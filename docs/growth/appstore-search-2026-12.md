# App Store: be found by more searches (iOS 3.16.1)

2026-12-15. The owner's request: widen our search reach with the keyword field
and the subtitle, in the release that is going out now (3.16.1, waiting for
review). Texts only, no new build.

## What we measured

574 store + search pairs on 2026-12-15 with Apple's public search API
(`tool/store/ios_rank.py`). Every number below is in `ios-rank-2026-12-15.csv`.
The API isn't the App Store itself, so numbers are only compared with the same API.

1. **Which texts count.** Name, subtitle, keywords and the two categories count.
   The description doesn't: "mqtt schlüsselbund" finds nothing in Germany.
2. **Which pages count today.** In every store our main page, English (U.S.), counts,
   and so do the store's own languages from Apple's table. "zigbee sensor" finds us in
   France, Poland and Czechia, where only the English page has that word. Our Russian
   "розетка" finds us in the US; our German and Italian words don't.
3. **Words only meet within one page.** "fernsteuerung wall" finds nothing in
   Germany, although each of the two words finds us next to "mqtt". So a phrase
   people type must be whole on one page.
4. **Where search wants every word, a word that is on the page puts us near the top
   and a missing word puts us nowhere.** For "zigbee" + a device word:

   | On the page | Place | Missing from the page | Place |
   |---|---|---|---|
   | dk dashboard, sensor, lamp, remote, hub, switch | 2, 2, 3, 3, 4, 4 | controller, control, gateway, thermostat, bulb | - |
   | de steckdose, schalter, lampe | 2, 1, 4 | heizung, thermostat, rollladen, rollo | - |
   | fr prise, domotique | 3, 4 | ampoule, chauffage | - |
   | es enchufe, domótica | 2, 2 | bombilla, termostato, luz | - |
   | it presa, domotica | 2, 8 | lampadina, termostato, tapparella | - |
   | nl stekker, domotica | 1, 6 | stopcontact, thermostaat | - |
   | br tomada | 4 | termostato, automação residencial | - |
   | pl, se, no, cz: the word for socket | 1 each | bulb, lighting or thermostat | - |
   | il שקע, ru розетка | 1, 1 | נורה, שלט, выключатель | - |

   "-" = not found at all, with only 0 to 53 other apps in the list.
5. **English-language stores guess**, so a missing word costs less there. Canada, on
   the page: light and sensor 1, switch 4, plug 6, lamp 7, remote 15; missing:
   control 53, bulb 55, thermostat 70. Britain, on the page: light, switch, sensor,
   lamp and blinds 1, plug 2, remote 4; missing: bulb 13, thermostat 15, control 22.
   The US is harder; on the page: hub 2, sensor 6, blinds 11, dashboard 19, light 27, switch 40, lamp 85,
   remote 175; missing: gateway 85, controller 144, thermostat 162, bulb not found.
   Australia hardly finds us at all ("zigbee" and "zigbee dashboard" not found), and
   Ireland and New Zealand put "zigbee dashboard" near the end of the list, while
   Britain puts it first. Too few installs there, or the missing English (U.K.) page:
   we don't know, and this change will show it.
6. **A plural on the page doesn't always catch the singular.** It does for fr volet
   and lumière, es persiana, br luz and persiana, nl rolluik, it luce, no persienne,
   ru датчик. It doesn't for de rollo, es luz, it tapparella, pl światło and roleta,
   cz světlo, se persienn, il תריס. Accents don't matter (domotica, zasuvka).
7. **"z2m" finds two other apps in most stores, and never us.** It was in our
   keywords until November; the November rewrite dropped it.
8. **The general phrases are out of reach**, though their words are on our pages:
   "smart home dashboard" 85 of 144 in Germany and not found in the US, "domotica",
   "умный дом", "בית חכם" not found, "slim huis" 81 of 84. We have one rating in the
   40 stores we looked at (Apple's lookup API). These words earn their space only next to "zigbee".
9. **The limit is 100 characters, not bytes.** Apple's help says both. Its API
   refuses 101 letters with "cannot be longer than 100 characters" and has nothing
   against 100 Hebrew letters (200 bytes) or any of our 14 fields. Asked with a
   request that can't create anything (a language that doesn't exist). Whether search
   also reads all of them isn't proven, so the important words come first in Russian
   and Hebrew.

