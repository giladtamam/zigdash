# ZigDash — Privacy Policy

**Effective date:** 28 December 2026 (from 3.23, an optional weather card, off by default, asks the Norwegian Meteorological Institute for the forecast of a town you pick; names you give a device's switches are counted when saved, never the names; replaces the policy of 21 December 2026)

ZigDash ("the app") is a client for controlling [Zigbee2MQTT](https://www.zigbee2mqtt.io/)
devices through MQTT brokers that **you** configure. This policy explains what
the app does and does not do with your data.

## Summary

ZigDash does not collect personal data unless you choose to give it: an
email in a support message, a place on the "Chat with your home"
early-access list (offered from 3.5.4 to 3.8.8, see
[Chat with your home](#chat-with-your-home-early-access)), or, from 3.7.0, a
Telegram account you link to your home for ZigDash Chat (see
[ZigDash Chat (beta)](#zigdash-chat-beta)), or, from 3.12, the account you
sign in with to open gates with People (see
[Gate access for People](#gate-access-for-people-from-312)). It never sells
personal data, and shares none, with one exception you switch on yourself:
from 3.23, the optional weather card asks the Norwegian Meteorological
Institute for the forecast of the town you pick (see
[Optional weather](#optional-weather-from-323)). Your broker settings, passwords, devices, topics and
their values stay on your device. There is no advertising, and no user
account except for People.

The developer runs these servers: a small service on Cloudflare that
passes support messages on and keeps the early-access list; the ZigDash
relay, used only if you turn on **Remote control** (part of ZigDash Pro, ZigDash Plus or
a founder's pass), which carries your home's data
encrypted so the developer cannot read it (see
[Remote control](#remote-control-from-31)); from 3.4.7 the usage-data
server described next; from 3.5.1 the assistant service behind Get help
and the help bubble, which passes your questions and the Support details
to Anthropic's Claude API (see
[The assistant](#the-assistant-on-get-help-and-the-help-bubble-from-351));
and from 3.7.0 the ZigDash Chat service at
chat.zigdash.app, used only for a Home where someone links a Telegram
account to it, which does read what it answers about that home (see
[ZigDash Chat (beta)](#zigdash-chat-beta)); and from 3.12 the People
server, used only by people who sign in to open a Home's gates and the
owners who invite them, which keeps their email address, name, phones and
gate presses (see [Gate access for People](#gate-access-for-people-from-312)).

Unless you **opt out**, ZigDash sends a short list of **anonymous usage
events** (which setup steps fail, which features get used) to a server the
developer runs (the open-source Aptabase software; versions before 3.4.7 sent
them to Aptabase's own EU service), which also keeps the country and, where
known, the region your connection comes from. New installs see the choice on the first
setup screen before anything is sent, and you can turn it off at any time. See
[Anonymous usage data](#anonymous-usage-data).

## Data stored on your device

All data stays on your device (People's sign-in excepted, see
[Gate access for People](#gate-access-for-people-from-312)):

- **Connection settings** — the MQTT broker host, port, protocol, and optional
  username you enter.
- **Passwords** — any broker password you enter is stored in the operating
  system's secure storage (Android Keystore / iOS Keychain), not in plain text.
- **Home Assistant sign-in** (from 2.10) — if you connect a home through Home
  Assistant, ZigDash keeps that sign-in (a refresh token from Home Assistant's
  login page, or the long-lived token you pasted) in the same secure storage,
  and uses it only to talk to Home Assistant's MQTT. It acts as your Home
  Assistant user, so that user must be an administrator. Deleting the home
  deletes the sign-in and tells Home Assistant to end it; you can also end it
  any time in Home Assistant under Profile › Security. It is not included in
  Android backups.
- **Dashboards and panels** — your dashboard layouts and panel configuration are
  stored in a local on-device database.
- **App preferences** — theme, Material You setting, and language.
- **Support details** — the kind of the last connection error and what the
  last hub scan tried (how many addresses, how many brokers found, Wi-Fi or
  Ethernet), kept only until the next successful connection. No addresses or
  names. They leave your device only if you send or share them yourself from
  Get help or Report a problem. They are not included in Android backups.
- **Ask your AI** (from 3.1.5) — where setup is stuck, ZigDash can write up
  what it found for an AI assistant of your choice: how ZigDash connects, your
  answer to where Zigbee2MQTT runs, Wi-Fi or Ethernet, whether a VPN was on,
  the kind of address your phone has (for example "a private address in
  192.168.x"), how many addresses the scan tried, and what stopped setup. No
  addresses, names, usernames or passwords. You see the text first. It leaves
  your device only if you share it to an app or copy it yourself, and then
  that app's own privacy policy applies. ZigDash keeps no copy.
- **Share this home** (from 3.1.7) — to add a Home to another phone, ZigDash
  shows a QR code, for two minutes, with the Home's broker address and login.
  While it shows, your dashboards wait on your own home broker under a
  one-time code and are removed when the code hides. Nothing goes to the
  developer or crosses the internet. Show the code only to people you trust.
- **Network map** (from 3.13.0) — the last map of your Zigbee network (your
  devices' names, Zigbee addresses and models, what each connects through,
  its signal and when it was last seen) is kept on your device, per Home, and deleted with the Home. It is never sent to the
  developer. When you tap Share picture, ZigDash makes a picture on your phone with the map,
  your device names and up to three counts. A device you never named is drawn by
  its model; no addresses, no Home name and no keys are drawn. It leaves
  your device only through the share sheet, to the app you pick, and then
  that app's own privacy policy applies.
- **Founder's pass** (from 3.7.0) — for a Home with remote control through a
  founder's pass, what the relay last said about it (the day it ends,
  whether it has ended or the Home was deleted, and when it was asked), kept
  with the Home's remote login in secure storage and deleted with it. The
  code itself is not kept. Until the relay accepts a code, the app also
  keeps a random number it sends with it, so a retry after a lost answer
  reaches the same Home.
- **Finding Home Assistant** (from 3.1.8) — when you connect through Home
  Assistant without typing an address, ZigDash looks for Home Assistant on
  your local network (the name and addresses it announces there) to fill in
  the address. Nothing leaves your phone.
- **Home Assistant without Zigbee2MQTT** (from 3.7.1) — when signing in to
  Home Assistant finds no MQTT integration, or no admin rights (from 3.8.1,
  at every sign-in during setup, since Home Assistant can have MQTT and
  still keep its Zigbee in ZHA), ZigDash
  reads whether your installation has apps and how many devices use ZHA,
  Home Assistant's own Zigbee, to show the right advice. This stays on your
  phone; when devices use ZHA, ZigDash keeps only the date it found them.
  Usage data records only "apps or not" and the device count in broad
  groups.
- **Moving from ZHA** (from 3.8) — if you tap I'm moving, ZigDash keeps the
  date on your phone for 60 days (or until a setup with devices finishes), so setup can
  lead with your new Zigbee2MQTT and offer your names and rooms from Home
  Assistant. It also keeps whether your last answer to "What runs your
  Zigbee?" was ZHA, to offer Moving from ZHA on the demo home. The import
  from Home Assistant then also reads the names and rooms you gave devices
  in ZHA, from the same lists it already reads; nothing of it leaves your
  phone.

- **Alerts** — your alerts for each Home, the push keys and this phone's
  push address, kept in the app's own storage and, as described under
  Alerts below, as a retained message on your own broker. Not in Android
  backups.
- **Shortcuts** — which device each Quick Settings tile controls, which
  device, scene or group each home-screen widget shows, the devices and
  scenes offered to Android's Device Controls and to the widget pickers, and
  the last state each shortcut showed, kept in the app's own storage so the
  tiles, widgets and controls can show them. Android's Quick Settings, home
  screen and Device Controls display these names and states on your phone
  (including, if you allow it in Android's settings, on the lock screen);
  they are not sent anywhere.

- **Wall display** — per dashboard: the idle screen, the readings it
  shows, the sensors that wake the screen, the night hours and whether
  alarms take over, kept in the app's own storage on that tablet (2.9).
- **Gates** (from 3.10) — for each Home with a gate, a copy of its gate
  settings (see [Gates](#gates-from-310)), so the gate's tile and shortcuts
  can press it; a random id the app makes for this phone; and this phone's
  name for gate history (**Settings › This phone's name**). Until you type
  one, the name is the one your phone gives itself, read again at each
  start: on Android its device name under Settings › About phone (such as
  "Galaxy S24 FE", or one you chose), else its model (such as
  "SM-S721B"); on iPhone the model. The id and the name are this phone's,
  not a Home's: deleting a Home removes its gates from the phone; the id
  and name stay until you uninstall ZigDash (or clear its storage). A
  phone restored from a backup made by 3.10 or later gets new ids (for
  gates and for Alerts). Presses from a Quick Settings tile, a widget,
  Device Controls or an NFC tag wait here, at most 50, until the app next
  starts and counts them (see `gate_press` below); they are then deleted,
  whether usage data is on or off.

This data is never uploaded to the developer (People's sign-in excepted). You can remove it at any time by
deleting a connection (which removes its dashboards, panels, and saved password or Home Assistant sign-in)
or by uninstalling the app.

## Network communication

ZigDash communicates with the MQTT broker(s) you configure, using the
address and credentials you provide. MQTT messages flow directly between your
device and your broker. Only if you turn on Remote control does your hub also
connect to the ZigDash relay, and your phone uses it while you are away; what
passes through it is encrypted (see [Remote control](#remote-control-from-31)).
If you sign in to open gates with People, the app also talks to the People
server (see [Gate access for People](#gate-access-for-people-from-312)).
If you switch on the weather card for a Home (from 3.23, off by default), the
app also asks the Norwegian Meteorological Institute for that town's forecast
(see [Optional weather](#optional-weather-from-323)).

The app requests the **INTERNET** permission to connect to your broker and,
unless you opt out, to send the anonymous usage events described below. On
Android, that permission also lets it talk to a hub on your home network; from
3.6.3 it no longer asks for Android 17's separate **local network**
permission, which Android gives apps like ZigDash with it. On iPhone and iPad, iOS
asks for **Local Network** access the first time ZigDash looks for your hub,
for the same reason. From 3.8.10, on Android, ZigDash also uses the
**network state** permission to notice when your phone switches between
Wi-Fi and mobile data, so it can reconnect at once; it reads only the kind of
network (Wi-Fi, mobile or none), never its name, and nothing of it leaves
your phone.

## Alerts

Alerts are off until you set them up for a Home (Settings › Home › Alerts).
When you do:

- **Your hub does the watching.** ZigDash writes your alerts (which devices,
  which conditions, the hours) as a retained message on your own broker, and
  puts ZigDash Engine on your hub (before 3.0, a flow in Node-RED), which
  watches the devices. ZigDash itself never watches in the background and
  runs no server.
- **Notifications reach your phone through Google's push service.** Each one
  is encrypted end to end on your hub (Web Push, RFC 8291) with keys that
  exist only on your phone and your broker, so Google carries the message but
  cannot read it. Google does see that a push was sent to your phone, and
  when. Your phone's push address and the encryption keys are stored in the
  same retained message on your broker, so every phone of the household can
  receive the Home's alerts.
- **Sharing alerts (optional)** sends the alert text (the kind, the device's
  name and the Home's name) to the ntfy server you choose (ntfy.sh unless you
  pick your own) **unencrypted**, for people who follow the Home's link in the
  ntfy app. **Pushover (optional)** sends the same text to Pushover, with the
  Pushover keys you enter, which are kept in the retained message on your
  broker. "Hide device names" leaves the names out on both paths.
- **Recent alerts** (the last 20) are kept retained on your broker by the hub,
  not by any server of ours.
- **Gate alerts** (from 3.10) use the same push; see
  [Gates](#gates-from-310).

## Anonymous usage data

**On unless you opt out.** New installs see the choice once, as a ticked box
on the first setup screen; untick it to say no. Nothing is sent before you move
past that screen. People who installed an earlier version are asked once, on
their dashboard, and nothing is sent until they answer. You can change your
answer in **Settings › About › Share anonymous usage data**. Turning it off
deletes any events not yet sent and stops sending immediately. Builds without
an analytics key (for example F-Droid builds, or one you build yourself) send
nothing at all.

**Where it goes.** From 3.4.7, to `aptabase.giladha.com`, an instance of the
open-source [Aptabase](https://github.com/aptabase/aptabase) software that the
developer runs on a server he rents from netcup in Vienna, Austria (EU),
under netcup's data processing agreement, reached through Cloudflare. No
third party receives the events. Versions before 3.4.7 send them to
[Aptabase's EU service](https://aptabase.com/legal/privacy) instead, where
data is kept for up to 5 years; the developer's copy is kept as long as the
app is maintained.

**What is sent with every event:** the operating system name and version, your
phone's language setting, the ZigDash version and build number, whether it is a
debug build, and a random session ID that changes after an hour of inactivity.
No device ID, advertising ID, account, or install ID is sent. The server
sees your IP address in order to receive the event. The Aptabase software does
not store the address. It stores the country and, where known, the region
(such as a state or province) that the address belongs to. It also stores a
scrambled ID made from the address and other connection details, with a salt
that changes daily, so visits cannot be linked across days. Cloudflare, which
carries the connection, keeps its own short-lived connection logs under
[its privacy policy](https://www.cloudflare.com/privacypolicy/).

**The events.** Every value is chosen from a fixed list in the app's code,
never from anything you typed or anything your broker sent.

| Event | When | Values |
|---|---|---|
| `app_started` | Once each time the app starts | phone or tablet; theme (system, light, dark); Material You on or off; number of homes (0, 1, 2+); number of tiles (0, 1–10, 11–30, 31+); demo or not; from 2.9.7, how long ago ZigDash was installed on this phone, in ranges (first day, 1 day, 2–7 days, 8–30 days, more than 30 days, or unknown); from 3.4.1, what your homes have set up, as ranges and never as names: automations (0, 1–3, 4+; the number your hub's ZigDash Engine last reported to this phone), saved scenes (0, 1+), and home-screen widgets and Quick Settings tiles (0, 1+). The demo home is not counted |
| `setup_step` | Each step of first-run setup | the step (started, scan found, scan empty, needs login, login rejected, failed, review, complete, manual, demo); the type of setup error, if any; number of devices found (0, 1–5, 6–20, 21+); from 2.5, your answer to where Zigbee2MQTT runs, if you gave one (Home Assistant, SMLIGHT hub, Raspberry Pi or Docker, not sure; from 3.1.3 also ZHA, Home Assistant's own Zigbee); and for an empty scan, the kind of hub it saw instead (Home Assistant, Zigbee2MQTT frontend, SMLIGHT hub, or none), how many addresses it tried (0, 1–253, 254–1020, 1021+), whether it widened to the surrounding network, and which private range your phone is in (192.168, 10, 172.16, other); from 2.6.2, also how many addresses answered at all (0, 1–5, 6–20, 21+), whether a VPN was on, and the kind of network (Wi-Fi, Ethernet, other); and for the address check (the address you type on the empty result), only its outcome: a broker found, a hub page found, nothing answered, the name could not be looked up, not a home address, or nothing typed; from 2.7.2, for Test & connect on the broker form, only whether it connected or which step failed (name lookup, connection, MQTT handshake, login), the number of devices found (0, 1–5, 6–20, 21+), and whether the app tidied what you typed (for example a pasted browser link); and when the scan saw Zigbee2MQTT's web page but no broker, only what asking that page found: a broker, a broker that listens only on its own machine, one that didn't answer, or no answer; from 2.9.3, how many addresses answered only to the scan's second, slower look (0, 1–5, 6–20, 21+), and for Test & connect, whether the failure was a .local name, Home Assistant without a broker, or a Home Assistant login; from 2.9.4, when your phone had no home network address, only why: mobile data, no network, or unknown; from 2.9.6, for Test & connect, also whether the failure was an SMLIGHT hub not accepting connections from other devices or a Zigbee2MQTT machine whose broker accepts only local connections; from 2.9.6 until 3.1.13, on an empty scan, which of its three choices you tapped (no hub yet, Home Assistant, hub on another network); from 2.9.7, that you tapped Remind me tomorrow, and that the app was opened from that reminder; and on the first screen, that you tapped Try the demo home or Which hub to get; from 2.10, for Connect through Home Assistant, only how each try ended (connected, no address, nothing answered, not Home Assistant, certificate not trusted, sign-in cancelled, refused or failed, token refused, not an administrator, no MQTT integration); never the address; from 2.10.2, at the device review, how many devices were ticked in advance (0, 1–5, 6–20, 21+), and that you left the review without creating a dashboard, with how many devices were listed and ticked at that moment; from 2.10.4, when asking Zigbee2MQTT's web page, also whether it named its broker by a name only that machine knows, or whether the page is protected by a token; for Test & connect, the class of the port you typed (1883, 8883, a web port, other) and whether the failure was a Zigbee2MQTT machine whose settings name the broker elsewhere; never the address; from 3.1.3, your answer to where Zigbee2MQTT runs also at the moment you pick it, and that you opened Connect through Home Assistant during setup, and from where: while scanning, the card on an empty result, the note under "I use Home Assistant", Home Assistant found without a broker, the login prompt, or the broker form (from 3.1.9 also the no-Wi-Fi screen); and when setup is finished, which way it finished: the scan, Home Assistant sign-in, or the broker form; never the address; from 3.1.5, that you opened the "Ask your AI" write-up on a setup screen and whether you then shared or copied it, with which screen (empty scan, setup failure, broker without Zigbee2MQTT, login, Home Assistant sign-in), and when setup is finished, whether you had shared or copied it first; never the write-up; from 3.1.6, when you press back on the device list, which you chose: create the dashboard, start over, or stay, with how many devices were listed and ticked; from 3.1.7, a setup can also finish by joining a Home shared from another phone; from 3.1.8, whether looking for Home Assistant on your network found one, several or none (or found it by its usual name), and that a sign-in used the address it found; never the address; from 3.1.12, for each Connect through Home Assistant try, only the kind of address it went to (nothing typed, a home address in your phone's own network, a home address in another network, a home address with your phone's network unknown, a .local or short name, a Nabu Casa address, another web address, a public IP address) and the class of its port (8123, 443, other); never the address; from 3.2, your answer to the first question (Zigbee2MQTT, Home Assistant with the Zigbee2MQTT add-on or with ZHA, an SMLIGHT hub) is counted like the answer to where Zigbee2MQTT runs, a setup can also finish through the Zigbee2MQTT web page, the Home Assistant sign-in can be opened from that first question, and two more kinds of setup error are told apart (Zigbee2MQTT's device list missing, Home Assistant without Zigbee2MQTT); Remind me tomorrow is gone; never the address; from 3.2.7, after the SMLIGHT answer, which SMLIGHT device you have (an SMHUB, or an SLZB adapter); from 3.2.8, on an empty scan that saw no hub, your answer to whether Zigbee2MQTT already runs (yes, not yet, not sure); from 3.3.2, also whether looking for Home Assistant found it by checking your phone's own network for Home Assistant's port; on an empty scan, which step of the step-by-step guide you reached (VPN, guest network, hub found, what you open to add a Zigbee device, Home Assistant sign-in, ZHA, whether Zigbee2MQTT runs, Zigbee2MQTT not set up yet, Zigbee2MQTT's page, the whole network, the address, help) and whether you took its action or tapped That didn't help; and at the login, that you opened No MQTT login? Make one, or tapped Try without a login; never the address; from 3.3.4, on Connect through Home Assistant, which you tapped for where you open Home Assistant (at home, Nabu Casa, DuckDNS, own domain or Cloudflare); never the address; from 3.4, on the "Nothing yet" screen (no hub runs Zigbee2MQTT yet), where it was opened from (the first screen or the setup guide) and what you tapped there: one of the three ways to a hub (an SMHUB, a Raspberry Pi, Home Assistant), the hubs page, the demo home, Remind me in a week, or I have one now; the taps on the first screen's Try the demo home and Which hub to get are gone with it; Remind me in a week is one notification on your phone a week later, like Remind me tomorrow was; from 3.4.1, when the broker asks for a login, only what looking for Zigbee2MQTT's web page found first (its page wanting a password, no page, or not looked) and what kind of web page answers on the broker's machine (Home Assistant, Zigbee2MQTT, SMLIGHT hub, or none); never the address; on the Home Assistant sign-in, how the address got into its field (typed, found by ZigDash, pasted with the Paste button, or shared from another app), and whether pasted or shared text held an address (yes or no). Never the address, and never the text. The Paste button reads your clipboard only when you tap it, and keeps only the address in it; text another app shares to ZigDash is used the same way; from 3.5.2, when looking for Home Assistant found nothing, that the card saying so was shown (with whether your phone was on Wi-Fi) and which of its buttons you tapped: open the Home Assistant app, look again, or ask the assistant; from 3.6 also whether the Home Assistant app really opened, and whether you came back from it (or ZigDash started again within 30 minutes after it closed meanwhile). ZigDash checks on the phone whether the Home Assistant app is installed, to offer that button; that is never sent; from 3.7.1, when Connect through Home Assistant ends with no MQTT integration or not an administrator, whether your Home Assistant has apps (yes or no) and how many devices use ZHA (0, 1–10, 11–30, 31–60, 61+), and (in 3.7.1 only; from 3.8 it is counted under `zha_move`) that you then tapped Moving from ZHA; never a device name, address or identifier; from 3.8, when setup finishes, whether it followed I'm moving or a Home Assistant check that found ZHA devices within the last 60 days (moving, devices); from 3.8.1, the same for a setup that ends with Home Assistant without Zigbee2MQTT, and for a Connect through Home Assistant try that connected, whether your Home Assistant has apps and how many devices use ZHA (in the same groups); never a device name, address or identifier; from 3.8.3, that a ZigDash connect link brought a Home Assistant address (see ZigDash connect links): how it opened (the link, the browser button, or Google Play on first start), whether it held an address (yes or no) and where the link came from (zigdash.app or the ZigDash integration in Home Assistant); on the Home Assistant sign-in, that its address came from such a link; when setup is finished, where the link came from if the setup used its address unchanged; and on the card when looking for Home Assistant found nothing, that you tapped Use a computer; never the address; from 3.8.5, two more kinds of setup error are told apart, and Test & connect tells the same two apart: your phone doesn't trust the broker's encryption certificate, or the encrypted connection failed for another reason; when setup fails because the broker didn't answer the login, its certificate isn't trusted, the encrypted connection failed or nothing answered on its port, the class of the broker's port (1883, 8883, a web port, other); when the scan finds a broker, whether one it found uses encryption on port 8883 (yes, or its certificate isn't trusted); and Test connection on the connection form (adding or editing a home) is counted like Test & connect, with the same values and that it came from that form; and that you tapped Edit settings after one of the two encrypted-connection errors in setup; never the address |
| `zha_move` | From 3.8: the Moving from ZHA sheet | what was done (opened, Read the steps, I'm moving, Not now) and where it was opened (the ZHA answer in setup, the demo home, the Home Assistant sign-in after no MQTT integration or not an administrator, Settings; from 3.8.1 also setup's Home Assistant without Zigbee2MQTT). Never a device name, address or identifier |
| `feature_used` | The first use of a feature in a session | Devices tab, device page (from 3.14.1, once per kind of device in a session, with only the kind, such as "light" or "switch or plug"; never which device), Scenes, Edit mode, Wall display, tile added (with the kind of tile, such as "light" or "toggle"), history (from 2.7), controlling a device from the app (from 2.9.2, with only the kind of device, such as "light" or "cover"; never which device or what it was set to), or kiosk (with whether a PIN is set, whether Android screen pinning is on, and the dim delay as one of off, 1, 5 or 15 minutes; from 2.9 also what the idle screen shows (dimmed, clock, clock and readings, or black) and whether wake on motion, the night schedule and alarm takeover are on), or, from 3.1.2, a scene created or run from the app (never which scene or what it does), or, from 3.10.3, the Automations tab opened, or, from 3.23, the weather card switched on (never the town) |
| `ha_import` | From 2.8, the import from Home Assistant | the step (the offer after setup accepted or declined, a read that failed, the preview, the import done); for a failed read only why (no address, no token, nothing answered, not Home Assistant, token refused, certificate not trusted, read failed, home not connected); counts in buckets (0, 1–5, 6–20, 21+) of devices, rooms, renamed tiles; from 2.9.7, only whether you signed in on Home Assistant's login page or pasted a token, and how it ended (signed in, cancelled, refused by Home Assistant, failed); never the address or the token and added dashboards; and whether Home Assistant had only ZHA devices; from 3.8, at the preview, how many devices took their name or room from their old ZHA entry (0, 1–5, 6–20, 21+). Never the address, the token, or any device or room name |
| `help_opened` | Get help was opened | where from: no connection found, a setup error, manual connect, home can't be reached, device list missing, Settings, the demo, or (from 3.5.1) the help button on an empty scan |
| `help_offered` | From 2.9.2: the "ask a person" card was shown after two failed checks on the broker form | where: the broker form |
| `support_contact` | Support details were shared from Get help | where from (as above); email, copy or (from 3.5.1) the share sheet |
| `support_sent` | From 3.5.1: Send was tapped on Get help | where from (as above); whether it was delivered, failed, or was shared after failing. Never the message |
| `community_opened` | Until 3.4.7: the Telegram community link was opened (the link is gone from 3.5.1) | where from: Settings, the one-time dashboard card, or the place Get help was opened from (as above) |
| `shortcut_added` | A Quick Settings tile was given a device, a home-screen widget was added, or ZigDash's Device Controls were first shown | tile, control, widget, scene widget or group widget; from 3.3.3, where it was added from (the offer below, a tile's menu, a device's page, a section, or outside the app) |
| `shortcut_nudge` | From 3.3.3: ZigDash offered to put a device you switch often on your home screen or in Quick Settings, and what you chose (shown, home screen, Quick Settings, or not now). Never which device; how often each device was switched is counted only on your phone | the step |
| `shortcut_used` | A tile, widget or Device Control was used (sent at most once per kind when the app next starts) | tile, control, widget, scene widget or group widget |
| `chat_early` | From 3.5.4 to 3.8.8, Google Play build only: the "Chat with your home" card was shown (once per install), Join on Telegram or Join by email was tapped, an email sign-up was sent or failed, "Not for me" was tapped, or the price question was answered (never the email address or the Telegram chat) | which of these happened, and whether it was on the card or in Settings |
| `chat_link` | From 3.7.0, Google Play build only: the ZigDash Chat screen was opened on a Home that can link, a Telegram account was linked or removed, or a step failed | which of these happened, and for a failure only why: away from home, ZigDash Engine too old, a server not reachable, the relay refused this phone's login, Google Play did not confirm the purchase, too many tries, the code ran out, a wrong code, or refused. Never a name, a code, the Telegram account or anything about the home |
| `poll_answer` | "What should ZigDash do next?" was answered: until 3.1.13 on a one-time card; from 3.3.5 on a one-time card or in Settings, one event for each choice picked (Not now sends nothing; what you write after "Something else" goes only where you send it, by email or on GitHub) | until 3.1.13: notifications, history graphs, kiosk mode or Zigbee groups; from 3.3.5: pairing new devices, device settings and firmware updates, working with ZHA, control from an AI assistant, or something else; and from 3.3.5, where it was answered (the card or Settings) |
| `why_zigdash` | From 3.1.10 until 3.1.13: the one-time "What made you try ZigDash?" card after the first setup was answered (Not now sends nothing; the card is gone from 3.2) | quicker than another app, easy for the family, a wall tablet, works without Home Assistant, or something else |
| `remote` | From 3.1.11: remote control was turned on or off. From 3.4.4: the Remote control page was opened, or "See Pro" was tapped on it (each counted once per app start). Until 3.4.3: the one-time "Control your home from anywhere" card was shown, opened or put away | the step, and whether this phone has Pro. From 3.4.4, for an opened page: how it was reached (the button on the dashboard, Settings, or People) and what it had to show (no Pro, not connected, no ZigDash Engine, away from home, ready, on, or a home it can't work for). From 3.12.1: that the page showed a home whose hub already has remote control, and that "Start over" was confirmed. Nothing about the home, its address or the relay |
| `alerts_setup` | A step of setting alerts up | the step (flow installed, flow installed by hand, no Node-RED, phone registered, no Google services, test sent, test failed); the channel (push, ntfy, Pushover) |
| `alert_added` | An alert was added | its kind: leak, smoke, door or window opened, or battery low |
| `alarm_shown` | From 2.9: alarm takeover filled a wall display | only the kind: leak, smoke, gas or carbon monoxide. Never the device or where it is |
| `history_setup` | From 2.7: setting up the history recorder on the hub ended | installed, updated, imported by hand (Node-RED asked for a login), no Node-RED found, or refused; from 2.9.1 also recording on this device instead; from 3.6 also where it was set up (a History sheet, the Turn on History card right after setup, or that card later); from 3.6.2, when it failed, why (away from home, no connection to the broker, the hub didn't say which Zigbee2MQTT it runs, or which add-ons it has, Zigbee2MQTT too old, add-ons blocked, refused, no answer, or other) |
| `engine_setup` | From 3.0: a step of putting ZigDash Engine on the hub | offered, installed, consent shown, given or declined, Zigbee2MQTT too old, failed, removed, started again, seen paused or stopped, and from 3.6.2 an Install button tapped; which screen it came from (automations, alerts, history, from 3.6 the Turn on History card, and from 3.6.2 saving an automation); from 3.6.2, when it failed, why (the same reasons as `history_setup`); from 3.8.8, the hub check on the Automations screen gave up after 20 seconds, with why (the same reasons); from 3.10.3, why the Engine was seen paused (no report from it, an old kept report, or silent for 90 seconds), and the app's own update of an older Engine on the hub (updated, or failed with why); Zigbee2MQTT's version as major.minor only |
| `hub_backup` | From 3.3: hub backup | the step: a backup of Zigbee2MQTT's data folder was taken (and whether automatically or by hand), Zigbee2MQTT on the hub could not make one or did not answer, a copy was saved, or a backup was restored (or the restore stopped). From 3.5.3 also how long taking it took (under 10 s, 10-30 s, 30-60 s, over 60 s), whether it was the first or second automatic try, and for one that got no answer whether the app had left the screen or the connection dropped meanwhile. From 3.10.3 a failed one can also say that Zigbee2MQTT answered with an error (never the error's text). Never the backup, its size, or anything in it |
| `network_map` | From 3.13: the Zigbee network map | the step: the map was opened (and whether one from before was shown, and whether it was the demo Home), a scan was asked for (the first one or a refresh), a scan ended (how many devices in four ranges, how long in four ranges, how many routers did not answer and how many devices had no path to the hub, each in three ranges), a scan failed (Zigbee2MQTT answered with an error, did not answer, was not running, or the connection dropped), Share picture opened the share sheet or failed, or the one-time line asking for a star on GitHub was shown or its button was tapped. No names, no addresses, nothing from the picture. |
| `automation_saved` | From 3.0: an automation was saved | its shape only: the kind of trigger (a device's state, a button, a reading, a clock time or the sun), how many conditions, a scene or a device, whether it turns off again, new or edited, and how many the home has, in ranges; from 3.6.2 also whether ZigDash Engine runs it or it waits for the Engine. Never a device, a name or a time |
| `home_share` | From 3.1.7, sharing a Home with another phone | that a phone showed its share code, that another phone joined, and whether the dashboards arrived; never the Home, its address or its login |
| `pro` | From 2.7, Google Play and App Store versions only: a step of ZigDash Pro | a locked view was shown, the Pro screen was opened (from 2.9.6), Unlock was tapped, or Pro became unlocked. From 3.4.4: which view led to the Pro screen (remote control, Settings, history, automations, the wall tablet or, from 3.4.6, the sale card), and for a tap on the price whether a sale price was showing. From 3.6: whether the 14-day trial had not started, was running or had ended. From 3.10.3: how a purchase ended (unlocked, unlocked but not yet confirmed by Google Play, payment pending, no purchase, Google Play can't sell Pro here, could not reach Google Play, cancelled, the price changed, or a purchase already open), with Google Play's short reason code when it couldn't sell or couldn't be reached (for example `network_error`); that Google Play kept refusing to confirm a purchase, with its reason code; and what Restore purchase found (unlocked, no purchase, pending, Google Play can't sell Pro here, or could not reach Google Play). Nothing about the payment, the price, the currency or the purchase token |
| `history_on` | From 3.6: the Turn on History card | shown, tapped, put off, the consent shown or declined, this phone chosen to record, or the broker asked for; and whether it was right after setup or later |
| `page_broker` | From 3.8.6: saving your MQTT broker for a home that connects through the Zigbee2MQTT page | whether it was saved, you kept the page, saved anyway or cancelled; whether the broker answered, refused the login, or the check gave up after 15 seconds; how many devices it had (0, 1–5, 6–20, 21+) |
| `pro_trial` | From 3.6, Google Play version only: the 14-day Pro trial | started (from where: right after setup, the History card, a History sheet or the offer; the Home's kind of connection; the week ZigDash was installed), the offer declined, a Pro feature used during it (the week or month History, the wall tablet extras, more than three automations; once each), the ending card shown, ended, or Pro bought during it or within a week after. Never a device, a reading or a time of day |
| `sale_card` | From 3.4.6, Google Play version only: the card on the Devices tab that announces a sale on ZigDash Pro | the step only: shown, opened or closed |
| `add_menu` | From 3.9: a row of the + (Add) menu on the dashboards was used | which row: add device, add scene, add automation, add dashboard, share this home or add a home |
| `more_menu` | From 3.9: a row of the ⋯ menu on the dashboards was used | which row: edit dashboard, wall display, export and import, or Settings |
| `settings_opened` | From 3.9: Settings was opened | from where: the gear on the Devices, Scenes or Automations tab (or a home with no dashboards), the ⋯ menu on the dashboards, or Manage homes in the home switcher |
| `pair` | From 3.9: the Add device (pairing) screen was left | how it ended only: a device was ready; none was ready and one failed to pair; the time ran out with none ready or failed (one may still have been joining); or it was left before that. And whether Add to dashboard was used on it. Never a device's name, model or address |
| `gate_press` | From 3.10: a gate was pressed from a Quick Settings tile, a widget, Device Controls or an NFC tag (kept on the phone and sent when the app next starts) | where from (Quick Settings tile, widget, Device Controls, NFC tag); whether ZigDash had to connect to the hub first; the time from the tap to the hub's answer (under 1 s, 1–2 s, 2–3 s, 3–6 s, 6–8 s, over 8 s); and how it ended (pressed, not pressed because the gate may be open, too late to send, no answer, hub not reachable, not pressed because it was pressed moments ago, or ZigDash Engine stopped or the gate missing on the hub). Where from is empty for a press from a surface of an older version. Never the gate, its name, the phone's name or the Home |
| `gate_app_press` | From 3.14: a gate with no sensor that opens, stops and closes on the same button was pressed from inside the app, and the hub took the press | whether "Press with one tap" was on or off for that gate on this phone. Never the gate, its name, the phone's name or the Home |
| `gate_one_tap_changed` | From 3.14: "Press with one tap" was turned on or off on a gate's page | on or off. Never the gate, its name, the phone's name or the Home |
| `switch_names_saved` | From 3.23: names for a device's switches (the lights of a wall panel) were saved or cleared from the device's page, and Zigbee2MQTT took the change | nothing more. Never a name, how many were named, the device or the Home |
| `weather_shown` | From 3.23: the weather card was drawn on a dashboard, at most once a day for each time the app is started | whether it was a phone or a tablet layout. Never the town, the coordinates or the weather |
| `weather_source` | From 3.23: MET Norway answered that its service is changing or refused the request, at most once a day for each time the app is started | which of the two. Nothing about the town or the request |
| `review_prompt` | From 2.6.5: the app asked Google Play (or, on iPhone and iPad, the App Store) to show its "rate this app" dialog, at most once in 90 days and only from the second day of use. From 3.6.1 at one of three moments: a device you control answered, a home with sensors only after four days of use, or closing History after a week or month chart | whether the dialog was requested, or could not be because the review flow is not available on the device, and which of the three moments it was. Nothing about whether you rated, or what |

**Never sent:** broker addresses, ports, usernames or passwords; the address you type into setup; MQTT topics or
messages; device names or addresses; home or dashboard names; device states or
values; error messages.

Because nothing identifies you, the developer cannot find or delete "your"
events on request. To stop sending, turn the switch off.

## Support messages

From 3.5.1, Get help has a Send button. Only when you tap it, what you typed,
the email you may have given and the Support details are sent to a small
service the developer runs on Cloudflare, which passes the message straight
on to the developer's Telegram account; it does not log the message. Telegram
(Telegram FZ-LLC) stores the message as part of that chat, under
[its privacy policy](https://telegram.org/privacy). If Send fails, nothing is
sent; the app offers Android's share sheet instead, and where the message goes
is then your choice.

If you gave an email, the developer may answer from Telegram. The answer is
emailed to that address through [Resend](https://resend.com/legal/privacy-policy)
(Plus Five Five, Inc., USA; sent from its EU region in Ireland, under the
EU-US Data Privacy Framework and standard contractual clauses), which keeps a
sending log for 30 days. While the answer is being written, the service keeps
a draft (your address, the answer and your message) for at most one hour, and
it counts how many answers are sent each month, with nothing about who. A copy
of the answer goes to the developer's support inbox.

Whatever way you contact support, your email and the Support details you
chose to include are used only to help you, are not shared with anyone beyond
the services named here, and are deleted within 6 months after the issue is
closed. The Telegram copy (your message, the answer and a note that it was
sent) is deleted when the conversation is over: by the service while it is
under 48 hours old, otherwise by hand, and in any case within 6 months.

## Chat with your home: early access

From 3.5.4 to 3.8.8 the Google Play build asked whether you'd like to
control your home by sending chat messages (ZigDash Chat, out from 3.7.0 for
Pro owners; the first 20 on the list are offered a founder's pass). From 3.8.9 the
app no longer offers the list; entries already on it are kept and deleted
under the rules below. Nothing was sent unless you joined the list:

- **Join on Telegram** opens the ZigDash Home bot (@ZigDashHomeBot) in
  Telegram. If you start it, the developer's service on Cloudflare keeps the
  chat's id, the language your Telegram app reports, the date, your place on
  the list, whether you joined from the card with usage data on, and your
  answer to the price question. Telegram (Telegram FZ-LLC) also holds the
  chat, under [its privacy policy](https://telegram.org/privacy).
- **Join by email** sends the email address you type, the app's language, a
  random id the app makes for this sign-up, and whether you joined from the
  card with usage data on. The same service keeps them with the date, your
  place on the list and your answer to the price question.

**The invitation** (from 3.7.0). If you are one of the first 20 on the list,
the developer sends you a founder's code once: by Telegram through the bot,
or, if you joined by email, by email through
[Resend](https://resend.com/legal/privacy-policy) (as for support answers
below), which keeps a copy of sent emails under its terms. The code is not
stored in your entry; the entry records the date you were invited and is
deleted under the rule below. Questions about the invitation go through Get
help in the app, or by replying to the email, and are handled like
[support messages](#support-messages).

**Why:** only to invite you to the beta of "Chat with your home" and to tell
you its price. The developer is told that someone joined (place, Telegram or
email, language), never your address. Nothing is shared or sold, and nothing
about your home is sent.

**How long:** each entry is deleted after 180 days, or earlier once you have
answered the beta invitation, or when you ask. If the feature is not built,
the whole list is deleted and everyone on it gets one message saying so.

**Deleting it yourself:** send /stop to the bot, or email the address under
[Contact](#contact).

## ZigDash Chat (beta)

From 3.7.0, in the Google Play build, owners of ZigDash Pro or a founder's
pass can link a Telegram account to a Home and talk to it from Telegram ("is
the back door open?", "close the office shutter"). It is a free beta: up to 300 messages a
month for each Home. Nothing about it runs until someone links an account in
**Settings › Home › Chat**. The App Store version is not in this beta.

Unlike remote control, ZigDash Chat is **not end-to-end encrypted**: to
answer, the Chat service and Anthropic read the question and what your home
says about the devices it asks about. Link it only if that is fine for you.

- **What it can do.** Read: answer questions about your devices, their
  states and their recorded history. Read and control: also switch the
  lights, covers, switches, plugs and thermostats chosen on the Chat screen.
  It never opens, closes or changes locks, valves or sirens, whatever the
  setting, never presses a gate (from 3.10), and never changes automations,
  alerts or settings.
- **Linking.** At home, the app creates a Chat client for that one Telegram
  account on your hub, over your home network: a random token (the hub keeps
  only its SHA-256 hash), a key made on your phone for this link only (not
  the Home's remote key), the scope and the list of devices it may switch.
  ZigDash Engine takes them into its data folder and clears the copy on your
  broker. The relay checks this phone's remote login and checks the purchase
  or the pass again (for Pro, it asks Google Play whether the purchase is
  valid and belongs to this Home; for a founder's pass, whether it is still
  running), and signs a ticket valid for 10 minutes. The app sends the
  ticket, the token, the key and the scope to the Chat service, which gives
  back a code; Telegram opens with it, and the bot sends a 4-digit code that
  you type into the app to finish. A link that is never finished is deleted.
- **What the Chat service reads and keeps.** The service runs at
  chat.zigdash.app on a server the developer rents from netcup in Vienna,
  Austria (EU), under netcup's data processing agreement. For each linked
  account it keeps the Home's relay ID, the client ID, the Telegram chat ID
  and the name Telegram shows for it, the scope, the token and key
  (encrypted with a key kept separately from them), when it was linked and
  when it was last used, and how many messages the Home sent this month. It
  reads your messages and what ZigDash Engine on your hub returns for them
  (device and group names, states, readings and history, and which devices
  Chat may switch), only for the linked Home. The conversation (the last 10
  turns) is kept for 24 hours, then deleted; a list of your devices and rooms
  is kept in memory only, never written to disk. The service's logs hold
  counters only (messages, tool calls, costs), never message text or names.
- **Through the relay.** The service reaches your hub through the ZigDash
  relay, sealed with the link's own key (AES-256-GCM) under topic ids that
  reveal nothing, so the relay itself still sees only sealed data. Requests
  carry a time and a random id, and your hub refuses old or repeated ones.
- **Telegram.** Messages travel through Telegram (Telegram FZ-LLC). Bot chats
  are not end-to-end encrypted: Telegram's servers can read them, and
  Telegram keeps them under [its own privacy policy](https://telegram.org/privacy)
  whatever we delete.
- **Anthropic.** To write each answer, the service sends your message, the
  recent conversation and what your hub returned to Anthropic's Claude API
  (Anthropic, PBC, in the United States), which processes them for us. The
  transfer to the US relies on the Standard Contractual Clauses in
  Anthropic's data processing terms. Anthropic deletes API inputs and
  outputs within 30 days by default (longer only if they are flagged for
  breaking its Usage Policy, up to 2 years, or where the law requires) and
  does not train on them; see
  [Anthropic's commercial terms](https://www.anthropic.com/legal/commercial-terms).
- **On your hub.** ZigDash Engine keeps a list of the last 200 Chat actions,
  refusals and rejected requests (time, client, what, which device, result)
  on your own broker, so the Chat screen can show **What Chat did**.
- **Family members.** Each person links their own Telegram account, with its
  own scope. Linked people must be 16 or older. Anyone who can use a linked
  Telegram account can do what its scope allows, and even Read shows whether
  anyone is home and which doors and windows are open.
- **Removing a link.** Remove it in **Settings › Home › Chat** (at home or
  away), or send /unlink to the bot from the linked chat. The service deletes
  that account's binding, token, key and conversation at once; your hub
  deletes its client then if the phone is at home, or else the next time
  the Chat screen is opened at home. To ask
  for a copy of what the service holds about your Telegram account, or for
  its deletion, email the address under [Contact](#contact) with your
  Telegram chat ID or the Home ID.
- **After a founder's pass ends.** The Home's links can still be listed and
  removed in the app, but no new one made, and the Chat service answers a
  linked chat only with a note that the pass ended (its record of that note
  is kept until the pass is extended or the Home moves to Pro). If the Home
  is deleted (see [Remote control](#remote-control-from-31)), its links are
  deleted with it, and each linked chat gets one message saying so.
- **Why we may process it:** to provide the feature you linked
  (Art. 6(1)(b) GDPR): each person who links their own Telegram account
  asks for the service for themselves, including family members the owner
  lets link. The usage counters are kept to run the beta's limits and its
  costs (Art. 6(1)(f) GDPR).

## The assistant on Get help and the help bubble (from 3.5.1)

When Get help is opened from setup (an empty scan, a setup error, the
broker form, and from 3.5.2 the Home Assistant sign-in when Home Assistant
wasn't found), an assistant answers first. To answer, the app sends the
Support details, your answers to its questions (whether Zigbee2MQTT runs,
which kind of hub) and the app's language to a small service the developer
runs on Cloudflare, which adds its instructions and forwards the request to
Anthropic's Claude API (Anthropic, PBC, in the United States); when you
reply to the assistant, what you type goes
the same way. Nothing is sent before the panel opens on such a screen, and
nothing from Settings or the demo.

The same assistant is behind the "Need help?" bubble on a home's dashboard
(from 3.5.1). Opening the bubble sends nothing; the first request leaves
when you tap one of its quick questions or write a message. It carries the
Support details of that home (the app's version and build, the Android or
iOS version, the phone's model, the connection kind, port and address shape,
whether it goes through the ZigDash relay or has one set up,
the Zigbee2MQTT version, whether its bridge is online, how many devices it
has, how many the Devices tab lists under Needs attention and how many of
those did not answer, the last error and the last scan), the app's language,
and your messages. Never the home's name, device names, dashboard names,
addresses or logins. A quick question is sent as its English wording. The
bubble can be hidden from its own sheet, by a long-press, or with the
"Help bubble on the home screen" switch in Settings › Help & support;
hiding it is remembered on the phone only. The demo home has no
bubble. Setup's Support details carry the same app version and build,
Android or iOS version and phone model.

Anthropic receives these requests as the developer's service provider, in
the United States, under the Standard Contractual Clauses in
[its commercial terms](https://www.anthropic.com/legal/commercial-terms).
It does not train on them. It deletes API inputs and outputs within 30
days by default; a request its safety systems flag as breaking its usage
policy may be kept for up to 2 years.

The developer's service does not keep or log the messages; the conversation lives only in the app's memory until you
leave the screen. No account, device or install identifier is sent. Limits
are applied at the service by a keyed hash of your network address (not the
address itself), counted for the current hour and dropped with the first
request after it, next to totals of what the assistant cost each day and month. The assistant never
needs, and is instructed never to ask for, your passwords, tokens or
addresses. It is instructed never to suggest opening a port to the
internet or editing Zigbee2MQTT's configuration by hand, and to suggest
login-free access only on your home network, in two cases: a Mosquitto
broker that already runs without a login, and an SMLIGHT hub's Allow
Anonymous switch.

"Did this help? No" opens the Send form with that answer attached, which is
also how you report a bad answer; it reaches the developer like any other
support message (see Support messages above).

| Event | What it records | Values |
|---|---|---|
| `assistant` | From 3.5.1: what happened with the assistant on Get help or in the help bubble | where it was opened from (as above, or the bubble); that it was shown (for the bubble, whether as the "Need help?" pill or the small dot), answered, was resting (over a limit), declined, failed, got a reply from you (which one: 1st, 2nd-3rd, 4th-9th, 10th or later; for the bubble's first message, which quick question it was: a device stopped responding, add a tile, automations, home can't be reached, or typed), got a yes or a no to "Did this help?", that Talk to a person was tapped, or that the bubble was hidden. Never the text |

The `setup_step` event's `complete` step gains `help_seen`: whether the
assistant had answered on this phone within the last 24 hours before the
setup finished, read from a timestamp kept in the app's preferences. Yes
or no, nothing else.

## Automations and ZigDash Engine (from 3.0)

If you set up automations, alerts, history or (from 3.10) a gate, ZigDash
installs ZigDash Engine on your hub: one JavaScript file that Zigbee2MQTT
saves in its own data folder and runs as an extension. ZigDash sends it
through your own broker; nothing is downloaded from anywhere else. ZigDash Engine runs your automations, alerts and
history recorder on your hub, inside your network. Your automations (which
devices, what they do, when), the Home's time zone and, if you use sunrise or
sunset, the name and coordinates of the town you picked from a list built into
the app (never your phone's location) are stored as retained messages on your
own broker, with the last 20 runs. Nothing of it is sent to the developer or
anyone else. On new Zigbee2MQTT installs, ZigDash asks before turning on
Zigbee2MQTT's "Allow external JavaScript" setting and restarting it. Remove
from hub deletes the file; your automations stay on your broker until you
delete them. From 3.6.2 you can save an automation before ZigDash Engine is on
your hub: it is kept on your broker the same way, not running.

From 3.7.0 ZigDash Engine also contains the code for
[ZigDash Chat](#zigdash-chat-beta). Because ZigDash keeps the Engine on your
hub up to date by itself, every hub with ZigDash Engine gets this code, but it
stays dormant: until a Telegram account is linked for that Home, it only
listens on your own broker for a Chat setup and sends nothing anywhere.

## Gates (from 3.10)

A relay you set up as a gate (the relay wired to your gate's control
board) is pressed only through ZigDash Engine on your hub. What the gates
need is kept on your own hub and broker, not by the developer (People,
below, is the exception: its server keeps who opened which gate):

- **Gate settings.** For each gate: the relay, its name, how the gate
  board's input works, its door sensor and the reading that means closed,
  how long a press lasts, the Zigbee buttons that may press it (their
  addresses), when it was set up, and the random id of the
  phone that set it up when the app sends one. If a gate PIN is set (this
  version sets none), the Engine keeps only its salted hash. ZigDash
  Engine keeps them in `zigdash-gates.json` in Zigbee2MQTT's data folder
  and publishes read-only retained copies on your broker.
- **Gate history.** ZigDash Engine keeps the last 300 gate events of your
  hub in `zigdash-gate-log.json` in the same folder, with a retained copy
  on your broker (`zigdash/gate/log`), so every phone of the Home shows the
  same history. An event holds the hub's time, which gate, and what
  happened: pressed, not pressed (and why: the gate may be open, it was
  pressed a moment ago, the press came too late, a button pressed too
  many times in an hour, or the hub could not take a button's press),
  opened,
  closed, or left open for 5 minutes. A press also holds the pressing
  phone's random id and name (for a Zigbee button of your Home: its
  address and name), how it was pressed (the app, a widget, a
  Quick Settings tile, an NFC tag, a shortcut, Device Controls or a
  button) and
  whether it came from away through the relay. An opening notes the press
  it followed, or that no ZigDash press came before it (a remote or the
  gate's own button). The history screen shows who pressed and whether
  from away; how is recorded (in the log on your hub and broker, and its
  sealed copy on the relay) but not shown. Older events drop off as new
  ones come.
- **Phones.** Each press (including the presses of the guided setup
  check), each change of Gate alerts and each change of this phone's name
  in Settings carries this phone's name and its random id to your hub, and
  the clock checks before a press carry the id. The hub keeps, for up to 50
  phones, each one's name, its id in the Home's Alerts, whether Gate alerts
  are on, and when it was last seen, as a retained message on your broker
  (`zigdash/gate/phones`). A phone's name shows in the history and in the
  gate alerts of everyone who uses the Home; a press without a name shows
  as "a phone". As with everything on your broker, anyone with its login
  can read these.
- **Gate alerts** (Android). If you turn on **Gate alerts** on a gate's
  page (this needs Alerts set up for the Home on that phone), your hub
  notifies that phone when a gate is opened by a ZigDash press, pressed (a
  gate without a door sensor), or left open for 5 minutes, and when a
  gate's Zigbee button needs a new battery (at most once a day). They go
  through
  the same end-to-end encrypted push as other alerts (see
  [Alerts](#alerts)) and hold the Home's name, the gate's name, the time,
  the name of the phone or button that pressed, and the ids the phone needs to open
  the gate's history. Opened and pressed alerts never go to the phone that
  pressed; left open goes to every phone with Gate alerts on, also when a
  remote or the gate's own button opened it (such an opening sends no
  alert of its own). Nothing goes to ntfy or Pushover.
- **Away from home.** With Remote control on, the gate settings (and a
  PIN's hash, if one is set), the history and the phones list pass
  through the relay sealed, like your device states and automations (see
  [Remote control](#remote-control-from-31)), and the relay keeps the
  latest sealed copy of each; it cannot read them. Presses from away and
  the hub's answers pass through it sealed too, and are never kept.

Nothing of this is sent to the developer, apart from the anonymous
`gate_press`, `gate_app_press` and `gate_one_tap_changed` counts described
under [Anonymous usage data](#anonymous-usage-data)
and, for a Home with People on, what
[Gate access for People](#gate-access-for-people-from-312) describes.

## Gate access for People (from 3.12)

People lets the owner of a Home with remote control invite others (family,
a cleaner, a guest) to open the Home's gates from their own phones, without
the Home's key. Unlike the rest of ZigDash, People needs an account on a
server the developer runs: the People server, on the same machine as the
relay (netcup, Vienna, Austria, EU). It never holds the Home key and cannot
read your device states, but it does know who opened which gate and when.

**Your gate presses are logged with your name for the home's owner. If you
work in the home or are a guest, that includes you.**

**What the People server keeps, why, and for how long:**

| What | Why | Kept |
|---|---|---|
| Your email address, your name and the app's language | to sign you in, to show who you are to the Homes you belong to, and to write to you in your language | until you delete your account |
| Your Homes: owner or member, and the name the owner gave you there | to know which gates you may open | until the owner removes you from the Home, or you delete your account |
| Your phones: model (such as "Pixel 8"), public key, which Homes approved it, when it was added and last signed in | to check that a request comes from your phone; the owner sees the model when approving a new phone | until you delete your account; when a phone is removed its model is deleted at once and its public key kept, so that phone can't sign in again |
| Sign-in sessions | to keep you signed in | 90 days after the phone last used it; deleted a day after it ends or you sign out |
| Request ids (nonces) | to stop a request being sent twice | 5 minutes |
| Push subscriptions: the push address and keys for your phone | to send you notices (below) | until you sign out, the phone is removed or you delete your account; a count of notices sent, 24 hours |
| Invites: the invitee's email address and the name the inviter typed | to send the invite and let only that address join the Home: by the link, or by signing in with that address while the invite is open | until the invite expires (48 hours) |
| Gate link ids used once (nonces) | to stop a link press being sent twice | 10 minutes |
| Gate links: their label, the gate and its name, and each use (when and whether the gate opened) | so the owner can share and stop a link and see it was used | until 30 days after the link ends; uses at most 12 months |
| Gate presses: who, from which phone, which gate, when and the result | the owner's gate log | 12 months; if you delete your account, kept without your name |
| A new owner's approval for their next sign-in, after an ownership move | so the new owner's phone is let in | 7 days |
| Ownership moves and the support log of changes made on request | to move a Home to a new owner or phone safely and to answer questions about it | 24 months after they finish |
| Sign-in starts: the email address and the IP address; for invites, the inviter's IP address and the invitee's email address | to limit how often codes and invites are sent | 24 hours |
| Sign-in codes (only as a salted hash), with the email address, the signing-in phone's public key, model and language, and, when a Home's owner turns People on, that Home's ID | to sign you in | 10 minutes |
| A scrambled copy (keyed hash) of a deleted account's email address | so that signing in again within 30 days needs the owner's approval again | 30 days |
| Each Home's name, as its owner set it | to show the Home's name to its people | until the Home is deleted or its owner deletes their account |
| Each Home's People service keys and its hub's public key | to sign presses for its hub | until People is turned off for the Home |
| Wrong-login and rate counts per IP address | to stop abuse | in memory, at most an hour (sign-in starts: 24 hours, above) |

Rows past their time are removed by a daily cleanup. The server keeps no
access logs; its error messages are capped and overwritten.

**Backups.** The server's database is copied daily, encrypted, to the
server itself and to a private Cloudflare R2 storage bucket in Cloudflare's
EU jurisdiction. Each copy is locked against changes for 30 days and
deleted after 30 days, so data you delete leaves the backups within 30
days. Cloudflare stores only the encrypted copies and cannot read them.

**Emails.** Sign-in codes, invites, and the warning to a Home's owner when
the Home or its owner phone is being moved, are sent by
[Resend](https://resend.com/legal/privacy-policy), which receives the
address and the email's text and keeps a log of sent emails for 30 days.

**Notices.** On Android, the server can tell your phone that a new phone
waits for approval, an invite was accepted, a link was used or an ownership
move is pending. It sends them by Web Push through Google's push service
(Firebase Cloud Messaging) or Mozilla's, encrypted for your phone, so the
push service sees only the push address and the size. At most 30 a day per
phone.

**On your phone.** ZigDash keeps your phone's People key and your session
in the system's secure storage, on this phone only: they are never in a
backup or moved to a new phone. It also keeps, in its own settings, your
Homes and their gates (so they show at once) and this phone's push
registration. Signing out deletes the session, the Homes and the push
registration; deleting your account deletes the key too. If several people
sign in on one phone, it keeps a key for each address a code was entered
for, with the address only as a scrambled copy, until that account is
deleted on this phone or, on Android, ZigDash or its data is removed.

**On the owner's hub.** A person's press is added to the gate history (see
[Gates](#gates-from-310)) with the person's name and an id made from their
account id. Like every history event it drops off as newer ones come (the
last 300 are kept); deleting the account does not remove it there. ZigDash
Engine also keeps, in `zigdash-people.json` and `zigdash-people-key.json`:
whether People is on, the People server's public key and its own key pair,
the account ids of people whose press notices the owner muted, the last
day's press and limit counts for the owner's daily summary, notices about
ownership moves until the owner's phone has them (at most 50), and the
last 20 moves and 20 cancellations told (the masked contact and the date),
so a repeat tells nobody.

**Not sold or shared.** People data is used only to run People, never sold,
and shared with no one beyond Resend, the push services and Cloudflare's
encrypted backup storage above.

**Why we may process it:** to provide People to the people who sign in and
to the owner who invites them (Art. 6(1)(b) GDPR); the IP and sign-in
limits, the 30-day scrambled address and the press log kept without a
name after deletion are kept to prevent abuse and keep the owner's log
whole (Art. 6(1)(f)).

**Deleting your account.** In the app: **Settings › Gate access › Delete my
account**. It deletes your email address, name, phones, sessions, push
subscriptions and Home memberships at once; if you own Homes, People turns
off for them and everyone you invited loses access. Or email
**support@zigdash.app** from the account's address and we delete it within
30 days. What stays is listed above: presses without your name for up to
12 months, the scrambled address for 30 days, ownership-move and support
records about you for 24 months with your address removed, backups for up
to 30 days, Resend's log of emails sent to you for up to 30 days, and your name in the gate history on the owner's hub until
newer events push it out. See [zigdash.app/delete-account](https://zigdash.app/delete-account/).

## Optional automation panels

If you create a "schedule" or "auto-close" panel, ZigDash publishes its
configuration as a retained MQTT message to your own broker, where a flow you
run (e.g. on Node-RED) executes it. This data also stays within your own
infrastructure. Automations from 3.0 are described above.

## Optional weather (from 3.23)

A Home can show a small weather card on its dashboard. It is **off by
default**; you switch it on in the Home's settings and pick a town from a list
inside the app. ZigDash never reads your phone's location for it.

While the card is on, the app asks the weather service of the **Norwegian
Meteorological Institute** (MET Norway, Oslo; api.met.no) for the forecast,
directly from your phone: normally no more than once every three hours for a
town, and once more right after you change the town. The request carries:

- the coordinates of the centre of the town you picked, rounded to two
  decimals (about a kilometre),
- the app's name and version and the support address (support@zigdash.app),
  which MET Norway asks every app to send,
- the time stamp MET Norway gave with the previous forecast, so it can answer
  "nothing new",
- and, as with any internet request, your connection's IP address.

Nothing else is sent: no Home, device, broker or account. The developer does
not receive the request or the town. MET Norway keeps logs of requests with
the IP address; see its
[privacy statement](https://www.met.no/en/About-us/privacy) and
[terms of service](https://api.met.no/doc/TermsOfService).

The town you picked and the last forecast are kept on your device, per Home,
and are removed when you delete the Home; like the app's other settings they
can be part of your phone's own Android backup. To stop, switch the weather card off
in the Home's settings: the app then asks MET Norway nothing.

Weather data from MET Norway, under the Norwegian Licence for Open Government
Data (NLOD) 2.0 and Creative Commons BY 4.0.

## History (from 2.7)

If you set up history, ZigDash puts ZigDash Engine on your own hub (before
3.0, a "ZigDash history" flow in Node-RED) and publishes, as a retained MQTT message on your own broker, the
list of readings shown on your dashboards (device addresses, state topics,
value names and units) and your phone's time zone. ZigDash Engine records those
values every 15 minutes as retained messages on your broker and deletes them
after 30 days. Nothing of it leaves your network: no copy is sent to the
developer or anyone else.

From 3.2.3, the list also names the lights, plugs, doors and motion sensors on
your dashboards, and ZigDash Engine counts, for each 15 minutes, how many times
each one turned on, opened or saw motion, and for how many minutes it stayed
on. It keeps those counts the same way: as retained messages on your own
broker, deleted after 30 days, never sent anywhere else.

From 2.9.1, if your hub can't record, you can let ZigDash record on one phone or
tablet you choose (Record on this device). While ZigDash is open there, it
does what the hub does: it reads the same values from your broker and
writes the same 15-minute records back to your broker, retained, and
deletes them after 30 days. The choice is stored on that device only.

## Hub backup (from 3.3)

Once a day when you open a home on your home network, and whenever you tap
Back up now, ZigDash asks Zigbee2MQTT on your hub for its own backup: a
copy of its data folder, which holds its settings, your Zigbee network and
its key, and your device list and names. ZigDash keeps the newest seven per
home **on your phone only**, encrypted with a key kept in the phone's
secure storage. They are not sent to the developer or anyone else, never
pass through the relay, and are deleted when you delete the home.

- **Save a copy** writes one backup, unencrypted, as Zigbee2MQTT's own zip
  file to the place you pick. It holds your Zigbee network key: keep it
  private.
- **Restore** sends a backup from your phone to your hub over your own
  network, with a small one-time extension that writes it into
  Zigbee2MQTT's data folder and then removes itself. The files it replaces
  stay on the hub in `zigdash-restore-previous`.

## Import from Home Assistant (from 2.8)

If you import from Home Assistant, ZigDash connects from your phone to the
Home Assistant address you give, with the access token you paste, and reads
its lists of devices, areas (rooms), floors and the rooms of entities. It
uses them on the phone to name tiles and add dashboards, and stores only
those names and rooms in your dashboards. The token is used for that one
read and is not stored; you can delete it in Home Assistant afterwards.
ZigDash never writes to Home Assistant, and nothing of it leaves your
network: no copy is sent to the developer or anyone else.

## ZigDash connect links (from 3.8.3)

If you open a ZigDash connect link (from zigdash.app), ZigDash receives the
Home Assistant address it holds and uses it only to fill in the sign-in. If
ZigDash was installed from such a link, Google Play passes that address to
ZigDash once, on first start. With usage data on, ZigDash counts that a link
was opened, how it opened (link, browser button or Google Play), whether it
held an address and where the link came from, never the address itself; and
whether a setup finished with the address from a link.

The address sits in the part of the link after `#`, which your browser never
sends to zigdash.app; the page at zigdash.app/connect makes the link and its
code in your browser and sends nothing anywhere.

## ZigDash Pro (from 2.7)

ZigDash Pro is an optional one-time purchase in the Google Play version and,
on iPhone and iPad, the App Store version. Google Play or Apple's App Store
handles the payment under its own privacy policy; ZigDash never sees your
payment details and stores nothing about the purchase on your device: the app
asks the store whether Pro was bought. If you turn on Remote control, the relay
keeps a one-way hash of the purchase, as described there. Versions
from GitHub, IzzyOnDroid and F-Droid contain no billing code and have Pro
unlocked.

From 3.6 the Google Play version offers 14 days of Pro to try, once per
install, when History first records (or, for a Home that already recorded,
when you start it). No payment is taken and nothing renews. The trial's dates
stay on your phone, in a file that is not included in Android backups.

## ZigDash Plus (Google Play version)

ZigDash Plus is an optional subscription, by the month or the year, in the
Google Play version. It holds everything ZigDash Pro holds, and it is what
new buyers get in place of the one-time Pro; whoever bought Pro keeps it.
Google Play handles the payment, the free trial, renewals and cancelling
under its own privacy policy; ZigDash never sees your payment details. On
your phone the app keeps only whether Google Play last listed Pro or Plus
and when, so Plus keeps working for up to 7 days without an answer from
Google Play. This sits in the app's settings on your phone and, like them,
can be part of your phone's own Android backup; it holds no purchase token.

If you turn on Remote control with Plus, the app sends the Google Play
purchase token of your subscription to the relay. Unlike for Pro, the relay
keeps this token, encrypted with a key that is not in its database or its
backups, next to a one-way hash of it, because it has to ask Google Play
again (in a regular check, at most hourly, and when your phone reports a
change) whether the plan is still paid, in its grace period,
on hold or ended, and until when. It keeps Google Play's answer (the state
and the paid-until date) with the Home. The token identifies a purchase, not
you: the relay never learns your Google account, name or payment details.
When a plan ends, the Home is switched off and, unless you subscribe again,
deleted with its token at least 90 days later, as described under Remote
control. The `pro` usage event (in the table above, if usage data is on) also says
which plan was tapped (month or year, or that the phone holds the one-time
Pro), whether Google Play's free trial was on
the button, and that a plan lapsed or came back; never the price, the
currency or the token.

## Remote control (from 3.1)

Remote control is off until you turn it on for a Home (Settings › Home ›
Remote control). It is part of ZigDash Pro in the Google Play and App Store
versions, of ZigDash Plus in the Google Play version, or of a founder's pass
(below). When
you turn it on:

- **How it works.** ZigDash Engine on your hub keeps one connection open to
  the ZigDash relay at relay.zigdash.app, a server the developer runs at
  netcup in Vienna, Austria (EU). Away from home, your phone reaches your hub
  through it. At home, your phone talks to your broker directly, as before.
- **Homes on Zigbee2MQTT's page or Home Assistant** (from 3.20, Google Play
  version). A Home that ZigDash reaches through Zigbee2MQTT's own page, or
  through Home Assistant, can turn Remote control on too, and then uses the
  relay in the same way. At home, your phone keeps talking to that page or
  to Home Assistant directly. The Home's key and the hub's relay login are
  handed to ZigDash Engine over that direct connection only: at home, or at
  your own encrypted (HTTPS) address. They never pass through the relay.
- **Encrypted end to end.** Your hub and your phones seal every device state
  and every command with a key made on your phone (AES-256-GCM). The key is
  kept only on your hub and your phones, never on the relay. Device and topic
  names are replaced by ids that reveal nothing. The relay sees only the
  sealed data, its size and timing, and whether your hub is online. From
  3.1.7 the same applies to your automations: their rules, whether ZigDash
  Engine is running, and its last runs travel sealed the same way, so a phone
  away from home can show and change them. From 3.10 so do gate presses,
  gate settings, gate history and the gate phones list (see
  [Gates](#gates-from-310)).
- **Checking Pro.** When you turn it on, the app sends the proof of your Pro
  purchase to the relay: on Android the Google Play purchase token, and the
  relay asks Google Play whether it is a completed purchase of Pro; on iPhone
  and iPad the App Store's signed transaction, which the relay checks against
  Apple's signature itself, without contacting Apple. The relay keeps only a
  one-way hash (SHA-256) of the token, or of the App Store's original
  transaction number, so the same purchase brings back the same Home after a
  reinstall. It never receives your name, email address or
  payment details. From 3.12.1 the app also says whether you chose "Start
  over"; if you did, the relay deletes the Home's other phone logins and
  its People key before it sets the Home up again.
- **What the relay stores**, for each Home: a random Home ID, the hash of the
  purchase token and when the Home was created; logins for the hub and for up
  to five phones (random user names, with passwords kept only as salted
  hashes, and the date each phone was added); and the latest sealed state of
  each device, of your automations, of ZigDash Engine and (from 3.10) of
  your gate settings, gate history and gate phones list, and whether the
  hub is online, so a phone sees them at once.
- **Homes set up by an installer.** If an installer set up your Home and
  you agreed to their support, the relay also keeps whether your hub is
  connected and since when, and warns the installer through Telegram, with
  part of the Home ID, when it goes offline. This is deleted when that
  service ends; backups hold it for up to 30 days, and the record that the
  Home was added and removed for 24 months.
- **A founder's pass** (from 3.7.0, Google Play version) gives one Home
  remote control and Chat for 90 days from the day its code is entered.
  The app sends the code in place of the purchase, at home, and the relay
  keeps, instead of a purchase hash, a keyed hash of the code (never the
  code itself), its dates (made, deadline to enter it, entered, end, and
  withdrawn if it was), the Home it was used for, and for Chat the topics it
  allowed each linked account. When the pass ends, the Home is switched off
  on the relay: the hub's and phones' logins are disabled and Chat access is
  removed. Unless it moves to a Pro purchase, the Home is deleted 90 days
  later with its relay data (the sealed copies and online flag, the logins
  and the Chat access), leaving only a note that the Home existed and was
  deleted, kept for a year. The pass's own record (the hash and dates) is
  deleted a year after the code was made, or a year after its Home was
  deleted if that is later. Your hub keeps its relay login and key until
  remote control is turned off on it.
- **Your IP address** reaches the relay while your hub or phone is connected,
  as with any internet connection. It is not stored. Apart from installer
  Homes (above), the relay keeps no connection or access logs, only its own error messages, which are capped
  at a few megabytes and overwritten. To stop abuse, attempts to turn remote
  control on are counted per IP address in memory for one hour.
- **Adding a phone** with the QR code passes the login straight from one of
  your phones to the other. A **key backup** is a file encrypted with your
  passphrase (PBKDF2, AES-256-GCM) that you save where you choose, for
  example Google Drive. Neither the relay nor the developer ever sees it.
- **Turning it off** deletes this phone's login, and your hub deletes all its
  sealed copies and its online flag from the relay. Removing a phone under
  "Phones with remote access" deletes that phone's login. The Home ID, the
  purchase-token hash and the hub's login stay, so you can turn remote
  control on again with the same purchase. Email us to have them deleted
  too; we do so within 30 days.
- **Why we may process it:** to provide the feature you bought or were
  given with a founder's pass (Art. 6(1)(b) GDPR). It is shared with no
  one (an installer's warning, above, goes through Telegram); only the Google Play purchase check goes to Google, under Google's
  privacy policy.
- **Fair use.** Remote control is included with Pro or Plus while the relay runs, for
  one Home, up to five phones and normal household use. It may change or end
  with notice.

## Your rights

For the data on the relay, the Chat service or the People server, you can ask for access,
correction, deletion or a copy, or object, by email (below). For the relay, give the Home ID shown in the app, as
the relay holds nothing else that identifies you; for People, write from your account's email address. You can also complain to a
data protection authority in the EU country where you live.

## The zigdash.app website

The website counts page views with [GoatCounter](https://www.goatcounter.com/help/privacy):
the page address, the site that linked to it, the screen size, the browser
and the country, plus clicks on the Google Play button. It sets no cookies and
stores nothing on your device. GoatCounter does not store your IP address; it
uses it, with the browser, to tell unique visits apart for a few hours. The
app itself sends nothing to GoatCounter. Invite pages (zigdash.app/i/) and
the account deletion page count nothing and load nothing from other sites.

## Children

ZigDash is a utility app and is not directed at children.

## Changes to this policy

If this policy changes, the updated version will be published at this URL with a
new effective date.

## Contact

The controller for the relay, the Chat service and the People server is the developer, Gilad Tamamski, Israel.

Questions about this policy, privacy and support: **support@zigdash.app**
