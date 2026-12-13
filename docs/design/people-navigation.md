# People: easy to find

Status: plan, revision 6.1, 2026-12-13, scored 9/10 by Neon. Approved by the
owner on 2026-12-13 with every decision as recommended: D1 (b), D2 (a),
D3 (a), D4 (a). Being built on `feat/people-navigation`. Release:
3.14.3 (158), built on main at d8849255, sent to Play only after 3.14.2 (157)
is live.

## What was asked

- The owner, 2026-12-13: "its very hard to navigate to people". Neon
  reviewed the navigation to People and scored it 3/10. The owner said yes to
  a plan for Neon's fixes 1 to 5.
- Then the owner: "People is for gate users, it should be on the gate page".
  So this revision makes the gate's page People's home, and takes People off
  Remote control. One thing stays there: a phone that can't open People
  keeps the switch, so People can always be stopped without a sign-in.
- Neon, asked to compare three entry points against the gate's page alone,
  scored three entry points 7.5 and the gate's page alone 8.5–9, with these
  additions: an arrow on the gate tile's name, the row kept away from home,
  Presses left to the gate's History, and the off switch kept on Remote
  control for phones that can't reach People. All are in this revision.
- Revision 6 scored 9/10, with no blocking issue. Revision 6.1 takes its
  three small points: `peopleHeard` also ignores an error that carries an
  older value, the wording on when the manager clears its endpoint is
  exact, and step A now carries the fresh-state work it depends on.
- Revision 5 scored 8/10. Its one blocking issue is fixed in revision 6:
  on the relay, `peopleStateProvider` yielded nothing, and Riverpod 2.6.1
  keeps the previous value through a rebuild, so readers still saw the state
  heard at home. It now yields `null` there (change 4, "Only fresh states").
  Revision 6 also takes Neon's four smaller points: the route's errors and
  its wait (change 2), the gate row's login check (change 1), the
  notification scan's errors (change 7), and reconnect tests that drop first.
- Revision 4 scored 8/10. Its one blocking issue is fixed in revision 5:
  the phone's MQTT session cache replayed a state heard at home after the
  phone had left. `peopleStateProvider` now counts only states from the
  current connection to the hub's own broker (change 4, "Only fresh
  states").
- Revision 3 scored 8/10. Its two blocking issues are fixed in revision 4:
  - the hub never seals an "off" (`hub/src/people.js:654`), so "off" is read
    plain, as `peopleSetAndWait` already reads it (`people_hub.dart:190`);
    only an "on" has to be sealed before it is kept;
  - a state heard from the hub always wins over what the phone kept (changes
    1 and 2).
- Revision 2 scored 7/10. Its three blocking issues are fixed in revision 3:
  - how `people.seen.<id>` is written, checked and read (change 4);
  - the gate row's checks: the login still loading, turning on only straight
    at home, the sign-in, and a home turned off (change 1);
  - row 2 of the route, which now reads only what the phone keeps, catches a
    deleted home, and uses `replace` (change 2).
- Revision 1 scored 6/10. Its four blocking issues are fixed below:
  - away from home (change 2's table, and the gate row);
  - the route page deciding once (change 2);
  - the hand-over from the steps to People (change 3);
  - the switcher never hiding the home on screen (change 6).

## What is true today (checked in the code)

- People lives only on the Remote control page, and only when remote control
  is on (`lib/remote/remote_screen.dart:553`; the People, Limits and Presses
  rows at :597). The ways there are the dashboard's globe (no label) or ⋯ ›
  Settings › the home › Remote control, then a scroll.
- On the owner's signed-in phone, the People row does two things: a tap on
  the word opens People, and a tap on its switch asks "Turn People off?"
  (`lib/features/people/people_row.dart:95`). On any other phone the whole row
  is a switch (`:108`).
- The last step of turning People on, "That's everyone", goes back to Remote
  control instead of to People (`people_on_screen.dart:601`, `pop(true)`).
- The gate's page has no way to People. Its one People item is the broker
  warning (`gate_page.dart:244`, `:320` `brokerOnly`). The page opens from
  three places:
  - the gate tile's header, the name and chip (`gate_tile.dart:42`,
    `device_tile_panel.dart:150`);
  - the Devices list (`devices_screen.dart:96`);
  - a gate notification.

  A kiosk opens the tile's sheet instead.
- The hub never sends People's state through the relay (`hub/src/engine.js:269`,
  `remoteMirrored`; `people_hub.dart:347`). Away from home, a phone knows
  only what it kept itself: `people.on.<id>`, which is set only on the phone
  that turned People on (`people_on_screen.dart:404`), so
  `peopleStateProvider` never gets a value. `peopleOnProvider` falls back to
  the kept `people.on.<id>` (`people_hub.dart:390`).
- People's notifications carry no payload, so a tap opens nothing
  (`lib/alerts/alert_push.dart:399`, `showPeople`).
