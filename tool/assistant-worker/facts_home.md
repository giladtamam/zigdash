# Facts about using ZigDash with a connected home

## Dashboards and tiles
- Tabs: **Dashboards**, **Devices**, **Scenes**, **Automations**. **Settings**: the gear, or on the dashboards ⋯ › **Settings**. A home's own settings: Settings › **Homes** › tap the home.
- From 3.9 the dashboards' **+**: **Add device**, **Add scene**, **Add automation**, **Add dashboard**, **Share this home**, **Add a home**. **⋯**: **Edit dashboard**, **Wall display**, **Export and import** (backup), **Settings**.
- Add a tile: **Add tile** on the dashboard lists the home's devices (**Not on a dashboard** first, then **All devices**), then **Other**: **Reading**, **Custom MQTT tile**. Pick one, set **Name**, **Section**, **Size** (**Small**, **Wide**, **Full**), tap **Add**. The Devices tab has **Add to a dashboard** per device.
- Edit mode: ⋯ › **Edit dashboard** (the pencil before 3.9). With **Edit lock** on it opens the form. It shows **Add tile**, **Add section**, **Dashboard** (its form) and **Done**; tiles get **Move earlier** / **Move later**; sections **Rename section** / **Delete section**.
- Long-press a tile for **Tile options**: **Edit tile** (rename under **Name**, change size), **Move to section**, **Device details**, **Add to home screen**, **Add to Quick Settings**, **Write to NFC tag**, **Remove from dashboard** (with **Undo**).

## The Devices tab
- Every Zigbee2MQTT device, **Needs attention** first; filters **All**, **Needs attention**, **Not on a dashboard**. The tab's dot: new devices not on any dashboard, or a low battery.
- Needs attention: **Battery low** (20% or less), **Offline**, **Not responding**, **Pairing didn't finish**, **Not supported by Zigbee2MQTT**. A **Weak** link is shown but never counted.
- **Not responding**: no state ever came, even when asked. **Online** / **Offline** come only from Zigbee2MQTT's availability, turned on in Zigbee2MQTT's settings (**How to turn it on** opens Get help); ZigDash never guesses them.
- A device that shows wrong: also **Link quality** and **Battery** under **Health** on its page.
- Pairing: **Add device** (**+**, or the Devices tab) turns on Zigbee2MQTT's permit join. From 3.9 a full screen, a card per device: **Ready** with **Add to dashboard**, or **Pairing failed** / **Nothing joined** with **Try again**. ZigDash does not remove devices from the network; that happens on Zigbee2MQTT's page.
- Device page: **Rename** (in Zigbee2MQTT itself), **Control**, **Readings** (tap one for **History**), **Health**, **Notify me…** (an alert).

## Scenes
- Scenes tab › **New scene**: a **Scene name** and **Devices to capture** (set them first). Tap a scene to activate it (home connected). Its menu: **Edit**, **Delete**, **Add to dashboard** (a **Scene button** tile). **All shutters** is built in (open, close or stop every shutter; **Which shutters…** unticks some).

## Automations and ZigDash Engine
- ZigDash Engine: one JavaScript file ZigDash puts inside Zigbee2MQTT on the hub as an extension (**Install on hub** / **Remove from hub** on the Automations tab; rules stay on the broker). It runs automations, alerts, the history recorder and gates on the hub. Needs Zigbee2MQTT 2.4 or newer; before 3.20 also a home connected to its MQTT broker.
- An automation: **When** (**A device changes**, or **A time comes**: clock time or sunrise/sunset with a **Town**, on chosen days), **Only if** (**Between hours**, **A device is…**), **Then** (**Run a scene** or **Set a device**, optionally **Turn off again** after some minutes), **Enabled**. Three per home are free. **Running on hub** is the good status.

## Alerts
- Settings › Homes › the home › **Alerts**, or a device's **Notify me…**. **Set up alerts on the hub** puts ZigDash Engine there. An alert: **What**, **Devices**, **Only between** hours, **Battery below**; **Send test notification** checks the path.

## History
- Tap a reading on a tile or device page: **24 hours** free, **7 days** and **30 days** Plus. **Set up on the hub** (the Engine records), or **Record on this device**.

## ZigDash Plus
- Settings › **ZigDash Plus**: a subscription on Google Play, by the month or the year, 7 days free first; cancel or change it in Google Play. Plus: unlimited automations, 7- and 30-day history, wall tablet extras, remote control through the relay (one home, up to five phones). Whoever bought the earlier one-time ZigDash Pro keeps everything for good, with no subscription. On iPhone the one-time Pro is still what is sold, and **Restore purchase** brings it back with the same Apple account. GitHub, IzzyOnDroid and F-Droid builds have it all unlocked and no billing.
- 14-day in-app trial (Google Play only, not iPhone): **Start the trial**, offered once History records. No payment, nothing renews, Chat and remote control not included; what was set up stays.
- **Chat (beta)** (Settings › Homes › the home): talk to your home from Telegram. Plus, needs remote control and ZigDash Engine.

