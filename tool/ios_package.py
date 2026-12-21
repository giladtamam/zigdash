#!/usr/bin/env python3
"""Turns the unsigned App Store archive into the ipa to upload (docs/design/ios.md, Signing).

  tool/ios_package.py build/ios/archive/Runner.xcarchive   sign, export, check
  tool/ios_package.py --check build/ios/ipa/zigdash.ipa    check only

The archive is built without signing, so Xcode's export finds no entitlements
in it and gives the store build none: up to 162 an invite link never opened
the app and the widget was empty. So the archive is signed ad hoc first, with
the repo's entitlements files, and the ipa must have exactly those.
"""
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OPTIONS = ROOT / 'ios/ExportOptions.plist'
OUT = ROOT / 'build/ios/ipa'
WIDGET = 'PlugIns/ZigDashWidgets.appex'
# The bundles with entitlements: where they are in the app, id, entitlements file.
BUNDLES = [
    (WIDGET, 'com.giladtamam.zigdash.widgets', ROOT / 'ios/ZigDashWidgets/ZigDashWidgets.entitlements'),
    ('.', 'com.giladtamam.zigdash', ROOT / 'ios/Runner/Runner.entitlements'),
]


def run(*args):
    done = subprocess.run([str(a) for a in args], capture_output=True)
    if done.returncode:
        sys.exit(f'{" ".join(str(a) for a in args)}\nfailed:\n{(done.stderr + done.stdout).decode()}')
    return done


def sign(archive):
    """Ad hoc, the inside first: a bundle's signature covers what it holds."""
    app = archive / 'Products/Applications/Runner.app'
    adhoc = ['codesign', '--force', '--sign', '-', '--timestamp=none']
    for framework in (app / 'Frameworks').glob('*.framework'):
        run(*adhoc, framework)
    for path, _, entitlements in BUNDLES:
        run(*adhoc, '--generate-entitlement-der', '--entitlements', entitlements, app / path)


def export(archive):
    """Xcode signs it for the store, with the account it is signed in to."""
    shutil.rmtree(OUT, ignore_errors=True)
    run('xcodebuild', '-exportArchive', '-archivePath', archive, '-exportPath', OUT,
        '-exportOptionsPlist', OPTIONS, '-allowProvisioningUpdates')
    (ipa,) = OUT.glob('*.ipa')
    return ipa


def allows(profile, value):
    """Whether what a profile allows covers [value]."""
    if isinstance(value, list):
        return profile == '*' or isinstance(profile, list) and all(v in profile for v in value)
    return profile == value


def check(ipa):
    """What is wrong with [ipa]."""
    team = plistlib.loads(OPTIONS.read_bytes())['teamID']
    release = re.search(r'^version: (\S+)', (ROOT / 'pubspec.yaml').read_text(), re.M).group(1)
    wrong = []
    with tempfile.TemporaryDirectory() as tmp:
        run('ditto', '-x', '-k', ipa, tmp)
        app = Path(tmp) / 'Payload/Runner.app'
        run('codesign', '--verify', '--deep', '--strict', app)
        for path, bundle_id, entitlements in BUNDLES:
            bundle = app / path
            want = {
                'application-identifier': f'{team}.{bundle_id}',
                'com.apple.developer.team-identifier': team,
                'get-task-allow': False,
                'beta-reports-active': True,
                **plistlib.loads(entitlements.read_bytes()),
            }
            # Something extra is wrong too: a keychain-access-groups would move
            # where the saved logins are.
            has = plistlib.loads(run('codesign', '-d', '--entitlements', '-', '--xml', bundle).stdout)
            for key in sorted(want.keys() | has.keys()):
                if has.get(key) != want.get(key):
                    wrong.append(f'{bundle_id}: {key} is {has.get(key)}, not {want.get(key)}')
            profile = run('security', 'cms', '-D', '-i', bundle / 'embedded.mobileprovision').stdout
            allowed = plistlib.loads(profile)['Entitlements']
            for key, value in want.items():
                if not allows(allowed.get(key, []), value):
                    wrong.append(f'{bundle_id}: its profile does not allow {key}')
            info = plistlib.loads((bundle / 'Info.plist').read_bytes())
            built = f"{info['CFBundleShortVersionString']}+{info['CFBundleVersion']}"
            if built != release:
                wrong.append(f'{bundle_id}: it is {built}, pubspec says {release}')
            if b'\nAuthority=Apple Distribution: ' not in run('codesign', '-dvv', bundle).stderr:
                wrong.append(f'{bundle_id}: not signed by Apple Distribution')
    return wrong


def main():
    *option, path = sys.argv[1:] or ['']
    if option == ['--check']:
        ipa = Path(path)
    elif not option and Path(path).suffix == '.xcarchive':
        sign(Path(path))
        ipa = export(Path(path))
    else:
        sys.exit(__doc__)
    if wrong := check(ipa):
        sys.exit('\n  - '.join([f'DO NOT UPLOAD {ipa}', *wrong]))
    print(f'ready to upload: {ipa}')


if __name__ == '__main__':
    main()