Of our 196 iPhone and iPad sessions in the last 30 days, 74 came from countries whose
store has English (U.K.) as its main language (Denmark, Britain, Israel, Czechia,
Turkey, Romania, Ireland) and 33 from the US. We have no English (U.K.) page.

## What changes

**The keywords of all 13 pages.** The current fields repeat "zigbee" (already in
the subtitle), "mqtt", "dashboard", "smart home", "hub", "broker" on almost every
page. Now the main page has the core words, and the other pages their own language's
device words. A word that is the same in English (sensor, thermostat, hub, plug) is
on the English pages only: they count everywhere (2).

**A 14th page: English (U.K.)**, which Apple also reads in nearly all European
stores, Israel, Australia, India and others. A copy of the English page, the
subtitle included, so people see the same texts as today. Its keywords are the core
words again, plus three that don't fit on the main page: remote, lamp, control. The
core words are on both pages because we can't be sure that Apple reads both (see
What could go wrong). "map", "led" and "automation" are on the main page only: they
will tell us.

**The 13 subtitles stay.** Their words bring first places, and a rewrite towards
"smart home dashboard" would spend the strongest 30 characters on a phrase we can't
win (8).

| Page | Keywords |
|---|---|
| en-US (main) | mqtt,z2m,map,hub,dashboard,switch,plug,controller,gateway,bulb,thermostat,smart,home,automation,led |
| en-GB (new) | mqtt,z2m,hub,dashboard,switch,plug,remote,lamp,controller,control,gateway,thermostat,bulb,smart,home |
| de-DE | steckdose,schalter,lampe,rollladen,rollo,heizung,temperatur,fernsteuerung,fernbedienung,smart,home |
| fr-FR | prise,interrupteur,capteur,ampoule,lampe,maison,connectée,domotique,chauffage,télécommande,éclairage |
| es-ES | enchufe,interruptor,bombilla,foco,lámpara,luz,casa,hogar,inteligente,domótica,calefacción,termostato |
| it | presa,interruttore,sensore,lampadina,tapparella,casa,smart,domotica,termostato,riscaldamento,lampada |
| nl-NL | stekker,stopcontact,schakelaar,licht,verlichting,slim,huis,domotica,thermostaat,verwarming,gordijn |
| pl | gniazdko,włącznik,czujnik,żarówka,światło,lampa,roleta,pilot,inteligentny,dom,termostat,sterowanie |
| pt-BR | tomada,interruptor,lâmpada,casa,inteligente,automação,residencial,cortina,termostato,controle,remoto |
| ru | умный,дом,розетка,выключатель,лампа,лампочка,шторы,термостат,реле,управление,пульт,температура,хаб |
| sv | uttag,strömbrytare,lampa,belysning,ljus,smart,hem,värme,rullgardin,fjärrkontroll,styrning,termostat |
| no | stikkontakt,bryter,lampe,belysning,smart,hjem,smarthus,varme,gardin,fjernkontroll,styring,termostat |
| cs | zásuvka,vypínač,čidlo,senzor,žárovka,světlo,chytrá,domácnost,topení,ovládání,rolety,termostat,lampa |
| he | בית,חכם,שקע,מתג,מפסק,אור,נורה,מנורה,תריס,חיישן,גלאי,שלט,שליטה,מרחוק,וילון,תרמוסטט,טמפרטורה,חשמל,שער |

Rules, checked by `tool/store/check_ios_meta.py`: 100 characters, single words, no
word twice, no word from the page's own name or subtitle, at least 3 characters; the
U.K. page equals the main page in every other text. No other product's or company's
name. Only things the app does: thermostats and blinds have their controls on the
device page, gates have their own tile, the network map is a screen of its own.

**Left out on purpose**

- "zha": ZigDash can't show the devices of Home Assistant's own Zigbee. "wifi",
  "matter", "bluetooth" and the plain phrases: they bring people the app can't help.
- The Hebrew word for a boiler: the common Tuya boiler switches don't obey the app's
  switch yet.
