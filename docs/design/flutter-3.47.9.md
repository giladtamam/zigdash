# Flutter 3.47.9 (from 3.47.5)

2026-12-15. The owner asked for the iPad's VoiceOver fix in the next iOS version.
Flutter fixed the cause in a patch of the version we build with, so the fix is the
patch. The same patches close a security hole in our Android builds. No Dart code of
ours changes.

On main since 2026-12-15 (PR #118). Android has it in 3.16.2 (164), live on Google Play
since the same day. iOS gets it in the version after 3.16.1 (163).

## What is wrong

**VoiceOver, Voice Control and Switch Control get wrong places (iPhone and iPad).**
The page's elements report a place in the top left corner of the screen, at half their
size on an iPad and a third on an iPhone, without the side rail's width. Touching "Kitchen
plug" finds nothing, or another device. Normal touch isn't affected.

Measured on simulators (iOS 27), demo home, the same commit built with both versions.
Read from the accessibility tree that VoiceOver uses; not yet heard with VoiceOver on a
real device. How many of the page's elements on the screen report a wrong place:

| | 3.47.5 | 3.47.9 |
|---|---|---|
| iPad, opened again after closing (5 times each) | 29 of 29, every time | 0 |
| iPad, then the Devices tab | 15 of 15 | 0 |
| iPhone, opened upright | 0 | 0 |
| iPhone, turned sideways and back | 17 of 17 | 0 |
| iPhone, opened while sideways | 14 of 14 | 0 |

The rail and the bar are right in both. On the iPad it is every start, on every tab.

**Cause.** `home_shell.dart` has three layouts: bottom bar, side rail, no bars. When one
replaces another, the page moves to a new parent in the accessibility tree. Flutter's
`SemanticsObject.mm` then clears the page's parent after the new parent has taken it, so
the chain to the screen's scale and the rail's offset is cut. Flutter #100946 and
#182604, fixed by #189686 in 3.47.7.

**Android: forged certificates are accepted.** [GHSA-frr6-h895-5pxp](https://github.com/dart-lang/sdk/security/advisories/GHSA-frr6-h895-5pxp),
rated high, published 2026-10-23: the private keys of eight intermediate issuers
(eMudhra) can be computed, so someone between the phone and a server can make a
certificate for any name. Android apps built with Flutter before 3.47.8 accept it, and
our Android builds before 3.16.2 are such builds. iOS isn't affected: there the system checks
certificates. Our relay and chat servers run Node versions that already refuse them
(tested with the same versions).

What it means for ZigDash's own parts comes in here about two weeks after 3.16.2, when
most phones have it: this file is public.

## The change

- `.fvmrc`: 3.47.5 → 3.47.9, the last patch of 3.47. CI, `tool/flutter`,
  `tool/build_release.sh` and the GitHub agents read it from there.
- `pubspec.yaml`: the lowest Flutter allowed goes from 3.47.0 to 3.47.8, so no build can
  quietly go back to a version with the hole.
- The version in four files that name the SDK's folder, and in `.flutter-version`, which
  is meant for F-Droid and still said 3.32.5.

One version for both systems. 3.47.7 would be enough for VoiceOver and has neither of the
two changes below, but Android needs 3.47.8, and every later Flutter has them too.

## What comes with it

23 commits. Compared file by file, between the two SDKs on disk:

| Part | What differs | For us |
|---|---|---|
| iOS engine | `SemanticsObject.mm` only | the fix |
| Android engine, Skia, Impeller | nothing besides Dart, below | nothing |
| Framework | 4 files, the copy/paste menu (`ContextMenuButtonKind`) | we don't customise that menu |
| Icons, icon font | nothing | the icon table stays |
| Dart 3.13.4 → 3.13.7 | BoringSSL, 382 revisions; Android 14+ reads the certificate store that Google updates | the security fix, and the one real risk |
| Tools | Windows paths, plugin links, `flutter test` in workspaces | nothing |

**The risk is in the secure connections.** Two changes in BoringSSL:

1. **ML-KEM (post-quantum) is offered by default**, on Android and iOS. The first message
   grows by about 1.2 kB, and some old servers and boxes can't read that. Dart has no
   setting to turn it off. Chrome on computers has sent one as big since April 2024, and
   Home Assistant Cloud was changed for it that month. We found one such server, the old
   test site badssl.com: it reset 33 of 75 connections from the new version and none of 75
   from the old one.
2. **The code that follows a certificate up to its issuer** was rewritten on 2026-10-20.
   Android only: on iOS the system does that.

People run their own Home Assistant and brokers, so we can't test all of them. Seven weeks
after 3.47.8, the Flutter and Dart issue lists have no report of a connection that
stopped working. A home that is already connected tries again by itself after a reset.
Setup tries once, so there it would read as "can't reach it" until the next try.

## Checks

The same commit with both versions where it says "both".

| | What | Result on 3.47.9 |
|---|---|---|
| 1 | The steps of CI: generated code, analyze, all tests. And the five test files for the App Store build, with its settings | no changes, no issues, 3,891 pass, 30 skip (most are for the App Store build); 126 pass, 1 skips |
| 2 | VoiceOver's places, both, iPad and iPhone simulator | the table above |
| 3 | RunnerTests on an iPhone and an iPad simulator | pass |
| 4 | Release builds: iOS unsigned, Android for Play and for GitHub (R8 on) | all build |
| 5 | The Play release build on Android 13: first screen, demo home and its four tabs, the gate sign-in page with its text from the relay. On Android 16: installed over 3.10.3, opens | works |
| 6 | Connections, both, on Android 13, Android 16 and iOS, 5 times each: our five servers, the relay over WSS, Home Assistant's demo, Nabu Casa, DuckDNS, Let's Encrypt, three public brokers over TLS and two over WSS, through `HttpClient` and `mqtt_client` as the app uses them | 75 of 75 on both Androids, as with 3.47.5. 74 of 75 on iOS, where 3.47.5 had 75. The one was a 15 s timeout of test.mosquitto.org, a slow server that took up to 14 s to answer the old version too. Repeated: 40 of 40 logins with each version |
| 7 | Certificates, both, on Android 13 and 16 | the 14 public [test addresses](https://emudhra.we-have-a-problem.com/) of the compromised issuers: **3.47.5 accepts all 14, 3.47.9 refuses all 14**. 80 ordinary addresses from about 60 issuers: the same answer from both. Unknown issuer, expired and wrong name: refused, with the error the app looks for |
| 8 | 18 local servers with old settings, both, from Dart's command line on the Mac: TLS 1.2 with old ciphers, one curve only, small keys, SHA-1 | the same answer from both |
| 9 | CI on Linux: the golden images and the Android unit tests | pass (PR #118) |
| 10 | The release, 3.16.2 (164), against the live 3.16.0 (160): the two bundles file by file, and the update on Android 16 with both real bundles | only the version, `libapp.so` and `libflutter.so` differ; the Android code, resources and permissions are the same bytes. The home and the settings are kept, all tabs open |

**Stop if** a server that answered on 3.47.5 doesn't on 3.47.9, a bad certificate is
accepted, or a golden image changes.

## Releases

- **iOS:** the next version after 3.16.1. What's New: "VoiceOver finds everything in its
  place, also on an iPad and when the iPhone is held sideways."
- **Android:** 3.16.2 (164), live on 2026-12-15, to everybody: 3.16.0 plus this commit,
  and nothing from main, which also holds shared code from the iPhone work (the encryption
  wrapper, Pro and the setup reminder, among others) that no Android user has run yet.
  The review of the release (9 of 10) would have started with 20% for a day, because the
  build had not run on a real phone. We didn't: the few secure setups a day can't show
  anything in a day, and the Android side is the same bytes as the live version.
- The APKs on GitHub are built by the same script, so the next ones have it too.

**How we'll know that connections still work.** A server that can't read the bigger
message breaks off or stays silent. Setup counts that as `unreachable` or `certificate`
for a Home Assistant on the internet, and as `connack`, `login_no_answer` or `tls_failed`
for a broker on port 8883. Today that is 6 of the 46 sessions in 30 days that tried one of
the two (without Google's test robot). If it passes a quarter in the new version, on
Android or on iOS, we look at which servers they are. One automatic second try helps where
the break comes and goes, as at badssl.com. Against a server that never reads the message
only a setting in Dart would help, and there is none.

Not counted: a broker without a login, and homes that are already set up. There the sign
is a request for help or a review.

## Going back

Revert the commit. Flutter 3.47.5 stays in `~/development/flutter-3.47.5`, also because
3.16.1 is built with it and may have to be built again. On Android going back opens the
hole again, so a broken connection is better fixed forward.

## Not now

- **Flutter 3.50.** A new version of the whole framework, with changes to how things look.
- **Changing our layout** so that the page never moves in the tree. It would fix this one
  case, and Flutter's patch fixes all of them.
- **A test of our own for the positions.** The cause is in Flutter's engine, which our
  tests don't run. Flutter added its own test with the fix. The pin's floor in
  `pubspec.yaml` is our guard.
