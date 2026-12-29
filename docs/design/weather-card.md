# Weather card

One optional card at the top of the dashboard with the weather in a town the user
picks. Off by default. Data from MET Norway, asked by the phone directly.

Decided by the owner, 2026-12-27:
- The phone calls MET Norway directly (no server of ours).
- Both chips are shown (humidity, tomorrow).
- The card is shown on a locked wall tablet (kiosk) too.
- Per home and per phone; its own town for weather, never written to the hub; tapping
  the Weather row changes the town; the first switch-on always shows the town picker.
- The stores' forms declare "approximate location, optional".

Where this text and "Details that win" (at the end) differ, "Details that win" wins.

## What the user sees
One card at the top of the dashboard, only when switched on:
- an icon, one of 8 kinds (clear, partly cloudy, cloudy, fog, rain, snow, sleet, thunder),
  with night forms for the first two;
- the temperature now, large ("17°");
- one line: the condition word and the town ("Cloudy · Haifa");
- at most two chips: "Humidity 63%" and "Tomorrow 19°" (tomorrow's highest).
Nothing else: no hourly or weekly forecast, no wind, pressure, air quality or radar, no tap
action, no second screen, no alerts or automations from weather. It is not a tile: it
cannot be moved, resized or put in a section.

Details:
- °C; °F when the PLATFORM locale's country is US, BS, BZ, KY, PW or LR (not the app
  language, which may have no country), until the user picks °C or °F in Home settings.
  Percent through the locale's number
  format. Mirrors in right-to-left languages.
- The town is shown without its country: the name is cut at its LAST ", " ("Haifa, IL" →
  "Haifa"; "Misato, Saitama, JP" → "Misato, Saitama"), one line with an ellipsis,
  bidi-isolated.
- One merged screen-reader label: "Weather in Haifa: cloudy, 17 degrees, humidity 63
  percent, tomorrow 19".
- Chips sit on one line. "Tomorrow" is dropped when both do not fit. At text scale 1.6 and
  up there are no chips.
- No value to show (see Data) → "—" in place of the temperature, no chips, line = the town.

### Where it shows
First in the dashboard body's column, above the tab content
(`dashboards_screen.dart:307`). It is pinned: it does not scroll away.
- Height: fixed per window class and text scale, the same in every state (values, "—",
  never fetched): 88 dp on a phone, 104 medium, 120 tablet, times the text scale clamped
  to 1.0–1.6.
  Whether it shows is a synchronous preference, so it is there on the first frame and
  nothing moves when data arrives. Later one-time cards (broker bar, History card) still
  appear below it as today; their own shift is not made worse and not fixed here.
- Hidden: in Edit mode (the tab bar already disappears there, `dashboards_screen.dart:279`;
  the tiles move up by the card's height when Edit starts and back when it ends, accepted);
  on the empty-dashboards screen; in the demo home; when the window is 480 dp high or less
  (phone landscape; a 480×480 wall panel therefore has no card, accepted).
- Kiosk (a locked wall tablet): shown.

### Switching it on (off by default)
Home settings (`home_settings_screen.dart`), one row "Weather". Not offered for the demo
home.
- Subtitle, on or off: "MET Norway" (the provider is named before anything is sent), with
  the town once one is chosen for weather: "Haifa · MET Norway".
- Turning the switch on ALWAYS opens the town picker the first time. When this phone has
  the home's automations town, the picker opens with that town's name typed in the search
  field (`pickTown(..., initial:)`, a `Town`: its name cut at its last ", " is typed in,
  and that exact town, by name, country and coordinates, is pinned first); the user
  still taps it. Picking a town turns the card on; backing out leaves
  it off. So a town once chosen "for sunrise and sunset" is never sent anywhere
  without the user seeing and confirming it for weather.
- Later: the switch turns the card on and off; tapping the row (on or off) opens the picker
  to change the town and changes nothing else (it does not turn the card on).
- While the card is on, a line "Temperature" under the row with two buttons, °C and °F.
  Until one is tapped it shows what the phone's region gives (many people outside the US
  keep their phone in US English). One choice per phone, for every home's card.
