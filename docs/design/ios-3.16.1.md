# iOS 3.16.1 (163): the App Store build gets its entitlements

Status: plan scored 9 (rev 2, 2026-12-15); built work scored 9. Go from the
owner: "do the release".
iOS only. Branch `release/ios-3.16.1`, from `ios/merge-3.16` (the live 3.16.0
line, with main merged).

## The problem

Two things the code has had for weeks never worked in an App Store build:

- **An invite link never opens ZigDash.** `https://zigdash.app/i/<token>`
  opens the website, which can only send the person to the App Store.
  (Since 2026-12-15 a sign-in with the invited address joins the Home
  anyway, so nobody is stuck. The link is still what the email tells people
  to tap.)
- **The Home Screen widget has no devices.** The app writes them where the
  widget can't read: Edit Widget shows an empty list.

The code is right, and so are both entitlements files. The builds were not
signed with them. App Store Connect's record of builds 153 (3.12.1), 161 and
162 (3.16.0, live) says the app and the widget each have
`application-identifier`, the team, `get-task-allow` and
`beta-reports-active`, and nothing else.

Why: the team has no registered device, so Xcode can't sign an archive for
development, so we archive with `--no-codesign`. The export then signs for the
store with the entitlements it finds in the archive: none.

## Measured before this plan

| Check | Result |
|---|---|
| A copy of 162's archive, signed ad hoc with the App Group entitlement, then exported as usual (locally, nothing uploaded) | The store-signed app and widget both have the App Group; `codesign --verify --deep --strict` passes; the export adds no `keychain-access-groups` |
| A simulator build (those do get the entitlements) and `simctl openurl` with a made-up token | Fresh install: ZigDash opens on Invite. Running in the background: the same. `zigdash.app/gate/` stays in Safari |
| The same build's App Group | `widgets.data` is there after the first start |
| Apple's copy of the site's link file | 200, our team and app, `/i/*` only |
| App IDs | App Groups on for both; **Associated Domains off** for the app |

## Decision

Keep the unsigned archive. Sign it ad hoc with the repo's two entitlements
files, let the export sign it for the store as before, and refuse the result
unless the app and the widget have exactly the entitlements the files say.

Not chosen: registering a device and signing for development (one more thing
that expires, and the export signs again anyway); a local distribution
certificate with manual profiles (a private key to keep and renew).

## Changes

### 1. Apple's side, once

Turn on Associated Domains for the App ID `com.giladtamam.zigdash`
(`POST /v1/bundleIdCapabilities`). If our API key may not, the owner ticks it
at developer.apple.com › Identifiers. Xcode makes the store profile again at
the next export. Live builds don't depend on it. Undo: turn it off.

### 2. `tool/build_release.sh ipa` does the whole thing

Today it calls `flutter build ipa` with signing on, which this team can't do;
the real releases were typed by hand. It becomes:

1. Pro is on unless `ZIGDASH_PRO_LIVE=0`, as in the Play build (today the
   `ipa` target leaves it **off**), and the App Store id (public) is in the
   script. Then the same guard as `bundle`: no analytics key or no Pro, no
   build.
2. `flutter build ipa --release --no-codesign`, with the defines it has.
3. `tool/ios_package.py <archive>`, new, one file:
   - signs ad hoc, inside out: frameworks, the widget, the app;
   - empties `build/ios/ipa/` and exports there, with
     `-allowProvisioningUpdates` (the Apple account in Xcode) and a new
     `ios/ExportOptions.plist`: App Store, automatic signing, our team,
     `destination: export`, so nothing leaves the Mac;
   - **fails** unless the exported app and widget each pass:
     - the entitlements are exactly these, values included: our team and app
       ids, `get-task-allow` false, `beta-reports-active` true, and what
       `Runner.entitlements` or `ZigDashWidgets.entitlements` says. Something
       extra fails too: a `keychain-access-groups` would move where logins are
       saved;
     - the embedded profile allows them;
     - it is signed by Apple Distribution, and
       `codesign --verify --deep --strict` passes;
     - version and build are pubspec's, in both.
   - `--check <ipa>` runs the checks alone. Their own test: an ipa exported
     the old way must fail.

The upload then sends **that file** (`xcrun altool`, `--validate-app` first,
our API key), not a second export.