- A People home is named only from the People screen (`setHomeName`, whose
  only caller is `people_screen.dart:359`). Until then:
  - the home switcher shows it as "Gate" (`home_shell.dart:305`);
  - its notifications are titled "ZigDash" (`alert_push.dart:408`);
  - the owner's invited person saw "שער" on 2026-12-12.
- The home switcher lists the phone's hubs, then every People home, with no
  filter by role (`home_shell.dart:304`). The People server lists the owner's
  own home with role `owner` (`relay/verifier/gates.mjs:92`), so on the
  owner's phone the home shows twice: once as the hub, and once as "Gate".
  This is read from the code; no one has seen it on a phone yet.
- The People screen's one main action is + (Invite or New link, `:595`).
  Above the list it shows a no-gate line when nothing can be shared (`:618`),
  then the home's name row, "Name this home" while unnamed (`:620`).

## The changes

No new text: every word below is already in the app in its 13 languages
("People", "Remote control", "Limits", "Turn off", "Turn People off?", "Home
name", "Name this home"). No new usage event, and nothing new is sent to the
People server. One existing count gets one new value (see Counts).

### 1. A People row on the gate's page

One row: "People", the group icon, a chevron. It is the last row in the card
under the Open button (the `rows` card in `gate_page.dart`). If that card has
no other row, it holds only People. The row is a way in, not a switch.

The gate's page makes no People server call. For People, the row reads only
what the phone keeps or hears from the hub:
- the remote login (`remoteHomeProvider`);
- `peopleOnProvider` and `peopleStateProvider`;
- the People sign-in and the kept People list (`peopleHomesProvider`, no
  refresh).

Its first row uses the globe's own rule (`remoteSoldForProvider`). In a build
where Pro isn't sold, that rule may ask the relay about a founder's pass, at
most once a day (`founder.dart:149`). The dashboard's globe already does the
same.

| This home, on this phone (the first row that holds) | The row |
| --- | --- |
| Remote control not sold, or can't work for this home (the globe's rule: `remoteSoldForProvider`, `remoteFitsProvider`; the dashboard's globe reads the same) | hidden |
| The remote login not settled: still loading, or an error, even one that still carries an older value. It counts only when `remoteHomeProvider`'s value `is AsyncData`, `!isLoading` and `!hasError`. | hidden |
| No remote login on this phone (read, and none) | shown, opening the route's People page with the one "Remote control" button (decision D1) |
| Connected straight to the hub's broker (`MqttEndpoint.local`, which turning on needs, `people_on_screen.dart:140`), and the hub's People state, heard (`peopleHeard`), says off (`!state.on`; the hub never seals an off, `hub/src/people.js:654`) | shown: a tap opens the route (turning on) |
| All three of the following hold. The row is shown, and a tap opens the route (People), at home and away. | |
| (1) Signed in to People (`peopleSessionProvider` has a session) | |
| (2) The kept list says this phone owns the home: role `owner`, not pending, its id equal to the remote login's `homeId` (the match `peopleOwnedHomeProvider` uses) | |
| (3) People is on. If the hub's People state is heard (`peopleHeard`, change 4: a state from the current direct connection to the hub's broker), its `on` is the answer, and nothing kept can overrule it. If none is heard (away, or not yet): `peopleOnProvider`'s kept answer, or, on a phone that never turned People off itself (`people.on.<id>` is not `false`), the kept list entry isn't `offline` | |
| Anything else: a family phone, signed out, a session the server ended, or a home turned off | hidden |

So the owner's phones show the row at home and away. That includes the
owner's other phone, which never turned People on itself (rule 3's second
half). After the owner turns People off, the server still lists the home as
theirs, but `offline` (`relay/verifier/gates.mjs:93`), and `people.on.<id>`
is `false`. So the row stays hidden, and it is never a way into a dead end.
The route checks everything again at the tap (change 2).

### 2. One address for People: `/connections/:id/people`

A new route, a sibling of `:id/people/move` (`app_router.dart:419`), not its
parent, so the move screen keeps its own route. Used by the gate row and by
notification taps (change 7).

**It decides once.** On opening, it shows a spinner while it reads, picks a
target from the table below (the first row that holds), and keeps it. It
never re-decides from `ref.watch`. That matters because the hub publishes
"People on" in the middle of the turn-on steps (`people_on_screen.dart:397`),
before the Engine is registered and before "That's everyone". The one move
it makes by itself is from the steps to People (change 3).