- "broker" and "iot", on the main page until now: "mqtt broker" (25th in Britain) and
  "mqtt iot" (13th) are for people who look for an MQTT tool.
- A Spanish (Mexico) page, which the US store reads too. It would hold English words
  on a Spanish page, which Apple may refuse as misleading, for little: "zigbee
  remote" is 175th in the US with the word on our main page. Latin America sees the
  Spanish page already, so that one got "foco" and "hogar".

## What could go wrong

- **3.16.1 reaches people later.** It makes the invite links and the widget work on
  the iPhone. The texts can't change while it waits, so it is taken back and
  submitted again, and loses the time it has waited since 08:52. 3.16.0 took about 4
  hours. If Apple has started the review or is done, nothing is taken back.
- **English (U.K.) replaces English (U.S.) in its stores** instead of adding to it.
  All our numbers were measured without a U.K. page, so they can't tell "the main
  page always counts" from "it fills in for the missing one". 19 other apps speak for
  adding: all 19 are found in Israel and in Britain by words that only their American
  name has (`ios-two-english-pages-2026-12-15.csv`). But Britain guesses, and we see
  only names: such a word may sit in the British subtitle or keywords. So the U.K. page carries the core
  words itself, and nothing important can drop out. If the page does add, the repeated
  words cost about 60 characters of rare words (socket, dimmer, motion, panel), and
  the next version can put those in.
- **The US and Canada lose the words that leave the main page**: lamp (7th in
  Canada, 85th in the US) and remote (15th, 175th). They get bulb, led, controller,
  gateway, thermostat and map instead. "wall" and "tablet" leave it too: "wall
  dashboard" is 11th in Israel today and "tablet dashboard" 15th in Germany.
- **The words bring people who can't finish setup** (a Zigbee bulb, no hub). The
  setup's numbers per platform show it.
- **The read of the November listing** (due Dec 23) ends on the day this goes live.
  It then has 3 weeks of data instead of 4.

## Steps

1. Take 3.16.1 back from review. Set the 13 keyword fields and create the U.K. page
   (it shows the main page's screenshots, as Apple does by default).
2. Read every text back and compare it with the files. Run the usual check of the
   version (build 163, contact, screenshots, open submissions). Submit again, with
   release after approval.
3. If Apple starts or approves 3.16.1 before step 1, the texts wait for the next
   version.

Done on 2026-12-15 (Israel time): taken back at 10:32, all 14 pages set and read back
equal to the files, submitted again at 10:35 with the same build 163. That is 1 hour
43 minutes after the first submission.

## How we'll know

`tool/store/ios_rank.py --again docs/growth/ios-rank-2026-12-15.csv`, a day after it
goes live and again two weeks later:

- "z2m" in the first 3 in at least 10 of the 16 stores;
- at least two thirds of the pairs that are missing today and whose word is now on
  the page found in the first 10, outside the US and Canada;
- "zigbee dashboard", "zigbee hub" and "zigbee switch" no more than 5 places lower in
  Britain, Denmark and Israel than today;
- replaces or adds, read in Denmark, Israel and Germany (Britain guesses): "zigbee
  automation" is 3rd to 5th there today, "zigbee map" and "zigbee led" aren't found.
  All three found: the page adds. All three gone: it replaces, and "automation" goes
  into its field with the next version;
- the ends of the long fields: "zigbee хаб" still found in Russia (6th of 20 today)
  and "zigbee שער" found in Israel. If not, search reads 100 bytes only, and the
  fields get shorter;
- Australia finds us for "zigbee dashboard" or not: the answer to the question in 5.

Impressions from App Store search (App Store Connect, the owner's login): Dec 1–14
against Dec 17–30, with Christmas in mind. If the places are right and impressions
don't move, these searches are too rare, and the next step is ratings and installs,
not more words.

## Not now

- **The app's name.** Four small apps with "ZigBee" alone in their name are in the
  first 21 for "zigbee" in nearly every store with 10 ratings at most, but a fifth
  ("UpaSmartHome: Zigbee Control") is no better than we are. Not proven, and the name
  is the owner's decision.
- Other languages the app isn't translated into (Danish, Finnish, …).