### 3. The demo home in the widget

`iosWidgetHome` (lib/shortcuts/ios_widgets.dart) says the demo home can be
reached over MQTT, so its widget would show a power button that can only
answer "Can't reach home". Apple's reviewer uses the demo home. With
`isDemoConnection(c.host)` it becomes `direct: false`: the widget shows the
device and a tap opens it in ZigDash, as for a Home Assistant home. One
condition and a test. With it, one line in the same file: a password is shared
only for a home with a username, so an empty one never sends a login MQTT
doesn't allow.

And one in Swift: builds up to 162 wrote the widget's data into the app's own
preferences, the only place they could. That copy (home names, addresses, user
names, device names; no passwords) is removed when 163 writes the new one.
Otherwise a home deleted later would stay in it, and the privacy policy says it
goes.

The privacy manifests name the shared preferences (Apple's reason `1C8F.1`): one
line in the app's, and a new one in the widget, as Apple wants it in each bundle
that uses them.

### 4. Version and texts

- pubspec `3.16.1+163`.
- What's New, 13 languages: two new lines, then 3.16.0's list (it went live on
  2026-12-14, so most people come from 3.12.1 and never saw it):
  - "Invite links now open ZigDash: tap the link in the email and the invite
    opens in the app."
  - "Home Screen widgets now find your devices: open ZigDash once, then add or
    edit the widget (iOS 17 or later). On your home's Wi-Fi, a tap switches a
    light or plug or moves a shutter; with Home Assistant it opens the device
    in ZigDash."
- Review notes: the same two, and how to see the widget with the demo home.
- docs/design/ios.md: how a release is signed, and the trap.

No change to the policy, the server or Android. The site's invite page keeps
its iPhone text: it is what a person without the app sees, and what Gmail's
own browser shows. Only a comment in it goes stale; fixed after 163 is live.

## What an update changes for someone who has ZigDash

- **Saved logins and the People sign-in stay.** The app saves them with no
  access group, so iOS uses the default one. Apple: "An app group can't ever
  be the default, because the app ID is always present and appears earlier in
  the list" (Sharing access to keychain items among a collection of apps). We
  have no keychain groups of our own.
- **The widget's data** is written again at every start and on each change, so
  it is there after the first start of 163. A widget already on the Home
  Screen says "Choose a device" until someone does.
- **The widget's passwords** (only for brokers it reaches itself) go to the
  App Group's Keychain. The list is replaced each time, so a deleted home's
  password goes with it.
- **Gates are never offered** in the widget (gate-press.md §3.5; tests exist).
- **No new permission question.** Extensions share the app's Local Network
  answer (Apple, TN3179).
- **A link only opens the invite screen.** Joining still takes a sign-in with
  the invited address and a tap.

## Order and gates

1. `ios/merge-3.16` goes to main first, in its own PR.
2. This plan scored 9 or more.
3. Build. `flutter analyze`, the full tests, RunnerTests, the smoke test. On a
   simulator:
   - **the update**: in a build without the entitlements, as live, set up a
     home on a broker with a username and password (on this Mac); put a build
     with them over it, and the home still connects without asking;
   - the widget: add it, pick a device and tap it, with that home (so with the
     shared password) and with the demo home.
4. The capability, the archive, the export, the check.
5. The built work scored 9 or more.
6. Upload. Once processed, App Store Connect's record for 163 must show
   Associated Domains on the app and the App Group on both.
7. One check on a real device through TestFlight, by the owner, as an update
   over 3.16.0. Only a device enforces the store's signing, so I'd not skip it:
   - the gate is still there without signing in again;
   - the invite email's link opens ZigDash;
   - the widget lists a device, and a tap on it works at home.
8. Version 3.16.1 with the texts, submit, release after approval.
9. When live: a PR to main, and the site's comment.

## If it goes wrong

- Steps 4 to 7 fail: nothing is submitted; 3.16.0 stays.
- After release there is no going back on the App Store, only build 164. The
  worst case for links and widgets is what people have today. What must not
  break is a saved login, so it is tested first in steps 3 and 7.

## Not in this release

Widget texts in other languages (the Swift ones are English today), widget
buttons away from home (the relay), scene and group widgets, notifications on
iPhone, links from Gmail's own browser (it opens the page, which says what to
do).