- The demo home (`isDemoConnection(home.host)`; the settings screen has no demo check today)
  has no Weather row.
- The picker is the existing one (`town_picker.dart`, 34,179 bundled towns, no network), but
  its helper line is a parameter: for weather it reads "Sent to MET Norway to get the
  weather." (new string) instead of the sunrise text (`autoTownWhy`,
  `town_picker.dart:105`), which would be false here.
- The device's location is never read; no location permission is added.
- Stored on the phone only, three keys per home: `weather.on.<connectionId>`,
  `weather.town.<connectionId>` (name, lat, lon) and `weather.cache.<connectionId>`; plus
  two per phone, `weather.hold_until` (see Data) and `weather.fahrenheit`. It never calls `setTown` and never publishes to the broker
  (`setTown` writes the home's sunrise/sunset place for every phone,
  `automations_repo.dart:140-155`). Per home, per phone: a wall tablet is switched on at the
  tablet.
- Removing the home removes its `weather.*` keys, beside `forgetHomeGates`
  (`home_settings_screen.dart:306`).

## The source: MET Norway, Locationforecast 2.0 (compact)
Read on MET's live pages 2026-12-27 (terms of service, last revised 2026-11-05; FAQ;
Locationforecast FAQ) by two reviewers:
- No key. Commercial use is allowed, "this includes paid-for apps". Licence NLOD 2.0 / CC BY
  4.0; credit "Data from MET Norway" may sit on a separate, easy-to-find page.
- An identifying User-Agent (app name + contact) is required, or the caller is blocked.
- Coordinates at most 4 decimals. Obey `Expires`; send `If-Modified-Since` with the previous
  `Last-Modified` unchanged. Outside the Nordics the forecast changes 6-hourly and callers
  should wait at least half of that: a 3 h floor.
- Mobile apps "must not retrieve new data as long as the application is not in use";
  scheduled requests add a random number of minutes.
- 429 = reduce traffic at once; 203 = this version is deprecated and should be logged; 403 =
  blocked. Limit: 20 requests a second per application in total.
- "Browsers and mobile apps should not contact the API directly, but instead use a local
  proxy"; yet "for moderate traffic amounts it is ok to contact the API directly". MET logs
  the caller's IP with the coordinates, in Oslo.
- The terms are accepted by the owner, not by the code.
Open-Meteo is out: its free tier excludes apps with subscriptions, and the owner's rule is
no paid services.

## Data
- Kept on the phone per home, keyed by the town's coordinates: about 36 hourly entries
  (time, temperature, humidity, symbol), the highest temperature per local date for 3 days,
  `Last-Modified` exactly as received, `Expires`, and when it was fetched (about 1.5 KB).
  A changed town starts with an empty cache and fetches at once.
- "Now" is chosen at render time and on a 30-minute tick: the latest hourly entry not after
  the clock. So temperature, day/night icon and "Tomorrow" stay right between fetches and
  across midnight.
- No value: when no entry lies within 2 hours before now (never fetched, or the tablet was
  offline past the end of its 36 hours). Then "—".
- A forecast fetched up to 36 hours ago can be shown as "now" with no mark. Accepted to
  keep the card to one line.
- When to fetch: only while the app is in use (lifecycle `resumed`; a wall tablet's app is
  in use all day), when the town's cache is past its `Expires` AND at least 3 h old (or
  empty). On resume, first show, or a town change: AT ONCE. On the 30-minute tick (any
  device with the card on screen): after a random 0–10 minutes. Timeout 10 s.
- Answers: 200 and 203 = use it; 304 = keep the data, take the new `Expires`; 429 = no
  fetch for at least 3 h; 403 = none for 24 h; anything else = try at the next allowed time.
  The 429/403 hold is one stored time per phone (`weather.hold_until`) and beats every
  trigger: a town change or an app restart during a hold does not fetch.
  A 203 or 403 is counted (see Measuring) so a deprecation is seen before cards go blank;
  the owner subscribes to MET's api-users list.