| # | Holds when | The page shows |
| --- | --- | --- |
| 1 | No such connection on this phone | the start page (`go`) |
| 2 | Remote control can't work here or isn't sold, there is no remote login, or the home is ended or deleted. See the note below the table. | a People page with the group icon and one button, "Remote control" (existing words). The button opens `Routes.homeRemote` with `from=people`, using `context.replace`, so Back from Remote control returns to the gate's page and not to this stale page (D1). |
| 3 | Connected straight to the hub's broker (`MqttEndpoint.local`), and the hub's People state says off (`!state.on`). See the note on reading the state below the table. | the turn-on steps, then People (change 3) |
| 4 | Signed in, and this phone owns the home: `peopleOwnedHomeProvider` (it asks the People server, or uses the kept list if the server isn't reached), not pending. And People is on: the state kept from row 3, when there is one, decides alone. With none: `peopleOnProvider`, or `people.on.<id>` is not `false` and the home isn't `offline`. | the People screen |
| 5 | Anything else: a family phone, signed out, away with nothing known, or a hub that says off when the phone isn't straight on its broker | the Remote control page, through the router (`replace` with `Routes.homeRemote`, `from=people`), where the off switch is (change 4) |

**Reading the hub's People state, before row 3.** The page reads it whenever
the phone talks to the hub's own broker, either straight at home or through
the home's remote address, and waits for it for at most 5 s. Through the
relay it never comes (`hub/src/engine.js:269`), so the page doesn't wait
there.
- For the wait, the page holds `ref.listenManual(peopleStateProvider(id),
  …, fireImmediately: true)` and closes it in a `finally`. The listener keeps
  the `autoDispose` provider, and its MQTT watcher, alive for the whole
  wait. A bare `ref.read(….future)` has no listener: the provider could be
  disposed during the wait, and its watcher released after `releaseGrace`
  (3 s, `mqtt_manager.dart:1331`).
- The wait ends at the first settled state: a value that `is AsyncData`, is
  not loading, and is not `null`. A value carried over a rebuild
  (`isReloading`) is not one.
- With no connection yet when the page opens (a cold start from a
  notification tap), the same 5 s also covers the connection. The page
  listens to `connectionEndpointProvider(id)` too, and the wait ends at once
  when the connection lands on the relay.
- The state read, or none, is kept in the page's own state for rows 3 and 4.

**Errors never leave the spinner up.** The page catches secure-storage
errors from `remoteHomeStoreProvider.read` and `readFounder`
(`remote_home.dart:66`, `:88`), which don't catch them themselves:
- an unreadable login counts as no login (row 2);
- an unreadable founder status counts as none;
- an error from `peopleOwnedHomeProvider`, which reads the same storage and
  the People sign-in (`people_screen.dart:33`), counts as not owned: row 4
  doesn't hold, and the page goes on to row 5.

Reading the hub's state ends in one of three ways: a settled state, the 5 s
limit, or the stream failing (an `AsyncError`). Only a settled state is a
state; the other two count as no state. A stream that ends with nothing
leaves the provider loading, so the 5 s limit ends that wait too.

**Row 2 reads only what the phone keeps.** Sold is `remoteSoldProvider`, or
the kept founder status (`remoteHomeStoreProvider.readFounder`) says
`founder`. Not `remoteSoldForProvider`: that one watches
`founderStatusProvider`, which can call the relay (`founder.dart:149`).
"Ended or deleted" is the kept status's `deleted`, for any home, or
`endedAt(now)`. `endedAt` alone misses a deleted home that isn't a founder's
(`founder.dart:42`).

Row 4's second half covers the owner's other phone when it is away from
home. That phone never set `people.on.<id>`, but the server knows the home is
on.

Why a route and not a pushed page:
- A route goes through the router's `kioskRedirect` (`kiosk.dart:149`), which
  sends every address except the pinned dashboard back there, so a wall
  display can't reach People.
- Pages pushed with `MaterialPageRoute` skip that check.

`brokerOnly` (the gate page's broker warning) keeps opening `PeopleOnScreen`
directly, and keeps popping back.

### 3. Turning People on ends on the People screen

A small new widget, `PeopleFlow`, holds the two screens in its own state.
First it shows the turn-on steps (`PeopleOnScreen`), then the People screen.
There is no route replacement, so nothing calls `Navigator.pushReplacement`
on a router page.

`PeopleOnScreen` gets `onDone(PeopleHome owned)`. Without it, the screen
still does `pop(true)`, so `brokerOnly` and every other caller stay the same.

**On "That's everyone":**
1. The button shows it is busy.
2. The People list is refreshed.
3. The owned home is found: role `owner`, not pending, its id equal to the
   login's `homeId`.
4. `onDone(owned)` runs, and `PeopleFlow` shows People.

If no owned home is found (the server isn't reached and nothing is kept), the
screen pops as it does today.

**`_keys()`** also refreshes the People list (`unawaited`) right after it
keeps "People on" (`people_on_screen.dart:404`). So a Back before "That's
everyone" still leaves the list right for the gate row.

The route's page shows `PeopleFlow` in place.

### 4. Remote control keeps only a way to stop People

On the Remote control page (`RemoteState.on`), the People area becomes the
following. The owner is decided from what the phone keeps, with no People
server call: the kept list and the sign-in (`peopleHomesProvider`,
`peopleSessionProvider`).

| On this phone | Today | After |
| --- | --- | --- |
| People off | a switch row that turns it on | nothing: turning on starts from the gate's page |
| People on, this phone owns the home (signed in), and the home has a gate whose page opens | the row with a switch, then Limits and Presses | nothing: it is all on the gate's page and in People |
| People on, and either the phone isn't the owner's, it is signed out (including a sign-in that can't be read), or the home has no gate left (`homeGatesNow(...).gates.gates` empty, which also holds while the gate list can't be trusted; a gate unmarked or removed leaves no gate page) | the switch row ("Turn People off?"), Limits, Presses | the switch row only. People can always be stopped without a sign-in, and without a gate page. |
| Owner or not, not yet read (the sign-in still loading, with no value yet) | a switch that can't be tapped | nothing until it is read |
| People off, and the off still waiting for the server (`peopleDropWaitingProvider`) | "peopleDropLater" under the row | the same line, in a slot of its own, since the row it sat under is gone |

**Away from home** (People's state never crosses the relay): a family phone
didn't turn People on itself, so today it has nothing kept, and its switch
shows off. The fix is a new key on the phone, `people.seen.<id>`: the hub's
People state last heard at home.

- **Only fresh states** (this part goes in with step A, since the gate row
  and the route read it): `MqttManager` keeps the newest message per topic for
  the whole app session (`_latest`, `mqtt_manager.dart:355`). It hands that
  message to every new watcher (`:1298`), even after the phone has moved
  from the home's broker to the relay. So `peopleStateProvider` changes in
  four ways:
  1. Its type becomes `StreamProvider.autoDispose.family<PeopleHubState?,
     String>`. It first awaits
     `ref.watch(connectionEndpointProvider(id).future)`. A `.future` watch is
     told of every new value of the stream (riverpod 2.6.1,
     `async_notifier/base.dart:292`), so the provider starts again whenever
     the endpoint changes.
  2. On any endpoint other than `MqttEndpoint.local` and
     `MqttEndpoint.remote` (the relay, or `null` while there is no
     connection), it yields `null` and ends. Yielding nothing would not do:
     Riverpod 2.6.1 keeps the previous value through a rebuild
     (`stream_provider/base.dart:166`, then `copyWithPrevious` with
     `hasValue: true`), so `.valueOrNull` would still give the state heard at
     home. The `null` clears it for every reader at once: `peopleOnProvider`,
     the gate row, Remote control, the People screen
     (`people_screen.dart:282`) and Limits (`people_limits_screen.dart:125`).
     Each of them reads `.valueOrNull?.…` today, so the nullable type changes
     no reader's code beyond the helper below.
  3. On `local` or `remote` it subscribes at once, with no `null` first, so
     the route's wait never takes a made-up "no state".
  4. It drops every message from an earlier connection
     (`m.connectionGeneration != mgr.connectionGeneration`, in place of
     today's `< 0`, `people_hub.dart:376`).

  The manager emits `null` at the start of every connection attempt
  (`mqtt_manager.dart:466`) and when it ends a connection itself (`:1111`,
  `:1219`, `:1234`). It emits the next endpoint only when the new connection
  is adopted, after the generation has gone up (`:564`, then `:603`). A drop
  the manager didn't ask for (`_onDisconnected`, `:1494`) leaves the
  endpoint as it was until the next attempt, which begins at `:466` after the
  backoff. Until then the last state heard is still the newest there is. So
  the state is cleared before any new connection, not only on the way to
  the relay.

  Riverpod can fold two endpoint changes into one rebuild, for example while
  the app is in the background. That rebuild may start on `local` or
  `remote` still carrying the old connection's state. So every reader takes
  the state through one helper, `peopleHeard`, which is `v.asData?.value`
  (`common.dart:612`). It gives a value only from an `AsyncData`:
  - a value carried over a rebuild that a watched dependency caused is an
    `AsyncLoading` (`isReloading`, `common.dart:597`), so it gives `null`;
  - an error that still carries an older value is an `AsyncError`, so it
    gives `null` too;
  - a plain refresh (`ref.invalidate`) stays an `AsyncData` while it reads
    again on the same connection (`isRefreshing`), so the value stays
    shown.

  The effects:
  - Leaving home clears the state heard at home, and the kept keys answer
    from then on.
  - A refresh after turning off away can't bring back an old "on", or
    rewrite `people.seen` with it.
  - A new connection waits for its own retained state, which the broker
    sends at once.

  `peopleSetAndWait` makes its own subscription and checks the seal's time
  (`people_hub.dart:186`), so it is not affected.
- **Writing it:** `peopleStateProvider` sets it to `true` only on a sealed
  state that says on (`enginePub` checked with the home key,
  `people_hub.dart:82`). That is the same rule `peopleKeepCaps` follows
  (`:379`). An "on" that anyone on the broker could have written is never
  kept.
- **Removing it:** it is removed on any state that says off. The hub never
  seals an off (`hub/src/people.js:654`), and `peopleSetAndWait` reads an off
  the same way (`people_hub.dart:190`).
- **Reading it:** with no heard state (`peopleHeard` is `null`),
  `peopleOnProvider` returns `people.on.<id> == true ||
  people.seen.<id> == true`. It is not a `??`
  chain, because `peopleTurnOff` stores `false`, not nothing (`:412`), and a
  `??` would stop there. A family phone away then shows the off switch while
  People is on. It knows that only if it had the gate's page or Remote
  control open at home since People was turned on.
- **Keeping `people.on.<id>`'s meaning:** it still means "this phone turned
  People on", because the daily broker check reads it (`:473`), and so does
  remote control's turn-off (`remote_screen.dart:348`).
- **Clearing it:** `people.seen.<id>` is cleared where `people.on.<id>` is:
  People off, its forgetting (`:446`), and remote control off
  (`remote_screen.dart:355`, which then calls `peopleForgetOn`).

On the People screen, the owner's ⋯ menu in the top bar gets:
- **Limits**, which opens `PeopleLimitsScreen` as today. It talks to the hub
  only, so it works even when the People server can't be reached.
- **Turn off**, which asks "Turn People off?" and then runs the same
  `peopleTurnOff` as the switch.

The + button stays the screen's one main action.

**Presses goes away.** The gate's History, one row below People on the
gate's page, already shows People's presses and marks them
(`gate_history.dart:319`, the rows marked `p`). It works for family phones
and signed-out owners too.

The switch's `_turnOff` becomes one shared function:
- **It returns whether the hub was told.** The People screen closes only
  then. When the hub didn't answer, the screen stays, with the usual line.
- **The server not reached:** the hub was told, and the server is told at
  the next start. The People screen shows "peopleDropLater" as a short line
  as it closes, because the row that used to show it is gone.
- **Afterwards:** it refreshes `peopleStateProvider`, `peopleOnProvider`,
  `peopleDropWaitingProvider` and `peopleBrokerOpenProvider`.
  - The state is refreshed too because away, an off goes through the relay
    and the hub's new state never comes back. Without that, a state heard
    earlier at home would still say on.
  - The broker refresh stops the gate's page under People from keeping a
    broker warning that no longer applies.
- **While it runs**, the screen's other actions wait (`_working`).
- **No People server needed:** it works when the server can't be reached,
  because it talks to the hub.

When the route closes, the gate's page refreshes `peopleOnProvider`,
`peopleSessionProvider` and `peopleBrokerOpenProvider`. So Back after a
turn-on left halfway, or after the server ended the sign-in, always shows the
row right. `_keys()` refreshes `peopleOnProvider` too, where it keeps
`people.on.<id>` (`people_on_screen.dart:404`).

`PeoplePressesRow` and `PeopleLimitsRow`, and their tests, go once Remote
control no longer shows them. `PeopleLimitsScreen` stays.

Neither the privacy policy nor the user guide says where People is turned
off, so no text outside the app changes.

### 5. The home's name for People (decision D2)

On the People screen, `_invite` (the + button's Invite, after the 3.14.2
no-gate stop) asks for the name first:
- once per home on this phone (one kept flag, by the People home's id);
- only while the home has no name.

The ask is the existing name dialog, "Home name", filled in with the hub's
name in ZigDash (`Connection.name`). The name is cut to 40 code points
(`runes`), as `cleanModel` does (`people_client.dart:245`), so an emoji is
never split. That matches the server's count (`invites.mjs:81`,
`[...clean].length`). The dialog, the save and the refresh all run under
`_working`, so a double tap doesn't ask twice.

- **Save** sends it with `setHomeName` directly. Not through `_once`, which
  would reload three lists just before Invite opens. Then the People list
  is refreshed, and Invite opens if the screen is still on top.
- **Cancel** opens Invite anyway.
- **A refusal or no answer** shows the usual line and then opens Invite. A
  refusal is a name the server won't take once control, zero-width and bidi
  characters are stripped.

Homes that already have People on get the same ask at their next Invite, the
owner's own included. Invited people see the name at their next refresh.
The name is one the owner chose, typed or kept in the dialog, so the policy's
"Each Home's name, as its owner set it" (`store/PRIVACY.md:625`) stays true.

The People screen also takes the name from the refreshed list when it loads.
So a home named on another phone shows its name even when the screen opened
with none.

### 6. The home switcher lists each home once

`HomeTitle` (`home_shell.dart:304`) leaves out a People home when all of
these hold:
- its role is `owner`;
- its id equals the remote login `homeId` of a hub on this phone;
- it is not the entry on screen now.

Those `homeId`s come from a provider that watches the phone's connections and
each `remoteHomeProvider(id)`. Every change to a remote login already
invalidates that provider, so the list follows remote control turning on or
off, and a hub being removed. While it loads, nothing is left out.

The entry on screen is never left out. Otherwise an owner whose last page was
their own People home would get a blank title and no switcher to leave it
(`people_home_screen.dart:49`, `:132`). On the owner's other phone with no
hub, the People home stays: it is the only way in there. Without this
change, change 5 would show the same name twice in the owner's switcher.

### 7. A tap on a People notification opens People

`showPeople` gets a payload `people:<home>:<kind>`.
- People home ids are `[A-Za-z0-9_-]{1,64}` (`people_homes.dart:20`), and
  `PeoplePushNotice.decode` (`people_notice.dart:32`) will now refuse any
  other. So no `:` or `|` can get in.
- `AlertTap.parse` returns null for this payload (`alert_push.dart:54`, fewer
  than two `|` parts). People taps go to their own `AlertPush.peopleTaps`
  stream, from the live handler (:156), and through `takeLaunchPeopleTap()`
  at the app's start (beside `takeLaunchTap`, :338).
- `AlertPush.taps` keeps its `AlertTap` type, which the existing tests write
  to (`test/shortcuts/shortcut_app_bridge_test.dart:238`).

| Notice (`relay/verifier/notices.mjs:21`) | Who gets it | A tap opens |
| --- | --- | --- |
| `phone_waiting` | the home owner's phones | the route: People, where Approve is |
| `invite_accepted` | the inviting owner's phones | the route |
| `link_used` | the link maker's phones, while they own the home | the route |
| `move_pending` | the current owner's phones, and the new owner's | the app, as today: the hub's own move notice already opens the move screen |
| any, when no hub on this phone has that home's id | | the app, as today |

The hub is found by id only: the one whose remote login `homeId` is the
notice's `home`, the id the People server and `peopleOwnedHomeProvider` use.
Each connection's login is read on its own, inside its own `try`
(`remoteHomeStoreProvider.read` doesn't catch storage errors,
`remote_home.dart:66`). An unreadable login counts as no match, so one bad
entry never stops the scan or the app's start. There is no fallback by name
or "the only hub", so a tap can never open another home. The route then decides (change 2), at home and away. Only
Android shows People notifications (`AlertPush.available`), so this change
is Android only.

### 8. An arrow on the gate tile's header, beside its chip (decision D4)

The gate's page is now People's only home, so it has to be easy to find.
Today only the gate tile's header (the name and chip) opens it
(`gate_tile.dart:42`), and nothing shows that the header can be tapped.

The header gets a small trailing chevron (`Icons.chevron_right`) whenever the
header opens something (`onOpenDetails != null`). A kiosk passes the tile's
sheet there, so it gets the arrow too.

The arrow sits right after the chip, in one piece with it inside the
name-and-chip `Wrap`, so the name keeps the header's whole width and the arrow
never ends up alone on a line. A long state still wraps inside its pill. The
Open button and its hold are unchanged. No text is added.

Built first as a trailing `Row` outside the `Wrap`: that took 28 dp from the
name, and on a half-width tile German "Tiefgaragentor" broke mid-word at
normal text size ("Underground parking gate" did at large text). The owner
chose the arrow beside the chip on 2026-12-13.

## Owner decisions

- **D1. The gate row when remote control is off on this phone.**
  - (b) Shown *(recommended, and Neon's choice)*. The row opens a People
    page with one button, "Remote control". People is the strongest reason
    for a gate owner to buy Pro, and with the gate's page as People's only
    home, hiding the row would mean an owner without Pro never learns People
    exists.

    The count's new `from` value (see Counts) then gives a first read of
    whether People brings owners to Remote control.
  - (a) Hidden. People stays invisible without Pro. The count's new value
    is still needed for the route's fallback (row 5).
- **D2. The home's name.**
  - (a) Asked once at Invite, filled in with the hub's name *(recommended,
    change 5)*.
  - (b) Set from the hub's name, unasked, when People is turned on. It saves
    a tap, but it sends a name the owner didn't choose for People, so the
    policy line at `PRIVACY.md:625` would change.
- **D3. "Invite" in the + menu.**
  - (a) Not now *(recommended)*. It would sit next to "Share this home",
    which gives a phone the whole home at home, and with no explanation text
    the two can't be told apart. The policy's `add_menu` line
    (`PRIVACY.md:276`) lists the rows by name, so it would also change.
  - (b) Yes.
- **D4. The arrow on the gate tile's header** (change 8).
  - (a) Yes *(recommended)*. It changes how every gate tile looks, by one
    small arrow.
  - (b) No. The gate's page stays findable only by people who know that
    the name can be tapped.

## Not in this plan

- The videos and "Watch how" (stopped 2026-12-12).
- Gates per person (later).
- Sharing other devices (cancelled).
- People homes in Settings › Homes.
- Moving "Invited to a gate? Sign in" up on setup.
- Renaming "Gate access".
- A People row in Settings › the home. It was in revision 1; it is dropped,
  so People has one home.
- Chips naming the shared gates on the People screen, for homes with
  several gates. People covers the whole home today and that doesn't
  change. The per-gate view comes with gates per person.
- A way for a signed-out owner to sign back in to People. That gap exists
  today: Settings › Gate access shows only when signed in
  (`settings_screen.dart:163`), and `Routes.peopleSignIn` is the invited
  person's path. This plan keeps the off switch on Remote control for that
  case, so People can still be stopped.
- A People-only filter in the gate's History.

## Counts

No new event, and nothing new is sent to the People server. The app has no
People count today, and this plan adds none.

One existing count gets one new value. Remote control's "opened" count
(`remote`, once per app start and home) records how the page was reached:
`door` or `settings` (`RemoteFrom`, `analytics_events.dart:1496`). Every open
from the People route gets the new value `people`: the People page's button
(row 2), and the route's own fallback (row 5).

So the policy's `remote` line (`store/PRIVACY.md:261`) changes from "how it
was reached (the button on the dashboard or Settings)" to "(the button on the
dashboard, Settings, or People)". The edit goes to GitHub main with the
release, on the owner's go.

The same value also travels with that page's "See Pro" step (`RemoteEvent`
`went`, `analytics_events.dart:1543`; `remote_screen.dart:390`). That line of
the policy covers it. `openPro` keeps mapping every way in other than the
globe to `ProFrom.remoteSettings` (`remote_screen.dart:667`), which the
policy's Pro line already words as "remote control".

`Routes.homeRemote` takes a `RemoteFrom` in place of `bool fromDoor`
(`routes.dart:79`), and the router reads all three names
(`app_router.dart:470`). Nothing else is counted or sent.

How the result is read:
- Neon scores the navigation again on the built app, aiming for 9 or more,
  with the same tasks as the 3/10 review.
- The owner tries it on his phone.

## Steps

Each step is its own commit, tests first, on `feat/people-navigation` from
main:

- **A** (changes 1, 2, 3, 8, and change 4's "Only fresh states"): the gate
  row, the route and its People page, `PeopleFlow`, the arrow, the policy
  line, and the fresh `peopleStateProvider` with `peopleHeard`, which the
  gate row and the route read. It can ship alone, in which case People
  stays on Remote control too.
- **B** (the rest of change 4): Remote control trimmed, `people.seen.<id>`,
  People's ⋯ menu, and Presses gone.
- **C** (changes 5, 6): the name ask and the switcher. Change 6 goes in with
  or before change 5.
- **D** (change 7): notification taps.

If a step slips, the steps before it ship. Then:
1. Neon scores the built work, 9 or more.
2. Emulator screenshots of each row of the tables in changes 1 and 4, plus
   the People screen and its menu.
3. The version bump, the changelog and the AAB.

iOS gets A to C with the next iOS merge. D is Android only.

## Tests (widget tests with the existing People fakes)

- **The gate row** (change 1):
  - one test per row of its table, at home and away;
  - away, the owner's phone (kept `people.on`) shows the row;
  - building the gate's page makes no People server call (a `PeopleClient`
    fake that counts calls).
- **The route** (change 2):
  - one test per row of its table, at home and away;
  - row 4 for the owner's other phone, away, with no kept `people.on`;
  - a spinner while `peopleOwnedHomeProvider` loads, and no early fallback;
  - the 5 s wait at home, then on to the next rows;
  - an unknown connection id goes to the start page;
  - a kiosk is sent back to its dashboard;
  - no relay call (founder status read from the phone only).
- **Deciding once:**
  - the hub publishing "on" during the turn-on steps doesn't take the steps
    away (registration, the auto-close question and "That's everyone" still
    show);
  - turning off from People inside the route closes cleanly, with no flash
    of the steps or of Remote control.
- **Turning on** (change 3):
  - "That's everyone" shows People;
  - with no owned home found, it pops as today;
  - `brokerOnly` still pops;
  - a Back from the auto-close step or "That's everyone" leaves the People
    list refreshed, and the gate row right.
- **Remote control** (change 4):
  - one test per row of its table, including the home with no gate left;
  - no People server call while Remote control builds;
  - "peopleDropLater" shows in its own slot;
  - a family phone away with `people.seen` on shows the off switch, and
    it turns People off through the relay;
  - `people.seen` doesn't start the daily broker check, and it is cleared
    with `people.on`;
  - on the People screen's ⋯ menu:
    - Limits opens, also while the People server can't be reached;
    - Turn off asks, turns off and closes;
    - a turn-off with no answer from the hub keeps the screen, with the line;
  - the switch still turns off on a signed-out phone and a family phone;
  - People's presses still show, marked, in the gate's History.
- **`peopleOnProvider` and `people.seen`:**
  - with `people.on` `false` and then a sealed "on" heard at home, it still
    says on away;
  - an unsealed "on" writes nothing;
  - an "off", which the hub never seals, clears it;
  - remote control off clears both keys.
- **More gate row cases** (change 1):
  - hidden while the remote login loads, while it refreshes, and while it
    holds an error that still carries an older value;
  - hidden away after People was turned off (`people.on` `false`, the kept
    list still owner but `offline`);
  - hidden when signed out, or when the server ended the sign-in while the
    kept list is still there;
  - no turn-on row at home through the home's remote address (not the local
    broker);
  - there, a hub state "off" wins over the kept list: no People row, and the
    route goes to row 5 and not to People;
  - an unreadable remote login keeps the row hidden;
  - after turning People off away, with a state heard at home earlier, the
    row and Remote control both show People off at once, and the old "on"
    is not replayed into `people.seen`;
  - from the home's broker to the relay in one session, `peopleStateProvider`'s
    value becomes `null` (not the state heard at home, "on" or "off", which
    Riverpod would otherwise keep), and `peopleOnProvider`, the gate row and
    Remote control answer from the kept keys at once;
  - after a reconnect, only the new connection's state counts. The test
    calls `FakeHub.drop()` and then `reconnect()`, the order the real
    manager follows (`mqtt_manager.dart:466`, `:603`);
  - two endpoint changes folded into one rebuild: the value carried over
    (`isReloading`) is not used, and the kept keys answer until the new
    connection's state comes.
- **The route's errors and its wait:**
  - an unreadable secure storage goes to row 2, with no endless spinner;
  - an error from `peopleOwnedHomeProvider` goes to row 5;
  - a state stream that fails counts as no state, and one that ends with
    nothing ends the wait at 5 s;
  - `releaseGrace` doesn't cut the wait short: with a fake clock past 3 s,
    the watcher is still there, and a state that comes at 4 s counts;
  - a value carried over a rebuild (`isReloading`) doesn't end the wait;
  - the listener is closed when the wait ends, by a state, the limit or an
    error;
  - a cold start with no connection yet: when it lands on the relay, the
    wait ends at once (no 5 s spinner); when it lands on the home's broker,
    the hub's state is read.
- **More route cases** (change 2):
  - a build where remote control isn't sold, with a founder's home, makes no
    relay call;
  - a deleted home that isn't a founder's goes to row 2;
  - row 2's button uses `replace`, so Back shows the gate's page;
  - row 4 with `offline` and `people.on` `false` goes on to row 5.
- **More People screen cases:**
  - turning off clears the broker warning on the gate's page underneath;
  - opened with no name, it takes the name from the refreshed list and
    doesn't ask at Invite.
- **More switcher cases:** removing a hub brings back the owner's People
  home on that phone.
- **More count cases:** "See Pro" after arriving from People sends
  `went: people`.
- **The arrow** (change 8):
  - it shows on the gate tile's header when the header opens something, the
    kiosk's sheet included;
  - it doesn't show when nothing opens, and the existing goldens stay as
    they are;
  - the Open button and its hold work as before;
  - on a half-width tile with large text it stays with the chip, and the name
    gets the same width as with no arrow.
- **The People page** (change 2, row 2): it shows one "Remote control"
  button, which opens Remote control counted with `from=people`; row 5's
  fallback is counted the same way.
- **The name** (change 5):
  - the first Invite with no name asks, filled in with the hub's name, cut
    at 40 characters with an emoji at the cut;
  - Save sends it and opens Invite, Cancel opens Invite, and a refusal shows
    the line and then opens Invite;
  - a second Invite doesn't ask, and a named home never asks;
  - Invite reached through the no-gate stop's Yes asks the same way.
- **The switcher** (change 6):
  - with the hub, the owner's People home is left out;
  - without the hub, and for a role that isn't `owner`, it stays;
  - turning remote control on or off updates it;
  - on the People home's own page, its entry and the switcher stay.
- **Notifications** (change 7):
  - the People payload is read only by the People path;
  - a bad home id in a notice is refused;
  - a connection whose login can't be read doesn't stop the scan: the right
    hub is still found, live and at the app's start;
  - each row of its table, live and at the app's start, at home and away;
  - a kiosk is sent back to its dashboard;
  - the existing Alerts tests pass unchanged.

## Risks

- **Away from home.** The People state never crosses the relay. The plan
  uses the hub's word only at home, and the phone's own record or the People
  server away. It never offers turn-on unless the hub itself said off.
- **A notification for a home this phone lost.** No hub matches, so the app
  opens as today. The match is by id only.
- **Turn off moves for the owner.** One more tap, for a rare action that
  removes access. A phone that can't open People keeps the switch.
- **Limits leaves family phones and signed-out owners.** It is the owner's
  tool. A signed-out owner can still stop People with the switch. Signing
  back in is a gap today too (see Not in this plan). People's presses stay
  for everyone in the gate's History.
- **Homes with several gates.** The row is on each gate's page, but People
  covers the home: an invite opens every gate People can take. That is the
  same as today, and gates per person come later.
- **The gate's page is found by its tile's header**, the Devices list or a
  notification. If owners miss the header, People is missed with it. Change
  8's arrow is the answer.
- **`people.seen.<id>` fills only while a family phone has the gate's page
  or Remote control open at home**, since those are what listen to the hub's
  People state. A family phone that never opened either at home since People
  went on shows no off switch while away, as today.
- **Family phones.** A family phone with its own remote login sees the row
  while People is off at home. It can turn People on, as it can from Remote
  control today; only the visibility changes.