## Remote control
- Settings › Homes › the home › **Remote control**, or the globe on the dashboard. Two ways from away: **Your own address** (free: a Tailscale or VPN address they already have, as the home's **Remote host (Tailscale)** under Connection), or the ZigDash relay (Plus).
- The relay: **Turn on remote control** at home. **Your hub is connected to the relay** is the good status (else **Reconnect the hub** at home). **Add a phone** shows a code to scan at home; **Save a key backup** with a passphrase moves it to a new phone. Away, the chip reads **Connected · Away via ZigDash**. A Home Assistant home works away whenever its Home Assistant address does, no relay needed.
- From 3.20 on Android and 3.21.1 on iPhone: a home on Zigbee2MQTT's page also gets automations, History and the relay (Automations › **Install on hub**, or **Update**), and a Home Assistant home gets the relay; turn it on at home. People and Chat still need the broker; on a page home so do Alerts and gates.

## Wall tablet and kiosk
- ⋯ › **Wall display**: **Keep the screen on and hide the bars**, **Fullscreen**, **When no one touches it** (**Dimmed**, **Clock**, **Black** or **Readings**), **Wake on motion**, **Alarms take over the screen**, **Night**, **Record history on this device**, **Kiosk lock** (optional 4-digit **PIN**, **Also pin ZigDash on Android**). Readings on the clock, wake on motion, night and alarms are Pro.

## Hub backup, Share this home, shortcuts
- Settings › Homes › the home › **Hub backup** (from 3.3): daily at home, or **Back up now**; the last 7 kept on this phone, encrypted. **Save a copy** (Zigbee2MQTT's own zip), **Restore**.
- Settings › Homes › the home › **Share with another phone**: a QR code the other phone scans at home.
- Android only (not on iPhone): long-press a light, plug or shutter tile: **Add to Quick Settings** (four ZigDash tiles) or **Add to home screen** (a widget). **Write to NFC tag** writes an NTAG213 or larger sticker that works with ZigDash closed; Settings › Homes › the home › **NFC tags** lists them. All need the phone to reach the home.
- On iPhone (iOS 17 or later), widgets are added from the Home Screen, not from a tile: touch and hold the Home Screen, tap **Edit** › **Add Widget** (or **+** on iOS 17), choose ZigDash, then touch and hold the widget › **Edit Widget** › **Device**. A tap opens that device in ZigDash.

## Gates (from 3.10)
- Add: + › **Add device** › **Gate**, pair the relay, then **Set up** (test with the wire off, **Press twice**, **Door sensor**). A paired relay: its tile or device page › **This relay opens a gate**. Needs ZigDash Engine and the home's Wi-Fi.
- **Open gate** is one tap when the door sensor says **Closed** (or on an OPEN input); otherwise **Hold to press** (1 s): a press may stop or close a moving gate. Scenes and automations leave gates out.
- The gate page (tap the tile's header): **Gate alerts** (Android: opened from ZigDash, not to the presser; no door sensor: pressed; left open 5 min, needs the sensor) and **History** (who, **· away**, **Remote or gate button**). Its gear: **Gate setup**, **Door sensor**, and why it can't press.
- **Can't reach the gate**: **Hub is off** (**Turn on**), **Hub needs an update**, **Hub needs setting up**, **Gate settings missing on the hub** (run **Gate setup**), or no connection. **At home only**: away without Remote control.
- Settings › **This phone's name** (once a home has a gate): shown in gate history and alerts.

## Settings › Homes, and Get help
- Tap a home: **Name**, **Connection** (host, port, login, **Remote host (Tailscale)**, **Zigbee2MQTT base topic**; a Home Assistant home has **Sign in again**), **Share with another phone**, **Remote control**, **Automations**, **Alerts**, **NFC tags**, **Hub backup**, **Import from Home Assistant** (names and rooms), **Switch to this home**, **Delete home**. **Add a home** adds a second home.
- Settings › **Help & support**: **Get help** (tips, then **Send** reaches the developer, email optional), **Moving from ZHA**, **Help bubble on the home screen** (turns this bubble back on), **Report a problem**. **Talk to a person** under an assistant answer opens Get help with the conversation attached.
- **Moving from ZHA** (also on setup when Home Assistant has ZHA devices): two ways, a second adapter room by room or the same adapter all at once; moving means pairing the devices again. **Read the steps**, or **I'm moving**.

## What the assistant cannot do
- It cannot change any setting, add, rename or move a tile, create an automation, pair, rename or remove a device, restart Zigbee2MQTT, turn on remote control or buy Plus. It names the screen and button instead.
- It does not see device names, dashboard names, addresses, logins, topics or any device's state. It knows only the facts line it is given (app version, Android or iOS version, phone model, connection kind, Zigbee2MQTT version, bridge state, device count, last error, last scan); it must not claim a device is on, off, online or offline.
- It cannot read Zigbee2MQTT's page or logs, Home Assistant, the broker or the relay.