- Symbol codes (about 40, with `_day/_night/_polartwilight` endings; intensity is at the
  front and thunder at the end, e.g. `lightrainshowersandthunder_day`): strip the ending,
  then test in this order: contains `thunder` → thunder; `sleet` → sleet; `snow` → snow;
  `rain` → rain; `fog` → fog; `partlycloudy` → partly cloudy; `cloudy` → cloudy; `fair` →
  partly cloudy; `clearsky` → clear. `_night` gives the night form, `_polartwilight` the day
  form. Unknown → the cloudy icon and no condition word. A test runs every code in MET's
  legend.

## The request
`GET https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=..&lon=..` with
`User-Agent: ZigDash/<version> support@zigdash.app` (the app's contact, nothing of the
user's) and `If-Modified-Since`. Coordinates are the town centre's from the bundled file
(already 2 decimals; a 2-decimal guard stays). `dart:io` `HttpClient`, as the app's other
calls.
- FOSS builds behave the same.

## Privacy and stores
- `store/PRIVACY.md` (the live policy; `docs/privacy.md` is an old copy): the Summary
 , Network communication (who the app talks to), the events
  table (new values below), and a new section "Optional weather": what is sent (the chosen
  town's coordinates and the app's name), to whom (the Norwegian Meteorological
  Institute, Oslo, which logs the IP address and coordinates, with a link to its privacy
  statement), off
  by default, how to stop.
- Play Data safety: approximate location, collected ("collect" = any transmission off the
  device), optional, app functionality.
- Apple: `store/appstore.md:68` already declares Coarse Location for the usage server; add
  weather as a purpose. `ios/Runner/PrivacyInfo.xcprivacy` has no location entry today: add
  coarse location, not linked, no tracking.
- Credit: a `LicenseRegistry` entry "Weather data from MET Norway (NLOD 2.0 / CC BY 4.0),
  https://api.met.no/" and the settings row's subtitle.
- Policy text is published only with the owner's OK, as always.

## Code
- `lib/features/weather/`: `weather_source.dart` (URL, headers, parse to the kept
  shape, symbol mapping), `weather_store.dart` (the preference keys above, the cache among them),
  `weather_provider.dart` (per home; state seeded synchronously from the cache; fetch rules;
  a lifecycle observer and the 30-minute tick only while a listener exists),
  `weather_card.dart` (fixed height; design tokens: tile + hairline, `reading` style for the
  temperature, `raised` chips).
- Icons: Material Symbols from the app's subset font. `wb_sunny`, `cloud` and `nightlight`
  are bundled; seven are added to `tool/fonts/symbols.txt`: `partly_cloudy_day`,
  `partly_cloudy_night`, `foggy`, `rainy`, `weather_snowy`, `weather_mix`, `thunderstorm`.
  `tool/fonts/build_fonts.py` downloads the font from an unpinned branch
  (`build_fonts.py:36-37`), so a rebuild can change existing glyphs: pin it to a commit in
  this change, and plan one full Linux golden re-render.
- `town_picker.dart`: `pickTown(..., helper:, initial:)`, `initial` a `Town` pinned first.
- `home_settings_screen.dart`: the row, the flow above, key removal.
- `dashboards_screen.dart`: `WeatherCard(connectionId)` first in the column, with the hide
  rules.
- Strings, 13 languages: "Weather", 8 condition words, "Humidity {value}", "Tomorrow
  {value}", the picker helper, the screen-reader sentence.

## Measuring
- `app_started` is sent once per process (`analytics_tracker.dart:50-52`), so a wall tablet
  that runs for weeks would be counted once. Therefore a new event: `weather_shown {form:
  phone|tablet}`, at most once per local day per phone, when the card is drawn.
- Also: `feature_used: weather_card` once when it is switched on, and `weather_source:
  deprecated | blocked` at most once a day per phone when MET says
  203 or 403. Values only; no town, coordinates or temperatures. All in the policy's table.

## Tests
- Source: parse of a recorded compact answer; symbol mapping for every code in MET's legend
  and an unknown one; headers;
  `Last-Modified` sent back unchanged; 200 / 203 / 304 / 429 (3 h) / 403 (24 h) / timeout.
- Fetch rules: at once on resume, first show and town change; none while paused; none before
  `Expires` and the 3 h floor; jitter only on the tick; cache keyed by coordinates; a hold beats a town change and a
  restart; `weather_shown` once per local day.
- Time: the hour rolls over from the cache; midnight moves "Tomorrow"; day/night icon; no
  value after 2 hours without an entry.
- Settings: first switch-on opens the picker with the automations town as the query and
  sends nothing before a pick;
  backing out stays off; row tap changes the town with the switch on or off and does not turn it on; the helper line
  is the weather one; °C or °F starts from the phone's region, a tap changes the card at once and is kept, per phone; nothing is published to the broker (a second phone turning it on
  leaves the home's place alone); not offered for the demo home; keys removed with the home.
- Card: first frame has the card at full height; same height with values and with "—";
  hidden in Edit mode, on the empty screen, in the demo, at 480 dp high and under; shown in kiosk; chips drop at 320 dp and at scale 1.6; German, Russian and Hebrew at scale
  2.0 without overflow; the merged screen-reader label; °F by platform country; a town name
  with commas.
- Goldens (Linux): the card in 4 states, light and dark, LTR and Hebrew; the settings row with °C and °F, also on a
  small phone at scale 2.0; the full re-render
  after the font rebuild.
- Before release: a wall tablet left a day (requests counted: at most 8), a phone opened
  and closed, airplane mode past two hours.

## Details that win
- Picker pre-fill: pass the stored `Town` and pin its exact match (name, country,
  coordinates) first in the results; a search by name alone does not put it first for 9% of
  towns. The picker gains a `TextEditingController` seeded with the query. Test with a
  duplicate town name.
- "First time" = no weather town stored. A row tap with no weather town behaves like the
  first switch-on (the pre-filled picker), without turning the card on.
- A 304 counts as a fetch for the 3 h floor (MET's `Expires` is only about 10–30 minutes
  ahead, so the floor is the real gate: at most 8 fetches a day). After a timeout or a 5xx:
  not before 30 minutes, also on resume.
- `weather_shown` and `weather_source` are "once per process per local day" (no stored
  date; duplicates do not change the count of distinct ids). `weather_shown` also fires on
  the tick, so a tablet left on past midnight is counted the next day.
- Text inside the card is capped at scale 1.6, like its height.
- Fields: symbol from `next_1_hours.summary.symbol_code`, humidity from
  `instant.details.relative_humidity`. `If-Modified-Since` is sent as the raw stored string
  (Dart's typed setter reformats it). `HttpClient`'s default `Dart/…` User-Agent is replaced.
- MET's legend has two misspelt codes and one with a trailing space: keep them as they are
  in the test fixture, and trim.

## Test data
`test/features/weather/fixtures/met_compact.json` is one real answer of the compact
endpoint (London, 2026-12-27; 89 entries: hourly first, then 6-hourly with no
`next_1_hours`). `met_legend.csv` is MET's list of symbol codes, kept as published
(with its misspelt codes). Tests use these and never call MET.

## Who builds what
The builder on GitHub writes the Dart code, strings and tests. Left to the owner: the
icon font (`tool/fonts`), `store/PRIVACY.md`, the stores' forms,
`ios/Runner/PrivacyInfo.xcprivacy`, the version and the release. Until the font has the
seven new icons, the card uses the three that are bundled (`wb_sunny`, `cloud`,
`nightlight`) through one mapping function, so the font change touches one place.

Tasks: 1, the source and the store (`weather_source.dart`, `weather_store.dart`); 2, the
provider, the settings row and the picker (#157); 3, the card on the dashboard.
