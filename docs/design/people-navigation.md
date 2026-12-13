# People: easy to find

Status: plan, 2026-12-13. Nothing is built. Release if approved: 3.14.3 (158),
built on main at d8849255, sent to Play only after 3.14.2 (157) is live.

## What was asked

The owner, 2026-12-13: "its very hard to navigate to people". Neon reviewed
the navigation to People and scored it 3/10. The owner said yes to a plan
for Neon's fixes 1 to 5. This is that plan.

## What is true today (checked in the code)

- People lives only on the Remote control page, and only when remote control
  is on (`lib/remote/remote_screen.dart:553`, the People rows at :597). The
  ways there are the dashboard's globe (no label) or ⋯ › Settings › the home
  › Remote control, then a scroll.
- On the owner's signed-in phone the People row does two things: a tap on the
  word opens People, a tap on its switch asks "Turn People off?"
  (`lib/features/people/people_row.dart:95`). On any other phone the whole
  row is a switch (`:108`).
- The last step of turning People on, "That's everyone", goes back to Remote
  control, not to People (`people_on_screen.dart:600`, `pop(true)`).
- The gate's page has no way to People. Its one People item is the broker
  warning (`gate_page.dart:244`, `:320` `brokerOnly`).
- People's notifications carry no payload, so a tap opens nothing
  (`lib/alerts/alert_push.dart:399`, `showPeople`).
- A People home is named only from the People screen (`setHomeName`, called
  only at `people_screen.dart:359`). Until then every phone shows it as
  "Gate". The owner's invited person saw "שער" on 2026-12-12.
- The home switcher lists the phone's hubs and then every People home, with
  no filter by role (`lib/features/home/home_shell.dart:304`). The People
  list holds the owner's own home (role `owner`;
  `peopleOwnedHomeProvider`, `people_screen.dart:33`, finds it there). So on
  the owner's phone the home very likely shows twice: once as the hub, and
  once as "Gate". This comes from reading the code; no one has seen it on a
  phone yet.
- The People screen has + (Invite) as its one action, and a "Name this home"
  row at the top while unnamed (`people_screen.dart:595`, `:620`).

## The changes

No new text: every word below is already in the app in its 13 languages
("People", "Turn off", "Turn People off?", "Home name", "Name this home").
Nothing new is sent to any server. No new usage count (see Counts).

### 1. One address for People: `/connections/:id/people`

A new route, a sibling of `:id/people/move` (`app_router.dart:419`),
not its parent: the move screen keeps its own route. Its page decides what to
show, in place:

| This home, on this phone, at the tap | The page shows |
| --- | --- |
| Not yet read (the remote login, the founder status, People's state) | a spinner |
| Remote control is not on: no remote login, the founder pass ended, or the relay deleted the home (`remoteStateOf`'s `on`, `passEnded`, `deleted`; `founderStatusProvider`, as Remote control reads them) | replaced by the Remote control page (`Routes.homeRemote`, as the in-app link opens it today; counted as from Settings, see Counts) |
| Remote control on, and the hub says People is off (`peopleStateProvider` has a state with `on: false`) | the steps that turn People on (`PeopleOnScreen`), then the People screen (change 3) |
| People on, and this phone is the signed-in owner (`peopleOwnedHomeProvider`: asks the server, else the kept list) | the People screen |
| People on, and this phone is not the owner's (a family phone, or signed out) | the Remote control page, where its People switch is, as today |
| The hub's People state not heard (away, and this phone never turned People on) | the Remote control page, as today |

Why a route, not a pushed page: a route passes the router's `kioskRedirect`
(`lib/features/kiosk/kiosk.dart:149`), which sends every address but the
pinned dashboard back there. A wall display can't reach People, and neither
can a notification tap on one. Pages pushed with `MaterialPageRoute` skip
that check, so notification taps (change 8) must use the route.

`brokerOnly` (the gate page's broker warning) keeps opening `PeopleOnScreen`
directly and keeps popping back: it is not a turn-on.

### 2. A People row on the gate's page

One row: "People", the group icon, a chevron. It is the last row in the
card under the Open button (`gate_page.dart`, the `rows` card). If that card
has no other row, it holds only People. The row is a way in, not a switch.

What the row shows comes only from what the phone already keeps. The gate's
page makes no new server call (the Dec 12 design promised this): the remote
login (`remoteHomeProvider`), People's state from the hub
(`peopleStateProvider`), the sign-in and the kept People list
(`peopleHomesProvider`, no refresh).

| This home, on this phone | The row |
| --- | --- |
| Remote control not sold in this build, or it can't work for this home (the globe's rule: `remoteSoldForProvider`, `remoteFitsProvider`) | hidden |
| No remote login on this phone | hidden (decision D1) |
| Remote login, and the hub says People is off | shown: a tap opens the route |
| People on, and the kept list says this phone is the owner's (role `owner`, not pending, home id = this phone's remote login's `homeId`, the match `peopleOwnedHomeProvider` uses) | shown: a tap opens the route |
| People on, and this phone is not the owner's | hidden |
| Any of these not yet read, or the hub's People state not heard | hidden until known |

The route checks everything again at the tap (change 1), so a row that is
out of date can't open the wrong screen.

### 3. Turning People on ends on the People screen

`PeopleOnScreen` gets an `onDone`. When nothing is passed it still does
`pop(true)`, so `brokerOnly` and every other caller stay the same.

Two callers pass one, and both do the same thing on "That's everyone":
- the route's page;
- the People switch on Remote control. It keeps opening `PeopleOnScreen`
  directly, not the route, so the route can't send it back to another
  Remote control page.

What `onDone` does:
1. The button shows it is busy.
2. It runs the refresh that the row runs today on return
   (`peopleOnProvider`, `peopleOwnedHomeProvider` invalidated).
3. It reads the owned home.
4. It replaces the steps with the People screen, so there is no step back
   to Remote control.

If the server isn't reached and nothing is kept, so no owned home is found,
it pops as today. Back from People goes to Remote control, which refreshes as
`_open` makes it do today.

### 4. The People row on Remote control: a link on the owner's phone

| On this phone | Today | After |
| --- | --- | --- |
| People off | a switch row; on opens the steps | the same; the steps now end on People (change 3) |
| People on, signed-in owner | a row with a switch (a tap on the word opens People, a tap on the switch asks to turn it off) | a row "People ›" with no switch: a tap opens People |
| People on, not the owner's phone, or signed out | a switch row; a tap asks "Turn People off?" | the same |
| Owner or not, not yet known | a switch that can't be tapped | the same |
| Turned off, the server not yet told | "peopleDropLater" under the row | the same |

Limits and Presses stay where they are, under People, for every phone with
People on. They work with the home's key, with no sign-in, and moving them
into the People screen would hide them from a signed-out owner and from
family phones.

Turn off, for the signed-in owner, moves to the bottom of the People screen.
It is an outlined "Turn off" button, as at the bottom of Remote control. It
asks "Turn People off?" and runs the same `peopleTurnOff` as the row. The
row's `_turnOff` becomes one shared function, used by both. When People is
off, the People screen closes. A phone that is signed out or not the owner's
keeps its switch row on Remote control, so a way to stop People always exists
without a sign-in. Neither the privacy policy nor the user guide says where
People is turned off, so no text outside the app changes.

### 5. The home's name for People (decision D2)

The People screen's `_invite` (the + button, after the 3.14.2 no-gate stop)
asks for the name first, once per home on this phone, and only while the home
has no name. The ask is the existing name dialog, "Home name", filled in with
the hub's name in ZigDash (`Connection.name`, cut to 40 characters).

- Save sends it with `setHomeName`, as the name row does today, and then the
  invite opens.
- Cancel, or a refusal, opens the invite anyway. A refusal is a name the
  server won't take (1 to 40 characters once control, zero-width and bidi
  characters are stripped) or no answer. It shows the usual line
  (`peopleCallError`), and "Name this home" stays at the top.
- It is never asked again on this phone for that home (one kept flag).

Homes that already have People on get the same ask at their next Invite,
including the owner's own. People already invited then see the name at their
next refresh. The name is the owner's choice, typed or kept in that dialog,
so the policy's "Each Home's name, as its owner set it" (`store/PRIVACY.md:625`)
stays true.

### 6. The home switcher lists each home once

`HomeTitle` (`home_shell.dart:304`) leaves out a People home when two things
hold: its role is `owner`, and its home id matches the remote login of a hub
on this phone. A new small provider reads the phones' remote logins once
(`remoteHomeStoreProvider`), and while it loads, nothing is left out. On
the owner's other phone with no hub, the People home stays: there it is the
only way in. Without this, change 5 would make the owner's switcher show the
same name twice.

### 7. People in Settings › the home

One row, "People", under Remote control (`home_settings_screen.dart:98`). It
has the same rules as the gate page's row and opens the route.

### 8. A tap on a People notification opens People

`showPeople` gets a payload `people:<home>:<kind>`. It has no `|`, so
`AlertTap.parse` already returns null for it (`alert_push.dart:54`: fewer than
two parts). Both tap paths check for the People payload before
`AlertTap.parse`: the live one (`onDidReceiveNotificationResponse`, :156) and
the app's start (`takeLaunchTap`, :338). The kind is the text after the last
`:`.

| Notice (`relay/verifier/notices.mjs:21`) | Who gets it | A tap opens |
| --- | --- | --- |
| `phone_waiting` | the home owner's phones | People, where Approve is |
| `invite_accepted` | the inviting owner's phones | People |
| `link_used` | the link maker's phones, while they own the home | People |
| `move_pending` | the current owner's phones and the new owner's (pending ones too) | the app, as today: the hub's own move notice already opens the move screen |
| any, when no hub on this phone has that home id | | the app, as today |

"People" means `router.push` of the route (change 1) for the hub whose remote
login's `homeId` is the notice's `home`: the same id the verifier and
`peopleOwnedHomeProvider` use. Only Android shows People notifications
(`AlertPush.available`), so this part is Android only.

## Owner decisions

- **D1. The row when remote control is off on this phone.**
  - (a) Hidden *(recommended)*. A tap on "People" never lands on a page
    called Remote control, and no count changes.
  - (b) Shown, opening Remote control. It shows People to owners without
    Pro, but the Remote control page doesn't mention People. The policy's
    `remote` line (`PRIVACY.md:261`, "how it was reached (the button on the
    dashboard or Settings)") would also need "or a People row", and a new
    `from` value.
- **D2. The home's name.**
  - (a) Asked once at Invite, filled in with the hub's name *(recommended,
    change 5)*.
  - (b) Set from the hub's name, unasked, when People is turned on. It saves
    one tap, but it sends a name the owner didn't choose for People, so the
    policy line at `PRIVACY.md:625` would change.
- **D3. "Invite" in the + menu.**
  - (a) Not now *(recommended)*. It would sit next to "Share this home",
    which gives a phone the whole home at home, and with no explanation text
    the two can't be told apart. The policy's `add_menu` line
    (`PRIVACY.md:276`) lists the menu's rows by name, so it would also change.
  - (b) Yes, on the owner's phone with People on, opening the route with
    Invite started.

## Not in this plan

- The videos and "Watch how" (stopped 2026-12-12).
- Gates per person (later).
- Sharing other devices (cancelled).
- People homes in Settings › Homes.
- Moving "Invited to a gate? Sign in" up on setup.
- Renaming "Gate access" in Settings.

## Counts

None new, and nothing new is sent. The app has no People count today, and
this plan adds none. The one existing count touched: change 1 can open
Remote control. That is rare, only in the states listed there, and it is
counted the way the in-app link to it is counted today ("Settings").

How the result is read:
- Neon scores the navigation again on the built app, aiming for 9 or more,
  with the same tasks as the 3/10 review.
- The owner tries it on his phone.

## Steps

Each step is its own commit, tests first, on `feat/people-navigation` from
main.

- **Step A** (changes 1, 2, 3, 7): the route, the gate page row, the turn-on
  that ends on People, and the Settings row. It can ship alone.
- **Step B** (change 4): the Remote control row and Turn off on the People
  screen.
- **Step C** (changes 5, 6): the name ask and the switcher. Change 6 has to
  ship with or before change 5.
- **Step D** (change 8): notification taps.

If a step slips, the steps before it ship. Then:
- the built work is scored by Neon, 9 or more;
- emulator screenshots of each row of the tables in 2 and 4, plus the People
  screen;
- the version bump, the changelog and the AAB.

iOS gets steps A to C with the next iOS merge; step D is Android only.

## Tests (widget tests, the existing People fakes)

- **The route:** one test per row of change 1's table, including a kiosk test
  where the route goes back to the dashboard.
- **The gate page row:** one test per row of change 2's table. It also
  checks that no People server call is made while the gate page builds (a
  `PeopleClient` fake that counts calls).
- **Turning on:** "That's everyone" from the route shows the People screen;
  `brokerOnly` still pops; the Remote switch path ends on People, and Back
  shows Remote refreshed.
- **The Remote row:** one test per row of change 4's table. Turn off on the
  People screen asks, turns off and closes. The switch still turns off on a
  signed-out phone.
- **The name:**
  - the first Invite with no name asks, filled with the hub's name (cut at
    40);
  - Save sends it, Cancel goes on to Invite, a refusal shows the line and
    goes on;
  - a second Invite doesn't ask, and a named home never asks.
- **The switcher:** on a phone with the hub, the owner's People home is left
  out. On a phone without the hub, and for a home whose role isn't
  `owner`, it stays.
- **Notifications:**
  - the payload is read by the People branch and not by `AlertTap.parse`;
  - each row of change 8's table, live and at start;
  - Alerts payloads are unchanged (the existing tests pass).

## Risks

- **The People state away from home.** If the hub's state doesn't reach a
  phone away, the row stays hidden there, and the route shows Remote control
  as today. It never offers turn-on unless the hub itself said People is off,
  which is stricter than today's switch.
- **A notification for a home this phone lost.** No hub matches, so the app
  opens as today. It never opens another home: the match is by id only, with
  no fallback by name or "the only hub".
- **Turn off moves for the owner.** One more tap, for a rare action that
  removes access. The switch stays on every phone that can't open People.
- **Family phones.** A family phone with its own remote login sees the gate
  page's row while People is off. It could turn People on, as it can today
  from Remote control. Only how visible this is changes, not what the phone
  can do.
