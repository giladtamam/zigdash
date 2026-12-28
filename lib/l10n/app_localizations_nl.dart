// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get reliabilityLastKnown => 'Laatst bekend';

  @override
  String get reliabilityControlsUnavailable => 'Bediening niet beschikbaar';

  @override
  String get appTitle => 'ZigDash';

  @override
  String get onboardingDemo => 'Demo proberen';

  @override
  String get navBrokers => 'Brokers';

  @override
  String get navDashboards => 'Dashboards';

  @override
  String get navSettings => 'Instellingen';

  @override
  String get settingsAppearance => 'Weergave';

  @override
  String get themeSystem => 'Systeem';

  @override
  String get themeLight => 'Licht';

  @override
  String get themeDark => 'Donker';

  @override
  String get settingsDynamicColor => 'Material You-kleuren gebruiken';

  @override
  String get settingsDynamicColorSubtitle =>
      'Android 12+; anders wordt de app-kleur gebruikt';

  @override
  String get settingsLanguage => 'Taal';

  @override
  String get languageSystem => 'Systeem';

  @override
  String get languageEnglish => 'Engels';

  @override
  String get languageHebrew => 'עברית';

  @override
  String get connectionsTitle => 'Huizen';

  @override
  String connLoadFailed(Object error) {
    return 'Laden mislukt: $error';
  }

  @override
  String get connAddBroker => 'Broker toevoegen';

  @override
  String get connEmpty =>
      'Nog geen verbindingen.\nTik op „Broker toevoegen” om ZigDash op je MQTT-server te richten.';

  @override
  String get connNew => 'Nieuwe verbinding';

  @override
  String get connEdit => 'Verbinding bewerken';

  @override
  String get save => 'Opslaan';

  @override
  String get saving => 'Opslaan…';

  @override
  String get fieldRequired => 'Verplicht';

  @override
  String get connName => 'Naam';

  @override
  String get connNameHint => 'Thuisbroker';

  @override
  String get connHost => 'Host';

  @override
  String get connHostHint => '192.168.1.10';

  @override
  String get connLocalHost => 'Lokale host';

  @override
  String get connFindBrokers => 'Brokers zoeken';

  @override
  String get connHowToFind => 'Hoe vind ik dit?';

  @override
  String get connRescan => 'Opnieuw scannen';

  @override
  String get connBrokerNeedsLogin => 'Inloggen vereist';

  @override
  String connFindBrokersScanning(Object subnet) {
    return 'Scannen van $subnet…';
  }

  @override
  String connFindBrokersFound(int count) {
    return '$count broker(s) gevonden — tik om te gebruiken';
  }

  @override
  String get connFindBrokersNone => 'Geen brokers gevonden op je wifi.';

  @override
  String get connFindBrokersNoIp =>
      'Je wifi-adres kon niet worden gelezen. Zorg dat wifi aanstaat en probeer het opnieuw.';

  @override
  String get connHelpTitle => 'Het IP-adres van je broker vinden';

  @override
  String get connHelpDockerTitle => 'Zigbee2MQTT in Docker';

  @override
  String get connHelpDockerBody =>
      'Het broker-IP is het LAN-adres van de machine waarop Docker draait (je NAS, Raspberry Pi, enz.). Vind het in de apparaatlijst van je router, of voer \'hostname -I\' / \'ip addr\' uit op die machine. De poort is meestal 1883 (Mosquitto). Gebruik het LAN-IP van de host — niet 127.0.0.1 — ook als Mosquitto in een eigen container draait.';

  @override
  String get connHelpSmhubTitle => 'SMLIGHT SMHUB';

  @override
  String get connHelpSmhubBody =>
      'Het broker-IP is het IP-adres van de hub. Open de webpagina van de hub (smhub.local): op het Dashboard staat het in het vak Network naast IPv4. De app van je router toont de hub ook als SMHUB. De poort is 1883, standaard zonder gebruikersnaam/wachtwoord.';

  @override
  String get connHelpZhaTitle => 'Home Assistant ZHA';

  @override
  String get connHelpZhaBody =>
      'ZHA heeft geen MQTT-broker — het praat rechtstreeks met Home Assistant, dus ZigDash kan er niet mee verbinden. Wil je ZigDash gebruiken, stap dan over op Zigbee2MQTT (beschikbaar als Home Assistant-app of Docker-container), dat werkt met een MQTT-broker zoals Mosquitto.';

  @override
  String get connHelpSameNetwork =>
      'Je telefoon en de broker moeten op hetzelfde wifi-netwerk zitten (geen gast- of geïsoleerd VLAN).';

  @override
  String get connRemoteHost => 'Externe host (Tailscale)';

  @override
  String get connRemoteHostHint =>
      'Wordt gebruikt wanneer de lokale host niet bereikbaar is. Gebruik bij voorkeur het Tailscale-IP van de hub, bijv. 100.x.y.z';

  @override
  String get connPort => 'Poort';

  @override
  String get connPortRange => '1–65535';

  @override
  String get connUsername => 'Gebruikersnaam';

  @override
  String get connUsernameOptional => 'Gebruikersnaam (optioneel)';

  @override
  String get connPasswordOptional => 'Wachtwoord (optioneel)';

  @override
  String get connPasswordKeepHint => 'Leeg laten om het bestaande te behouden';

  @override
  String get connAutoConnect =>
      'Automatisch verbinden bij het starten van de app';

  @override
  String get advanced => 'Geavanceerd';

  @override
  String get connKeepAlive => 'Keep-alive (seconden)';

  @override
  String get connKeepAliveRange => '5–3600';

  @override
  String get connProtocol => 'Protocol';

  @override
  String get edit => 'Bewerken';

  @override
  String get delete => 'Verwijderen';

  @override
  String get cancel => 'Annuleren';

  @override
  String get connDeleteTitle => 'Verbinding verwijderen?';

  @override
  String connDeleteContent(Object name) {
    return 'Verwijdert „$name”, de dashboards/panelen en het opgeslagen wachtwoord.';
  }

  @override
  String get statusDisconnected => 'Verbroken';

  @override
  String get statusConnecting => 'Verbinden…';

  @override
  String get statusConnected => 'Verbonden';

  @override
  String get statusReconnecting => 'Opnieuw verbinden…';

  @override
  String get statusError => 'Fout';

  @override
  String get statusConnectedRemote => 'Verbonden · Extern';

  @override
  String get dashPlaceholder =>
      'Open een broker via het tabblad Brokers om de dashboards te bekijken en beheren.';

  @override
  String get dashAddDashboard => 'Dashboard toevoegen';

  @override
  String get dashEditDashboard => 'Dashboard bewerken';

  @override
  String get dashAddPanel => 'Paneel toevoegen';

  @override
  String get dashEmpty =>
      'Nog geen dashboards.\nTik op „Dashboard toevoegen” om er een voor deze broker te maken.';

  @override
  String dashLoadFailed(Object error) {
    return 'Fout: $error';
  }

  @override
  String get panelPickerTitle => 'Paneel toevoegen';

  @override
  String get panelPickerSectionControl => 'Bediening';

  @override
  String get panelPickerSectionState => 'Status';

  @override
  String get panelPickerToggleTitle => 'Schakelaar';

  @override
  String get panelPickerToggleSubtitle =>
      'Aan/uit-schakelaar voor een apparaatstatus';

  @override
  String get panelPickerSliderBrightnessTitle => 'Schuifregelaar — Helderheid';

  @override
  String get panelPickerSliderBrightnessSubtitle =>
      'Licht dimmen (0–254, brightness:N)';

  @override
  String get panelPickerSliderPositionTitle => 'Schuifregelaar — Positie';

  @override
  String get panelPickerSliderPositionSubtitle => 'Rolluik (0–100, position:N)';

  @override
  String get panelPickerCoverTitle => 'Rolluik';

  @override
  String get panelPickerCoverSubtitle =>
      'Rolluik: OPEN·STOP·DICHT + positieregelaar';

  @override
  String get panelPickerScheduleTitle => 'Schema';

  @override
  String get panelPickerScheduleSubtitle =>
      'Dagelijkse open-/sluittijden, draait op de hub (Node-RED)';

  @override
  String get panelPickerAutoCloseTitle => 'Auto-sluitregel';

  @override
  String get panelPickerAutoCloseSubtitle =>
      'Sluit een apparaat automatisch N seconden nadat het aangaat, draait op de hub (Node-RED)';

  @override
  String get panelPickerMultiStateTitle => 'Meervoudige status';

  @override
  String get panelPickerMultiStateSubtitle =>
      'Gesegmenteerde knoppen voor een opsomming (bijv. OPEN/STOP/DICHT)';

  @override
  String get panelPickerComboTitle => 'Dropdown';

  @override
  String get panelPickerComboSubtitle => 'Dropdown-selectie voor een opsomming';

  @override
  String get panelPickerRadioTitle => 'Radio';

  @override
  String get panelPickerRadioSubtitle => 'Radioknoplijst voor een opsomming';

  @override
  String get panelPickerButtonTitle => 'Knop';

  @override
  String get panelPickerButtonSubtitle => 'Een eenmalig commando versturen';

  @override
  String get panelPickerTextInputTitle => 'Tekstinvoer';

  @override
  String get panelPickerTextInputSubtitle =>
      'Een vrije waarde of JSON publiceren';

  @override
  String get panelPickerLedTitle => 'LED';

  @override
  String get panelPickerLedSubtitle =>
      'Kleurindicator voor een booleaanse status (contact, lekkage)';

  @override
  String get panelPickerNodeStatusTitle => 'Knooppuntstatus';

  @override
  String get panelPickerNodeStatusSubtitle =>
      'Beschikbaarheid van Z2M-apparaten (online/offline)';

  @override
  String get panelPickerProgressTitle => 'Voortgang';

  @override
  String get panelPickerProgressSubtitle =>
      'Numerieke balk voor batterij, verbindingskwaliteit, enz.';

  @override
  String get panelPickerTextLogTitle => 'Tekstlogboek';

  @override
  String get panelPickerTextLogSubtitle =>
      'Doorlopende berichtgeschiedenis op een topic';

  @override
  String get dashExportMenu => 'Dashboards exporteren';

  @override
  String get dashImportMenu => 'Dashboards importeren';

  @override
  String get dashExportTitle => 'Dashboards exporteren';

  @override
  String get dashExportClose => 'Sluiten';

  @override
  String get dashExportCopy => 'Kopiëren';

  @override
  String get dashExportCopied => 'Naar klembord gekopieerd';

  @override
  String get dashImportTitle => 'Dashboards importeren';

  @override
  String get dashImportHint => 'Plak hier geëxporteerde JSON';

  @override
  String get dashImportButton => 'Importeren';

  @override
  String dashImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dashboards geïmporteerd',
      one: '1 dashboard geïmporteerd',
    );
    return '$_temp0';
  }

  @override
  String dashImportFailed(Object error) {
    return 'Importeren mislukt: $error';
  }

  @override
  String get dashFormNew => 'Nieuw dashboard';

  @override
  String get dashFormEdit => 'Dashboard bewerken';

  @override
  String get dashFormName => 'Naam';

  @override
  String get dashFormNameHint => 'Kantoor';

  @override
  String get dashFormTopicPrefix => 'Topic-voorvoegsel (optioneel)';

  @override
  String get dashFormTopicPrefixHint => 'zigbee2mqtt/woonkamer';

  @override
  String get dashFormTopicPrefixHelper =>
      'Wordt voor elk paneel-topic in dit dashboard geplaatst';

  @override
  String get dashFormColorSeed => 'Kleur';

  @override
  String get dashFormIcon => 'Pictogram';

  @override
  String get dashFormLock => 'Bewerkvergrendeling';

  @override
  String get dashFormLockSubtitle => 'Verbergt Bewerken voor dit dashboard';

  @override
  String get dashFormDelete => 'Dashboard verwijderen';

  @override
  String get dashDeleteTitle => 'Dit dashboard verwijderen?';

  @override
  String get dashDeleteContent => 'Alle panelen eronder worden ook verwijderd.';

  @override
  String get dashDeleteConfirm => 'Verwijderen';

  @override
  String panelFormNew(Object type) {
    return 'Nieuw $type';
  }

  @override
  String panelFormEdit(Object type) {
    return '$type bewerken';
  }

  @override
  String get panelTypeButton => 'Knop';

  @override
  String get panelTypeToggle => 'Schakelaar';

  @override
  String get panelTypeSlider => 'Schuifregelaar';

  @override
  String get panelTypeLed => 'LED';

  @override
  String get panelTypeNodeStatus => 'Knooppuntstatus';

  @override
  String get panelTypeProgress => 'Voortgang';

  @override
  String get panelTypeMultiState => 'Meervoudige status';

  @override
  String get panelTypeCombo => 'Dropdown';

  @override
  String get panelTypeRadio => 'Radio';

  @override
  String get panelTypeCover => 'Rolluik';

  @override
  String get panelTypeTextInput => 'Tekstinvoer';

  @override
  String get panelTypeTextLog => 'Tekstlogboek';

  @override
  String get panelTypeSchedule => 'Schema';

  @override
  String get panelTypeAutoClose => 'Auto-sluiten';

  @override
  String get panelTypeDevice => 'Apparaat';

  @override
  String get panelTypeReading => 'Meetwaarde';

  @override
  String get panelFormName => 'Naam';

  @override
  String panelFormDashboardPrefix(Object prefix) {
    return 'Dashboard-voorvoegsel: $prefix/ (gebruikt tenzij hieronder overschreven)';
  }

  @override
  String get panelFormTopicPrefixOverride =>
      'Topic-voorvoegsel overschrijven (optioneel)';

  @override
  String get panelFormTopicPrefixOverrideHint => 'zigbee2mqtt/rolluik';

  @override
  String get panelFormTopicPrefixOverrideHelper =>
      'Een ander apparaat op dit dashboard gebruiken. Leeg = dashboard-voorvoegsel gebruiken.';

  @override
  String get panelFormPublishTopic => 'Publicatie-topic (achtervoegsel)';

  @override
  String get panelFormPublishTopicHint => 'set';

  @override
  String get panelFormPublishTopicHelper =>
      'Wordt aan het effectieve voorvoegsel toegevoegd. Leeg laten om op het voorvoegsel zelf te publiceren.';

  @override
  String get panelFormTopicSuffix => 'Topic (achtervoegsel)';

  @override
  String get panelFormSubscribeTopic =>
      'Abonnement-topic (achtervoegsel, optioneel)';

  @override
  String get panelFormSubscribeTopicHelperReadOnly =>
      'Wordt aan het dashboard-voorvoegsel toegevoegd. Leeg = op het voorvoegsel zelf abonneren (Z2M-status).';

  @override
  String get panelFormSubscribeTopicHelper =>
      'Leeg = op het voorvoegsel zelf abonneren (Z2M-status). Zelfde als Publicatie-topic = dat gebruiken.';

  @override
  String get tileSize => 'Grootte';

  @override
  String get tileSizeSmall => 'Klein';

  @override
  String get tileSizeWide => 'Breed';

  @override
  String get tileSizeFull => 'Volledig';

  @override
  String get panelFormQos => 'QoS';

  @override
  String get panelFormQos0 => '0 — hoogstens één keer';

  @override
  String get panelFormQos1 => '1 — minstens één keer';

  @override
  String get panelFormQos2 => '2 — precies één keer';

  @override
  String get panelFormRetain => 'Retain';

  @override
  String get panelToggleOnPayload => 'Aan-payload';

  @override
  String get panelToggleOffPayload => 'Uit-payload';

  @override
  String get panelToggleJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelToggleJsonPathHint => 'state';

  @override
  String get panelToggleOnMatch => 'Aan-matching';

  @override
  String get panelToggleOnMatchHelper =>
      'Waarde op het JSON-pad die „aan” betekent (bijv. „ON”)';

  @override
  String get panelSliderMin => 'Min';

  @override
  String get panelSliderMax => 'Max';

  @override
  String get panelSliderStep => 'Stap';

  @override
  String get panelSliderTemplate => 'Waardesjabloon';

  @override
  String get panelSliderTemplateHelper =>
      'Gebruik het woord value als placeholder — het wordt vervangen door de schuifwaarde';

  @override
  String get panelSliderJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelSliderJsonPathHint => 'brightness';

  @override
  String get panelButtonPayload => 'Payload';

  @override
  String get panelLedJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelLedJsonPathHint => 'contact';

  @override
  String get panelLedJsonPathHelper =>
      'bijv. „contact”, „occupancy”, „water_leak”';

  @override
  String get panelLedOnMatch => 'Aan-matching';

  @override
  String get panelLedOnMatchHelper =>
      'Waarde op het JSON-pad die de LED laat branden (bijv. „true”, „ON”)';

  @override
  String get panelLedOnLabel => 'Aan-label (optioneel)';

  @override
  String get panelLedOnLabelHint => 'ON';

  @override
  String get panelLedOffLabel => 'Uit-label (optioneel)';

  @override
  String get panelLedOffLabelHint => 'OFF';

  @override
  String get panelNodeOnlinePayload => 'Online-payload';

  @override
  String get panelNodeOnlinePayloadHelper =>
      'Waarde die „online” betekent (Z2M-standaard: „online”)';

  @override
  String get panelNodeJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelNodeJsonPathHelper =>
      'Leeg laten voor de Z2M-standaard (ruwe „online”/„offline”-string)';

  @override
  String get panelProgressMin => 'Min';

  @override
  String get panelProgressMax => 'Max';

  @override
  String get panelProgressUnit => 'Eenheid';

  @override
  String get panelProgressUnitHint => '%';

  @override
  String get panelProgressJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelProgressJsonPathHint => 'battery';

  @override
  String get panelProgressJsonPathHelper => 'bijv. „battery”, „linkquality”';

  @override
  String get panelOptionsJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelOptionsJsonPathHint => 'state';

  @override
  String get panelOptionsJsonPathHelper =>
      'Veld in de ontvangen payload dat de huidige waarde bevat';

  @override
  String get panelOptionsHeader => 'Opties';

  @override
  String get panelOptionsLabel => 'Label';

  @override
  String get panelOptionsPayload => 'Payload';

  @override
  String get panelOptionsMatch => 'Matching (huidige waarde)';

  @override
  String get panelOptionsAdd => 'Optie toevoegen';

  @override
  String get panelCoverDescription =>
      'OPEN-/STOP-/DICHT-knoppen plus een rij positievoorinstellingen. Gebruikt de standaard Z2M-rolluik-payloads (state en position).';

  @override
  String get panelCoverPresets => 'Positievoorinstellingen';

  @override
  String get panelCoverPresetsHint => '0, 25, 50, 100';

  @override
  String get panelCoverPresetsHelper =>
      'Kommascheiding, percentages (0–100). Leeg = geen voorinstellingenrij.';

  @override
  String get panelCoverShowSlider => 'Positieregelaar tonen';

  @override
  String get panelTextInputHint => 'Hint (optioneel)';

  @override
  String get panelTextInputHintHint => 'Typ een waarde…';

  @override
  String get panelTextInputTemplate => 'Sjabloon';

  @override
  String get panelTextInputTemplateHelper =>
      'Gebruik het woord value als placeholder — het wordt vervangen door de getypte tekst. Standaard wordt de ruwe tekst gepubliceerd.';

  @override
  String get panelTextInputClearAfterSend => 'Leegmaken na verzenden';

  @override
  String get panelTextLogMaxLines => 'Max. regels';

  @override
  String get panelTextLogMaxLinesHelper =>
      'Hoeveel recente berichten worden bewaard';

  @override
  String get panelTextLogJsonPath => 'JSON-pad (optioneel)';

  @override
  String get panelTextLogJsonPathHelper =>
      'Alleen dit veld loggen in plaats van de hele payload';

  @override
  String get panelScheduleDescription =>
      'Draait op de SMHUB via Node-RED — ook als deze telefoon uitstaat. Het publicatie-topic hierboven is het doel voor rolluikcommando\'s.';

  @override
  String get panelScheduleOpenTime => 'Opentijd';

  @override
  String get panelScheduleCloseTime => 'Sluitijd';

  @override
  String get panelScheduleOpenPayload => 'Open-payload';

  @override
  String get panelScheduleClosePayload => 'Sluit-payload';

  @override
  String get panelScheduleEnabled => 'Ingeschakeld';

  @override
  String get panelScheduleSavedOffline =>
      'Opgeslagen — niet verbonden; het schema wordt gesynchroniseerd zodra online.';

  @override
  String get panelAutoCloseDescription =>
      'Draait op de SMHUB via Node-RED — ook als deze telefoon uitstaat. Het publicatie-topic hierboven is het commando-doel van het apparaat (bijv. deur).';

  @override
  String get panelAutoCloseTriggerPath => 'Trigger-JSON-pad';

  @override
  String get panelAutoCloseTriggerPathHelper =>
      'Veld in de status-JSON van het apparaat om te volgen (standaard: state)';

  @override
  String get panelAutoCloseTriggerValue => 'Triggerwaarde';

  @override
  String get panelAutoCloseTriggerValueHelper =>
      'De timer starten wanneer het triggerveld gelijk is aan deze waarde (standaard: ON)';

  @override
  String get panelAutoCloseClosePayload => 'Sluit-payload';

  @override
  String get panelAutoCloseDelaySeconds => 'Vertraging (seconden)';

  @override
  String get panelAutoCloseDelaySecondsHelper =>
      '1–3600. Tijd wachten nadat het apparaat aangaat voordat de sluit-payload wordt gepubliceerd.';

  @override
  String get panelAutoCloseEnabled => 'Ingeschakeld';

  @override
  String get panelAutoCloseSavedOffline =>
      'Opgeslagen — niet verbonden; de regel wordt gesynchroniseerd zodra online.';

  @override
  String get panelTileEdit => 'Paneel bewerken';

  @override
  String get panelTileDuplicate => 'Paneel dupliceren';

  @override
  String get panelTileMoveUp => 'Naar boven';

  @override
  String get panelTileMoveDown => 'Naar beneden';

  @override
  String get panelTileDelete => 'Paneel verwijderen';

  @override
  String get panelCoverOpen => 'Openen';

  @override
  String get panelCoverStop => 'Stoppen';

  @override
  String get panelCoverClose => 'Sluiten';

  @override
  String get panelStateOn => 'ON';

  @override
  String get panelStateOff => 'OFF';

  @override
  String get panelNodeStatusOnline => 'online';

  @override
  String get panelNodeStatusOffline => 'offline';

  @override
  String get panelNodeStatusUnknown => 'onbekend';

  @override
  String get panelNodeStatusError => 'fout';

  @override
  String get panelMultiStateNoOptions => 'Geen opties geconfigureerd';

  @override
  String get panelTextInputDefaultHint => 'Typ een waarde…';

  @override
  String get panelTextLogWaiting => 'Wachten op berichten…';

  @override
  String panelScheduleOpensAt(Object time) {
    return 'Opent $time';
  }

  @override
  String panelScheduleClosesAt(Object time) {
    return 'Sluit $time';
  }

  @override
  String get panelScheduleOfflineWarning => 'Scheduler offline — draait niet';

  @override
  String get panelScheduleDisabled => 'Uitgeschakeld';

  @override
  String panelScheduleNext(Object action, Object at) {
    return 'Volgende: $action om $at';
  }

  @override
  String get panelScheduleActionOpen => 'openen';

  @override
  String get panelScheduleActionClose => 'sluiten';

  @override
  String get panelAutoCloseIdle => 'Inactief';

  @override
  String get panelAutoCloseDisabled => 'Uitgeschakeld';

  @override
  String get panelAutoCloseOffline =>
      'Automatisering offline — regel draait niet';

  @override
  String panelAutoCloseClosingIn(int seconds) {
    return 'Sluit over ${seconds}s';
  }

  @override
  String get panelAutoCloseClosingNow => 'Sluiten…';

  @override
  String get panelGridEmpty =>
      'Nog geen tegels.\nTik op Tegel toevoegen om je apparaten hier te zetten.';

  @override
  String get panelsOffline => 'Offline — laatste waarden worden getoond';

  @override
  String get connectionConnecting => 'Verbinden…';

  @override
  String get connectionReconnecting => 'Opnieuw verbinden…';

  @override
  String get connectionShowingLastKnownValues =>
      'Laatst bekende waarden worden weergegeven';

  @override
  String get connectionFailed => 'Verbinding mislukt';

  @override
  String get connectionAutomaticRetry =>
      'Automatisch opnieuw proberen gaat door';

  @override
  String get connectionReconnectNow => 'Nu opnieuw verbinden';

  @override
  String get settingsAbout => 'Over';

  @override
  String get settingsHelp => 'Help & Handleiding';

  @override
  String get settingsVersion => 'Versie';

  @override
  String get settingsRateApp => 'Beoordeel ZigDash';

  @override
  String get settingsRateAppSubtitle =>
      'Tevreden? Een korte review helpt anderen de app te vinden.';

  @override
  String get settingsFeatureRequest => 'Functie aanvragen';

  @override
  String get settingsFeatureRequestSubtitle =>
      'Vertel me wat ZigDash beter zou maken.';

  @override
  String get featureRequestGithub => 'Op GitHub';

  @override
  String get featureRequestGithubSubtitle =>
      'Openbaar: anderen kunnen het zien en erop stemmen.';

  @override
  String get featureRequestEmail => 'Per e-mail';

  @override
  String get featureRequestEmailSubtitle =>
      'Privé, rechtstreeks naar de ontwikkelaar.';

  @override
  String get featureRequestEmailSubject => 'ZigDash: functieverzoek';

  @override
  String get featureRequestEmailPrompt =>
      'Wat zou je willen dat ZigDash doet, en waarom?';

  @override
  String get settingsReportProblem => 'Probleem melden';

  @override
  String get settingsReportProblemSubtitle =>
      'Werkt iets niet of is iets onduidelijk? Laat het me weten.';

  @override
  String get reportProblemEmailSubject => 'ZigDash: probleemmelding';

  @override
  String get reportProblemEmailPrompt =>
      'Wat gebeurde er, en wat verwachtte je?';

  @override
  String get settingsBuyCoffee => 'Trakteer me op een koffie';

  @override
  String get settingsBuyCoffeeSubtitle =>
      'Gratis & open source — fooien houden de koffie stromen.';

  @override
  String get a11yBackupMenu => 'Back-up & herstel';

  @override
  String get a11ySelectColor => 'Kleur selecteren';

  @override
  String get a11ySelectIcon => 'Pictogram selecteren';

  @override
  String get a11yDeleteOption => 'Optie verwijderen';

  @override
  String get a11yPanelOptions => 'Paneelopties';

  @override
  String get a11yMoreOptions => 'Meer opties';

  @override
  String get a11yRefresh => 'Vernieuwen';

  @override
  String get a11yDeleteConnection => 'Verbinding verwijderen';

  @override
  String get controlNotConnected => 'Niet verbonden — wijziging niet verzonden';

  @override
  String get discoverFromDevice => 'Toevoegen vanaf een apparaat…';

  @override
  String get discoverFromDeviceSubtitle =>
      'Een Zigbee2MQTT-apparaat automatisch detecteren';

  @override
  String get discoverTitle => 'Toevoegen vanaf apparaat';

  @override
  String get discoverBaseTopic => 'Zigbee2MQTT-basis-topic';

  @override
  String get discoverScanning => 'Zoeken naar apparaten…';

  @override
  String get discoverNone => 'Geen apparaten gevonden.';

  @override
  String get discoverFailed =>
      'Geen apparaatlijst gevonden. Controleer het basis-topic en dat de broker is verbonden.';

  @override
  String get retry => 'Opnieuw proberen';

  @override
  String get previewTitle => 'Livevoorbeeld';

  @override
  String previewWaiting(Object topic) {
    return 'Wachten op een bericht op $topic…';
  }

  @override
  String previewExtracted(Object path, Object value) {
    return 'Geëxtraheerd ($path): $value';
  }

  @override
  String get previewNoValue => '(geen waarde op dit pad)';

  @override
  String get connErrorTitle => 'Verbindingsfout';

  @override
  String get connErrorUnknown => 'Geen foutdetails beschikbaar.';

  @override
  String get connTestButton => 'Verbinding testen';

  @override
  String get connTestOk => 'Verbinding geslaagd';

  @override
  String connTestFailed(Object error) {
    return 'Verbinding mislukt: $error';
  }

  @override
  String get devicesTitle => 'Apparaten';

  @override
  String get devicesAddButton => 'Apparaat toevoegen';

  @override
  String get devicesPairingStop => 'Stoppen';

  @override
  String get devicesNone => 'Geen apparaten gevonden.';

  @override
  String get devicesListMissing =>
      'Zigbee2MQTT heeft zijn apparatenlijst niet verstuurd. Dat kan gebeuren nadat de MQTT-broker opnieuw is gestart.';

  @override
  String get devicesRestartZ2m => 'Zigbee2MQTT opnieuw starten';

  @override
  String get devicesRestartingZ2m =>
      'Zigbee2MQTT start opnieuw. Je apparaten verschijnen over een paar seconden.';

  @override
  String get devicesBattery => 'Batterij';

  @override
  String get devicesLinkQuality => 'Link';

  @override
  String get devicesOnline => 'Online';

  @override
  String get devicesOffline => 'Offline';

  @override
  String devicesPaired(Object name) {
    return 'Klaar: $name';
  }

  @override
  String get scenesTitle => 'Scènes';

  @override
  String get scenesNone =>
      'Nog geen scènes. Zet je apparaten naar wens en leg ze daarna vast als scène.';

  @override
  String get scenesNewButton => 'Nieuwe scène';

  @override
  String scenesActivated(Object name) {
    return '$name geactiveerd';
  }

  @override
  String get scenesActivateOffline =>
      'Niet verbonden — de scène kan niet worden geactiveerd';

  @override
  String get sceneFormNewTitle => 'Nieuwe scène';

  @override
  String get sceneFormEditTitle => 'Scène bewerken';

  @override
  String get sceneFormNameLabel => 'Scènenaam';

  @override
  String get sceneFormDevicesHeader => 'Apparaten om vast te leggen';

  @override
  String get sceneFormCaptureHint =>
      'De huidige instelbare status van elk geselecteerd apparaat (aan/uit, helderheid, kleur, positie…) wordt opgeslagen. Alleen-lezen waarden worden genegeerd.';

  @override
  String get sceneFormNoDevices =>
      'Geen bestuurbare apparaten of tegels gevonden. Controleer of ze zijn gekoppeld en tik daarna op vernieuwen.';

  @override
  String get sceneFormReadingState => 'Huidige status lezen…';

  @override
  String get sceneCtrlPower => 'Stroom';

  @override
  String get sceneCtrlBrightness => 'Helderheid';

  @override
  String get sceneCtrlPosition => 'Positie';

  @override
  String sceneFormSelectedCount(int count) {
    return '$count geselecteerd';
  }

  @override
  String get sceneFormNoDevicesSelected =>
      'Selecteer minstens één apparaat of tegel.';

  @override
  String get sceneFormNothingCaptured =>
      'Er kon niets instelbaars worden vastgelegd van de geselecteerde apparaten.';

  @override
  String get sceneFormTilesHeader => 'Jouw tegels';

  @override
  String get sceneFormTilesHint =>
      'Tegels die je zelf hebt gemaakt. De scène stuurt wat de tegel stuurt.';

  @override
  String get sceneTileHomeOnly =>
      'Werkt alleen vanaf deze telefoon thuis: niet vanuit Automatiseringen of op afstand.';

  @override
  String sceneFormKeptActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count andere acties blijven behouden',
      one: '1 andere actie blijft behouden',
    );
    return '$_temp0';
  }

  @override
  String get sceneFormRemoveKept => 'Verwijderen';

  @override
  String get sceneDeleteTitle => 'Scène verwijderen?';

  @override
  String sceneDeleteMessage(Object name) {
    return '„$name” wordt verwijderd. Apparaten behouden hun huidige status.';
  }

  @override
  String get sceneEditAction => 'Bewerken';

  @override
  String get sceneDeleteAction => 'Verwijderen';

  @override
  String get sceneAddToDashboard => 'Aan dashboard toevoegen';

  @override
  String sceneAddedToDashboard(Object name) {
    return 'Toegevoegd aan $name';
  }

  @override
  String sceneActionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count acties',
      one: '1 actie',
    );
    return '$_temp0';
  }

  @override
  String get scenesAllShutters => 'Alle rolluiken';

  @override
  String get sceneCloseAllShutters => 'Alle rolluiken sluiten';

  @override
  String get sceneOpenAllShutters => 'Alle rolluiken openen';

  @override
  String get sceneStopAllShutters => 'Alle rolluiken stoppen';

  @override
  String sceneShuttersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rolluiken',
      one: '1 rolluik',
    );
    return '$_temp0';
  }

  @override
  String get sceneWhichShutters => 'Welke rolluiken…';

  @override
  String get sceneWhichShuttersHint =>
      'Alle rolluiken van dit huis doen mee. Vink uit wat erbuiten moet blijven, zoals een garagedeur.';

  @override
  String get scenesYours => 'Jouw scènes';

  @override
  String get panelTypeScene => 'Scène';

  @override
  String get panelPickerSceneTitle => 'Scèneknop';

  @override
  String get panelPickerSceneSubtitle =>
      'Eén tik activeert een opgeslagen scène';

  @override
  String get panelSceneChoose => 'Scène';

  @override
  String get panelSceneMissing => 'Scène niet gevonden — kies opnieuw';

  @override
  String get languageGerman => 'Deutsch';

  @override
  String get languageDutch => 'Nederlands';

  @override
  String get languageSwedish => 'Svenska';

  @override
  String get languageNorwegian => 'Norsk';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageFrench => 'Français';

  @override
  String get guidedConnectTitle => 'Broker instellen';

  @override
  String get guidedConnectIntro =>
      'We testen elke stap van de verbinding en tonen uw Zigbee-apparaten.';

  @override
  String get guidedBaseTopic => 'Basis-topic';

  @override
  String get guidedBaseTopicHint => 'zigbee2mqtt';

  @override
  String get guidedConnect => 'Testen en verbinden';

  @override
  String get guidedTesting => 'Verbinding testen…';

  @override
  String get stepResolve => 'Host oplossen';

  @override
  String get stepTcp => 'TCP-verbinding';

  @override
  String get stepConnack => 'MQTT-handshake';

  @override
  String get stepAuth => 'Authenticatie';

  @override
  String get stepDevices => 'Apparaten zoeken';

  @override
  String get diagResolveFail =>
      'De hostnaam kon niet worden opgelost. Controleer het ingevoerde adres.';

  @override
  String get diagResolveTimeout =>
      'Het oplossen van de host duurde te lang. Controleer adres en netwerk.';

  @override
  String get diagTcpFail =>
      'De broker accepteerde de verbinding niet. Controleer of je MQTT-broker (meestal Mosquitto) draait en verbindingen van andere apparaten accepteert, en of adres en poort (meestal 1883) kloppen.';

  @override
  String get diagTcpTimeout =>
      'Verbinding met de broker verliep te lang. Deze is mogelijk offline of niet bereikbaar.';

  @override
  String get diagConnackFail =>
      'De broker heeft de MQTT-handshake niet voltooid. Zorg dat het een MQTT-broker is (Mosquitto, Zigbee2MQTT).';

  @override
  String get diagLoginNoAnswer =>
      'De broker antwoordde niet op tijd op de aanmelding. Home Assistant kan een paar seconden nodig hebben om die te controleren, probeer het opnieuw.';

  @override
  String get diagTlsUntrusted =>
      'Je telefoon vertrouwt het versleutelingscertificaat van deze broker niet: het is zelfondertekend, verlopen of gemaakt voor een andere naam. ZigDash kan het nog niet gebruiken. Gebruik op je thuisnetwerk in plaats daarvan de onversleutelde poort 1883 van de broker, of geef de broker een certificaat van een publieke certificaatautoriteit.';

  @override
  String get diagTlsFailed =>
      'De versleutelde verbinding kwam niet tot stand. De broker wil misschien een clientcertificaat, en dat ondersteunt ZigDash niet. Maak op je thuisnetwerk in plaats daarvan verbinding zonder versleuteling: TCP in plaats van TLS, meestal op poort 1883.';

  @override
  String get diagAuthRejected =>
      'De broker heeft gebruikersnaam of wachtwoord geweigerd. Controleer uw gegevens.';

  @override
  String get diagAuthRefused =>
      'De broker heeft de verbinding geweigerd. Controleer de verbindingsinstellingen.';

  @override
  String get diagResolveLocalName =>
      'Je telefoon kon deze naam niet vinden. Android kan namen die op .local eindigen vaak niet opzoeken; vul in plaats daarvan het IP-adres in (Home Assistant toont het onder Instellingen › Systeem › Netwerk).';

  @override
  String get diagTcpHaNoBroker =>
      'Dit is je Home Assistant, maar er draait geen MQTT-broker op. Installeer en start de app Mosquitto broker (Instellingen › Apps) en probeer het opnieuw.';

  @override
  String get diagTcpSmlightClosed =>
      'Dit is je SMLIGHT-hub, maar de MQTT-broker erop accepteert geen verbindingen van andere apparaten. Open op de webpagina van de hub Settings › MQTT, zet Allow External aan, sla op en probeer het opnieuw.';

  @override
  String get diagTcpZ2mBrokerElsewhere =>
      'Op dit adres draait Zigbee2MQTT, maar het bereikt zijn broker onder een andere naam (zie Zigbee2MQTT › Settings › MQTT › Server). Is dat een andere machine, typ dan haar adres, meestal met poort 1883. Is het een container op deze machine, publiceer dan zijn poort (ports: \"1883:1883\") en laat hem op het netwerk luisteren; probeer het daarna opnieuw.';

  @override
  String get diagTcpZ2mNoBroker =>
      'Op dit adres draait Zigbee2MQTT, maar de MQTT-broker accepteert geen verbindingen van andere apparaten. Mosquitto luistert alleen op zijn eigen machine tot je de regels \"listener 1883\" en \"allow_anonymous true\" aan mosquitto.conf toevoegt (of een wachtwoord instelt). Herstart Mosquitto en probeer het opnieuw.';

  @override
  String get diagAuthRejectedHa =>
      'De broker van Home Assistant weigerde deze aanmelding. Gebruik de naam en het wachtwoord van een Home Assistant-gebruiker (Instellingen › Personen › Gebruikers); het liefst een aparte gebruiker alleen voor MQTT.';

  @override
  String foundDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten gevonden',
      one: '1 apparaat gevonden',
    );
    return '$_temp0';
  }

  @override
  String get foundDevicesHint =>
      'Uw Zigbee-apparaten zijn zichtbaar. Ga verder met uw dashboard.';

  @override
  String get noDevicesTitle => 'Verbonden – nog geen apparaten gevonden';

  @override
  String get noDevicesHint =>
      'ZigDash ziet de broker, maar heeft nog geen Zigbee-apparaten gevonden. U kunt het koppelen starten.';

  @override
  String get startPairing => 'Koppelen starten';

  @override
  String get pairingEnabled =>
      'Koppelen is ingeschakeld. Druk op de koppelknop van je apparaat.';

  @override
  String get continueToDashboard => 'Naar dashboard';

  @override
  String get guidedBackToForm => 'Instellingen bewerken';

  @override
  String get guidedStuckTitle => 'Vast? Vraag het een mens';

  @override
  String get guidedStuckBody =>
      'Twee pogingen zonder verbinding. Vertel ons welke hub je hebt en wat je hebt ingevuld, dan helpen we je hem te vinden.';

  @override
  String ladderTriedHint(Object count) {
    return '$count adressen geprobeerd';
  }

  @override
  String get guidedSaveFailed =>
      'De verbinding kon niet worden opgeslagen. Probeer het opnieuw.';

  @override
  String get setupWelcomeTitle => 'Welkom bij ZigDash';

  @override
  String get setupWelcomeHeadline => 'Je Zigbee-huis, op je telefoon';

  @override
  String get setupWelcomeBody =>
      'Een kleine hub met Zigbee2MQTT is alles wat je nodig hebt: een SMLIGHT-hub, een Raspberry Pi of elke Linux-machine. Geen Home Assistant nodig, en als je het hebt, werkt ZigDash er ook mee. Alles blijft lokaal, zonder cloud.';

  @override
  String get setupFindMySetup => 'Vind mijn installatie';

  @override
  String get setupErrPageTitle => 'De Zigbee2MQTT-pagina antwoordde niet';

  @override
  String get setupErrPageBody =>
      'Op dat adres antwoordde geen Zigbee2MQTT-pagina. Open het in de browser van deze telefoon om het te controleren en kopieer het adres precies (met poort, vaak 8080). Vraagt de pagina om een token, voer dan je brokergegevens in.';

  @override
  String get setupErrPageAction => 'Opnieuw proberen';

  @override
  String get setupLookWider => 'Zoek op het hele netwerk';

  @override
  String get setupAsk => 'Wat stuurt je Zigbee aan?';

  @override
  String get setupAskZ2m => 'Zigbee2MQTT';

  @override
  String get setupAskZ2mSub => 'Op een Raspberry Pi, een server of Docker';

  @override
  String get setupAskHa => 'Home Assistant';

  @override
  String get setupAskHaSub => 'Met de Zigbee2MQTT-app, of ZHA';

  @override
  String get setupAskSmlight => 'SMLIGHT';

  @override
  String get setupAskSmlightSub => 'Een SMHUB of een SLZB-adapter';

  @override
  String get setupAskSmlightWhich => 'Welk SMLIGHT-apparaat heb je?';

  @override
  String get setupAskSmhub => 'SMHUB';

  @override
  String get setupAskSmhubSub => 'Zigbee2MQTT draait op de hub zelf';

  @override
  String get setupAskSlzb => 'Een SLZB-adapter';

  @override
  String get setupAskSlzbSub =>
      'SLZB-06, SLZB-MR en andere: alleen de Zigbee-radio';

  @override
  String get setupSlzbWhere =>
      'Je SLZB is de Zigbee-radio. Zigbee2MQTT draait op een andere machine: welke?';

  @override
  String get setupRunningAsk => 'Draait Zigbee2MQTT al?';

  @override
  String get setupRunningYes => 'Ja, het draait';

  @override
  String get setupRunningNotYet => 'Nog niet';

  @override
  String get setupRunningNotSure => 'Weet ik niet';

  @override
  String get setupRunningYesNote =>
      'Dan bereikt deze telefoon het niet vanaf hier. Meestal zit de telefoon op een gastnetwerk of een ander wifi-netwerk, of accepteert de broker alleen verbindingen vanaf zijn eigen machine (Mosquitto 2 doet dat tot de configuratie \"listener 1883\" bevat). Vul hieronder het adres in om het te controleren.';

  @override
  String get setupRunningNotYetNote =>
      'ZigDash maakt verbinding met een Zigbee2MQTT dat al draait. Bekijk wat je nodig hebt om te beginnen en probeer intussen de demo.';

  @override
  String setupRunningNotSureNote(String button) {
    return 'Zigbee2MQTT heeft een eigen webpagina, waar je je Zigbee-apparaten koppelt. Heb je die al geopend, dan draait het: tik hieronder op \"$button\". Heb je die nooit gezien, dan is het nog niet ingesteld.';
  }

  @override
  String get setupRunningWhatToGet => 'Wat je nodig hebt';

  @override
  String get setupAskNothing => 'Nog niets';

  @override
  String get setupAskNothingSub =>
      'Nog geen hub of Zigbee2MQTT, of nog aan het kiezen';

  @override
  String get noHubTitle => 'Nog niets';

  @override
  String get noHubHeadline => 'Haal een hub waarop Zigbee2MQTT draait';

  @override
  String get noHubIntro =>
      'ZigDash heeft thuis één klein kastje nodig waarop Zigbee2MQTT draait, de vrije software die met Zigbee-apparaten praat. Kies een van de drie wegen hieronder, koppel je apparaten op zijn pagina, en ZigDash bouwt het dashboard. Geen cloud, geen account.';

  @override
  String get noHubSmhub => 'SMLIGHT SMHUB: de makkelijke start';

  @override
  String get noHubSmhubBody =>
      'Een klein kastje met Zigbee2MQTT en de broker ingebouwd. Steek het in je router en koppel op zijn webpagina. Niets te installeren.';

  @override
  String get noHubPi => 'Een Raspberry Pi of een andere Linux-machine';

  @override
  String get noHubPiBody =>
      'Installeer Zigbee2MQTT en de Mosquitto-broker zelf. Ongeveer een uur, met de handleiding van Zigbee2MQTT.';

  @override
  String get noHubHa => 'Home Assistant';

  @override
  String get noHubHaBody =>
      'Voeg de apps Mosquitto broker en Zigbee2MQTT toe (Instellingen › Apps) en meld je daarna vanuit ZigDash aan met je Home Assistant-login.';

  @override
  String get noHubRadio =>
      'Een Pi of Home Assistant heeft ook een Zigbee-adapter nodig, zoals een SLZB-06 of een Sonoff-dongle. De SMHUB heeft er een ingebouwd.';

  @override
  String get noHubDemoNote =>
      'Bekijk intussen hoe ZigDash werkt, met een voorbeeldhuis.';

  @override
  String get noHubRemind => 'Herinner me over een week';

  @override
  String get noHubRemindSet =>
      'We herinneren je over een week, op deze telefoon.';

  @override
  String get noHubHaveOne => 'Ik heb er nu een';

  @override
  String get reminderHubTitle => 'Is je hub er?';

  @override
  String get reminderHubBody =>
      'ZigDash stelt hem in ongeveer een minuut in. Open de app thuis, op je wifi.';

  @override
  String get setupAskHaWhich => 'Hoe draait je Home Assistant Zigbee?';

  @override
  String get setupAskHaZ2m => 'De Zigbee2MQTT-app';

  @override
  String get setupAskHaZ2mSub => 'Inloggen met Home Assistant';

  @override
  String get setupAskHaZha => 'ZHA, de eigen Zigbee van Home Assistant';

  @override
  String get setupAskHaZhaSub => 'Zigbee Home Automation, zonder Zigbee2MQTT';

  @override
  String get setupZ2mPageEntry => 'Verbinden met mijn Zigbee2MQTT-pagina';

  @override
  String get setupManualEntryAdvanced =>
      'Brokergegevens invoeren (geavanceerd)';

  @override
  String get z2mPageTitle => 'Je Zigbee2MQTT-pagina';

  @override
  String get z2mPageBody =>
      'Het adres in je browser als de Zigbee2MQTT-pagina open is, de pagina waarop je apparaten koppelt. Geen MQTT-gebruikersnaam of -wachtwoord nodig.';

  @override
  String get z2mPageLabel => 'Adres van de pagina';

  @override
  String get z2mPageConnect => 'Verbinden';

  @override
  String z2mPageFoundName(String host, String ip) {
    return '$host gevonden op $ip';
  }

  @override
  String z2mPageNoName(String host) {
    return 'Niets antwoordde voor $host op dit netwerk';
  }

  @override
  String get engineNeedsBrokerTitle =>
      'Automatiseringen hebben je MQTT-broker nodig';

  @override
  String get engineNeedsBrokerBody =>
      'Dit huis verbindt via de Zigbee2MQTT-pagina, genoeg voor je dashboards. Automatiseringen, meldingen en geschiedenis draaien in de ZigDash Engine op je hub, die via je MQTT-broker praat. Voer de gegevens één keer in, daarna verbindt ZigDash via de broker.';

  @override
  String get engineNeedsBrokerButton => 'Brokergegevens invoeren';

  @override
  String get connFromPageNote =>
      'Dit huis verbindt via de Zigbee2MQTT-pagina. Voer je MQTT-broker in (meestal hetzelfde apparaat, poort 1883) om automatiseringen, meldingen en geschiedenis aan te zetten. Zodra de broker je apparaten heeft, schakelt ZigDash ernaar over.';

  @override
  String get connBrokerNoDevices =>
      'Verbonden, maar deze broker heeft geen van je apparaten. Heb je de broker net aangezet, herstart Zigbee2MQTT dan zodat het ermee verbindt.';

  @override
  String connZ2mUses(String server) {
    return 'Zigbee2MQTT gebruikt $server';
  }

  @override
  String get connReadingZ2m => 'Instellingen van Zigbee2MQTT lezen…';

  @override
  String get connKeepPageTitle => 'De Zigbee2MQTT-pagina blijven gebruiken?';

  @override
  String get connKeepPageBodyEmpty =>
      'Deze broker antwoordde, maar heeft geen van je apparaten, dus je dashboards zouden leeg zijn. Zigbee2MQTT gebruikt misschien een andere broker, of moet herstart worden nadat de broker aanging.';

  @override
  String get connKeepPageBodyNoAnswer =>
      'De broker antwoordde niet, dus je dashboards zouden leeg zijn.';

  @override
  String get connKeepPageBodyRefused =>
      'De broker weigerde de login, dus je dashboards zouden leeg zijn.';

  @override
  String get connKeepPage => 'Zigbee2MQTT-pagina houden';

  @override
  String get connSaveAnyway => 'Toch opslaan';

  @override
  String get connChecking => 'Broker controleren…';

  @override
  String get setupManualEntry => 'Gegevens handmatig invoeren';

  @override
  String get setupScanningTitle => 'Verbinding zoeken…';

  @override
  String get setupScanningHint =>
      'Houd dit apparaat op hetzelfde lokale netwerk als je Zigbee2MQTT-host.';

  @override
  String get setupCandidateFound => 'Mogelijke verbinding gevonden';

  @override
  String get setupNoCandidatesTitle => 'Geen verbinding gevonden';

  @override
  String get setupNoCandidatesBody => 'Waar draait Zigbee2MQTT?';

  @override
  String get setupGuideHa =>
      'Home Assistant: controleer dat de apps Mosquitto broker en Zigbee2MQTT geïnstalleerd zijn en draaien (Instellingen › Apps).';

  @override
  String get setupGuidePi =>
      'Raspberry Pi / Linux: controleer dat je broker (bijv. Mosquitto) en de Zigbee2MQTT-service draaien en dat poort 1883 bereikbaar is.';

  @override
  String get setupGuideSmlight =>
      'SMLIGHT / SMHUB: open de webinterface, ga naar Settings > MQTT, zet Allow External aan zodat je telefoon de broker bereikt, en controleer dat Zigbee2MQTT draait.';

  @override
  String get setupTryAgain => 'Opnieuw proberen';

  @override
  String get reminderButton => 'Herinner me morgen';

  @override
  String get reminderSet => 'We herinneren je morgen, op deze telefoon.';

  @override
  String get reminderNoPermission =>
      'Meldingen staan uit voor ZigDash, dus er komt geen herinnering. Je kunt ze aanzetten in de Android-instellingen.';

  @override
  String get reminderChannel => 'Herinnering voor instellen';

  @override
  String get reminderTitle => 'Rond het instellen van ZigDash af';

  @override
  String get reminderBody =>
      'Thuis op je wifi? Tik om het opnieuw te proberen: het duurt ongeveer een minuut.';

  @override
  String get setupWelcomeNoZ2m => 'Nog geen Zigbee2MQTT?';

  @override
  String get setupWelcomeDemo => 'Probeer het demohuis';

  @override
  String get setupWelcomeHubs => 'Welke hub kiezen';

  @override
  String get haConnectTitle => 'Verbinden via Home Assistant';

  @override
  String get haConnectIntro =>
      'Log één keer in met Home Assistant, en ZigDash praat via Home Assistant met Zigbee2MQTT: thuis of onderweg, zonder brokerinstellingen.';

  @override
  String get haNoneTitle =>
      'ZigDash vond Home Assistant niet vanaf deze telefoon';

  @override
  String get haNoneOffWifi =>
      'Deze telefoon zit niet op wifi. Maak verbinding met je wifi thuis en tik op Opnieuw zoeken, of gebruik het adres waarmee je Home Assistant van buitenaf opent.';

  @override
  String get haNoneOnWifi =>
      'Het zit misschien op een ander netwerk, of je opent het van buitenaf (Nabu Casa, DuckDNS, je eigen domein).';

  @override
  String get haNoneGetAddress => 'Haal het adres uit Home Assistant:';

  @override
  String get haNoneOpenApp => 'Home Assistant-app openen';

  @override
  String get haNoneAppStep1 => 'Open in de app Instellingen › Companion-app.';

  @override
  String get haNoneAppStep2Share =>
      'Tik op je server, dan bovenaan op het deelicoon, en kies ZigDash.';

  @override
  String get haNoneAppStep2Copy =>
      'Tik op je server, dan bovenaan op het deelicoon, en Link kopiëren. Kom terug en tik op Plakken.';

  @override
  String get haNoneBrowserShare =>
      'Open Home Assistant in de browser die je ervoor gebruikt, dan Delen › ZigDash.';

  @override
  String get haNoneBrowserCopy =>
      'Open Home Assistant in de browser die je ervoor gebruikt, kopieer het adres uit de adresbalk, kom terug en tik op Plakken.';

  @override
  String get haNoneTypeLabel => 'Of typ het adres';

  @override
  String get haNoneLookAgain => 'Opnieuw zoeken';

  @override
  String get haNoneAssistant => 'Twijfel je? Vraag het de assistent';

  @override
  String get haConnectAddressHelp =>
      'Het adres waarmee je Home Assistant opent: 192.168.1.20:8123, of een extern adres zoals je Nabu Casa- of Cloudflare-adres';

  @override
  String get haConnectSignInHelp =>
      'De eigen aanmelding van Home Assistant opent in je browser. ZigDash ziet je wachtwoord nooit.';

  @override
  String get haConnectKeeps =>
      'ZigDash bewaart deze aanmelding op je telefoon en handelt als jou in Home Assistant, alleen voor MQTT. Beëindig dit wanneer je wilt in Home Assistant onder Profiel › Beveiliging.';

  @override
  String get haConnectTokenHelp =>
      'Open in Home Assistant je profiel, dan Beveiliging › Langdurige toegangstokens › Token aanmaken. Kopieer het en plak het hier. ZigDash bewaart het op deze telefoon om te verbinden; verwijder het in Home Assistant wanneer je dat wilt beëindigen.';

  @override
  String get haConnectWithToken => 'Verbinden met token';

  @override
  String get haConnectChecking => 'Home Assistant controleren…';

  @override
  String get setupStillChecking =>
      'Nog bezig met controleren. Dit kan tot 30 seconden duren.';

  @override
  String get aiHelpTitle => 'Vast? Vraag je AI-assistent';

  @override
  String get aiHelpBody =>
      'ZigDash zet op een rij wat het vond, voor ChatGPT, Claude, Gemini of een andere AI-app, zonder wachtwoorden of adressen. Je ziet het voordat het gedeeld wordt.';

  @override
  String get aiHelpButton => 'Vraag een AI';

  @override
  String get aiHelpPreviewTitle => 'Wat er gedeeld wordt';

  @override
  String get aiHelpShare => 'Delen met een AI-app';

  @override
  String get aiHelpCopied => 'Gekopieerd. Plak het in een AI-chat naar keuze.';

  @override
  String get haConnectWhereAddress =>
      'Weet je het niet zeker? Open in de Home Assistant-app Instellingen › Companion-app en tik op je server: daar staat het adres. Op een computer is het het adres dat de browser toont als Home Assistant open is.';

  @override
  String get haFindLooking => 'Zoeken naar Home Assistant op dit netwerk…';

  @override
  String get haFindSeveral =>
      'Meer dan één Home Assistant gevonden. Tik op de juiste:';

  @override
  String get haFindNone =>
      'Deze telefoon ziet Home Assistant niet op deze wifi. Gebruik het adres dat je Home Assistant-app opent: vaak een extern adres, zoals https://abcd1234.ui.nabu.casa of https://mijnhuis.duckdns.org.';

  @override
  String get haPaste => 'Plakken';

  @override
  String get haPasteNothing => 'Geen adres in wat je hebt gekopieerd.';

  @override
  String get haSharedNote =>
      'Dit is het adres dat je hebt gedeeld. Log in om te verbinden.';

  @override
  String get haShareNothing =>
      'Daar stond geen adres in. Open in de Home Assistant-app Instellingen › Companion-app, tik op je server en dan bovenaan op het deelpictogram.';

  @override
  String get haLinkNote =>
      'Dit is het adres uit je link. Log in om te verbinden.';

  @override
  String get haLinkReferrerNote =>
      'Dit is het adres uit de link die je opende voordat je ZigDash installeerde. Log in om te verbinden.';

  @override
  String get haLinkNothing =>
      'Die link bevatte geen Home Assistant-adres. Maak een nieuwe op zigdash.app/connect.';

  @override
  String get haNoneComputer => 'Een computer gebruiken';

  @override
  String get haComputerTitle => 'Een computer gebruiken';

  @override
  String get haComputerBody =>
      'Ga op een computer waarop Home Assistant open is naar deze pagina en plak daar het adres van Home Assistant. Scan daarna de code met de camera van deze telefoon.';

  @override
  String get haComputerCopy => 'Link kopiëren';

  @override
  String get setupLinkPending =>
      'Je link bracht een Home Assistant-adres mee. Tik op Home Assistant om het te gebruiken.';

  @override
  String get setupLinkPendingNothing =>
      'Je link bevatte geen Home Assistant-adres. Maak een nieuwe op zigdash.app/connect.';

  @override
  String get haHandoverShare =>
      'Het snelst: open in de Home Assistant-app Instellingen › Companion-app, tik op je server, dan bovenaan op het deelpictogram, en kies ZigDash. Deel vanuit een browser de pagina met ZigDash.';

  @override
  String get haHandoverCopy =>
      'Het snelst: open in de Home Assistant-app Instellingen › Companion-app, tik op je server, dan bovenaan op het deelpictogram en op Link kopiëren. Kom terug en tik op Plakken.';

  @override
  String haConnectOtherNetwork(String network) {
    return 'Dat adres zit op een ander netwerk dan deze telefoon, die op $network zit. Gebruik het adres dat je Home Assistant-app opent, vaak een extern adres, of verbind de telefoon met het netwerk van Home Assistant.';
  }

  @override
  String get haConnectLocalNameUnreachable =>
      'Deze telefoon vond die naam niet: Android kan .local-namen vaak niet openen. Typ het IP-adres van Home Assistant (zoals 192.168.1.20:8123) of het externe adres.';

  @override
  String get haConnectRemoteUnreachable =>
      'Er antwoordde niets op dat externe adres. Open het in de browser van deze telefoon om te controleren of het werkt, en kopieer het precies zoals je Home Assistant-app het toont.';

  @override
  String get setupNoWifiHa => 'Gebruik je Home Assistant? Inloggen';

  @override
  String get haConnectNotAdmin =>
      'Je Home Assistant-gebruiker is geen beheerder. ZigDash heeft er een nodig voor de MQTT van Home Assistant. Meld je aan als beheerder, of plak een token dat een beheerder heeft aangemaakt.';

  @override
  String get haConnectNoMqtt =>
      'Deze Home Assistant heeft geen MQTT-integratie. Zigbee2MQTT heeft er ook een nodig: voeg in Home Assistant de app Mosquitto broker (Instellingen › Apps) en de MQTT-integratie toe en probeer het opnieuw.';

  @override
  String haConnectZhaFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten',
      one: '1 apparaat',
    );
    return 'Je Zigbee draait in ZHA, de eigen Zigbee van Home Assistant ($_temp0). ZigDash werkt met Zigbee2MQTT en kan ze dus niet tonen. Overstappen naar Zigbee2MQTT betekent je apparaten opnieuw koppelen; de handleiding toont twee manieren.';
  }

  @override
  String get haConnectZhaMove => 'Overstappen van ZHA';

  @override
  String get haConnectNoMqttNoApps =>
      'Deze Home Assistant heeft geen MQTT-integratie en geen apps (hij draait als container), dus Mosquitto en Zigbee2MQTT draaien als eigen containers ernaast. Draaien ze al, verbind ZigDash dan direct met Mosquitto. Of voeg in Home Assistant de MQTT-integratie toe en probeer het opnieuw.';

  @override
  String get haConnectNoAppsGuide => 'Zo verbind je';

  @override
  String get zhaMoveBody =>
      'ZigDash werkt met Zigbee2MQTT. Overstappen betekent je apparaten opnieuw koppelen. Home Assistant kan ze blijven gebruiken zodra je de MQTT-integratie toevoegt.';

  @override
  String get zhaMoveWaySecond =>
      'Tweede adapter: kamer voor kamer, ZHA blijft draaien';

  @override
  String get zhaMoveWaySame => 'Zelfde adapter: gratis, alles in één keer';

  @override
  String get zhaMoveReadSteps => 'Lees de stappen';

  @override
  String get zhaMoveImMoving => 'Ik stap over';

  @override
  String get zhaMoveNotNow => 'Niet nu';

  @override
  String get zhaMovingNoted =>
      'Genoteerd. Als Zigbee2MQTT draait, open dan de installatie: ZigDash vindt het en biedt je namen en kamers uit Home Assistant aan.';

  @override
  String get setupMovingTitle => 'Verbind met je nieuwe Zigbee2MQTT';

  @override
  String get setupMovingBody =>
      'Overstappen van ZHA? Zodra Zigbee2MQTT draait, zoekt ZigDash het op je netwerk.';

  @override
  String get haConnectSignInFailed =>
      'De aanmelding is niet voltooid. Probeer het opnieuw, of gebruik een langdurig token.';

  @override
  String get setupHaShortcut =>
      'Draait Zigbee2MQTT in Home Assistant? Sla de broker en zijn login over: meld je aan met je Home Assistant-beheerdersaccount. Dat werkt vanaf elk netwerk.';

  @override
  String get haConnectButton => 'Verbinden via Home Assistant';

  @override
  String get haConnectManualLink =>
      'Gebruik je Home Assistant? Verbind dan daardoor';

  @override
  String get haConnectEmptyNote =>
      'Bereikt deze telefoon de broker niet? Home Assistant kan de verbinding voor je dragen.';

  @override
  String get haHomeConnected => 'Verbonden via Home Assistant';

  @override
  String get haHomeChange =>
      'Als de aanmelding niet meer werkt, op een nieuwe telefoon of nadat je het token in Home Assistant hebt verwijderd, meld je je hier opnieuw aan. Je kunt het ook beëindigen in Home Assistant onder Profiel › Beveiliging.';

  @override
  String get haHomeSignInAgain => 'Opnieuw aanmelden';

  @override
  String get haHomeRemote => 'Extern adres van Home Assistant (optioneel)';

  @override
  String get setupAuthTitle => 'Deze broker vereist een login';

  @override
  String setupAuthBody(Object host) {
    return 'Voer de MQTT-gebruikersnaam en het wachtwoord voor $host in.';
  }

  @override
  String get setupAuthRejectedBody =>
      'De gebruikersnaam of het wachtwoord is geweigerd. Controleer ze en probeer het opnieuw.';

  @override
  String get setupAuthRejectedZ2m =>
      'Zigbee2MQTT logt al in op deze broker: de webpagina toont de gebruikersnaam onder Instellingen › MQTT. Gebruik die gebruiker en het wachtwoord.';

  @override
  String get setupAuthWhich =>
      'Dit is de MQTT-login, niet het wachtwoord van de webpagina van je hub.';

  @override
  String get setupAuthHintHa =>
      'Home Assistant: gebruik een Home Assistant-gebruiker. De meeste mensen maken er een alleen voor MQTT aan onder Instellingen › Personen › Gebruikers, en de app Mosquitto broker accepteert die.';

  @override
  String get setupAuthHintPi =>
      'Raspberry Pi of Docker: de gebruiker en het wachtwoord uit het wachtwoordbestand van Mosquitto, dezelfde als in configuration.yaml van Zigbee2MQTT onder mqtt.';

  @override
  String get setupAuthHintSmlight =>
      'SMLIGHT: de login op de webpagina van de hub onder Settings › MQTT. Of zet daar Allow Anonymous aan en sla op: dan is geen login nodig.';

  @override
  String get setupVerifyingTitle => 'Verbinding controleren…';

  @override
  String get setupReviewTitle => 'Je apparaten';

  @override
  String setupReviewSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten gevonden.',
      one: '1 apparaat gevonden.',
    );
    return '$_temp0 Kies wat op je eerste dashboard komt.';
  }

  @override
  String get setupReviewLastStep =>
      'Laatste stap: vink de apparaten aan die je wilt en tik onderaan op Dashboard maken.';

  @override
  String get setupLeaveTitle => 'Je dashboard maken?';

  @override
  String get setupLeaveBody =>
      'Je apparaten zijn gevonden. Maak het dashboard nu, of begin opnieuw en verlies deze lijst.';

  @override
  String get setupStartOver => 'Opnieuw beginnen';

  @override
  String setupCreateWithCount(Object count) {
    return 'Dashboard maken met $count';
  }

  @override
  String get setupReviewNoneSelected =>
      'Er is nog niets aangevinkt. Vink de apparaten aan die je op het dashboard wilt, of maak het leeg aan en voeg later tegels toe.';

  @override
  String get setupCreateEmpty => 'Leeg dashboard maken';

  @override
  String get setupGroupOther => 'Andere apparaten';

  @override
  String get setupGroupUnsupported => 'Niet-ondersteunde apparaten';

  @override
  String get setupCreatingTitle => 'Je dashboard wordt gemaakt…';

  @override
  String get setupReadyTitle => 'Je dashboard is klaar';

  @override
  String setupReadyBody(Object count) {
    return '$count bedieningen gemaakt.';
  }

  @override
  String get setupOpenDashboard => 'Dashboard openen';

  @override
  String get setupErrUnreachableTitle => 'Dit adres is niet bereikbaar';

  @override
  String get setupErrUnreachableBody =>
      'Dit apparaat en de Zigbee2MQTT-host kunnen elkaar niet bereiken. Controleer dat beide op hetzelfde lokale netwerk zitten.';

  @override
  String get setupErrUnreachableAction => 'Opnieuw proberen';

  @override
  String get setupErrPortClosedTitle => 'Niets antwoordt op deze poort';

  @override
  String get setupErrPortClosedBody =>
      'De host is bereikbaar, maar geen MQTT-broker heeft geantwoord. Controleer dat de broker draait en dat de poort klopt.';

  @override
  String get setupErrPortClosedAction => 'Opnieuw proberen';

  @override
  String get setupErrAuthRequiredTitle => 'Login vereist';

  @override
  String get setupErrAuthRequiredBody =>
      'Deze broker vereist een gebruikersnaam en wachtwoord.';

  @override
  String get setupErrAuthRequiredAction => 'Login invoeren';

  @override
  String get setupErrAuthRejectedTitle => 'Login geweigerd';

  @override
  String get setupErrAuthRejectedBody =>
      'De broker heeft deze inloggegevens geweigerd.';

  @override
  String get setupErrAuthRejectedAction => 'Opnieuw proberen';

  @override
  String get setupErrNotZ2mTitle => 'Hier is geen Zigbee2MQTT';

  @override
  String get setupErrNotZ2mBody =>
      'Hier antwoordt een MQTT-broker, maar er zijn geen Zigbee2MQTT-topics gevonden. Het kan een andere broker zijn.';

  @override
  String get setupErrNotZ2mAction => 'Kies een andere';

  @override
  String get setupErrNoDevicesBody =>
      'Zigbee2MQTT draait en heeft nog geen apparaten. Koppel het eerste hier.';

  @override
  String get setupErrNoDevicesAction => 'Opnieuw controleren';

  @override
  String get setupErrZ2mStoppedTitle => 'Zigbee2MQTT is gestopt';

  @override
  String get setupErrZ2mStoppedBody =>
      'Je MQTT-broker antwoordt, maar Zigbee2MQTT draait niet. Start Zigbee2MQTT en probeer het opnieuw.';

  @override
  String get setupErrListMissingTitle =>
      'Zigbee2MQTT stuurde zijn apparatenlijst niet';

  @override
  String get setupErrListMissingBody =>
      'Zigbee2MQTT antwoordt, maar zijn apparatenlijst kwam niet. Dat gebeurt meestal nadat de MQTT-broker opnieuw is gestart: Zigbee2MQTT vóór 2.14.2 stuurt de lijst pas opnieuw als het zelf herstart. Herstart Zigbee2MQTT (of werk het bij) en probeer het opnieuw.';

  @override
  String get setupErrListMissingAction => 'Opnieuw proberen';

  @override
  String get setupErrHaNoZ2mTitle => 'Geen Zigbee2MQTT in deze Home Assistant';

  @override
  String get setupErrHaNoZ2mBody =>
      'Je bent ingelogd bij Home Assistant, maar Zigbee2MQTT stuurt niets over zijn MQTT. Als je Zigbee-apparaten in ZHA zitten (de ingebouwde Zigbee van Home Assistant), kan ZigDash ze niet zien: het werkt met Zigbee2MQTT. Gebruik je de Zigbee2MQTT-app, open die dan onder Instellingen › Apps, controleer dat hij gestart is en probeer het opnieuw.';

  @override
  String get setupErrHaNoZ2mAction => 'Opnieuw proberen';

  @override
  String get setupErrScanFailedTitle => 'Geen lokaal netwerk';

  @override
  String get setupErrScanFailedBody =>
      'Het lokale netwerk van dit apparaat kon niet worden bepaald. Verbind met wifi en probeer het opnieuw.';

  @override
  String get setupErrScanFailedAction => 'Opnieuw proberen';

  @override
  String get setupNoWifiTitle => 'Je telefoon zit niet op wifi';

  @override
  String get setupNoWifiMobileData =>
      'Hij gebruikt mobiele data en ziet daardoor de apparaten thuis niet. Zet wifi aan en maak verbinding met je thuisnetwerk: de installatie start dan vanzelf opnieuw.';

  @override
  String get setupNoWifiOffline =>
      'Je telefoon heeft geen netwerkverbinding. Zet wifi aan en maak verbinding met je thuisnetwerk: de installatie start dan vanzelf opnieuw.';

  @override
  String get setupNoWifiUnknown =>
      'ZigDash vindt het wifi-adres van je telefoon niet. Controleer of wifi aan staat en verbonden is met je thuisnetwerk: de installatie start dan vanzelf opnieuw. Via vpn of niet thuis? Vul de gegevens handmatig in.';

  @override
  String get setupOpenWifiSettings => 'Wifi-instellingen openen';

  @override
  String get setupWaitingForWifi => 'Wachten op wifi…';

  @override
  String get setupErrSaveFailedTitle => 'Opslaan mislukt';

  @override
  String get setupErrSaveFailedBody =>
      'Het opslaan van je installatie is mislukt. Er is niets half opgeslagen — je kunt het veilig opnieuw proberen.';

  @override
  String get setupErrSaveFailedAction => 'Opnieuw proberen';

  @override
  String get setupErrUnknownTitle => 'Er is iets misgegaan';

  @override
  String get setupErrUnknownBody => 'Er is een onverwachte fout opgetreden.';

  @override
  String get setupErrUnknownAction => 'Opnieuw proberen';

  @override
  String get setupErrLoginNoAnswerTitle =>
      'De broker antwoordde niet op de aanmelding';

  @override
  String get setupErrLoginNoAnswerBody =>
      'Je broker is gevonden, maar hij antwoordde niet op tijd op de gebruikersnaam en het wachtwoord. De app Mosquitto broker van Home Assistant controleert logins bij Home Assistant, wat op een Raspberry Pi een paar seconden kan duren. Probeer het opnieuw en controleer dat deze gebruiker bestaat in Home Assistant. Op een SMLIGHT-hub zet je in plaats daarvan Allow Anonymous aan onder Settings › MQTT, dan is geen login nodig.';

  @override
  String get setupErrLoginNoAnswerAction => 'Opnieuw proberen';

  @override
  String get setupErrTlsUntrustedTitle =>
      'Je telefoon vertrouwt het certificaat van deze broker niet';

  @override
  String get setupErrTlsFailedTitle => 'Versleutelde verbinding mislukt';

  @override
  String get setupErrTlsAction => 'Instellingen bewerken';

  @override
  String get setupNoZ2mTitle =>
      'Je broker werkt, maar Zigbee2MQTT publiceert hier niet';

  @override
  String setupNoZ2mBody(String base) {
    return 'We luisterden op $base/bridge en hoorden niets.';
  }

  @override
  String get setupBaseTopicQuestion => 'Een ander basistopic?';

  @override
  String get setupGuidesTitle => 'Zigbee2MQTT instellen';

  @override
  String get setupTryDemoMeanwhile => 'Probeer intussen de demo';

  @override
  String get setupPlatformQuestion =>
      'Terwijl we zoeken: waar draait Zigbee2MQTT?';

  @override
  String get setupPlatformQuestionDone => 'Waar draait Zigbee2MQTT?';

  @override
  String get setupScanDoneTitle => 'Kies een verbinding';

  @override
  String get setupScanDoneHint =>
      'Meer dan één broker antwoordde. Kies degene die Zigbee2MQTT gebruikt.';

  @override
  String get setupPlatformHa => 'Home Assistant';

  @override
  String get setupPlatformSmlight => 'SMHUB';

  @override
  String get setupPlatformPi => 'Raspberry Pi of Docker';

  @override
  String get setupPlatformZha => 'ZHA, geen Zigbee2MQTT';

  @override
  String get setupZhaNote =>
      'ZigDash toont apparaten uit Zigbee2MQTT en ziet dus geen apparaten in ZHA, de eigen Zigbee van Home Assistant. Probeer het demohuis om te zien hoe ZigDash werkt.';

  @override
  String get setupPlatformNotSure => 'Weet ik niet';

  @override
  String setupScanProgress(int checked, int total) {
    return '$checked van $total adressen gecontroleerd';
  }

  @override
  String get setupScanHintHa =>
      'Zoeken naar Home Assistant en zijn MQTT-broker…';

  @override
  String get setupScanHintSmlight => 'Je SMHUB zoeken…';

  @override
  String get setupScanHintPi => 'Zoeken naar een MQTT-broker in je netwerk…';

  @override
  String setupHubSeenHa(String host) {
    return 'Home Assistant gevonden op $host';
  }

  @override
  String setupHubSeenZ2m(String host) {
    return 'Zigbee2MQTT gevonden op $host';
  }

  @override
  String setupHubSeenSmlight(String host) {
    return 'Je SMLIGHT-hub gevonden op $host';
  }

  @override
  String get setupHubSeenHint => 'Nog op zoek naar zijn MQTT-broker…';

  @override
  String get setupNoBrokerHaTitle =>
      'Home Assistant gevonden, maar geen MQTT-broker';

  @override
  String setupNoBrokerHaBody(String host) {
    return 'Home Assistant staat op $host, maar niets antwoordt op MQTT-poort 1883. Open in Home Assistant Instellingen › Apps, installeer en start de app Mosquitto broker en probeer het opnieuw.';
  }

  @override
  String get setupNoBrokerHaZha =>
      'Gebruik je de ingebouwde Zigbee van Home Assistant (ZHA) in plaats van Zigbee2MQTT? ZigDash werkt alleen met Zigbee2MQTT en ziet ZHA-apparaten dus niet. De demo laat zien wat je zou krijgen.';

  @override
  String get setupNoBrokerHaDocker =>
      'Geen Apps in de Instellingen van je Home Assistant? Dan draait het in Docker (Home Assistant Container), dat geen apps heeft: Mosquitto draait in een eigen container. Vul hieronder het adres in van de machine waarop die draait.';

  @override
  String get setupVpnHint =>
      'Er staat een VPN aan, en die kan je thuisnetwerk voor de scan verbergen. Ben je thuis, zet de VPN dan uit en tik op Opnieuw proberen. Of laat hem aan en sta in de instellingen van de VPN-app toegang tot het lokale netwerk (LAN) toe.';

  @override
  String get setupNoBrokerZ2mTitle =>
      'Zigbee2MQTT gevonden, maar zijn broker is niet bereikbaar';

  @override
  String setupNoBrokerZ2mBody(String host) {
    return 'Zigbee2MQTT staat op $host, maar zijn MQTT-broker accepteert geen verbindingen van je telefoon. Mosquitto 2 luistert alleen op de hub zelf totdat de configuratie \'listener 1883\' en \'allow_anonymous true\' (of een login) bevat. Herstart hem en probeer het opnieuw.';
  }

  @override
  String get setupNoBrokerSmlightTitle =>
      'SMLIGHT-hub gevonden, maar MQTT staat uit';

  @override
  String setupNoBrokerSmlightBody(String host) {
    return 'Je hub staat op $host, maar zijn MQTT-broker is niet bereikbaar. Open in de webinterface van de hub Settings › MQTT, zet Allow External aan en controleer of Zigbee2MQTT draait. Probeer het daarna opnieuw.';
  }

  @override
  String get setupZ2mAsking => 'Zigbee2MQTT vragen waar zijn broker is…';

  @override
  String get setupZ2mLocalOnlyTitle =>
      'Je broker accepteert alleen verbindingen van zijn eigen machine';

  @override
  String setupZ2mLocalOnlyBody(String server) {
    return 'Zigbee2MQTT gebruikt $server, en vanaf je telefoon antwoordt daar niets. Mosquitto 2 doet dit standaard. Voeg deze twee regels toe aan mosquitto.conf, herstart Mosquitto en probeer het opnieuw:';
  }

  @override
  String get setupZ2mLocalOnlyNote =>
      'Liever een login dan open toegang? Gebruik een password_file in plaats van allow_anonymous.';

  @override
  String get setupZ2mNameOnlyTitle =>
      'Zigbee2MQTT bereikt zijn broker via een naam die je telefoon niet kan gebruiken';

  @override
  String setupZ2mNameOnlyBody(String server, String name, int port) {
    return 'Zigbee2MQTT gebruikt $server. \"$name\" is een naam die alleen de machine van Zigbee2MQTT kent, een Docker-service of een hostnaam. Typ in plaats daarvan het IP-adres van de broker-machine met poort $port. Draait de broker in een container, dan moet zijn poort ook op de machine gepubliceerd zijn (ports: \"$port:$port\").';
  }

  @override
  String get setupZ2mTokenRequired =>
      'De webpagina van Zigbee2MQTT is beveiligd met een token, dus de app kon niet lezen waar zijn broker is. Typ het broker-adres uit Zigbee2MQTT › Settings › MQTT.';

  @override
  String setupZ2mUnreachable(String server) {
    return 'Zigbee2MQTT gebruikt de broker op $server, maar die antwoordde je telefoon niet. Controleer of de broker draait en je telefoon op hetzelfde netwerk zit.';
  }

  @override
  String setupConnectTo(String host) {
    return 'Verbinden met $host';
  }

  @override
  String get setupNotFoundHa =>
      'Geen Home Assistant gevonden op dit netwerk. Controleer of je telefoon op dezelfde wifi zit als Home Assistant (geen gastnetwerk) en probeer het opnieuw. Ken je het adres, vul het dan hieronder in.';

  @override
  String get setupNotFoundSmlight =>
      'Geen SMLIGHT-hub gevonden op dit netwerk. Controleer of de hub aanstaat en je telefoon op dezelfde wifi zit, en probeer het opnieuw. Ken je het adres, vul het dan hieronder in.';

  @override
  String get setupNotFoundPi =>
      'Geen MQTT-broker gevonden in dit netwerk. Controleer of Mosquitto draait en op het netwerk luistert (poort 1883) en of je telefoon op dezelfde wifi zit. Probeer het daarna opnieuw.';

  @override
  String get setupAddressQuestionHa => 'Waar open je Home Assistant?';

  @override
  String get setupAddressQuestionSmlight =>
      'Wat is het adres van je SMLIGHT-hub?';

  @override
  String get setupAddressWhereSmlight =>
      'Open de webpagina van je hub: smhub.local, of smhub.local:3000 bij vroege hubs. Op het Dashboard toont het vak Network het adres naast IPv4. Typ het hier. Opent de pagina niet, dan toont de app van je router de hub als SMHUB, met zijn IP.';

  @override
  String get setupAddressSlzbSmlight =>
      'Een SLZB-06, MR of UltimaX is alleen de Zigbee-radio en heeft geen broker. Typ in plaats daarvan het adres van de computer waarop Zigbee2MQTT en Mosquitto draaien.';

  @override
  String get setupAddressQuestionPi =>
      'Wat is het adres van de machine waarop Mosquitto draait?';

  @override
  String get setupAddressQuestionAny =>
      'Wat is het adres van je hub, of van de machine waarop Zigbee2MQTT draait?';

  @override
  String get setupAddressHint =>
      'Een adres zoals 192.168.1.20, een naam of de link uit je browser';

  @override
  String get setupAddressCheck => 'Dit adres controleren';

  @override
  String setupAddressNothing(String host) {
    return 'Niets antwoordde op $host. Controleer het adres, en of je telefoon op dezelfde wifi zit.';
  }

  @override
  String setupAddressNotResolved(String host) {
    return '$host kon niet worden opgezocht. Namen die eindigen op .local werken op Android vaak niet; probeer het IP-adres. Home Assistant toont het onder Instellingen › Systeem › Netwerk.';
  }

  @override
  String setupAddressNotResolvedHa(String host, String button) {
    return '$host is vanaf deze telefoon niet te vinden; Android kan .local-namen vaak niet opzoeken. Tik hierboven op $button en gebruik het adres waarmee je Home Assistant in de browser opent, of typ hier het IP-adres. Home Assistant toont het onder Instellingen › Systeem › Netwerk.';
  }

  @override
  String setupAddressNotLocal(String host) {
    return '$host zit niet op je thuisnetwerk. Gebruik het adres dat op je wifi werkt, geen externe link zoals Nabu Casa of DuckDNS.';
  }

  @override
  String get setupAddressInvalid => 'Vul eerst een adres in.';

  @override
  String get setupChoicesTitle => 'Welke past bij jou?';

  @override
  String get setupChoiceNoHub => 'Ik heb nog geen hub';

  @override
  String get setupChoiceNoHubSub =>
      'Bekijk kleine hubs waarop Zigbee2MQTT draait';

  @override
  String get setupChoiceHa => 'Ik gebruik Home Assistant';

  @override
  String get setupChoiceHaSub => 'Zoek op homeassistant.local';

  @override
  String get setupChoiceHaNote =>
      'ZigDash verbindt met de MQTT-broker van Home Assistant, de app Mosquitto broker onder Instellingen › Apps, en Zigbee2MQTT moet die ook gebruiken. Wordt homeassistant.local niet gevonden, vul dan hieronder het IP-adres van Home Assistant in. Dat staat onder Instellingen › Systeem › Netwerk.';

  @override
  String get setupChoiceOther => 'Mijn hub zit op een ander netwerk';

  @override
  String get setupChoiceOtherSub => 'Een gastnetwerk of een tweede router';

  @override
  String get setupChoiceOtherNote =>
      'Je telefoon moet je hub kunnen bereiken. Een gastnetwerk, of een tweede router met eigen wifi, houdt ze gescheiden. Verbind met de wifi waarop je hub zit en tik op Opnieuw proberen. Of vul hieronder het IP-adres van de hub in, of probeer een van deze gebruikelijke namen:';

  @override
  String guidedHostYourPhone(String ip, String prefix) {
    return 'Je telefoon is $ip, dus de hub begint meestal met $prefix.';
  }

  @override
  String get guidedHostHa =>
      'Gebruik je Home Assistant? De host is het adres waarmee je Home Assistant opent, poort 1883.';

  @override
  String get demoBannerText => 'Je zit in demomodus';

  @override
  String get demoBannerAction => 'Verbind je huis';

  @override
  String get deviceOn => 'Aan';

  @override
  String get deviceOff => 'Uit';

  @override
  String get deviceOpen => 'Open';

  @override
  String get deviceClosed => 'Dicht';

  @override
  String get deviceMotion => 'Beweging';

  @override
  String get deviceClear => 'Rustig';

  @override
  String get deviceLeakDetected => 'Lek gedetecteerd';

  @override
  String get deviceSmokeDetected => 'Rook gedetecteerd';

  @override
  String get deviceGasDetected => 'Gas gedetecteerd';

  @override
  String get deviceWaiting => 'Wacht op eerste melding';

  @override
  String deviceEndpointsOnOff(int on, int off) {
    return '$on aan · $off uit';
  }

  @override
  String get deviceBrightness => 'Helderheid';

  @override
  String get deviceWhite => 'Wit';

  @override
  String get deviceColor => 'Kleur';

  @override
  String get deviceHue => 'Tint';

  @override
  String get devicePosition => 'Positie';

  @override
  String get deviceControls => 'Bediening';

  @override
  String deviceBattery(int percent) {
    return 'Batterij $percent%';
  }

  @override
  String get deviceToggle => 'Aan- of uitzetten';

  @override
  String get deviceMore => 'Meer';

  @override
  String get sectionLights => 'Verlichting';

  @override
  String get sectionSwitchesCovers => 'Schakelaars en rolluiken';

  @override
  String get sectionSensors => 'Sensoren';

  @override
  String get sectionOther => 'Overig';

  @override
  String get homeFirstName => 'Mijn huis';

  @override
  String homeNumberedName(int number) {
    return 'Huis $number';
  }

  @override
  String get dashAddTile => 'Tegel toevoegen';

  @override
  String get addTileSearch => 'Apparaten zoeken';

  @override
  String get addTileNotOnDashboard => 'Op geen dashboard';

  @override
  String get addTileAllDevices => 'Alle apparaten';

  @override
  String get addTileReading => 'Meetwaarde';

  @override
  String get addTileReadingSubtitle => 'Eén waarde van een apparaat of topic';

  @override
  String get readingShowAs => 'Weergeven als';

  @override
  String get readingStyleValue => 'Waarde';

  @override
  String get readingStyleGauge => 'Meter';

  @override
  String get gaugeBands => 'Kleurzones';

  @override
  String get gaugeBandsHelper =>
      'Maximaal drie. De zone waarin de waarde valt, kleurt de boog.';

  @override
  String get gaugeBandFrom => 'Van';

  @override
  String get gaugeBandTo => 'Tot';

  @override
  String get gaugeBandAdd => 'Zone toevoegen';

  @override
  String get gaugeBandRemove => 'Zone verwijderen';

  @override
  String get gaugeToneNormal => 'Normaal';

  @override
  String get gaugeToneGood => 'Goed';

  @override
  String get gaugeToneAttention => 'Let op';

  @override
  String get addTileCustom => 'Eigen MQTT-tegel';

  @override
  String get addTileCustomSubtitle => 'Elk tegeltype, ingesteld via topic';

  @override
  String get addTileNoDevices =>
      'Geen apparaten. Verbind met je broker of koppel een apparaat in Zigbee2MQTT.';

  @override
  String get addTileAdd => 'Toevoegen';

  @override
  String get addTileName => 'Naam';

  @override
  String addTileNameHint(String model) {
    return 'bijv. $model';
  }

  @override
  String get addTileSection => 'Sectie';

  @override
  String get addTileNoSection => 'Geen sectie';

  @override
  String get addTileSize => 'Grootte';

  @override
  String get deviceClassColorLight => 'Kleurenlamp';

  @override
  String get deviceClassLight => 'Lamp';

  @override
  String get deviceClassSwitch => 'Schakelaar of stekker';

  @override
  String get deviceClassCover => 'Rolluik';

  @override
  String get deviceClassLeak => 'Lek of rook';

  @override
  String get deviceClassContact => 'Contact';

  @override
  String get deviceClassMotion => 'Beweging';

  @override
  String get deviceClassClimate => 'Klimaatsensor';

  @override
  String get deviceClassGeneric => 'Apparaat';

  @override
  String get deviceNotResponding => 'Reageert niet';

  @override
  String get homeAdd => 'Huis toevoegen';

  @override
  String get homeManage => 'Huizen beheren';

  @override
  String get homeSwitch => 'Ander huis';

  @override
  String get navDevices => 'Apparaten';

  @override
  String get navScenes => 'Scènes';

  @override
  String get devicesNewDot => 'Nieuwe apparaten';

  @override
  String get editEditing => 'Bewerken';

  @override
  String get editDashboard => 'Dashboard';

  @override
  String get editDone => 'Klaar';

  @override
  String get editAddSection => 'Sectie toevoegen';

  @override
  String get editSectionName => 'Naam van sectie';

  @override
  String get editRenameSection => 'Sectie hernoemen';

  @override
  String get editDeleteSection => 'Sectie verwijderen';

  @override
  String get editDeleteSectionBody => 'Wat moet er met de tegels gebeuren?';

  @override
  String get editKeepTiles => 'Tegels houden, sectie weghalen';

  @override
  String get editDeleteTiles => 'Tegels ook verwijderen';

  @override
  String get editMoveToSection => 'Naar sectie verplaatsen';

  @override
  String get editEditTile => 'Tegel bewerken';

  @override
  String get editRemove => 'Van dashboard verwijderen';

  @override
  String get editRemoved => 'Tegel verwijderd';

  @override
  String get editUndo => 'Ongedaan maken';

  @override
  String get editReplaceWithDevice => 'Vervangen door apparaattegel';

  @override
  String get editMoveEarlier => 'Naar voren';

  @override
  String get editMoveLater => 'Naar achteren';

  @override
  String editUnassigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten staan op geen dashboard',
      one: '1 apparaat staat op geen dashboard',
    );
    return '$_temp0';
  }

  @override
  String get editTileActions => 'Tegelopties';

  @override
  String get editSave => 'Opslaan';

  @override
  String get editCancel => 'Annuleren';

  @override
  String get ageJustNow => 'Zojuist';

  @override
  String ageMinutes(int n) {
    return '$n min geleden';
  }

  @override
  String ageHours(int n) {
    return '$n u geleden';
  }

  @override
  String get statusCantReach => 'Broker niet bereikbaar';

  @override
  String get statusWhy => 'Waarom?';

  @override
  String get statusWhyTitle => 'Je broker reageert niet';

  @override
  String get statusWhyBody =>
      'ZigDash blijft het zelf proberen. Tot die tijd tonen tegels hun laatst bekende waarden, gedimd en met hun leeftijd. Controleer of de broker aan staat en deze telefoon op hetzelfde netwerk zit, of test de verbinding in de instellingen.';

  @override
  String get statusSettings => 'Verbindingsinstellingen';

  @override
  String get deviceAddToDashboard => 'Aan een dashboard toevoegen';

  @override
  String get deviceDismiss => 'Negeren';

  @override
  String get devicesFilterAll => 'Alle';

  @override
  String devicesFilterAttention(int count) {
    return 'Aandacht nodig · $count';
  }

  @override
  String devicesFilterUnassigned(int count) {
    return 'Op geen dashboard · $count';
  }

  @override
  String get devicesNoMatch => 'Geen apparaten gevonden';

  @override
  String get deviceBatteryLow => 'Batterij bijna leeg';

  @override
  String get deviceLinkWeak => 'Zwak';

  @override
  String get deviceUnsupported => 'Niet ondersteund door Zigbee2MQTT';

  @override
  String get deviceInterviewFailed => 'Koppelen niet voltooid';

  @override
  String get deviceNoReport => 'Nog geen melding';

  @override
  String get devicesAvailabilityOff =>
      'Beschikbaarheid staat uit in Zigbee2MQTT, dus offline apparaten tonen als Reageert niet.';

  @override
  String get devicesAvailabilityHow => 'Zo zet je het aan';

  @override
  String get devicesDotBattery => 'Batterij bijna leeg';

  @override
  String get deviceDetails => 'Apparaatdetails';

  @override
  String get deviceGone => 'Dit apparaat staat niet meer in Zigbee2MQTT.';

  @override
  String get deviceControlTitle => 'Bediening';

  @override
  String get deviceReadingsTitle => 'Meetwaarden';

  @override
  String get deviceHealthTitle => 'Gezondheid';

  @override
  String get deviceOnDashboards => 'Op dashboards';

  @override
  String get deviceUnsupportedBody =>
      'Zigbee2MQTT ondersteunt dit apparaat nog niet, dus er valt niets te bedienen.';

  @override
  String get deviceAddReadingTile => 'Toevoegen als meetwaardetegel';

  @override
  String get deviceAddReadingTo => 'Aan welk dashboard toevoegen?';

  @override
  String deviceAddedTo(Object dashboard) {
    return 'Toegevoegd aan $dashboard';
  }

  @override
  String get deviceLinkQuality => 'Verbindingskwaliteit';

  @override
  String get deviceLinkGood => 'Goed';

  @override
  String get devicePowerSource => 'Voeding';

  @override
  String get devicePowerBattery => 'Batterij';

  @override
  String get devicePowerMains => 'Netstroom';

  @override
  String get deviceLastHeard => 'Laatst gehoord';

  @override
  String get deviceAvailability => 'Beschikbaarheid';

  @override
  String get deviceAvailabilityOff => 'Uit in Zigbee2MQTT';

  @override
  String get settingsPrivacy => 'Privacybeleid';

  @override
  String get settingsPrivacySubtitle =>
      'Geen telemetrie. Alles blijft op deze telefoon.';

  @override
  String get homeCurrent => 'Huidig huis';

  @override
  String get homeConnection => 'Verbinding';

  @override
  String get homeSwitchTo => 'Naar dit huis wisselen';

  @override
  String get homeDelete => 'Huis verwijderen';

  @override
  String get devicesSelect => 'Kies een apparaat';

  @override
  String get scenesSelect => 'Kies een scène om te bewerken';

  @override
  String get panelFormTopic => 'Topic';

  @override
  String get panelFormPickDevice => 'Apparaat kiezen';

  @override
  String get panelFormStateTopic => 'Status-topic';

  @override
  String get panelFormCommandTopic => 'Commando-topic';

  @override
  String get panelFormCommandTopicDerived =>
      'Overgenomen van het status-topic totdat je het wijzigt.';

  @override
  String panelFormLinkedTo(Object device) {
    return 'Gekoppeld aan $device';
  }

  @override
  String get panelFormOpenDevice => 'Apparaat openen';

  @override
  String get panelFormUnlink => 'Ontkoppelen';

  @override
  String get panelFormValueChoices => 'Waarden van dit apparaat';

  @override
  String get panelFormAdvanced => 'Geavanceerd';

  @override
  String get panelFormAdvancedSubtitle => 'Prefix overschrijven, QoS, retain';

  @override
  String get panelFormStateTopicHelper =>
      'Leeg = het voorvoegsel zelf (status van een Zigbee2MQTT-apparaat).';

  @override
  String get dashWallDisplay => 'Wandweergave';

  @override
  String get analyticsSetupCheckbox =>
      'Anonieme gebruiksgegevens delen om de installatie te verbeteren';

  @override
  String get analyticsWhatsShared => 'Wat wordt gedeeld';

  @override
  String get analyticsCardTitle => 'ZigDash helpen verbeteren?';

  @override
  String get analyticsCardBody =>
      'Anonieme gebruiksgegevens delen: welke installatiestappen mislukken en welke functies worden gebruikt. Nooit je apparaten, topics of broker.';

  @override
  String get analyticsShare => 'Delen';

  @override
  String get analyticsNoThanks => 'Nee, bedankt';

  @override
  String get settingsAnalytics => 'Anonieme gebruiksgegevens delen';

  @override
  String get settingsAnalyticsSubtitle =>
      'Installatiestappen en gebruikte functies. Nooit je apparaten, topics of broker.';

  @override
  String get settingsPrivacySubtitleOptIn =>
      'Anonieme gebruiksgegevens. Zet ze uit met de schakelaar hierboven.';

  @override
  String get dashDefaultName => 'Thuis';

  @override
  String get dashExportSaveFile => 'Bestand opslaan';

  @override
  String get dashExportSaved => 'Back-up opgeslagen';

  @override
  String get dashImportChooseFile => 'Bestand kiezen';

  @override
  String get dashImportFileUnreadable => 'Dat bestand kon niet worden gelezen';

  @override
  String get getHelpTitle => 'Hulp krijgen';

  @override
  String get getHelpTryFirst => 'Probeer eerst dit';

  @override
  String get getHelpPromise =>
      'Kom je er nog steeds niet uit? Ik antwoord meestal binnen 3 dagen, in het Engels of het Hebreeuws. Ik vraag nooit om je wachtwoorden.';

  @override
  String get getHelpIncluded => 'Wat er wordt meegestuurd';

  @override
  String get getHelpContact => 'Contact met support';

  @override
  String get getHelpCopy => 'Gegevens kopiëren';

  @override
  String get getHelpCopied => 'Gegevens gekopieerd';

  @override
  String get getHelpLink => 'Kom je er niet uit? Hulp krijgen';

  @override
  String get getHelpEmailSubject => 'ZigDash: hulp om het werkend te krijgen';

  @override
  String get getHelpEmailPrompt =>
      'Wat probeerde je te doen, en wat gebeurde er?';

  @override
  String get settingsHelpSupport => 'Help & support';

  @override
  String get settingsGetHelp => 'Hulp krijgen';

  @override
  String get settingsGetHelpSubtitle =>
      'Lukt het niet? Eerst tips, dan contact';

  @override
  String get getHelpWarm => 'Niets gevonden? Geen zorgen, ik help je';

  @override
  String get getHelpAskRunning =>
      'Draait Zigbee2MQTT op dit moment ergens bij jou thuis?';

  @override
  String get getHelpEmailHint => 'Je e-mail, als je een antwoord wilt';

  @override
  String get getHelpSend => 'Versturen';

  @override
  String get getHelpSending => 'Versturen…';

  @override
  String get getHelpSent =>
      'Verstuurd. Ik antwoord meestal binnen 3 dagen als je een e-mail hebt achtergelaten.';

  @override
  String get getHelpSendFailed => 'Versturen mislukt. Deel in plaats daarvan';

  @override
  String get getHelpSendFailedNote =>
      'Probeer het over een uur opnieuw, of deel de details op een andere manier.';

  @override
  String get getHelpTooLarge =>
      'Te lang om te versturen. Deel het in plaats daarvan.';

  @override
  String get getHelpRetry => 'Opnieuw proberen te versturen';

  @override
  String get getHelpShare => 'Details delen';

  @override
  String get haConnectLooking => 'Zoeken naar Home Assistant…';

  @override
  String get assistantTitle => 'ZigDash-assistent';

  @override
  String get assistantNotice =>
      'Dit antwoord komt van een AI-dienst die je supportgegevens ziet. Hij heeft nooit je wachtwoorden of adressen nodig.';

  @override
  String get assistantPrivacy => 'Privacy';

  @override
  String assistantOpeningScan(Object network, Object hosts, Object brokers) {
    return 'Je scan via $network probeerde $hosts adressen en vond $brokers brokers.';
  }

  @override
  String get assistantOpeningRunningYes =>
      'Je zei dat Zigbee2MQTT draait. Laten we het vinden.';

  @override
  String get assistantOpeningRunningNotSure =>
      'Je wist niet zeker of Zigbee2MQTT draait. Laten we dat uitzoeken.';

  @override
  String get assistantOpeningGeneric =>
      'Vertel wat je probeerde te doen, dan help ik je verbinden.';

  @override
  String get assistantHomeOpeningGeneric => 'Waarmee kan ik je helpen?';

  @override
  String get assistantThinking => 'Even denken…';

  @override
  String get assistantResting =>
      'De assistent rust nu even. Een persoon blijft hieronder bereikbaar.';

  @override
  String get assistantRefused =>
      'Daar kan de assistent niet op antwoorden. Een persoon wel, hieronder.';

  @override
  String get assistantFailed =>
      'De assistent was niet bereikbaar. Controleer je verbinding of vraag het hieronder aan een persoon.';

  @override
  String get assistantRetry => 'Opnieuw proberen';

  @override
  String get assistantTruncated =>
      'Antwoord afgebroken. Vraag me om verder te gaan.';

  @override
  String get assistantReplyHint => 'Vraag of antwoord hier…';

  @override
  String get assistantTurnsUsed =>
      'Hier eindigt dit gesprek. Een persoon kan het overnemen.';

  @override
  String get assistantHelped => 'Heeft dit geholpen?';

  @override
  String get assistantHelpedYes => 'Ja';

  @override
  String get assistantHelpedNo => 'Nee';

  @override
  String get assistantTalkToPerson => 'Praat met een persoon';

  @override
  String assistantHomeOpening(String home, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten melden zich',
      one: '1 apparaat meldt zich',
      zero: 'geen apparaat meldt zich',
    );
    return '$home is verbonden en $_temp0. Waarmee kan ik helpen?';
  }

  @override
  String assistantHomeOpeningOffline(String home) {
    return 'ZigDash bereikt $home nu niet. Waarmee kan ik helpen?';
  }

  @override
  String get assistantChipDevice => 'Een apparaat reageert niet meer';

  @override
  String get assistantChipTile => 'Een tegel toevoegen';

  @override
  String get assistantChipAutomations => 'Automatiseringen';

  @override
  String get assistantChipUnreachable => 'Huis niet bereikbaar';

  @override
  String get helpBubbleLabel => 'Hulp nodig?';

  @override
  String get helpBubbleHide => 'Verbergen';

  @override
  String get helpBubbleHideSheet => 'Deze knop verbergen';

  @override
  String get helpBubbleHidden =>
      'Verborgen. Zet hem terug aan via Instellingen › Help & support.';

  @override
  String get settingsHelpBubble => 'Hulpknop op het startscherm';

  @override
  String get settingsHelpBubbleSubtitle =>
      'Vraag de assistent vanaf een dashboard';

  @override
  String get getHelpReportPrompt =>
      'Wat klopte er niet aan het antwoord van de assistent?';

  @override
  String get demoBannerHelp => 'Hulp krijgen';

  @override
  String get tipSameWifiTitle => 'Zelfde wifi als je hub';

  @override
  String get tipSameWifiBody =>
      'Je telefoon moet op hetzelfde netwerk zitten als de hub, niet op een gastnetwerk. Zet mobiele data uit tijdens het instellen.';

  @override
  String get tipBrokerRunningTitle => 'De broker draait';

  @override
  String get tipBrokerRunningBody =>
      'Home Assistant: de app Mosquitto broker is gestart. Raspberry Pi: Mosquitto draait. SMLIGHT: Settings › MQTT staat aan.';

  @override
  String get tipBrokerAcceptsTitle => 'De broker laat je telefoon toe';

  @override
  String get tipBrokerAcceptsBody =>
      'SMLIGHT: zet Allow External aan. Mosquitto 2 accepteert alleen verbindingen van de hub zelf, totdat het is ingesteld om op het netwerk te luisteren (poort 1883).';

  @override
  String get tipMeshTitle => 'Mesh-wifi of twee routers?';

  @override
  String get tipMeshBody =>
      'Hangt de hub aan een tweede router, dan ziet je telefoon hem misschien niet. Sluit de hub aan op de hoofdrouter, of verbind via zijn adres.';

  @override
  String get tipByAddressTitle => 'Verbinden via adres';

  @override
  String get tipByAddressBody =>
      'Zoek het adres van de hub op in de app van je router en tik dan op „Gegevens handmatig invoeren”.';

  @override
  String get tipSameNetworkTitle => 'Zelfde netwerk';

  @override
  String get tipSameNetworkBody =>
      'Telefoon en hub moeten op dezelfde wifi zitten. Zet mobiele data uit.';

  @override
  String get tipAddressChangedTitle => 'Het adres is veranderd';

  @override
  String get tipAddressChangedBody =>
      'Hubs kunnen na een herstart een nieuw adres krijgen. Controleer het in de app van je router en reserveer het daar, zodat het hetzelfde blijft.';

  @override
  String get tipRightPortTitle => 'De juiste poort';

  @override
  String get tipRightPortBody =>
      'MQTT is meestal 1883 (8883 met TLS). 8080 of 80 is de webinterface van de hub, niet MQTT.';

  @override
  String get tipStartBrokerTitle => 'De broker draait';

  @override
  String get tipStartBrokerBody =>
      'Start Mosquitto of de app Mosquitto broker en probeer het opnieuw.';

  @override
  String get tipMosquitto2Title => 'Mosquitto 2';

  @override
  String get tipMosquitto2Body =>
      'Mosquitto 2 accepteert alleen verbindingen van de hub zelf, totdat het is ingesteld om op het netwerk te luisteren (poort 1883).';

  @override
  String get tipMqttLoginTitle => 'De MQTT-login, niet de weblogin';

  @override
  String get tipMqttLoginBody =>
      'Het wachtwoord van de webpagina van je hub is meestal niet dat van MQTT. Home Assistant: gebruik een Home Assistant-gebruiker, of de login die in de app Mosquitto broker is ingesteld.';

  @override
  String get tipSpacesTitle => 'Let op spaties';

  @override
  String get tipSpacesBody =>
      'Bij het kopiëren van een wachtwoord kan er een spatie aan het eind bij komen.';

  @override
  String get tipZ2mBrokerTitle => 'Zigbee2MQTT gebruikt deze broker';

  @override
  String get tipZ2mBrokerBody =>
      'Controleer in de instellingen van Zigbee2MQTT dat de MQTT-server deze zelfde broker is.';

  @override
  String get tipBaseTopicTitle => 'Basis-topic';

  @override
  String get tipBaseTopicBody =>
      'Heb je het basis-topic „zigbee2mqtt” gewijzigd, vul het dan in bij handmatig instellen.';

  @override
  String get tipPairFirstTitle => 'Eerst apparaten koppelen';

  @override
  String get tipPairFirstBody =>
      'Open de webinterface van Zigbee2MQTT, koppel minstens één apparaat en controleer het daarna opnieuw.';

  @override
  String get tipRestartZ2mTitle => 'Zigbee2MQTT opnieuw starten';

  @override
  String get tipRestartZ2mBody =>
      'Zijn er apparaten gekoppeld maar komt er geen binnen, start Zigbee2MQTT dan opnieuw zodat het zijn apparatenlijst publiceert.';

  @override
  String get tipNumberAddressTitle => 'Gebruik het cijferadres';

  @override
  String get tipNumberAddressBody =>
      'Namen die eindigen op .local werken niet op elke Android-telefoon. Probeer het cijferadres van de hub, zoals 192.168.1.20.';

  @override
  String get tipPortProtocolTitle => 'Poort en protocol';

  @override
  String get tipPortProtocolBody =>
      'TCP op 1883 is gebruikelijk. Kies TLS of WebSocket alleen als je broker daarvoor is ingesteld.';

  @override
  String get tipManualLoginTitle => 'Login';

  @override
  String get tipManualLoginBody =>
      'Laat gebruikersnaam en wachtwoord leeg als je broker er geen heeft. Gebruik anders de MQTT-login, niet de weblogin van de hub.';

  @override
  String get tipHubOnTitle => 'Staat de hub aan?';

  @override
  String get tipHubOnBody =>
      'Een stroomstoring of update kan hem opnieuw hebben gestart. Geef hem een minuut als hij weer aan is.';

  @override
  String get tipAwayTitle => 'Ben je thuis?';

  @override
  String get tipAwayBody =>
      'Buitenshuis heeft de app een extern adres nodig (bijvoorbeeld Tailscale). Stel het in bij de verbindingsinstellingen van het huis.';

  @override
  String get tipTailscaleIpTitle => 'Gebruik het Tailscale-IP, niet de naam';

  @override
  String get tipTailscaleIpBody =>
      'Namen die eindigen op .ts.net worden in apps vaak niet opgelost. Open de Tailscale-app op de telefoon en controleer dat die verbonden is. Gebruik dan het 100.x.y.z-adres van de hub als externe host.';

  @override
  String get tipHomeAddressChangedTitle => 'Is het adres veranderd?';

  @override
  String get tipHomeAddressChangedBody =>
      'Na een herstart van de router kan de hub een nieuw adres krijgen. Reserveer zijn adres in de app van je router en werk daarna het huis bij.';

  @override
  String get tipRestartZ2mButtonTitle => 'Zigbee2MQTT opnieuw starten';

  @override
  String get tipRestartZ2mButtonBody =>
      'Als de broker opnieuw is gestart, is de apparatenlijst van Zigbee2MQTT weg totdat Zigbee2MQTT opnieuw start. Gebruik de knop „Zigbee2MQTT opnieuw starten” op het tabblad Apparaten.';

  @override
  String get tipZ2mRunningTitle => 'Draait Zigbee2MQTT?';

  @override
  String get tipZ2mRunningBody =>
      'Open de webinterface. Laadt die niet, start het dan opnieuw op je hub.';

  @override
  String get tipCantConnectTitle => 'Geen verbinding met mijn hub';

  @override
  String get tipCantConnectBody =>
      'Zelfde wifi, broker draait, Allow External aan of Mosquitto luistert op het netwerk, en dan verbinden via het adres.';

  @override
  String get tipDeviceWrongTitle =>
      'Een apparaat toont iets verkeerds of reageert niet';

  @override
  String get tipDeviceWrongBody =>
      'Controleer het eerst in de webinterface van Zigbee2MQTT. Werkt het daar wel, gebruik dan „Probleem melden”.';

  @override
  String get tipHowDoITitle => 'Hoe doe ik…';

  @override
  String get tipHowDoIBody =>
      'Scènes, Wandweergave, schema\'s en back-ups staan in „Help & Handleiding”.';

  @override
  String get tipRenameHomeTitle => 'Een huis hernoemen';

  @override
  String get tipRenameHomeBody =>
      'Een huis dat naar zijn adres heet? Instellingen › Huizen, tik op het huis en dan op Naam.';

  @override
  String get tipWhatYouNeedTitle => 'Wat je nodig hebt';

  @override
  String get tipWhatYouNeedBody =>
      'Een kleine hub met Zigbee2MQTT en een MQTT-broker (Mosquitto): een SMLIGHT-hub, een Raspberry Pi of elke Linux-machine. Home Assistant kan ook, maar is niet nodig.';

  @override
  String get tipSetupAtHomeTitle => 'Op dezelfde wifi';

  @override
  String get tipSetupAtHomeBody =>
      'Stel alles thuis in, met je telefoon op dezelfde wifi als de hub.';

  @override
  String get tipFindSetupTitle => 'Daarna';

  @override
  String get tipFindSetupBody =>
      'Verlaat de demo en tik op „Vind mijn installatie”. ZigDash zoekt je hub zelf.';

  @override
  String getHelpNoEmailApp(Object email) {
    return 'Geen e-mailapp gevonden. Kopieer de gegevens en mail naar $email.';
  }

  @override
  String get shortcutWorking => 'bezig…';

  @override
  String get shortcutCantReach => 'Huis niet bereikbaar';

  @override
  String get shortcutNotConfirmed => 'Niet bevestigd';

  @override
  String get shortcutRemoved => 'Verwijderd';

  @override
  String get shortcutSceneSent => 'Verstuurd';

  @override
  String get shortcutSceneConfirmed => 'Bevestigd';

  @override
  String get shortcutChooseDevice => 'Kies een apparaat';

  @override
  String get shortcutChooseScene => 'Kies een scène';

  @override
  String get shortcutOpenAppFirstScene =>
      'Open ZigDash en maak eerst een scène.';

  @override
  String get shortcutChooseGroup => 'Kies een groep';

  @override
  String get shortcutPickDevices => 'Apparaten kiezen…';

  @override
  String get shortcutGroupName => 'Groepsnaam';

  @override
  String get shortcutGroupLimit => 'Tot 5 apparaten en 3 scènes';

  @override
  String get shortcutAddTile => 'Toevoegen aan Snelle instellingen';

  @override
  String get shortcutAddShortcut => 'Snelkoppeling toevoegen';

  @override
  String get shortcutAddToHome => 'Toevoegen aan startscherm';

  @override
  String get shortcutWidgetHowToTitle => 'Widget toevoegen';

  @override
  String get shortcutWidgetHowTo =>
      'Houd een lege plek op je startscherm ingedrukt, tik op Widgets, zoek ZigDash en sleep de widget die je wilt.';

  @override
  String shortcutTileReady(Object name, Object slot) {
    return '$name staat op tegel ZigDash $slot in Snelle instellingen';
  }

  @override
  String shortcutTileAlready(Object name, Object slot) {
    return '$name staat al op tegel ZigDash $slot';
  }

  @override
  String get shortcutTileHowToTitle => 'Tegel toevoegen';

  @override
  String shortcutTileHowTo(Object slot) {
    return 'Open Snelle instellingen (twee keer omlaag vegen), tik op het potlood om te bewerken en sleep „ZigDash $slot” naar je tegels.';
  }

  @override
  String shortcutPickTitle(Object slot) {
    return 'Kies een apparaat voor ZigDash $slot';
  }

  @override
  String get shortcutPickEmpty =>
      'Nog geen apparaten om te schakelen. Zet eerst een lamp, stekker of rolluik op een dashboard.';

  @override
  String get shortcutSlotsFull =>
      'Alle 4 ZigDash-tegels zijn in gebruik. Welke moet dit apparaat in plaats daarvan tonen?';

  @override
  String shortcutSlotLabel(Object slot) {
    return 'ZigDash $slot';
  }

  @override
  String get shortcutSlotEmpty => 'Niet in gebruik';

  @override
  String get deviceRename => 'Naam wijzigen';

  @override
  String get deviceRenameTitle => 'Apparaat hernoemen';

  @override
  String get deviceRenameHint =>
      'Een naam voor de kamer of het apparaat, zoals Slaapkamer';

  @override
  String deviceRenamed(Object name) {
    return 'Hernoemd naar $name';
  }

  @override
  String deviceRenameFailed(Object reason) {
    return 'Hernoemen mislukt: $reason';
  }

  @override
  String get deviceRenameNoAnswer => 'Zigbee2MQTT gaf geen antwoord';

  @override
  String get deviceNamesTitle => 'Namen';

  @override
  String get deviceNamesFailed =>
      'De namen konden niet worden opgeslagen. Probeer het opnieuw.';

  @override
  String get shortcutOpenAppFirst =>
      'Open ZigDash en zet eerst een apparaat op een dashboard.';

  @override
  String get pollTitle => 'Wat moet ZigDash hierna doen?';

  @override
  String get pollBody =>
      'Kies alles wat je zou gebruiken. Je antwoorden worden met je anonieme gebruiksgegevens verstuurd.';

  @override
  String get pollNotNow => 'Niet nu';

  @override
  String get pollThanks => 'Bedankt! Dat helpt kiezen wat er komt.';

  @override
  String get pollPair => 'Nieuwe apparaten koppelen vanuit ZigDash';

  @override
  String get pollDeviceSettings => 'Apparaatinstellingen en firmware-updates';

  @override
  String get pollZha => 'Werken met ZHA, zonder Zigbee2MQTT';

  @override
  String get pollAiAssistant => 'Mijn huis bedienen vanuit mijn AI-assistent';

  @override
  String get pollOther => 'Iets anders';

  @override
  String get pollSend => 'Versturen';

  @override
  String get settingsPollSubtitle => 'Stem op wat er hierna komt';

  @override
  String get whyTitle => 'Waarom heb je ZigDash geprobeerd?';

  @override
  String get whyBody =>
      'Eén tik helpt kiezen wat we bouwen. Je antwoord wordt met je anonieme gebruiksgegevens verstuurd.';

  @override
  String get whyFaster => 'Sneller dan mijn andere app';

  @override
  String get whyFamily => 'Makkelijk voor het gezin';

  @override
  String get whyWallTablet => 'Een tablet aan de muur';

  @override
  String get whyWithoutHa => 'Werkt zonder Home Assistant';

  @override
  String get whyOther => 'Iets anders';

  @override
  String get whyThanks => 'Bedankt voor je antwoord!';

  @override
  String get pollNoAnalytics =>
      'Gebruiksgegevens staan uit, dus van hier wordt niets verstuurd. Laat het ons weten via Functie aanvragen.';

  @override
  String alertLeak(Object name) {
    return '💧 Lek — $name';
  }

  @override
  String alertLeakCleared(Object name) {
    return '✅ $name is weer droog';
  }

  @override
  String alertSmoke(Object name) {
    return '🔥 Rook — $name';
  }

  @override
  String alertSmokeCleared(Object name) {
    return '✅ Geen rook meer bij $name';
  }

  @override
  String alertOpened(Object name) {
    return '🚪 $name geopend';
  }

  @override
  String alertBattery(Object name, Object value) {
    return '🔋 Batterij bijna leeg — $name, $value%';
  }

  @override
  String get alertTest => 'ZigDash-testmelding';

  @override
  String get alertsChannel => 'Alarmen';

  @override
  String get alertsChannelDescription => 'Lekkages, rook en koolmonoxide';

  @override
  String get noticesChannel => 'Berichten';

  @override
  String get noticesChannelDescription =>
      'Deuren, ramen, batterijen en meetlimieten';

  @override
  String get alertsTitle => 'Alarmen';

  @override
  String get alertsStatusOn => 'Alarmen staan aan';

  @override
  String get alertsStatusPaused =>
      'Meldingen gepauzeerd: ZigDash Engine op je hub meldt zich niet';

  @override
  String get alertsStatusNotSetUp => 'Niet ingesteld';

  @override
  String get alertsStatusPhoneOff => 'Deze telefoon krijgt geen meldingen';

  @override
  String get alertsIntro =>
      'Ontvang een melding op deze telefoon bij een lekkage, rook, koolmonoxide, een meetlimiet, een geopende deur of een bijna lege batterij, zelfs als ZigDash gesloten is. ZigDash Engine op je hub bewaakt de apparaten; ZigDash stelt het in.';

  @override
  String get alertsSetUpHub => 'Alarmen instellen op de hub';

  @override
  String get alertsHubInstalled => 'Meldingen zijn ingesteld op je hub';

  @override
  String get alertsHubUpdated => 'De alarmflow op de hub is bijgewerkt';

  @override
  String get alertsHubNeedsLogin =>
      'Node-RED vraagt om in te loggen, importeer de flow daarom handmatig:';

  @override
  String get alertsHubManualSteps =>
      'Open Node-RED op de hub, kies Importeren, plak de gekopieerde flow, kies je broker in de broker-node en klik op Deploy.';

  @override
  String get alertsCopyFlow => 'Flow kopiëren';

  @override
  String get alertsFlowCopied => 'Flow gekopieerd';

  @override
  String alertsNoNodeRed(Object host) {
    return 'Alarmen hebben Node-RED op de hub nodig, en niets antwoordt op poort 1880 van $host. Op een SMLIGHT SMHUB installeer je het onder Apps.';
  }

  @override
  String get alertsHubFailed => 'Zigbee2MQTT nam ZigDash Engine niet aan';

  @override
  String get alertsRecent => 'Recente alarmen';

  @override
  String get alertsRecentNone => 'Nog niets';

  @override
  String get alertsYourAlerts => 'Je alarmen';

  @override
  String get alertsAdd => 'Alarm toevoegen';

  @override
  String get alertsNotificationsOnThisPhone => 'Meldingen op deze telefoon';

  @override
  String get alertsNoGoogle =>
      'Deze telefoon heeft geen Google-diensten, dus ZigDash kan hier geen pushes ontvangen.';

  @override
  String get alertsSendTest => 'Testmelding sturen';

  @override
  String get alertsTestSent => 'Test verstuurd. Hij zou nu moeten aankomen.';

  @override
  String alertsTestFailed(Object status) {
    return 'De hub kon hem niet sturen ($status)';
  }

  @override
  String get alertsTestTimedOut =>
      'Geen antwoord van de hub. Draait de alarmflow?';

  @override
  String get alertsNotConnected => 'Niet verbonden met de hub';

  @override
  String get alertsTurnOff => 'Alarmen uitzetten';

  @override
  String get alertsTurnOffBody =>
      'Alarmen stoppen voor elke telefoon van dit huis.';

  @override
  String get alertKindLeak => 'Lek';

  @override
  String get alertKindSmoke => 'Rook';

  @override
  String get alertKindOpened => 'Deur of raam geopend';

  @override
  String get alertKindBattery => 'Batterij bijna leeg';

  @override
  String get alertsEditTitle => 'Alarm';

  @override
  String get alertsKind => 'Wat';

  @override
  String get alertsDevices => 'Apparaten';

  @override
  String get alertsNoDevicesForKind => 'Geen apparaat van dit huis meldt dat.';

  @override
  String get alertsHours => 'Alleen tussen';

  @override
  String get alertsHoursAny => 'Altijd';

  @override
  String get alertsHoursFrom => 'Van';

  @override
  String get alertsHoursTo => 'Tot';

  @override
  String get alertsThreshold => 'Batterij onder';

  @override
  String get alertsDelete => 'Alarm verwijderen';

  @override
  String get alertsNotifyMe => 'Waarschuw me…';

  @override
  String get alertsWhatLeaves =>
      'Alarmen naar ZigDash zijn end-to-end versleuteld: Googles pushdienst vervoert ze maar kan ze niet lezen. Verder verlaat niets je hub.';

  @override
  String get alertsRestricted =>
      'Android kan ZigDash op de achtergrond stoppen, waardoor meldingen laat of niet aankomen. Sta uitvoeren op de achtergrond toe in de Android-instellingen (op Samsung: Batterij › Apps die nooit slapen).';

  @override
  String get alertsOpenSettings => 'Android-instellingen openen';

  @override
  String get alertsOff => 'Uit';

  @override
  String get alertsSuggested => 'Voorgestelde alarmen';

  @override
  String alertsSuggestedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten',
      one: '1 apparaat',
    );
    return '$_temp0';
  }

  @override
  String get alertsTurnOn => 'Aanzetten';

  @override
  String get alertsShare => 'Alarmen delen';

  @override
  String get alertsShareBody =>
      'Iedereen met deze link krijgt de alarmen van dit huis in de ntfy-app, zonder ZigDash. De alarmtekst gaat onversleuteld via ntfy.sh.';

  @override
  String get alertsShareLink => 'Link';

  @override
  String get alertsShareNewLink => 'Nieuwe link';

  @override
  String get alertsShareCopied => 'Link gekopieerd';

  @override
  String get alertsShareOff => 'Stoppen met delen';

  @override
  String get alertsGetWithNtfy => 'Meldingen krijgen via ntfy';

  @override
  String get alertsPushover => 'Pushover';

  @override
  String get alertsPushoverBody =>
      'Rook-, lekkage- en koolmonoxidemeldingen herhalen tot ze worden bevestigd. Vereist een Pushover-account (\$4,99 eenmalig na proefperiode); de sleutels blijven op je broker.';

  @override
  String get alertsPushoverUser => 'Gebruikerssleutel';

  @override
  String get alertsPushoverToken => 'App-token';

  @override
  String get alertsHideNames => 'Apparaatnamen verbergen';

  @override
  String get alertsNtfyServer => 'ntfy-server';

  @override
  String get wallSheetTitle => 'Wandweergave';

  @override
  String get wallSheetSubtitle => 'Voor een tablet aan de muur.';

  @override
  String get wallKeepOn => 'Scherm aan houden en balken verbergen';

  @override
  String get wallKeepOnSubtitle =>
      'Ze komen terug bij een aanraking en verdwijnen na 10 seconden weer.';

  @override
  String get wallFullscreen => 'Volledig scherm';

  @override
  String get wallFullscreenSubtitle =>
      'Verbergt ook de status- en navigatiebalk van Android.';

  @override
  String get wallDimAfter => 'Dimmen na';

  @override
  String get wallDimOff => 'Uit';

  @override
  String get wallIdleTitle => 'Als niemand het aanraakt';

  @override
  String get wallIdleAfter => 'Na';

  @override
  String get wallIdleNever => 'Nooit';

  @override
  String get wallIdleShow => 'Tonen';

  @override
  String get wallIdleShowDim => 'Gedimd';

  @override
  String get wallIdleShowClock => 'Klok';

  @override
  String get wallIdleShowBlack => 'Zwart';

  @override
  String get wallIdleShowReadings => 'Metingen';

  @override
  String get proBadge => 'Pro';

  @override
  String get wallIdleReadingsNone =>
      'Dit dashboard heeft nog geen metingen. Voeg eerst een meting- of sensortegel toe.';

  @override
  String wallIdleReadingsPick(int count) {
    return 'Metingen op de klok (maximaal $count)';
  }

  @override
  String get wallProNote =>
      'Metingen op de klok, wekken bij beweging, het nachtschema en alarmen horen bij ZigDash Pro, een eenmalige aankoop.';

  @override
  String get wallAlarmLeak => 'Waterlek';

  @override
  String get wallAlarmSmoke => 'Rook';

  @override
  String get wallAlarmGas => 'Gas';

  @override
  String get wallAlarmCo => 'Koolmonoxide';

  @override
  String get wallAlarmOk => 'OK';

  @override
  String get wallMotionTitle => 'Wekken bij beweging';

  @override
  String get wallMotionSubtitle =>
      'Een sensor die iemand ziet, wekt het scherm.';

  @override
  String get wallMotionNone =>
      'Geen bewegings-, aanwezigheids- of deursensoren in dit huis.';

  @override
  String get wallAlarmsTitle => 'Alarmen vullen het scherm';

  @override
  String get wallAlarmsSubtitle =>
      'Een lek, rook, gas of koolmonoxide vult het scherm tot iemand op OK tikt. Alleen zolang ZigDash open is op deze tablet; meldingen bereiken telefoons overal.';

  @override
  String get wallAlarmSound => 'Geluid afspelen';

  @override
  String get wallNightTitle => 'Nacht';

  @override
  String get wallNightSubtitle =>
      'Zwart tussen deze tijden. Beweging wekt het alleen gedimd; alarmen altijd volledig.';

  @override
  String get wallNightFrom => 'Van';

  @override
  String get wallNightTo => 'tot';

  @override
  String wallDimMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String get kioskLock => 'Kioskvergrendeling';

  @override
  String get kioskLockSubtitle =>
      'Alleen de dashboards van dit huis en hun bediening blijven bereikbaar. Houd de titel ingedrukt om te stoppen.';

  @override
  String get kioskPin => 'Pincode';

  @override
  String get kioskPinSet => 'Instellen';

  @override
  String get kioskPinNotSet => 'Niet ingesteld';

  @override
  String get kioskPinChange => 'Wijzigen';

  @override
  String get kioskPinRemove => 'Verwijderen';

  @override
  String get kioskPinSetTitle => 'Pincode instellen';

  @override
  String get kioskPinEnterTitle => 'Pincode invoeren';

  @override
  String get kioskPinHint => '4 cijfers';

  @override
  String get kioskPinConfirmHint => 'Nog eens';

  @override
  String get kioskPinMismatch => 'De twee pincodes verschillen.';

  @override
  String get kioskPinWrong => 'Verkeerde pincode.';

  @override
  String get kioskPinForgot => 'Pincode vergeten?';

  @override
  String get kioskPinForgotBody =>
      'Een vergeten pincode kun je alleen herstellen door de gegevens van ZigDash te wissen in de Android-instellingen, wat dit huis verwijdert tenzij je een back-up hebt. Exporteer er een voordat je een pincode instelt.';

  @override
  String get kioskExportBackup => 'Back-up exporteren';

  @override
  String get kioskOsPin => 'ZigDash ook vastzetten in Android';

  @override
  String get kioskOsPinSubtitle =>
      'Android blokkeert Home en recente apps tot ZigDash wordt losgemaakt. Een tablet zonder vergrendelscherm maakt het los met een gebaar, dus dit is niet de vergrendeling.';

  @override
  String get kioskOn => 'Kiosk aan. Houd de titel ingedrukt om te stoppen.';

  @override
  String get kioskLeaveTitle => 'Kiosk verlaten?';

  @override
  String get kioskLeave => 'Verlaten';

  @override
  String get kioskStay => 'Blijven';

  @override
  String get a11yKioskLeave => 'Ingedrukt houden om de kiosk te verlaten';

  @override
  String get historyTitle => 'Geschiedenis';

  @override
  String get historyRangeDay => '24 uur';

  @override
  String get historyRangeWeek => '7 dagen';

  @override
  String get historyRangeMonth => '30 dagen';

  @override
  String get historySetupTitle => 'Geschiedenis opnemen op je hub';

  @override
  String get historySetupBody =>
      'ZigDash heeft geen server, dus ZigDash Engine op je hub legt elke 15 minuten de waarden van je dashboards vast. Het bewaart 30 dagen, op je eigen broker.';

  @override
  String get historySetupAction => 'Instellen op de hub';

  @override
  String get historyInstalled =>
      'Opname loopt. De eerste waarden verschijnen binnen 15 minuten.';

  @override
  String historyNoNodeRed(String host) {
    return 'Geschiedenis heeft Node-RED op de hub nodig, en op poort 1880 van $host antwoordt niets. Op een SMLIGHT SMHUB installeer je het onder Apps.';
  }

  @override
  String historyRecordingSince(String date) {
    return 'Opgenomen sinds $date';
  }

  @override
  String get historyEmpty =>
      'Nog geen waarden. De recorder slaat elke 15 minuten op.';

  @override
  String get historyRecorderOffline =>
      'De recorder op de hub antwoordt niet, dus recente waarden kunnen ontbreken.';

  @override
  String get historyLocked =>
      'Langere geschiedenis hoort bij ZigDash Pro, een eenmalige aankoop.';

  @override
  String get historyUnlock => 'Ontgrendelen';

  @override
  String get proTitle => 'ZigDash Pro';

  @override
  String get proAbout =>
      'Onbeperkte automatiseringen, langere geschiedenis en extra\'s voor de wandtablet. Steunt het opensourceproject.';

  @override
  String get proUnlocked => 'Ontgrendeld. Bedankt dat je ZigDash steunt.';

  @override
  String get proScreenIntro =>
      'ZigDash is gratis en open source, gemaakt door één persoon in de vrije tijd. Pro is een eenmalige aankoop die het project draaiende houdt.';

  @override
  String get proWhatYouGet => 'Wat je krijgt';

  @override
  String get proGetHistory =>
      'Geschiedenis van 7 en 30 dagen, niet alleen van vandaag';

  @override
  String get proGetWall =>
      'Wandtablet: metingen op de klok, wakker worden bij beweging, een nachtschema en alarmen';

  @override
  String get proGetFuture =>
      'Elke Pro-functie die later komt, zonder extra kosten';

  @override
  String get proFreeTitle => 'Altijd gratis';

  @override
  String get proFreeBody =>
      'Instellen, dashboards, de bediening van elk apparaat, widgets, snelle-instellingentegels, meldingen, drie automatiseringen per huis en de wandtablet zelf blijven gratis. Niets wat vandaag gratis is, wordt betaald.';

  @override
  String get proBuy => 'Pro nemen';

  @override
  String proBuyPrice(String price) {
    return 'Pro nemen · $price';
  }

  @override
  String get proOnce =>
      'Eén betaling, geen abonnement. Gekocht op een andere telefoon met hetzelfde Google-account? Het wordt automatisch ontgrendeld.';

  @override
  String get proRestore => 'Aankoop herstellen';

  @override
  String get proRestored => 'Pro is ontgrendeld op deze telefoon.';

  @override
  String get proRestoreNone =>
      'Google Play heeft geen Pro-aankoop voor dit Google-account. Met een ander account gekocht? Wissel van account in de Play Store en probeer het opnieuw.';

  @override
  String get proRestoreFailed =>
      'Google Play was niet bereikbaar. Probeer het zo opnieuw.';

  @override
  String get proPending =>
      'Je betaling wacht in Google Play. Pro wordt ontgrendeld zodra die rond is.';

  @override
  String get proPlayCantSell =>
      'Google Play kan Pro nu niet verkopen op deze telefoon.';

  @override
  String get proPlayUnreachable => 'Google Play was niet bereikbaar.';

  @override
  String get historyNotRecorded =>
      'Alleen getallen die op een dashboard staan worden opgenomen. Voeg deze toe als tegel om de geschiedenis te starten.';

  @override
  String get historyRecordHere => 'Opnemen op dit apparaat';

  @override
  String get historyRecordHereHint =>
      'Kan ZigDash Engine niet op je hub? ZigDash kan vastleggen op een telefoon of tablet die open blijft, zoals een wandtablet. Elke telefoon van dit huis ziet de geschiedenis.';

  @override
  String get historyRecordingHere =>
      'Dit apparaat neemt de geschiedenis op zolang ZigDash open is. De eerste waarden verschijnen binnen 15 minuten.';

  @override
  String get wallRecordHistory => 'Geschiedenis opnemen op dit apparaat';

  @override
  String get wallRecordHistorySubtitle =>
      'Elke 15 minuten zolang ZigDash open is, voor elke telefoon van dit huis. Niet nodig als ZigDash Engine op je hub vastlegt.';

  @override
  String historyNeedsPassword(String host) {
    return 'Nog één stap: je broker vraagt om een login. Open Node-RED op $host:1880, dubbelklik op \"ZigDash history broker\", typ het MQTT-wachtwoord op het tabblad Security en klik op Deploy. ZigDash stuurt je wachtwoord nooit naar de hub.';
  }

  @override
  String get historyNotConnected =>
      'De opname meldt zich niet. Open Automatiseringen om ZigDash Engine op je hub te controleren.';

  @override
  String get historyPersistence =>
      'De geschiedenis staat op je broker. Draai je Mosquitto zelf, zorg dan dat de config \"persistence true\" bevat, anders gaat de geschiedenis verloren als de broker herstart.';

  @override
  String get haImportTitle => 'Importeren uit Home Assistant';

  @override
  String get haImportSettingsSubtitle => 'Namen en ruimtes uit Home Assistant';

  @override
  String get haImportIntro =>
      'Haal de namen en ruimtes op die je in Home Assistant hebt ingesteld. ZigDash leest ze één keer en bewaart verder niets uit Home Assistant.';

  @override
  String get haImportAddress => 'Adres van Home Assistant';

  @override
  String get haImportAddressHelp =>
      'Het adres waarmee je Home Assistant opent, zoals 192.168.1.20:8123';

  @override
  String get haImportToken => 'Langlevend toegangstoken';

  @override
  String get haImportTokenHelp =>
      'Open in Home Assistant je profiel, dan Beveiliging › Langlevende toegangstokens › Token aanmaken. Kopieer het en plak het hier. ZigDash gebruikt het één keer en bewaart het niet; daarna kun je het in Home Assistant verwijderen.';

  @override
  String get haImportRead => 'Lezen uit Home Assistant';

  @override
  String get haImportReading => 'Home Assistant lezen…';

  @override
  String get haImportApplying => 'Importeren…';

  @override
  String get haImportNoAddress =>
      'Typ het adres waarmee je Home Assistant opent.';

  @override
  String get haImportNoToken => 'Plak een langlevend toegangstoken.';

  @override
  String get haImportUnreachable =>
      'Niets antwoordde op dat adres. Controleer het, en of je telefoon op het thuisnetwerk zit. Het is het adres waarmee je Home Assistant in je browser opent, niet per se dat van je broker.';

  @override
  String get haImportNotHa =>
      'Er antwoordde iets op dat adres, maar het is geen Home Assistant.';

  @override
  String get haImportBadToken =>
      'Home Assistant weigerde dat token. Maak een nieuw aan en plak het opnieuw.';

  @override
  String get haImportCertificate =>
      'Je telefoon vertrouwt het certificaat van deze Home Assistant niet. Probeer het http://-adres op je thuisnetwerk.';

  @override
  String get haImportFailed =>
      'Home Assistant antwoordde, maar lezen mislukte. Probeer het opnieuw.';

  @override
  String get haImportNoDevices =>
      'ZigDash ziet de apparaten van dit huis nu niet. Maak verbinding met het huis en probeer het opnieuw.';

  @override
  String get haImportAutomations =>
      'Je automatiseringen blijven in Home Assistant en blijven werken.';

  @override
  String haImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten gevonden in Home Assistant',
      one: '1 apparaat gevonden in Home Assistant',
    );
    return '$_temp0';
  }

  @override
  String get haImportRenameNote =>
      'Tegels die nog de naam van hun apparaat hebben, krijgen de naam uit Home Assistant. Dashboards die je zelf maakte, blijven zoals ze zijn.';

  @override
  String get haImportMakeDashboards =>
      'Ook dashboards maken van je verdiepingen en ruimtes';

  @override
  String get haImportOtherRooms => 'Andere ruimtes';

  @override
  String get haImportNoRoom => 'Geen ruimte';

  @override
  String get haImportApply => 'Importeren';

  @override
  String get haImportBack => 'Terug';

  @override
  String get haImportZhaOnly =>
      'Deze apparaten draaien op ZHA, de eigen Zigbee van Home Assistant, niet op Zigbee2MQTT. ZigDash kan ze dus niet tonen.';

  @override
  String get haImportNothing =>
      'Geen van de Zigbee2MQTT-apparaten van dit huis staat in Home Assistant.';

  @override
  String haImportDone(int renamed, int dashboards) {
    return 'Klaar. Hernoemde tegels: $renamed. Toegevoegde dashboards: $dashboards.';
  }

  @override
  String get haImportOpen => 'Dashboards openen';

  @override
  String get haImportOfferTitle =>
      'Namen en ruimtes uit Home Assistant overnemen?';

  @override
  String get haImportOfferBody =>
      'Home Assistant staat op je netwerk. ZigDash kan je tegels een naam geven en een dashboard per verdieping en ruimte toevoegen, zoals je ze daar hebt ingesteld.';

  @override
  String get haImportOfferBodyZha =>
      'ZigDash kan je tegels een naam geven en een dashboard per verdieping en ruimte toevoegen, met de namen en ruimtes van je apparaten in Home Assistant, ook die uit ZHA.';

  @override
  String get haImportNoZ2mDevices =>
      'Zigbee2MQTT heeft nog geen apparaten. Koppel je apparaten daar eerst en open dan Importeren uit Home Assistant in de instellingen van dit huis.';

  @override
  String get haImportOfferLater => 'Niet nu';

  @override
  String get haImportOfferGo => 'Importeren';

  @override
  String get haImportSignIn => 'Inloggen met Home Assistant';

  @override
  String get haImportSignInHelp =>
      'De login van Home Assistant opent in je browser. ZigDash ziet je wachtwoord nooit en logt na het lezen weer uit.';

  @override
  String get haImportOrToken => 'Of gebruik een langlevend toegangstoken';

  @override
  String get haImportReadToken => 'Lezen met token';

  @override
  String get haImportSignInRefused =>
      'Home Assistant accepteerde de login niet. Dat gebeurt als Home Assistant geen internettoegang heeft. Gebruik hieronder een langlevend toegangstoken.';

  @override
  String get haImportSignInUnfinished =>
      'Het inloggen is niet afgerond. Als de pagina niet openging, controleer dan het adres: het is het adres waarmee je Home Assistant in je browser opent, niet per se dat van je broker. Of gebruik hieronder een langlevend token.';

  @override
  String get setupIsolatedHint =>
      'Je telefoon ziet bijna niets anders op deze wifi. Hij zit misschien op een gastnetwerk, of de router houdt apparaten gescheiden (vaak client- of AP-isolatie genoemd). Verbind met je hoofdwifi of zet dat uit, en probeer het opnieuw.';

  @override
  String get setupAuthTrust =>
      'Je login blijft op deze telefoon en gaat alleen naar je eigen broker. ZigDash heeft geen server en geen account, en elke MQTT-app logt zo in. Het veiligst: een aparte MQTT-gebruiker alleen voor ZigDash, die je altijd kunt verwijderen.';

  @override
  String get setupAuthWhatKept => 'Wat ZigDash bewaart';

  @override
  String get setupAuthDemoFirst => 'Eerst de demo proberen';

  @override
  String get automationsTitle => 'Automatiseringen';

  @override
  String get engineRunningOnHub => 'Draait op de hub';

  @override
  String get engineChecking => 'Hub controleren…';

  @override
  String get engineAwayNoHubTitle => 'Je hub is nu niet bereikbaar';

  @override
  String get engineAwayNoHubBody =>
      'Je bent weg en je hub is niet verbonden met de toegang op afstand van ZigDash, of het internet is weg. Je automatiseringen blijven op de hub draaien.';

  @override
  String get engineDemoHub => 'Automatiseringen draaien op je eigen hub.';

  @override
  String get engineAwayReinstallAtHome =>
      'Je kunt de Engine opnieuw installeren als je thuis bent.';

  @override
  String get engineNoConnection =>
      'ZigDash bereikt de broker van dit huis nu niet. Automatiseringen stel je thuis in, met verbinding.';

  @override
  String get engineCheckNoBrokerTitle =>
      'De broker van je hub is niet bereikbaar';

  @override
  String get engineCheckNoBrokerBody =>
      'ZigDash kan geen verbinding maken met je broker. Zit je op je wifi thuis? Buitenshuis hebben automatiseringen bediening op afstand nodig.';

  @override
  String get engineCheckNoZ2mTitle => 'Zigbee2MQTT antwoordt niet';

  @override
  String engineCheckNoZ2mBody(String base) {
    return 'ZigDash is verbonden met je broker, maar hoort niets van Zigbee2MQTT op \"$base\". Controleer of Zigbee2MQTT draait en deze broker gebruikt, en herstart het dan.';
  }

  @override
  String get engineCheckNoExtensionsTitle =>
      'Zigbee2MQTT antwoordde niet volledig';

  @override
  String get engineCheckNoExtensionsBody =>
      'Herstart Zigbee2MQTT en probeer het opnieuw. Gebeurt het weer, werk Zigbee2MQTT dan bij.';

  @override
  String get engineCheckNoAnswerTitle => 'Je hub antwoordde niet';

  @override
  String get engineCheckNoAnswerBody =>
      'Herstart Zigbee2MQTT en probeer het opnieuw.';

  @override
  String get engineCheckBrokerSettings => 'Brokerinstellingen';

  @override
  String get engineRestarting =>
      'Zigbee2MQTT herstart… Je apparaten zijn over ongeveer 30 seconden terug.';

  @override
  String get engineInstalling => 'Installeren op de hub…';

  @override
  String get engineTooOldTitle => 'Zigbee2MQTT moet worden bijgewerkt';

  @override
  String engineTooOldBody(Object version) {
    return 'Je Zigbee2MQTT is versie $version. Automatiseringen hebben 2.4 of nieuwer nodig. Werk Zigbee2MQTT op de hub bij en kom dan hier terug.';
  }

  @override
  String get engineInstall => 'Installeren op de hub';

  @override
  String get engineDeclinedTitle => 'Geen automatiseringen op deze hub';

  @override
  String get engineDeclinedBody =>
      'Zigbee2MQTT op je hub staat geen uitbreidingen toe, dus niets kan je regels uitvoeren als je telefoon weg is. Scènes, meldingen en het dashboard werken als voorheen.';

  @override
  String get engineAllowAfterAll => 'Uitbreidingen toch toestaan';

  @override
  String get engineConsentTitle => 'Zigbee2MQTT moet één instelling wijzigen';

  @override
  String get engineConsentBody =>
      'Je Zigbee2MQTT blokkeert uitbreidingen zoals ZigDash Engine, zoals nieuwe installaties doen. Om automatiseringen op de hub te draaien zou ZigDash „Externe JavaScript toestaan” in Zigbee2MQTT aanzetten en het herstarten.';

  @override
  String get engineConsentOutage =>
      'Zigbee2MQTT herstart één keer. Lampen en sensoren zijn ongeveer 30 seconden onbereikbaar.';

  @override
  String get engineConsentOpen =>
      'ZigDash Engine is open source. Je kunt het lezen op de Zigbee2MQTT-pagina onder Extensies.';

  @override
  String get engineConsentUndo =>
      'Je kunt de instelling later weer uitzetten. Dan stoppen de automatiseringen.';

  @override
  String get engineConsentYes => 'Instelling wijzigen en herstarten';

  @override
  String get engineConsentNo => 'Niet nu';

  @override
  String get automationsPausedTitle => 'Automatiseringen gepauzeerd';

  @override
  String get automationsPausedBody =>
      'Je hub heeft zich al meer dan een minuut niet gemeld, dus geen automatisering kan draaien tot hij dat weer doet. Je regels blijven bewaard.';

  @override
  String get engineReinstall => 'Opnieuw installeren op de hub';

  @override
  String get engineStoppedTitle =>
      'Automatiseringen gepauzeerd: ZigDash Engine is zelf gestopt';

  @override
  String get engineStoppedBody =>
      'Hij liep drie keer binnen een uur tegen fouten aan en schakelde zich uit zodat Zigbee2MQTT blijft draaien. Je regels blijven bewaard.';

  @override
  String get engineStartAgain => 'Opnieuw starten';

  @override
  String get engineReportProblem => 'Probleem melden';

  @override
  String get engineRunningTitle => 'Je hub is klaar voor automatiseringen';

  @override
  String engineRunningBody(Object count) {
    return 'Regels geladen op de hub: $count. Automatiseringen maken komt in de volgende stap van deze versie.';
  }

  @override
  String get engineClockOff =>
      'De klok van je hub loopt meer dan vijf minuten verkeerd. Tijdgebonden automatiseringen draaien op het verkeerde moment tot dat is opgelost.';

  @override
  String engineRulesUnknown(Object count) {
    return 'Regels die ZigDash Engine op je hub nog niet kan uitvoeren: $count. Installeer het opnieuw om het bij te werken.';
  }

  @override
  String engineInstallRefused(Object error) {
    return 'Zigbee2MQTT weigerde ZigDash Engine: $error';
  }

  @override
  String get engineInstallNoAnswer =>
      'Zigbee2MQTT antwoordde niet. Controleer of het huis verbonden is en probeer opnieuw.';

  @override
  String get engineConsentFailed =>
      'Zigbee2MQTT nam de wijziging niet over of kwam niet terug. Controleer je hub en probeer opnieuw.';

  @override
  String get autoValMotion => 'beweging';

  @override
  String get autoValNoMotion => 'geen beweging';

  @override
  String get autoValClosed => 'dicht';

  @override
  String get autoValOpened => 'open';

  @override
  String get autoValLeak => 'lek';

  @override
  String get autoValDry => 'droog';

  @override
  String get autoValSmoke => 'rook';

  @override
  String get autoValNoSmoke => 'geen rook';

  @override
  String get autoValOn => 'aan';

  @override
  String get autoValOff => 'uit';

  @override
  String get autoValToggle => 'omschakelen';

  @override
  String get autoValOpen => 'openen';

  @override
  String get autoValClose => 'sluiten';

  @override
  String get autoValStop => 'stoppen';

  @override
  String autoWhenAbove(Object device, Object property, Object value) {
    return 'Als $device: $property boven $value';
  }

  @override
  String autoWhenBelow(Object device, Object property, Object value) {
    return 'Als $device: $property onder $value';
  }

  @override
  String autoWhenDevice(Object device, Object what) {
    return 'Als $device: $what';
  }

  @override
  String autoAtTime(Object time) {
    return 'Om $time';
  }

  @override
  String get autoSunrise => 'zonsopkomst';

  @override
  String get autoSunset => 'zonsondergang';

  @override
  String autoAfterSun(Object minutes, Object sun) {
    return '$minutes min na $sun';
  }

  @override
  String autoBeforeSun(Object minutes, Object sun) {
    return '$minutes min voor $sun';
  }

  @override
  String autoAtSun(Object sun) {
    return 'Bij $sun';
  }

  @override
  String get autoEveryDay => 'elke dag';

  @override
  String get autoWeekdays => 'doordeweeks';

  @override
  String get autoWeekends => 'in het weekend';

  @override
  String autoBetween(Object from, Object to) {
    return 'tussen $from en $to';
  }

  @override
  String autoDeviceIs(Object device, Object value) {
    return '$device is $value';
  }

  @override
  String autoRunScene(Object scene) {
    return '„$scene” uitvoeren';
  }

  @override
  String autoSetDevice(Object device, Object state) {
    return '$device: $state';
  }

  @override
  String autoOffAfter(Object action, Object minutes) {
    return '$action, na $minutes min weer uit';
  }

  @override
  String get autoErrPickTrigger => 'Kies een apparaat en wat het doet.';

  @override
  String get autoErrValue => 'Typ een getal voor de meting.';

  @override
  String get autoErrDays => 'Kies minstens één dag.';

  @override
  String get autoErrTown =>
      'Stel je plaats in voor zonsopkomst en zonsondergang.';

  @override
  String get autoErrPickAction => 'Kies wat er moet gebeuren.';

  @override
  String get autoErrEmptyScene => 'Die scène heeft niets te versturen.';

  @override
  String autoSceneTilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count acties van deze scène werken alleen vanaf deze telefoon thuis, niet vanuit Automatiseringen.',
      one:
          '1 actie van deze scène werkt alleen vanaf deze telefoon thuis, niet vanuit Automatiseringen.',
    );
    return '$_temp0';
  }

  @override
  String get autoErrNotConnected =>
      'ZigDash is niet verbonden met dit huis. Probeer het thuis opnieuw.';

  @override
  String get autoNewTitle => 'Nieuwe automatisering';

  @override
  String get autoEditTitle => 'Automatisering bewerken';

  @override
  String get autoName => 'Naam';

  @override
  String get autoNameHint => 'Wat het doet (optioneel)';

  @override
  String get autoWhen => 'Als';

  @override
  String get autoOnlyIf => 'Alleen als';

  @override
  String get autoThen => 'Dan';

  @override
  String get autoEnabled => 'Ingeschakeld';

  @override
  String get autoDelete => 'Automatisering verwijderen';

  @override
  String get autoSave => 'Opslaan';

  @override
  String get autoDeviceChanges => 'Een apparaat verandert';

  @override
  String get autoTimeComes => 'Een tijdstip komt';

  @override
  String get autoDevice => 'Apparaat';

  @override
  String get autoAbove => 'boven';

  @override
  String get autoBelow => 'onder';

  @override
  String get autoClockTime => 'Tijdstip';

  @override
  String get autoAt => 'Om';

  @override
  String get autoShift => 'Verschuiving in minuten (min is ervoor)';

  @override
  String get autoTownNone => 'Geen plaats ingesteld';

  @override
  String autoTownIs(Object town) {
    return 'Zontijden voor $town';
  }

  @override
  String get autoTownSet => 'Plaats instellen';

  @override
  String get autoTownChange => 'Plaats wijzigen';

  @override
  String get autoDays => 'Dagen';

  @override
  String get autoNoConditions => 'Geen voorwaarden. Draait elke keer.';

  @override
  String get autoAddHours => 'Tussen tijden';

  @override
  String get autoFrom => 'Van';

  @override
  String get autoTo => 'Tot';

  @override
  String get autoAddDeviceCondition => 'Een apparaat is…';

  @override
  String get autoRunASceneOption => 'Een scène uitvoeren';

  @override
  String get autoSetADevice => 'Een apparaat instellen';

  @override
  String get autoScene => 'Scène';

  @override
  String get autoTurnOffAgain => 'Weer uitzetten';

  @override
  String get autoStaysAsSet => 'Blijft zo';

  @override
  String autoOffAfterMinutes(Object minutes) {
    return '$minutes minuten erna';
  }

  @override
  String get autoTownSearch => 'Plaats';

  @override
  String get autoTownWhy =>
      'Alleen voor zonsopkomst en zonsondergang. Bewaard op je hub, nooit je locatie.';

  @override
  String get autoNewButton => 'Nieuwe automatisering';

  @override
  String get autoEmptyBody =>
      'Er draait nog niets. Tik op Nieuwe automatisering voor de eerste.';

  @override
  String autoOnlyIfList(Object list) {
    return 'alleen als $list';
  }

  @override
  String get autoEdit => 'Bewerken';

  @override
  String get autoNeverRan => 'nog nooit gedraaid';

  @override
  String autoRanAt(Object time) {
    return 'draaide $time';
  }

  @override
  String autoFreeCount(Object count, Object max) {
    return '$count van $max gratis automatiseringen';
  }

  @override
  String get autoRecentRuns => 'Laatste uitvoeringen';

  @override
  String get autoDeleted => '(verwijderd)';

  @override
  String autoCeilingTitle(Object count) {
    return '$count automatiseringen zijn gratis. Meer nodig?';
  }

  @override
  String get autoCeilingBody =>
      'ZigDash is gratis en open source, gemaakt door één persoon. Pro is een eenmalige aankoop: onbeperkte automatiseringen, geschiedenis van 7 en 30 dagen en de extra\'s voor wandtablets. Je automatiseringen blijven draaien, wat je ook kiest.';

  @override
  String get autoCeilingSeePro => 'Pro bekijken';

  @override
  String get engineRemove => 'Van de hub verwijderen';

  @override
  String get engineRemoveTitle => 'ZigDash Engine van de hub verwijderen?';

  @override
  String get engineRemoveBody =>
      'Automatiseringen stoppen. Je regels blijven op de hub, dus ZigDash Engine opnieuw installeren brengt ze terug.';

  @override
  String get autoNoTargets =>
      'Dit huis heeft nog geen lamp, stekker, schakelaar of rolluik om te bedienen.';

  @override
  String get proGetAutomations =>
      'Onbeperkte automatiseringen; drie per huis zijn gratis';

  @override
  String get proGetRemote =>
      'Bediening op afstand van overal, via de ZigDash-relay, zonder maandelijkse kosten';

  @override
  String get proRemoteFair =>
      'Toegang op afstand is inbegrepen zolang de ZigDash-relay draait, voor één huis, tot vijf telefoons en normaal huishoudelijk gebruik. Dit kan met aankondiging veranderen of stoppen.';

  @override
  String get autoDeleteConfirm =>
      'Deze automatisering verwijderen? Hij draait dan niet meer op je hub.';

  @override
  String get statusConnectedRelay => 'Verbonden · Onderweg via ZigDash';

  @override
  String get shareHomeTitle => 'Delen met een andere telefoon';

  @override
  String get shareHomeSubtitle =>
      'Voeg dit huis met één QR-code toe aan een andere telefoon';

  @override
  String get shareHomeIntro =>
      'Scan op de andere telefoon, thuis op dezelfde wifi, de code met de camera. ZigDash voegt dit huis toe met de inloggegevens en je dashboards.';

  @override
  String get shareHomeLoginWarning =>
      'De code bevat de broker-inlog van dit huis. Hij staat 2 minuten in beeld; laat hem alleen zien aan mensen die je vertrouwt.';

  @override
  String get shareHomeShow => 'Code tonen';

  @override
  String get shareHomeAtHome =>
      'Maak eerst thuis verbinding: delen werkt alleen op je thuisnetwerk.';

  @override
  String get shareHomeScanHint =>
      'Scan met de camera van de andere telefoon. De code verdwijnt na 2 minuten.';

  @override
  String get shareHomeHide => 'Code verbergen';

  @override
  String get shareHomeViaHa =>
      'Dit huis maakt verbinding via Home Assistant. Installeer ZigDash op de andere telefoon en log in met Home Assistant.';

  @override
  String get joinHomeTitle => 'Een gedeeld huis toevoegen';

  @override
  String get joinHomeInvalid =>
      'Deze code is geen ZigDash-uitnodiging, of hij is beschadigd.';

  @override
  String joinHomeAlready(String name) {
    return '$name staat al op deze telefoon.';
  }

  @override
  String get joinHomeOpen => 'Openen';

  @override
  String joinHomeAsk(String name) {
    return '$name aan deze telefoon toevoegen?';
  }

  @override
  String get joinHomeBody =>
      'ZigDash voegt het huis toe met dezelfde verbinding en inlog, en neemt de dashboards over van de andere telefoon. Houd deze telefoon op de wifi thuis.';

  @override
  String get joinHomeAdd => 'Huis toevoegen';

  @override
  String get joinHomeNoDashboards =>
      'Huis toegevoegd. De dashboards kwamen niet aan; je apparaten staan op het tabblad Apparaten.';

  @override
  String get remoteTitle => 'Bediening op afstand';

  @override
  String get remoteSettingsSubtitle => 'Bedien dit huis overal, met Pro';

  @override
  String get remoteIntroTitle => 'Bedien je huis overal';

  @override
  String get remoteIntroBody =>
      'Je hub houdt één verbinding met de relay van ZigDash. Onderweg bereikt deze telefoon je apparaten daarlangs. Alles wordt versleuteld op je hub en je telefoon, dus de relay kan je apparaten en wat ze doen niet lezen.';

  @override
  String get remoteNeedsEngine =>
      'Bediening op afstand draait in ZigDash Engine. Installeer het eerst onder Automatiseringen.';

  @override
  String get remoteSetUp => 'Bediening op afstand aanzetten';

  @override
  String get remoteNeedsPro => 'Bediening op afstand hoort bij Pro.';

  @override
  String get remoteNotAtHome => 'Zet dit thuis aan, verbonden met je broker.';

  @override
  String get remoteUnreachable =>
      'De relay van ZigDash antwoordde niet. Probeer het later opnieuw.';

  @override
  String get remoteRefused =>
      'De relay weigerde. Probeer opnieuw of meld een probleem.';

  @override
  String get remoteOnTitle => 'Bediening op afstand staat aan';

  @override
  String get remoteOnBody => 'Onderweg verbindt ZigDash vanzelf via de relay.';

  @override
  String get remoteHubOnline => 'Je hub is verbonden met de relay';

  @override
  String get remoteHubOffline => 'Je hub is niet verbonden met de relay';

  @override
  String get remoteTurnOff => 'Bediening op afstand uitzetten';

  @override
  String get remoteViaRelayNow => 'Deze telefoon is nu via de relay verbonden.';

  @override
  String get remotePhones => 'Telefoons met toegang op afstand';

  @override
  String get remoteThisPhone => 'Deze telefoon';

  @override
  String get remoteOtherPhone => 'Een andere telefoon';

  @override
  String remotePhoneAdded(Object date) {
    return 'Toegevoegd op $date';
  }

  @override
  String get remoteRemovePhone => 'Verwijderen';

  @override
  String get remoteRemovePhoneConfirm =>
      'Deze telefoon verwijderen? Hij kan dit huis dan niet meer op afstand bereiken.';

  @override
  String get remoteAddPhone => 'Telefoon toevoegen';

  @override
  String get remoteAddPhoneHint =>
      'Scan dit thuis met de camera van de andere telefoon. Die opent ZigDash en zet daar bediening op afstand aan. Toon het alleen aan je eigen telefoons.';

  @override
  String get remoteAddPhoneFailed =>
      'De relay gaf geen toegang voor nog een telefoon. Een huis kan er tot vijf hebben.';

  @override
  String get remoteBackupSave => 'Sleutelback-up opslaan';

  @override
  String get remoteBackupRestore => 'Herstellen uit een sleutelback-up';

  @override
  String get remoteBackupPassphrase => 'Wachtzin voor de back-up';

  @override
  String get remoteBackupPassphraseHint =>
      'Raak je deze telefoon kwijt, dan brengen de back-up en deze wachtzin bediening op afstand terug op een nieuwe. Minstens 8 tekens, en bewaar de wachtzin ergens anders dan het bestand.';

  @override
  String get remoteBackupPassphraseAsk =>
      'De wachtzin die je koos bij het opslaan.';

  @override
  String get remoteBackupPassphraseAgain => 'Wachtzin nogmaals';

  @override
  String get remoteBackupSaved => 'Sleutelback-up opgeslagen';

  @override
  String get remoteBackupWrong => 'Die wachtzin opent deze back-up niet.';

  @override
  String get remoteBackupWrongFile => 'Dat is geen sleutelback-up van ZigDash.';

  @override
  String get remotePlayOnly =>
      'Bediening op afstand zit voorlopig in de Google Play-versie van ZigDash.';

  @override
  String get remotePairTitle => 'Bediening op afstand toevoegen';

  @override
  String get remotePairBody =>
      'Welk huis is dit? ZigDash bewaart de toegang op afstand daarvoor.';

  @override
  String get remotePairNoHomes =>
      'Stel dit huis eerst in op deze telefoon, thuis. Scan de code dan opnieuw.';

  @override
  String get remotePairInvalid =>
      'Dit is geen code voor bediening op afstand van ZigDash, of hij is afgeknipt.';

  @override
  String remotePairDone(Object home) {
    return 'Bediening op afstand staat aan voor $home';
  }

  @override
  String get remoteReconnectHub => 'Hub opnieuw verbinden';

  @override
  String get remoteTurnOffConfirm =>
      'Deze telefoon stopt met bediening op afstand en je hub verbreekt de verbinding met de relay. Een sleutelback-up van deze telefoon werkt dan niet meer; andere telefoons houden hun toegang tot je ze verwijdert.';

  @override
  String remoteHomeId(Object id) {
    return 'Huis-ID $id';
  }

  @override
  String get alertsHintTitle => 'Meldingen op deze telefoon';

  @override
  String get alertsHintBody =>
      'Een lekkage, rook, koolmonoxide, een meetlimiet, een geopende deur of een bijna lege batterij kan een melding naar deze telefoon sturen, zelfs als ZigDash gesloten is.';

  @override
  String get alertsHintButton => 'Alarmen instellen';

  @override
  String get alertsHintNotNow => 'Niet nu';

  @override
  String get guidedNoZ2mBody =>
      'Hier antwoordt een MQTT-broker, maar Zigbee2MQTT stuurt er niets over. Controleer of Zigbee2MQTT gestart is en deze broker gebruikt, en of het basistopic overeenkomt met de instellingen. Staan je Zigbee-apparaten in ZHA van Home Assistant, dan kan ZigDash ze niet zien: het werkt met Zigbee2MQTT.';

  @override
  String devicesOtherBaseBody(String found, String current) {
    return 'Zigbee2MQTT staat op deze broker met basistopic ‘$found’, maar dit huis zoekt ‘$current’.';
  }

  @override
  String devicesUseBase(String found) {
    return '‘$found’ gebruiken';
  }

  @override
  String get devicesChangeConnection => 'Verbinding wijzigen';

  @override
  String get updateAvailableTitle => 'Er is een nieuwe versie van ZigDash';

  @override
  String get updateAvailableBody =>
      'Hij wordt gedownload terwijl je ZigDash blijft gebruiken.';

  @override
  String get updateAvailableButton => 'Bijwerken';

  @override
  String get updateDownloading => 'Update downloaden…';

  @override
  String get updateReadyTitle => 'Update gedownload';

  @override
  String get updateReadyButton => 'Opnieuw starten om af te ronden';

  @override
  String get nfcWriteTag => 'Naar NFC-tag schrijven';

  @override
  String get nfcHoldTitle => 'Houd een tag tegen je telefoon';

  @override
  String nfcHoldBody(String name) {
    return 'Houd een lege NFC-sticker tegen de achterkant van je telefoon. Erop tikken start later $name.';
  }

  @override
  String get nfcWrittenTitle => 'Tag klaar';

  @override
  String nfcWrittenBody(String name) {
    return 'Tik met je telefoon op deze tag om $name te starten. Het werkt ook als ZigDash dicht is.';
  }

  @override
  String get nfcFailedTitle => 'Tag kon niet worden geschreven';

  @override
  String get nfcReadonlyBody =>
      'Deze tag is vergrendeld en kan niet worden gewijzigd. Probeer een andere.';

  @override
  String get nfcTooSmallBody =>
      'Deze tag is te klein. Gebruik een NTAG213-sticker of groter.';

  @override
  String get nfcFailedBody =>
      'Houd de tag stil tegen de achterkant van de telefoon en probeer het opnieuw.';

  @override
  String get nfcOffTitle => 'NFC staat uit';

  @override
  String get nfcOffBody =>
      'Zet NFC aan in de Android-instellingen en probeer het opnieuw.';

  @override
  String get nfcNoneTitle => 'Geen NFC op deze telefoon';

  @override
  String get nfcNoneBody =>
      'Deze telefoon kan geen NFC-tags lezen of schrijven.';

  @override
  String get nfcWriteAnother => 'Nog een tag schrijven';

  @override
  String get nfcUnsupportedBody =>
      'Deze telefoon kan dit soort tag niet beschrijven (vaak MIFARE Classic). Gebruik een NTAG213-, 215- of 216-sticker.';

  @override
  String get nfcTagsTitle => 'NFC-tags';

  @override
  String get nfcTagsSubtitle =>
      'Tags die een scène starten of een apparaat schakelen';

  @override
  String get nfcTagsEmpty =>
      'Nog geen tags. Houd een scène-, lamp-, stekker- of rolluiktegel ingedrukt en kies Naar NFC-tag schrijven.';

  @override
  String get nfcTagRunsScene => 'Start de scène';

  @override
  String get nfcTagSwitches => 'Zet aan en uit';

  @override
  String nfcTagWritten(String when) {
    return 'geschreven $when';
  }

  @override
  String nfcTagLastTap(String when) {
    return 'laatst getikt $when';
  }

  @override
  String get nfcTagNeverTapped => 'nog niet gebruikt';

  @override
  String get nfcTagOffLabel => 'Uit';

  @override
  String get nfcTagRewrite => 'Opnieuw schrijven';

  @override
  String get nfcTagForget => 'Uit de lijst halen';

  @override
  String get nfcTagOffToast => 'Deze tag staat uit in ZigDash';

  @override
  String get nfcTagsNote =>
      'Een tag die uit staat doet niets op deze telefoon. Tags die vóór deze lijst zijn geschreven staan er niet in: schrijf ze één keer opnieuw.';

  @override
  String get nfcPopupHeader => 'ZigDash-tag';

  @override
  String get nfcPopupRunning => 'Bezig…';

  @override
  String get nfcPopupSwitching => 'Schakelen…';

  @override
  String get nfcPopupDone => 'Klaar';

  @override
  String get nfcPopupClosing => 'Sluit over 2 seconden';

  @override
  String get nfcPopupUnreachable =>
      'Deze telefoon bereikt het huis nu niet. Controleer de wifi of zet bediening op afstand aan.';

  @override
  String get nfcPopupOffBody =>
      'Er is niets geschakeld. Zet hem weer aan in de instellingen van het huis, onder NFC-tags.';

  @override
  String get nfcPopupOpenApp => 'ZigDash openen';

  @override
  String get hubBackupTitle => 'Hubback-up';

  @override
  String get hubBackupSettingsSubtitle =>
      'Een dagelijkse kopie van het netwerk en de apparaatnamen van Zigbee2MQTT';

  @override
  String get hubBackupIntro =>
      'ZigDash bewaart een kopie van de instellingen van Zigbee2MQTT, het Zigbee-netwerk en de apparaatnamen van je hub, zodat een gereset of gewiste hub zijn netwerk terugkrijgt. Elke dag dat je ZigDash thuis opent wordt een nieuwe kopie gemaakt, en de laatste 7 blijven op deze telefoon.';

  @override
  String get hubBackupNone => 'Nog geen back-up';

  @override
  String hubBackupLast(String when) {
    return 'Laatste back-up: $when';
  }

  @override
  String get hubBackupNow => 'Nu back-up maken';

  @override
  String get hubBackupMade => 'Back-up gemaakt.';

  @override
  String get hubBackupRefused =>
      'Zigbee2MQTT op deze hub kan geen back-ups maken.';

  @override
  String get hubBackupNoAnswer =>
      'Zigbee2MQTT antwoordde niet. Controleer of het draait en probeer het opnieuw.';

  @override
  String get hubBackupOffline =>
      'Dit huis is nu niet verbonden. Maak verbinding en probeer het opnieuw.';

  @override
  String get hubBackupAway =>
      'Back-ups worden thuis gemaakt: de relay draagt ze niet over.';

  @override
  String get hubBackupNoBroker =>
      'Dit huis verbindt via de webpagina van Zigbee2MQTT. Back-ups hebben de MQTT-broker nodig.';

  @override
  String get hubBackupKept => 'Bewaard op deze telefoon';

  @override
  String get hubBackupSaveCopy => 'Kopie opslaan';

  @override
  String get hubBackupSaved => 'Kopie opgeslagen.';

  @override
  String get hubBackupUnreadable =>
      'Deze back-up kan op deze telefoon niet worden geopend.';

  @override
  String get hubBackupRestoreNote =>
      'Terugzetten zet een back-up terug op de hub en start Zigbee2MQTT opnieuw. Kopie opslaan geeft je de eigen back-upzip van Zigbee2MQTT om ergens anders te bewaren.';

  @override
  String get hubBackupPrivate =>
      'Een back-up bevat de sleutel van je Zigbee-netwerk. Houd opgeslagen kopieën privé.';

  @override
  String get hubBackupRestore => 'Terugzetten';

  @override
  String get hubBackupRestoreTitle => 'Deze back-up terugzetten?';

  @override
  String hubBackupRestoreBody(String when) {
    return 'De instellingen van Zigbee2MQTT, het Zigbee-netwerk en de apparatenlijst gaan terug naar $when. Zigbee2MQTT start opnieuw, wat ongeveer een minuut duurt. Apparaten die na deze back-up zijn gekoppeld, moet je opnieuw koppelen.';
  }

  @override
  String get hubBackupRestoreExtensions =>
      'Om de back-up te schrijven voegt ZigDash een kleine eenmalige extensie toe aan Zigbee2MQTT. Staan extensies uit, dan zet het ze eerst aan, waardoor Zigbee2MQTT nog een keer opnieuw start.';

  @override
  String get hubBackupRestoreStageAllow =>
      'Extensies toestaan en Zigbee2MQTT opnieuw starten…';

  @override
  String get hubBackupRestoreStageSend => 'Back-up naar de hub sturen…';

  @override
  String get hubBackupRestoreStageRestart =>
      'Zigbee2MQTT start opnieuw op de back-up…';

  @override
  String get hubBackupRestored =>
      'Teruggezet. Zigbee2MQTT draait op de back-up.';

  @override
  String get hubBackupRestoreNotWritten =>
      'Het terugzetten is niet gelukt en er is niets veranderd op de hub. Probeer het opnieuw.';

  @override
  String get hubBackupRestoreRefused =>
      'Zigbee2MQTT nam de terugzet-extensie van ZigDash niet aan. Er is niets veranderd op de hub.';

  @override
  String get hubBackupRestoreNotBack =>
      'De back-up is geschreven, maar Zigbee2MQTT is niet opnieuw gestart. Start het op de hub opnieuw en controleer het daarna hier.';

  @override
  String get guideIntro => 'Laten we het samen vinden, stap voor stap.';

  @override
  String guideStep(int step, int total) {
    return 'Stap $step van $total';
  }

  @override
  String get guideNotHelped => 'Dat hielp niet';

  @override
  String get guideBack => 'Terug';

  @override
  String get guideSkipToHelp => 'Naar hulp';

  @override
  String get guideVpnTitle => 'Zet de VPN uit';

  @override
  String get guideIsolatedTitle => 'Verbind met je hoofd-wifi';

  @override
  String get guideHubTitle => 'Je hub is hier';

  @override
  String get guideWhichTitle =>
      'Wat open je om een Zigbee-apparaat toe te voegen?';

  @override
  String get guideWhichHa => 'Home Assistant';

  @override
  String get guideWhichZ2m => 'De pagina van Zigbee2MQTT';

  @override
  String get guideWhichSmlight => 'De pagina van mijn SMLIGHT-hub';

  @override
  String get guideWhichNothing => 'Nog niets';

  @override
  String get guideHaTitle => 'Log in bij Home Assistant';

  @override
  String get guideHaBody =>
      'ZigDash kan verbinden via Home Assistant met de login die je daar al gebruikt. Geen brokerwachtwoord nodig.';

  @override
  String get guideZhaTitle => 'Gebruik je ZHA?';

  @override
  String get guideRunningTitle => 'Draait Zigbee2MQTT?';

  @override
  String get guideNotYetTitle => 'Zet eerst Zigbee2MQTT op';

  @override
  String get guideZ2mPageTitle => 'Open de pagina van Zigbee2MQTT';

  @override
  String get guideZ2mPageBody =>
      'ZigDash vraagt Zigbee2MQTT waar de broker is. Typ het adres van de pagina zoals je browser het toont, bijvoorbeeld 192.168.1.20:8080.';

  @override
  String get guideWiderTitle => 'Zoek in het hele netwerk';

  @override
  String get guideWiderBody =>
      'ZigDash heeft gezocht tussen de adressen rond je telefoon. Mesh-wifi en grotere routers gebruiken er meer. Ze allemaal doorzoeken duurt ongeveer een minuut.';

  @override
  String get guideAddressTitle => 'Vul het adres zelf in';

  @override
  String get guideHelpTitle => 'We helpen je verder';

  @override
  String get guideHelpBody =>
      'Nog steeds niets? Stop hier niet. Vraag je AI-assistent met de samenvatting die ZigDash maakt, of vraag het ons: elk bericht krijgt antwoord.';

  @override
  String get loginGuideTitle => 'Geen MQTT-login? Maak er een';

  @override
  String get loginGuidePick => 'Waar draait je broker?';

  @override
  String get loginGuideHa1 =>
      'Open in Home Assistant je profiel (je naam onderaan de zijbalk) en zet de Geavanceerde modus aan.';

  @override
  String get loginGuideHa2 =>
      'Ga naar Instellingen › Personen, open het tabblad Gebruikers en tik op Gebruiker toevoegen.';

  @override
  String get loginGuideHa3 =>
      'Geef hem een naam, bijvoorbeeld zigdash, stel een wachtwoord in en maak hem aan. Hij hoeft geen beheerder te zijn.';

  @override
  String get loginGuideHa4 =>
      'Typ hier zijn gebruikersnaam (die onder Gebruikersnaam, in kleine letters, niet de weergavenaam) en zijn wachtwoord. De namen homeassistant en addons werken niet.';

  @override
  String get loginGuidePi1 =>
      'Zigbee2MQTT logt al in: zijn configuration.yaml heeft de gebruiker en het wachtwoord onder mqtt. Die kun je gebruiken.';

  @override
  String get loginGuidePi2 =>
      'Of maak een nieuwe gebruiker op de machine waar Mosquitto draait. Het vraagt het wachtwoord twee keer:';

  @override
  String get loginGuidePi3 => 'Herstart daarna Mosquitto:';

  @override
  String get loginGuidePi4 =>
      'In Docker voer je beide in de container uit, met het bestand dat mosquitto.conf onder password_file noemt:';

  @override
  String get loginGuideSmlight1 =>
      'Open de webpagina van de hub en ga naar Settings › MQTT.';

  @override
  String get loginGuideSmlight2 =>
      'Kopieer de gebruikersnaam en het wachtwoord die daar staan, of zet Allow Anonymous aan en sla op.';

  @override
  String get loginGuideSmlight3 =>
      'Met Allow Anonymous aan is geen login nodig:';

  @override
  String get loginTryAnonymous => 'Probeer zonder login';

  @override
  String get loginCopied => 'Gekopieerd';

  @override
  String shortcutNudge(Object name) {
    return 'Bedien $name zonder ZigDash te openen';
  }

  @override
  String get shortcutNudgeLater => 'Niet nu';

  @override
  String get shortcutNudgeTile => 'Snelle instellingen';

  @override
  String get shortcutNudgeWidget => 'Startscherm';

  @override
  String get haWhereAsk => 'Waar open je Home Assistant?';

  @override
  String get haWhereHome => 'Thuis';

  @override
  String get haWhereNabuCasa => 'Nabu Casa';

  @override
  String get haWhereDuckDns => 'DuckDNS';

  @override
  String get haWhereOwnDomain => 'Eigen domein / Cloudflare';

  @override
  String get haWhereHomeHelp =>
      'Thuis ziet het adres eruit als 192.168.1.20:8123. Je vindt het in Home Assistant onder Instellingen › Systeem › Netwerk, of in de Home Assistant-app onder Instellingen › Companion-app › je server. Deze telefoon moet op dezelfde wifi zitten.';

  @override
  String get haWhereNabuCasaHelp =>
      'Open in Home Assistant Instellingen › Home Assistant Cloud en kopieer het adres onder Externe toegang: https://….ui.nabu.casa. Het werkt overal.';

  @override
  String get haWhereDuckDnsHelp =>
      'De naam die je op duckdns.org koos, met de poort van Home Assistant: myhome.duckdns.org:8123. Het werkt overal.';

  @override
  String get haWhereOwnDomainHelp =>
      'Het adres waarmee je Home Assistant buiten de deur opent, zoals ha.example.com. Met een Cloudflare-tunnel is het de hostnaam die je in Cloudflare voor Home Assistant hebt ingesteld. Het werkt overal.';

  @override
  String get remoteNowTitle => 'Hoe deze telefoon thuis bereikt';

  @override
  String remoteNowHome(String address) {
    return 'Thuis, rechtstreeks met je broker op $address';
  }

  @override
  String remoteNowHomePage(String address) {
    return 'Thuis, via de Zigbee2MQTT-pagina op $address';
  }

  @override
  String remoteNowHomeHa(String address) {
    return 'Thuis, via Home Assistant op $address';
  }

  @override
  String remoteNowOwn(String address) {
    return 'Onderweg, via je eigen adres $address';
  }

  @override
  String get remoteNowRelay => 'Onderweg, via de relay van ZigDash';

  @override
  String get remoteNowOffline => 'Nu niet verbonden met je huis';

  @override
  String get remoteWaysTitle =>
      'Twee manieren om thuis te bereiken van onderweg';

  @override
  String get remoteWayOwnTitle => 'Je eigen adres';

  @override
  String remoteWayOwnSet(String address) {
    return 'Gratis. Ingesteld op $address.';
  }

  @override
  String get remoteWayOwnUnset =>
      'Gratis. Tailscale, een VPN of een doorgestuurde poort: voeg het adres toe aan de verbinding van dit huis.';

  @override
  String get remoteWayRelayBody =>
      'Via de versleutelde relay van ZigDash. Geen VPN, niets openzetten op je router. Onderdeel van Pro.';

  @override
  String get remoteStepsTitle => 'Wat ervoor nodig is';

  @override
  String get remoteStepEngine => 'ZigDash Engine op je hub (gratis)';

  @override
  String get remoteStepEngineInstall =>
      'Nog niet geïnstalleerd. Installeer het onder Automatiseringen.';

  @override
  String get remoteStepEngineTooOld =>
      'De Zigbee2MQTT van deze hub is hiervoor te oud. Werk eerst Zigbee2MQTT bij.';

  @override
  String get remoteStepEngineLater => 'Wordt gecontroleerd als je thuis bent';

  @override
  String get remoteStepEngineSeen =>
      'Geïnstalleerd toen deze telefoon je hub voor het laatst zag';

  @override
  String get remoteStepDone => 'Klaar';

  @override
  String get remoteStepProNeeded => 'Eén betaling, geen maandelijkse kosten';

  @override
  String get remoteStepOnLater => 'Zet het aan als je thuis bent';

  @override
  String remoteSeePro(String price) {
    return 'Pro bekijken · $price';
  }

  @override
  String get remoteUnfitHa =>
      'Dit huis wordt bereikt via Home Assistant. Onderweg werkt het wanneer je Home Assistant-adres werkt.';

  @override
  String get remoteUnfitZ2m =>
      'Dit huis wordt bereikt via de eigen pagina van Zigbee2MQTT. Bediening op afstand heeft een huis nodig dat met zijn broker is verbonden.';

  @override
  String proSale(int percent, String date) {
    return 'Actie: $percent% korting tot en met $date';
  }

  @override
  String proSaleNoEnd(int percent) {
    return 'Actie: $percent% korting';
  }

  @override
  String get proSaleEnded => 'De actie is afgelopen. Dit is nu de prijs.';

  @override
  String get saleCardRemote =>
      'ZigDash Pro: bedien je huis overal vandaan, en meer.';

  @override
  String get saleCardHomeAssistant =>
      'ZigDash Pro: langere geschiedenis, meer automatiseringen en meer.';

  @override
  String get historyOnTitle => 'Zie je huis over dagen';

  @override
  String get historyOnBody =>
      'Zet geschiedenis aan om temperaturen, verbruik en deuren over dagen en weken te zien, niet alleen nu. ZigDash Engine neemt op je hub op, ook als je telefoon uit staat.';

  @override
  String get historyOnTurnOn => 'Geschiedenis aanzetten';

  @override
  String get historyOnLater => 'Niet nu';

  @override
  String get historyOnWorking => 'Geschiedenis wordt aangezet…';

  @override
  String get historyOnConsentBody =>
      'ZigDash Engine neemt de geschiedenis op je hub op, dus het gaat door als je telefoon uit staat. Je Zigbee2MQTT blokkeert uitbreidingen, zoals nieuwe installaties: ZigDash zou \"Externe JavaScript toestaan\" aanzetten en het herstarten.';

  @override
  String get historyOnAllow => 'Toestaan en herstarten';

  @override
  String get historyOnBrokerBody =>
      'Geschiedenis loopt via je MQTT-broker. ZigDash bereikt dit huis via de pagina van Zigbee2MQTT, voeg dus eerst de broker toe.';

  @override
  String get historyOnAddBroker => 'Broker toevoegen';

  @override
  String get historyOnPhoneBody =>
      'Je hub kan ZigDash Engine niet draaien. Deze telefoon kan in plaats daarvan opnemen zolang ZigDash open is: het best op een wandtablet dat aan blijft.';

  @override
  String get historyOnPhone => 'Op deze telefoon opnemen';

  @override
  String get proTrialStartedTitle => 'Pro staat 14 dagen aan';

  @override
  String get proTrialOfferTitle => 'Probeer ZigDash Pro 14 dagen gratis';

  @override
  String get proTrialWhat =>
      'Geschiedenis van 7 en 30 dagen, de extra\'s voor de wandtablet en meer dan drie automatiseringen.';

  @override
  String get proTrialNoPayment => 'Geen betaling, niets verlengt zich.';

  @override
  String get proTrialStart => 'Proef starten';

  @override
  String get proTrialEndingTitle => 'Je Pro-proef eindigt over 2 dagen';

  @override
  String proTrialKeep(String price) {
    return 'Pro houden · $price';
  }

  @override
  String get proTrialUsedHistory => 'de week- en maandgeschiedenis';

  @override
  String get proTrialUsedWall => 'de wandtablet-extra\'s';

  @override
  String get proTrialUsedAutomation => 'meer dan drie automatiseringen';

  @override
  String proTrialYouUsed(String features) {
    return 'Je gebruikte $features.';
  }

  @override
  String get proTrialAfterEnd =>
      'Daarna blijft alles wat je instelde; de week- en maandweergave en nieuwe automatiseringen na de derde vragen Pro.';

  @override
  String proTrialDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Proef: nog $days dagen',
      one: 'Proef: nog 1 dag',
    );
    return '$_temp0';
  }

  @override
  String get proTrialEnded =>
      'Je proef is voorbij. Alles wat je instelde, is er nog.';

  @override
  String get engineSlimCard =>
      'Automatiseringen draaien op je hub met ZigDash Engine. ZigDash zet het daar zodra je je eerste opslaat.';

  @override
  String get engineAwayMakeAtHome =>
      'Maak automatiseringen thuis: ZigDash zet zijn Engine dan via je thuisnetwerk op je hub.';

  @override
  String get engineSheetSource => 'Bekijk de broncode op GitHub';

  @override
  String get engineSheetTitle => 'ZigDash Engine voert je automatiseringen uit';

  @override
  String get engineSheetBody =>
      'ZigDash Engine is één opensourcebestand dat ZigDash in de map van Zigbee2MQTT op je hub zet. Het voert daar je automatiseringen uit, ook met je telefoon uit. Verwijder het wanneer je wilt via het tabblad Automatiseringen.';

  @override
  String get engineSheetInstallSave => 'Installeren en opslaan';

  @override
  String get engineSheetSaveOnly => 'Opslaan zonder uitvoeren';

  @override
  String get engineSheetSave => 'Opslaan';

  @override
  String get engineSheetNoAnswer =>
      'Zigbee2MQTT op je hub antwoordde niet op tijd, dus ZigDash kan zijn Engine nu niet installeren. Sla nu op en installeer hem via het tabblad Automatiseringen zodra je hub antwoordt.';

  @override
  String get engineSheetSavedNotRunning =>
      'Je automatisering is opgeslagen. Hij draait zodra ZigDash Engine op je hub staat.';

  @override
  String get engineWaitingTitle =>
      'Eerder opgeslagen, wachten op ZigDash Engine';

  @override
  String get engineWaitingRun => 'Draait na installatie';

  @override
  String get engineWaitingPaused => 'Blijft gepauzeerd';

  @override
  String get autoNotRunTitle => 'Geen hiervan draait nog';

  @override
  String get autoNotRunBody =>
      'Draait niet: ZigDash Engine staat niet op je hub. Tot die tijd bewaart je MQTT-broker ze, en een broker zonder persistence verliest ze bij een herstart.';

  @override
  String get autoNotRunning => 'Draait niet';

  @override
  String get historyUsePhoneInstead => 'Deze telefoon gebruiken';

  @override
  String get chatTitle => 'Chat (bèta)';

  @override
  String get chatRowReady => 'Praat met je huis via Telegram';

  @override
  String get chatRowNoPro =>
      'Onderdeel van ZigDash Pro (niet in de proefperiode)';

  @override
  String get chatRowNoRemote => 'Zet eerst bediening op afstand aan';

  @override
  String get chatRowNoEngine => 'Heeft ZigDash Engine op je hub nodig';

  @override
  String get chatIntroTitle => 'Praat met je huis via Telegram';

  @override
  String get chatIntroBody =>
      'Stuur de ZigDash Home-bot op Telegram een bericht als \"staat de achterdeur open?\" of \"doe het rolluik in het kantoor dicht\", en je huis antwoordt. Hij leest wat je apparaten melden en hun geschiedenis; met Lezen en bedienen kan hij ook de lampen, rolluiken, schakelaars, stekkers en thermostaten schakelen die je kiest.';

  @override
  String get chatIntroNever =>
      'Hij opent, sluit of wijzigt nooit sloten, kranen of sirenes, en wijzigt nooit automatiseringen of instellingen: daarvoor zegt hij je ZigDash te openen.';

  @override
  String get chatIntroBeta =>
      'Gratis tijdens de bèta: tot 300 berichten per maand voor dit huis.';

  @override
  String get chatIntroWho =>
      'Wie de berichten leest: Telegram, dat ze doorgeeft; onze server in de EU, die het gesprek 24 uur bewaart; en Anthropic (Claude) in de VS, dat de antwoorden schrijft. Wat Chat over je huis leest, gaat dezelfde weg.';

  @override
  String get chatPolicy => 'Hoe Chat met je gegevens omgaat';

  @override
  String get chatLinkedTitle => 'Gekoppelde accounts';

  @override
  String get chatLinkedNone => 'Nog geen Telegram-account gekoppeld.';

  @override
  String get chatLinkedLoadFailed =>
      'De gekoppelde accounts konden niet worden geladen. Controleer de internetverbinding.';

  @override
  String chatLinkedLine(String scope, String when) {
    return '$scope · laatst gebruikt $when';
  }

  @override
  String chatLinkedNeverUsed(String scope) {
    return '$scope · nog niet gebruikt';
  }

  @override
  String get chatRemove => 'Verwijderen';

  @override
  String chatRemoveTitle(String name) {
    return '$name verwijderen?';
  }

  @override
  String get chatRemoveBody =>
      'Dit Telegram-account kan je huis dan niet meer bereiken, en het gesprek wordt verwijderd.';

  @override
  String get chatRemovedLater =>
      'Verwijderd. Je hub vergeet het zodra ZigDash de volgende keer thuis open is.';

  @override
  String get chatAuditTitle => 'Wat Chat deed';

  @override
  String get chatAuditShow => 'Tonen';

  @override
  String get chatAuditEmpty => 'Nog niets.';

  @override
  String get chatAuditFailed =>
      'Je hub antwoordde niet. Probeer het later opnieuw.';

  @override
  String chatAuditSent(String what) {
    return 'ingesteld: $what';
  }

  @override
  String get chatAuditNotSent => 'niet verzonden';

  @override
  String get chatLinkNew => 'Een Telegram-account koppelen';

  @override
  String get chatLinkAnother => 'Nog een Telegram-account koppelen';

  @override
  String get chatScopeRead => 'Lezen';

  @override
  String get chatScopeReadHelp => 'Beantwoordt vragen. Verandert niets.';

  @override
  String get chatScopeControl => 'Lezen en bedienen';

  @override
  String get chatScopeControlHelp =>
      'Schakelt ook de apparaten die je hieronder kiest.';

  @override
  String get chatControlsTitle => 'Wat Chat mag schakelen';

  @override
  String get chatControlsHelp =>
      'Eerst aan: lampen en rolluiken op je dashboards. Eerst uit: schakelaars en stekkers (die kunnen een kachel, boiler of pomp voeden), thermostaten, poorten en garagedeuren. Sloten, kranen en sirenes staan er nooit bij.';

  @override
  String get chatControlsEmpty => 'Nog geen apparaten om uit te kiezen.';

  @override
  String get chatKindLight => 'Lamp';

  @override
  String get chatKindCover => 'Rolluik';

  @override
  String get chatKindSwitch => 'Schakelaar of stekker';

  @override
  String get chatKindThermostat => 'Thermostaat';

  @override
  String get chatGateNote => 'poort of deur, eerst uit';

  @override
  String get chatAgeAndAccount =>
      'Iedereen koppelt een eigen Telegram-account, met een eigen bereik. Gekoppelde personen moeten 16 jaar of ouder zijn. Wie een gekoppeld Telegram-account gebruikt, kan doen wat het bereik toestaat. Zelfs Lezen laat zien of er iemand thuis is en welke deuren en ramen open staan.';

  @override
  String get chatEngineOld =>
      'ZigDash Engine op je hub wordt bijgewerkt naar de versie met Chat. Probeer het over een minuut opnieuw.';

  @override
  String get chatLinkButton => 'Telegram koppelen';

  @override
  String get chatLinkAway =>
      'Koppel thuis: ZigDash stelt dit via je thuisnetwerk in op je hub.';

  @override
  String get chatCodeTitle => 'Rond af in Telegram';

  @override
  String get chatCodeBody =>
      'Tik in Telegram op Starten bij de ZigDash Home-bot. Hij stuurt je een code van 4 cijfers: typ die hier binnen 10 minuten.';

  @override
  String get chatCodeHint => 'Code van 4 cijfers';

  @override
  String get chatCodeConfirm => 'Bevestigen';

  @override
  String get chatOpenTelegram => 'Telegram opnieuw openen';

  @override
  String get chatLinkedDone =>
      'Gekoppeld. Stuur de bot een bericht om het te proberen.';

  @override
  String get chatFailUnreachable =>
      'De servers van ZigDash waren niet bereikbaar. Controleer de internetverbinding en probeer het opnieuw.';

  @override
  String get chatFailLogin =>
      'De relay accepteerde de externe login van deze telefoon niet. Open Bediening op afstand en zet het uit en weer aan.';

  @override
  String get chatFailPurchase =>
      'Google Play bevestigt geen aankoop van ZigDash Pro voor dit huis.';

  @override
  String get chatFailTooMany =>
      'Te veel pogingen. Probeer het over een uur opnieuw.';

  @override
  String get chatFailExpired => 'De code is verlopen. Begin opnieuw.';

  @override
  String get chatFailWrongCode =>
      'Dat is niet de code van de bot. Controleer hem en probeer het opnieuw.';

  @override
  String get chatFailRefused => 'Dat lukte niet. Probeer het later opnieuw.';

  @override
  String get chatFailNotClaimed =>
      'De bot heeft de code nog niet gekregen. Open Telegram, tik op Starten bij de ZigDash Home-bot en typ dan de code die hij stuurt.';

  @override
  String chatFailWrongCodeLeft(int count) {
    return 'Dat is niet de code van de bot. Pogingen over: $count.';
  }

  @override
  String get founderCodeAsk => 'Heb je een oprichterscode?';

  @override
  String get founderCodeLabel => 'Oprichterscode';

  @override
  String get founderCodeUse => 'Code gebruiken';

  @override
  String get founderCodeAtHome =>
      'Voer hem thuis in, met ZigDash Engine op je hub: ZigDash zet bediening op afstand op via je thuisnetwerk.';

  @override
  String get founderCodeWrong =>
      'Dat is geen oprichterscode. Controleer hem en probeer opnieuw.';

  @override
  String get founderCodeUsed =>
      'Die code is al gebruikt. Elke code werkt één keer.';

  @override
  String get founderCodeDeadline =>
      'De datum om die code in te voeren is voorbij. Vraag meer tijd via Hulp krijgen.';

  @override
  String get founderCodeRevoked => 'Die code is ingetrokken.';

  @override
  String founderCodeDone(String date) {
    return 'Je oprichterspas is actief: bediening op afstand en Chat voor dit huis tot $date.';
  }

  @override
  String founderEndsOn(String date) {
    return 'Je oprichterspas loopt af op $date. Met ZigDash Pro houd je bediening op afstand en Chat, zonder iets opnieuw in te stellen.';
  }

  @override
  String get founderGetPro => 'Pro nemen';

  @override
  String founderEnded(String date) {
    return 'Je oprichterspas is afgelopen op $date. ZigDash Pro brengt bediening op afstand en Chat terug, zonder iets opnieuw in te stellen.';
  }

  @override
  String get founderEndedNoDate =>
      'Je oprichterspas is afgelopen. ZigDash Pro brengt bediening op afstand en Chat terug, zonder iets opnieuw in te stellen.';

  @override
  String get founderDeleted =>
      'De oprichterspas van dit huis is afgelopen en de bediening op afstand is verwijderd.';

  @override
  String get remoteRemoved =>
      'De bediening op afstand van dit huis is van de relay verwijderd.';

  @override
  String get founderSetUpWithPro => 'Instellen met Pro';

  @override
  String get founderUseProTitle => 'Je Pro-aankoop voor dit huis gebruiken?';

  @override
  String get founderUseProBody =>
      'Bediening op afstand en Chat van dit huis gaan over op je Pro-aankoop: dezelfde telefoons en Chat-koppelingen, niets opnieuw in te stellen. Eén aankoop dekt één huis.';

  @override
  String get founderUsePro => 'Pro voor dit huis gebruiken';

  @override
  String get founderUpgraded => 'Dit huis draait nu op je Pro-aankoop.';

  @override
  String get founderUpgradeTaken => 'Die aankoop hoort al bij een ander huis.';

  @override
  String get founderUpgradeFailed =>
      'Kon dit huis niet overzetten naar je Pro-aankoop. Probeer het later opnieuw.';

  @override
  String get remoteHubRefused => 'De relay weigerde de login van de hub';

  @override
  String get chatRowPassEnded =>
      'Oprichterspas afgelopen: koppelingen kun je nog verwijderen';

  @override
  String get chatFailPassEnded =>
      'De oprichterspas van dit huis is afgelopen, dus er kan geen nieuw Telegram-account worden gekoppeld.';

  @override
  String get gateChipClosed => 'Dicht';

  @override
  String get gateChipOpen => 'Open';

  @override
  String get gateChipOpening => 'Gaat open';

  @override
  String get gateChipNoSensor => 'Geen sensor';

  @override
  String get gateChipUnknown => 'Onbekend';

  @override
  String get gateChipNotPressed => 'Niet ingedrukt';

  @override
  String get gateChipCantReach => 'Poort niet bereikbaar';

  @override
  String get gateChipNotResponding => 'Reageert niet';

  @override
  String get gateChipUpdateApp => 'ZigDash bijwerken';

  @override
  String get gateChipChecking => 'Controleren…';

  @override
  String get gateActionOpen => 'Poort openen';

  @override
  String get gateActionHold => 'Ingedrukt houden';

  @override
  String get gateActionPressed => 'Ingedrukt';

  @override
  String get gateActionTryAgain => 'Opnieuw';

  @override
  String get gateActionPressing => 'Drukken…';

  @override
  String get gateWarnMayClose => 'Kan de poort stoppen of sluiten';

  @override
  String gateHoldSemantics(String warning) {
    return 'Lang indrukken om de poort te bedienen. $warning';
  }

  @override
  String get gateActionPress => 'Indrukken';

  @override
  String gatePressSemantics(String warning) {
    return 'Bedient de poort. $warning';
  }

  @override
  String get gateOneTap => 'Indrukken met één tik';

  @override
  String get gatePinWrong => 'Verkeerde pincode';

  @override
  String get gateSetupBack => 'Terug';

  @override
  String get gateSetupNext => 'Volgende';

  @override
  String get gateSetupDone => 'Klaar';

  @override
  String get gateSetupEnterPin => 'Voer de poortpincode in';

  @override
  String get gateSetupPinLabel => 'Pincode';

  @override
  String get gateSetupTestTitle => 'Test het relais';

  @override
  String get gateSetupTestBody =>
      'Maak eerst de draad van het relais los van de poortbesturing.';

  @override
  String get gateSetupTestButton => 'Draad is los: testen';

  @override
  String get gateSetupTestAgain => 'Opnieuw testen';

  @override
  String gateSetupTestWorks(String seconds) {
    return 'Werkt: na $seconds s vanzelf uit';
  }

  @override
  String get gateSetupTestDidNotEnd =>
      'Het relais beëindigde de druk niet zelf';

  @override
  String get gateSetupTestNoAnswer => 'Geen antwoord van het relais';

  @override
  String get gateSetupTestSettings =>
      'Het relais behield zijn stroominstellingen niet';

  @override
  String get gateSetupInputTitle => 'Twee keer drukken';

  @override
  String get gateSetupInputBody =>
      'Sluit de draad aan. Poort dicht, niemand in de buurt.';

  @override
  String get gateSetupPress => 'Drukken';

  @override
  String get gateSetupPressAgain => 'Nogmaals drukken';

  @override
  String gateSetupPressAgainIn(int seconds) {
    return 'Nogmaals drukken over $seconds s';
  }

  @override
  String get gateSetupPress1Done =>
      'Druk 1: ingedrukt. Druk nogmaals terwijl hij beweegt.';

  @override
  String get gateSetupAfterSecond => 'Na de tweede druk is de poort…';

  @override
  String get gateSetupStopped => 'Gestopt of teruggegaan';

  @override
  String get gateSetupKeptOpening => 'Verder opengegaan';

  @override
  String get gateSetupDidNotMove =>
      'Niet in beweging gekomen: controleer de bedrading';

  @override
  String get gateSetupFullyOpenBody =>
      'Wacht tot hij helemaal open is en druk dan nog één keer.';

  @override
  String get gateSetupAfterFullyOpen => 'Na die druk is de poort…';

  @override
  String get gateSetupStayedOpen => 'Open gebleven';

  @override
  String get gateSetupInputOpen => 'OPEN-ingang: één tik opent';

  @override
  String get gateSetupInputStep => 'Stap-voor-stap-ingang';

  @override
  String get gateSetupSensorTitle => 'Deursensor';

  @override
  String get gateSetupSensorBody => 'Wacht tot de poort helemaal dicht is.';

  @override
  String get gateSetupNoSensor => 'Geen sensor';

  @override
  String get gateSetupNoSensorStep => 'Elke druk vraagt 1 s vasthouden';

  @override
  String get gateSetupSensorWaiting => 'Wachten';

  @override
  String get gateSetupSensorReady => 'Klaar';

  @override
  String get gateSetupSaveFailed => 'Opslaan op de hub mislukt';

  @override
  String get gateSetupBlockersTitle => 'Voordat je begint';

  @override
  String get gateSetupCheckAgain => 'Opnieuw controleren';

  @override
  String get gateSetupBlockEngineOff => 'Zet de ZigDash Engine aan';

  @override
  String get gateSetupBlockNotHome => 'Verbind met de wifi van thuis';

  @override
  String get gateSetupBlockRule =>
      'Verwijder regels, schema\'s en automatisch sluiten die dit relais gebruiken';

  @override
  String get gateSetupBlockGroup => 'Haal dit relais uit zijn Zigbee-groepen';

  @override
  String get gateSetupErrExpired =>
      'Te lang geleden gedrukt: druk opnieuw twee keer';

  @override
  String get gateSetupErrNoAnswer => 'De hub antwoordde niet';

  @override
  String get gateSetupRewire =>
      'Controleer de bedrading en druk opnieuw twee keer.';

  @override
  String get gateSetupFullyOpenPress => 'Helemaal open: drukken';

  @override
  String get gateSetupSensorClosedButton => 'Helemaal dicht';

  @override
  String get gateSetupSensorCycle =>
      'Open en sluit hem nu met zijn eigen afstandsbediening.';

  @override
  String get gateSetupSensorClosedAgain => 'Weer dicht';

  @override
  String get gateSetupSensorMismatch =>
      'De sensor klopte niet. Sluit de poort helemaal en begin opnieuw.';

  @override
  String get gateSetupSensorNoReading => 'Nog geen waarde van de sensor';

  @override
  String get gateSetupErrPinExists =>
      'Dit huis heeft al een poortpincode: voer die in';

  @override
  String get gateSetupStartAgain => 'Opnieuw beginnen';

  @override
  String get gateSetupStillOpen =>
      'Nog opgeslagen als OPEN-ingang: probeer opnieuw';

  @override
  String get shortcutGateOpenApp => 'Open ZigDash om te drukken';

  @override
  String get shortcutGateJustPressed => 'Net ingedrukt';

  @override
  String get shortcutAppOnly => 'Alleen in de app';

  @override
  String get scenesGatesSkipped => 'Poorten blijven buiten scènes';

  @override
  String get controlGateRefused => 'Poorten open je via hun poorttegel';

  @override
  String get controlNotSent => 'Wijziging niet verzonden, probeer het opnieuw';

  @override
  String get panelFormGateTopic => 'Dit topic kan een poort schakelen';

  @override
  String get gateSetupEntry => 'Dit relais opent een poort';

  @override
  String get pairChipDevice => 'Apparaat';

  @override
  String get pairChipGate => 'Poort';

  @override
  String get gatePairSetUp => 'Instellen';

  @override
  String get gatePairSettingUp => 'Instellen…';

  @override
  String get gatePairAlreadyGate => 'Al een poort';

  @override
  String get gatePairNotRelay => 'Geen poortschakelaar';

  @override
  String get pairFailed => 'Koppelen mislukt';

  @override
  String get pairNothingJoined => 'Niets gekoppeld';

  @override
  String get gateDefaultName => 'Poort';

  @override
  String get gatePageSetup => 'Poort instellen';

  @override
  String get gatePageSettings => 'Poortinstellingen';

  @override
  String get gateNotifications => 'Poortalarmen';

  @override
  String get gateNotificationsSetUp => 'Alarmen instellen';

  @override
  String gateLastSeen(String age) {
    return 'Laatst gezien $age';
  }

  @override
  String get gateCauseHubOff => 'Hub staat uit';

  @override
  String get gateCauseHubOutdated => 'Hub moet worden bijgewerkt';

  @override
  String get gateCauseHubNotSetUp => 'Hub moet worden ingesteld';

  @override
  String get gateCauseSettingsMissing =>
      'Poortinstellingen ontbreken op de hub';

  @override
  String get gateSetupInputBodyAgain => 'Poort dicht, niemand in de buurt.';

  @override
  String get gateEngineTurnOn => 'Aanzetten';

  @override
  String get gateEngineUpdate => 'Bijwerken';

  @override
  String get gateChipAtHomeOnly => 'Alleen thuis';

  @override
  String get gateOpenAutomations => 'Automatiseringen openen';

  @override
  String get gateHistoryOpened => 'Geopend';

  @override
  String get gateHistoryLeftOpen => 'Bleef open staan';

  @override
  String gateHistoryMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get gateHistoryRemote => 'Afstandsbediening of poortknop';

  @override
  String get gateHistoryMayBeOpen => 'Poort misschien open';

  @override
  String gateHistoryNameAway(String name) {
    return '$name · onderweg';
  }

  @override
  String get gateHistoryAPhone => 'een telefoon';

  @override
  String get settingsPhoneName => 'Naam van deze telefoon';

  @override
  String alertGateOpened(String name, String by) {
    return '🚪 $name geopend door $by';
  }

  @override
  String alertGatePressed(String name, String by) {
    return '🚪 $name ingedrukt door $by';
  }

  @override
  String alertGateLeftOpen(String name) {
    return '🚪 $name staat open';
  }

  @override
  String get topBarAdd => 'Toevoegen';

  @override
  String get topBarManage => 'Beheren';

  @override
  String get addMenuScene => 'Scène toevoegen';

  @override
  String get addMenuAutomation => 'Automatisering toevoegen';

  @override
  String get addMenuShareHome => 'Dit huis delen';

  @override
  String get moreMenuExportImport => 'Exporteren en importeren';

  @override
  String get topBarCloseMenu => 'Menu sluiten';

  @override
  String get pairPressButton => 'Druk op de knop van het apparaat';

  @override
  String get pairJoining => 'Koppelen…';

  @override
  String get pairSearching => 'Zoeken…';

  @override
  String get pairAddToDashboard => 'Aan dashboard toevoegen';

  @override
  String get pairAdded => 'Toegevoegd';

  @override
  String get pairOnDashboard => 'Op een dashboard';

  @override
  String alertGateButtonBattery(String name) {
    return '🔋 De knop van $name heeft een nieuwe batterij nodig';
  }

  @override
  String get gateHistoryJustPressed => 'Niet ingedrukt: net al ingedrukt';

  @override
  String get gateHistoryTooLate => 'Niet ingedrukt: kwam te laat aan';

  @override
  String get gateHistoryTooMany => 'Niet ingedrukt: te vaak ingedrukt dit uur';

  @override
  String get gateButtonsTitle => 'Knoppen';

  @override
  String get gateButtonsNone => 'Geen';

  @override
  String gateButtonsCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n knoppen',
      one: '1 knop',
    );
    return '$_temp0';
  }

  @override
  String get gateButtonsAdd => 'Knop toevoegen';

  @override
  String get gateButtonsRemove => 'Verwijderen';

  @override
  String get gateButtonsPick => 'Welke knop?';

  @override
  String get gateButtonsPairFirst => 'Koppel eerst een SONOFF SNZB-01P-knop.';

  @override
  String get gateButtonsPressOnce => 'Druk één keer op de knop';

  @override
  String get gateButtonsAnyone => 'Wie hem heeft, kan de poort openen.';

  @override
  String get gateButtonsTest =>
      'Druk nu 3 keer vanaf de plek waar je hem gebruikt';

  @override
  String gateButtonsTestCount(int n) {
    return '$n van 3';
  }

  @override
  String get gateButtonsWorks => 'Werkt vanaf daar';

  @override
  String get gateButtonsHowTo =>
      'Een druk werkt als de afstandsbediening van de poort.';

  @override
  String get gateButtonsDone => 'Klaar';

  @override
  String get gateButtonsLater => 'Later';

  @override
  String get gateButtonsAtHome =>
      'Knoppen stel je thuis in, op de wifi van thuis.';

  @override
  String get gateButtonsNotSaved => 'Niet opgeslagen. Probeer het opnieuw.';

  @override
  String gatePeopleStopped(String gate) {
    return '$gate gaat niet meer open voor People.';
  }

  @override
  String gatePeopleWillStop(String gate) {
    return '$gate gaat daarna niet meer open voor People.';
  }

  @override
  String get peopleTitle => 'People';

  @override
  String get peopleCheckingBroker => 'Je broker controleren…';

  @override
  String get peopleBrokerNoAnswer =>
      'Je broker antwoordde niet. Probeer het thuis opnieuw.';

  @override
  String get peopleAgree => 'Akkoord';

  @override
  String get peopleNumber => 'Je mobiele nummer';

  @override
  String get peopleEmail => 'Je e-mailadres';

  @override
  String get peopleEmailCode => 'Code uit de e-mail';

  @override
  String get peopleBadEmail => 'Vul een e-mailadres in';

  @override
  String get peopleSendCode => 'Code versturen';

  @override
  String get peopleCodeAgain => 'Nieuwe code sturen';

  @override
  String get peopleCode => 'Code uit de sms';

  @override
  String get peopleSignIn => 'Inloggen';

  @override
  String get peopleBadNumber => 'Vul een Israëlisch mobiel nummer in (05…).';

  @override
  String get peopleTooMany => 'Te veel codes. Probeer het later opnieuw.';

  @override
  String get peopleSendDown =>
      'Codes kunnen nu niet worden verstuurd. Probeer het later opnieuw.';

  @override
  String get peopleWrongCode => 'Verkeerde code.';

  @override
  String get peopleDeviceTaken =>
      'Deze telefoon heeft een nieuwe code nodig. Stuur hem opnieuw.';

  @override
  String get peopleUnreachable =>
      'ZigDash is niet bereikbaar. Probeer het opnieuw.';

  @override
  String get peopleRefused => 'Dat lukte niet. Probeer het opnieuw.';

  @override
  String get peopleOwned => 'Dit huis heeft al een eigenaar.';

  @override
  String get peopleNotOffered =>
      'People wordt voorlopig door een installateur ingesteld.';

  @override
  String get peopleTurningOn => 'People aanzetten…';

  @override
  String get peopleHubNoAnswer =>
      'De hub antwoordde niet. Probeer het opnieuw.';

  @override
  String peopleAutoClose(String gate) {
    return 'Sluit $gate vanzelf?';
  }

  @override
  String get peopleYes => 'Ja';

  @override
  String get peopleNo => 'Nee';

  @override
  String get peopleEveryone => 'Is dit iedereen?';

  @override
  String get peopleEveryoneNone => 'Nog geen telefoon krijgt poortalarmen.';

  @override
  String get peopleEveryoneYes => 'Dat is iedereen';

  @override
  String get peopleTurnOff => 'People uitzetten?';

  @override
  String get peopleTurnOffYes => 'Uitzetten';

  @override
  String get peopleBrokerWarning =>
      'Je broker laat iedereen binnen. Zet een wachtwoord aan.';

  @override
  String get peopleWaiting => 'Deze telefoon wacht op goedkeuring.';

  @override
  String get peopleRevoked => 'Deze telefoon is verwijderd.';

  @override
  String peopleSignedInAs(String contact) {
    return 'Ingelogd als $contact';
  }

  @override
  String get peopleContinue => 'Doorgaan';

  @override
  String get peopleNotYou => 'Niet jij? Opnieuw inloggen';

  @override
  String get peopleDropLater => 'Server niet bereikt; wordt later afgerond';

  @override
  String get peopleInviteTitle => 'Uitnodiging';

  @override
  String get peopleInviteGone => 'Deze uitnodiging werkt niet meer';

  @override
  String get setupGateSignIn => 'Uitgenodigd voor een poort? Inloggen';

  @override
  String get peopleSignInNone =>
      'Er is hier geen poort met je gedeeld. Heb je een uitnodiging, open dan de link daarin.';

  @override
  String get peopleSignInEmailHint =>
      'Het adres waar je uitnodiging naartoe ging';

  @override
  String get peopleHomePending =>
      'Wacht tot de eigenaar deze telefoon goedkeurt';

  @override
  String get peoplePressBusy => 'Net ingedrukt';

  @override
  String get peoplePressMayBeOpen => 'Misschien al open';

  @override
  String get peoplePressLate => 'Te laat. Opnieuw proberen';

  @override
  String get peoplePressLimit => 'Voorlopig te vaak gedrukt';

  @override
  String get peoplePressNotPeople => 'Niet open voor jou';

  @override
  String get peoplePressRefused => 'Niet ingedrukt';

  @override
  String get peoplePressNotConfirmed => 'Niet bevestigd, controleer de poort';

  @override
  String get peoplePressWait => 'Even wachten';

  @override
  String get peopleGateAccess => 'Poorttoegang';

  @override
  String get peopleSignOut => 'Uitloggen';

  @override
  String get peopleDeleteAccount => 'Mijn account verwijderen';

  @override
  String get peopleDeleteConfirm => 'Je poortaccount verwijderen?';

  @override
  String get peopleDeletePending => 'Keur eerst deze telefoon goed';

  @override
  String get peopleDeleteOwner =>
      'Je bent eigenaar van een huis; draag het eerst over';

  @override
  String get peopleDeleteOwnerConfirm =>
      'People gaat uit in je huizen en iedereen die je uitnodigde verliest de toegang.';

  @override
  String get peopleDeleteSignedOut => 'Uitgelogd. Log eerst opnieuw in';

  @override
  String peopleNoticePhoneWaiting(String name) {
    return 'De nieuwe telefoon van $name wacht op goedkeuring';
  }

  @override
  String get peopleNoticePhoneWaitingAnon =>
      'Een nieuwe telefoon wacht op goedkeuring';

  @override
  String peopleNoticeInviteAccepted(String name) {
    return '$name heeft je uitnodiging aangenomen';
  }

  @override
  String get peopleNoticeInviteAcceptedAnon => 'Je uitnodiging is aangenomen';

  @override
  String get peopleNoticeLink => 'Een link';

  @override
  String peopleNoticeLinkOpened(String label, String gate) {
    return '$label heeft $gate geopend';
  }

  @override
  String peopleNoticeLinkUnconfirmed(String label, String gate) {
    return '$label heeft $gate ingedrukt, niet bevestigd';
  }

  @override
  String peopleNoticeLinkRefused(String label, String gate) {
    return '$label kon $gate niet openen';
  }

  @override
  String peopleNoticeMovePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'De eigenaar van het huis verandert op $dateString';
  }

  @override
  String get peopleNoticeMovePendingSoon =>
      'De eigenaar van het huis verandert binnenkort';

  @override
  String peopleNoticePhonePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Een nieuwe telefoon wordt op $dateString die van de eigenaar';
  }

  @override
  String get peopleNoticePhonePendingSoon =>
      'Een nieuwe telefoon wordt die van de eigenaar';

  @override
  String get peopleNoticesChannel => 'Poorttoegang';

  @override
  String get peopleNoticesChannelDescription =>
      'Wachtende telefoons, uitnodigingen, links en overdrachten';

  @override
  String get peopleInviteIntro => 'Je bent uitgenodigd om een poort te openen';

  @override
  String get peopleInviteAccept => 'Uitnodiging aannemen';

  @override
  String get peopleHomeNameEmpty => 'Geef dit huis een naam';

  @override
  String get peopleHomeName => 'Naam van het huis';

  @override
  String get peopleWaitingList => 'In afwachting';

  @override
  String get peopleMembersList => 'Personen';

  @override
  String get peopleSearch => 'Zoeken';

  @override
  String get peopleSearchNone => 'Niemand gevonden';

  @override
  String get peopleLinksEnded => 'Beëindigde poortlinks';

  @override
  String get peopleInvitedList => 'Uitgenodigd';

  @override
  String get peopleApprove => 'Goedkeuren';

  @override
  String get peopleReject => 'Weigeren';

  @override
  String peopleSaysModel(String model) {
    return 'Zegt: $model';
  }

  @override
  String peopleApproveConfirm(String name, String model) {
    return 'Mag de telefoon van $name ($model) je poorten openen?';
  }

  @override
  String peopleApproveConfirmNoModel(String name) {
    return 'Mag de telefoon van $name je poorten openen?';
  }

  @override
  String get peopleOwnerRole => 'Eigenaar';

  @override
  String get peopleMemberRole => 'Lid';

  @override
  String get peopleNoName => 'Geen naam';

  @override
  String get peopleMemberName => 'Naam';

  @override
  String get peopleRemove => 'Verwijderen';

  @override
  String peopleRemoveConfirm(String name) {
    return '$name verwijderen?';
  }

  @override
  String get peopleCancelInvite => 'Uitnodiging intrekken';

  @override
  String peopleInviteUntil(String when) {
    return 'Tot $when';
  }

  @override
  String get peopleInviteAdd => 'Uitnodigen';

  @override
  String get peopleInviteName => 'Naam van de persoon';

  @override
  String get peopleInviteNumber => 'Mobiel nummer van de persoon';

  @override
  String get peopleInviteEmail => 'E-mailadres van de persoon';

  @override
  String get peopleNext => 'Volgende';

  @override
  String get peopleInviteSend => 'Uitnodiging versturen';

  @override
  String get peopleInviteBadName => 'Vul een naam in';

  @override
  String get peopleInviteMember => 'Al in dit huis';

  @override
  String get peopleInviteTooMany => 'Te veel uitnodigingen vandaag';

  @override
  String get peopleInviteSendDown =>
      'De uitnodiging kan nu niet worden verstuurd';

  @override
  String get peopleSignedOut => 'Uitgelogd. Log opnieuw in';

  @override
  String get peopleWaitMoment => 'Even wachten';

  @override
  String get peopleLinksList => 'Poortlinks';

  @override
  String get peopleLinkNew => 'Nieuwe link';

  @override
  String get peopleLinkGate => 'Welke poort?';

  @override
  String get peopleLinkGateNoName => 'Poort';

  @override
  String get peopleLinkLabel => 'Voor wie';

  @override
  String get peopleLinkBadLabel => 'Letters, cijfers en spaties';

  @override
  String get peopleLinkDays => 'Dagen';

  @override
  String get peopleLinkPresses => 'Aantal keer';

  @override
  String get peopleLinkMake => 'Link maken';

  @override
  String get peopleLinkAnyone => 'Iedereen met deze link kan de poort openen';

  @override
  String get peopleLinkSendBy =>
      'Stuur hem via WhatsApp of sms, niet via e-mail';

  @override
  String get peopleLinkShare => 'Delen';

  @override
  String get peopleLinkEnded => 'Beëindigd';

  @override
  String get peopleLinkRevoke => 'Intrekken';

  @override
  String get peopleLinkNotPeopleGate =>
      'Deze poort staat niet open voor People';

  @override
  String get peopleLinkOffline => 'De hub is niet bereikbaar';

  @override
  String get peopleLinkTooManyLive => 'Te veel actieve links';

  @override
  String get peopleLinkTooMany => 'Te veel links dit uur';

  @override
  String peopleLinkPressesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nog $count keer',
      one: 'Nog 1 keer',
    );
    return '$_temp0';
  }

  @override
  String peopleLinkRevokeConfirm(String label) {
    return '$label intrekken?';
  }

  @override
  String get peopleLinkCopied => 'Link gekopieerd';

  @override
  String peopleLinkUntil(String when) {
    return 'Tot $when';
  }

  @override
  String get peopleTryLater => 'Probeer het later opnieuw';

  @override
  String alertGateOpenedViaPeople(String name) {
    return '🚪 $name geopend via People';
  }

  @override
  String alertPeopleCapReached(String name) {
    return '🚪 $name: People-limiet bereikt';
  }

  @override
  String alertPeopleDigestPresses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vandaag: $count keer gedrukt via People',
      one: 'Vandaag: 1 keer gedrukt via People',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestCapHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vandaag: People-limiet $count keer bereikt',
      one: 'Vandaag: People-limiet één keer bereikt',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestStateAnswers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vandaag: poortstatus $count keer gevraagd',
      one: 'Vandaag: poortstatus één keer gevraagd',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleOwnerMove(String masked, DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Eigendom gaat op $dateString naar $masked';
  }

  @override
  String alertPeopleOwnerMoveSoon(String masked) {
    return 'Eigendom gaat naar $masked';
  }

  @override
  String alertPeopleOwnerPhone(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Nieuwe telefoon van de eigenaar op $dateString';
  }

  @override
  String get alertPeopleMoveCancelled => 'Eigendomsoverdracht geannuleerd';

  @override
  String get peopleMoveTitle => 'Eigendomsoverdracht';

  @override
  String get peopleMoveCancel => 'Annuleren';

  @override
  String get peopleMoveCancelConfirm => 'Deze overdracht annuleren?';

  @override
  String get peopleMoveKeep => 'Behouden';

  @override
  String get peopleMoveCancelled => 'Geannuleerd';

  @override
  String get peopleMoveNothing => 'Niets te annuleren';

  @override
  String get peopleMoveNotPhone => 'Geen telefoon van dit huis';

  @override
  String get peopleLimits => 'Limieten';

  @override
  String peopleLimitsChip(int hour, int day) {
    return '$hour/u · $day/dag';
  }

  @override
  String get peopleLimitsSaved => 'Opgeslagen';

  @override
  String get peopleLimitsNotSaved => 'Niet opgeslagen';

  @override
  String get peopleLimitsSent => 'Verstuurd';

  @override
  String get gateHistoryPeople => 'People';

  @override
  String gateHistoryNamePeople(String name) {
    return '$name · People';
  }

  @override
  String gateHistoryToday(int count) {
    return '$count vandaag';
  }

  @override
  String get peopleBrokerAddLogin =>
      'Je hub laat iedereen binnen. Voeg op de hub een gebruiker en wachtwoord toe en typ ze hier.';

  @override
  String get peopleBrokerAddLoginSmlight =>
      'SMLIGHT: Settings › MQTT › MQTT User Settings, dan Save';

  @override
  String get peopleBrokerPassword => 'Wachtwoord';

  @override
  String get peopleBrokerAnonOff => 'Zet nu Allow Anonymous uit op je hub.';

  @override
  String get peopleBrokerAnonOffSmlight =>
      'SMLIGHT: Settings › MQTT › Mosquitto MQTT Broker';

  @override
  String get peopleBrokerCheckAgain => 'Opnieuw controleren';

  @override
  String get peopleBrokerOneMoment => 'Even geduld…';

  @override
  String get peopleBrokerNotChecked =>
      'Je hub controleert nog geen wachtwoorden. Sla eerst de gebruiker op de hub op.';

  @override
  String get peopleBrokerLoginRefused => 'Die login werkte niet.';

  @override
  String get peopleZ2mUnreached => 'Zigbee2MQTT niet bereikt.';

  @override
  String get peopleZ2mRefused => 'Zigbee2MQTT nam de login niet aan.';

  @override
  String get peopleZ2mNotKept =>
      'Zigbee2MQTT hield de login niet vast. Stel hem in via Zigbee2MQTT › Settings › MQTT.';

  @override
  String get peopleZ2mNotBack =>
      'Zigbee2MQTT kwam niet terug. Controleer de gebruiker in Zigbee2MQTT › Settings › MQTT.';

  @override
  String get peopleBrokerStillOpen => 'Laat nog steeds iedereen binnen.';

  @override
  String get joinHomeUpdateLogin => 'Login bijwerken';

  @override
  String get peopleHomeOffline => 'Het huis is offline.';

  @override
  String get peopleHomeNoGateReady =>
      'Er is nog geen poort klaar. Vraag het de eigenaar van het huis.';

  @override
  String get peopleNoGateShareable => 'Er kan nog geen poort gedeeld worden.';

  @override
  String peopleNoGateSetUp(String gate) {
    return 'Er kan nog geen poort gedeeld worden. Stel $gate in.';
  }

  @override
  String remoteAlready(String remote, String add) {
    return 'Dit huis heeft al bediening op afstand. Op een telefoon die het heeft: $remote → $add.';
  }

  @override
  String get remoteStartOver => 'Opnieuw beginnen';

  @override
  String get remoteStartOverAsk =>
      'Andere telefoons verliezen de bediening op afstand. People gaat uit.';

  @override
  String get networkMapTitle => 'Netwerkkaart';

  @override
  String get networkMapReading => 'Je Zigbee-netwerk wordt gelezen';

  @override
  String get networkMapReadingHint => 'Dit kan een paar minuten duren.';

  @override
  String get networkMapFailed =>
      'Het netwerk kon niet worden gelezen. Probeer het opnieuw.';

  @override
  String get networkMapAway => 'Open dit thuis om het netwerk te lezen.';

  @override
  String networkMapDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apparaten',
      one: '1 apparaat',
    );
    return '$_temp0';
  }

  @override
  String get networkMapHub => 'Hub';

  @override
  String get networkMapThrough => 'Verbindt via';

  @override
  String get networkMapSignal => 'Signaal';

  @override
  String get networkMapLastSeen => 'Laatst gezien';

  @override
  String get networkMapWeak => 'Zwak signaal';

  @override
  String get networkMapNoReply => 'Gaf geen antwoord';

  @override
  String get networkMapNotSeen => 'Niet gezien in deze scan';

  @override
  String get networkMapNoPath => 'Geen pad naar de hub';

  @override
  String get networkMapShare => 'Afbeelding delen';

  @override
  String get networkMapShareTitle => 'Mijn Zigbee-netwerk';

  @override
  String networkMapShareDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'apparaten',
      one: 'apparaat',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareRouters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'routers',
      one: 'router',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareWeak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'zwakke verbindingen',
      one: 'zwakke verbinding',
    );
    return '$_temp0';
  }

  @override
  String get networkMapDemo => 'Demo';

  @override
  String networkMapShareText(String link) {
    return 'Mijn Zigbee-netwerk, gemaakt met ZigDash $link';
  }

  @override
  String get networkMapShareFailed => 'De afbeelding kon niet worden gedeeld.';

  @override
  String get networkMapStarAsk =>
      'Vind je ZigDash leuk? Geef het een ster op GitHub.';

  @override
  String get networkMapStar => 'Ster';

  @override
  String get networkMapRouter => 'Router';

  @override
  String get networkMapDevice => 'Apparaat';

  @override
  String get proRestoreNoneIos =>
      'Geen aankoop van ZigDash Pro gevonden voor deze Apple ID.';

  @override
  String get proRestoreFailedIos =>
      'De App Store was niet bereikbaar. Probeer het zo opnieuw.';

  @override
  String get panelToggleNoState => '(geen status)';

  @override
  String get panelToggleError => 'fout';

  @override
  String get diagResolveLocalNameIos =>
      'Je telefoon kon deze naam niet vinden. Controleer of hij goed gespeld is, of vul in plaats daarvan het IP-adres in (Home Assistant toont het onder Instellingen › Systeem › Netwerk).';

  @override
  String get reminderNoPermissionIos =>
      'Meldingen staan uit voor ZigDash, dus er komt geen herinnering. Je kunt ze aanzetten in Instellingen › ZigDash › Meldingen.';

  @override
  String get setupLocalNetworkIos =>
      'ZigDash heeft toegang tot het lokale netwerk nodig om je hub te vinden. Heb je nee gezegd, sta het dan toe in Instellingen › Privacy en beveiliging › Lokaal netwerk.';

  @override
  String setupAddressNotResolvedHaIos(String host, String button) {
    return '$host is vanaf deze telefoon niet te vinden. Tik hierboven op $button en gebruik het adres waarmee je Home Assistant in de browser opent, of typ hier het IP-adres. Home Assistant toont het onder Instellingen › Systeem › Netwerk.';
  }

  @override
  String setupAddressNotResolvedIos(String host) {
    return '$host kon niet worden opgezocht. Controleer de naam, of probeer het IP-adres. Home Assistant toont het onder Instellingen › Systeem › Netwerk.';
  }

  @override
  String get tipNumberAddressBodyIos =>
      'Werkt de naam niet, probeer dan het cijferadres van de hub, zoals 192.168.1.20.';

  @override
  String get wallFullscreenSubtitleIos =>
      'Verbergt ook de statusbalk; de thuisindicator wordt gedimd.';

  @override
  String get kioskPinForgotBodyIos =>
      'Een vergeten pincode kun je alleen herstellen door ZigDash te verwijderen en opnieuw te installeren, wat dit huis verwijdert tenzij je een back-up hebt. Exporteer er een voordat je een pincode instelt.';

  @override
  String get kioskGuidedAccessTitle =>
      'Vastzetten op ZigDash met Begeleide toegang';

  @override
  String get kioskGuidedAccess =>
      'iOS houdt ZigDash in beeld tot je Begeleide toegang beëindigt: zet het aan in Instellingen › Toegankelijkheid › Begeleide toegang en klik dan in ZigDash drie keer op de zijknop.';

  @override
  String get proFreeBodyIos =>
      'Instellen, dashboards, de bediening van elk apparaat, drie automatiseringen per huis en de wandtablet zelf blijven gratis. Niets wat je vandaag gebruikt, gaat op slot.';

  @override
  String get proOnceIos =>
      'Eén betaling, geen abonnement. Gekocht op een andere iPhone of iPad met hetzelfde Apple Account? Het wordt automatisch ontgrendeld, of tik op Aankoop herstellen.';

  @override
  String get engineIntroTitle =>
      'Automatiseringen draaien op je hub, niet op je telefoon';

  @override
  String get engineIntroBody =>
      'ZigDash zet ZigDash Engine in Zigbee2MQTT op je hub. Het let op je apparaten en voert je regels uit, zodat een lamp aangaat als de deur opengaat, ook met je telefoon uit en zonder internet.';

  @override
  String get engineIntroNothingByHand =>
      'Niets met de hand te installeren. ZigDash doet het via je thuisnetwerk.';

  @override
  String engineIntroVersion(Object version) {
    return 'Je Zigbee2MQTT is versie $version.';
  }

  @override
  String get engineIntroRemove =>
      'Je kunt hem altijd vanaf dit scherm verwijderen.';

  @override
  String get proPendingIos =>
      'Je aankoop wacht op goedkeuring. Pro wordt ontgrendeld zodra die rond is.';

  @override
  String get proPlayCantSellIos =>
      'De App Store kan Pro nu niet verkopen op dit apparaat.';

  @override
  String get proPlayUnreachableIos => 'De App Store was niet bereikbaar.';

  @override
  String get plusTitle => 'ZigDash Plus';

  @override
  String get plusBadge => 'Plus';

  @override
  String get plusIntro =>
      'ZigDash is gratis en open source, gemaakt door één persoon. Plus houdt de app en de servers draaiend.';

  @override
  String get plusGetRemote =>
      'Bediening op afstand, overal, via de ZigDash-relay';

  @override
  String get plusGetChat => 'Chat';

  @override
  String plusMonthPrice(String price) {
    return '$price per maand';
  }

  @override
  String plusYearPrice(String price) {
    return '$price per jaar';
  }

  @override
  String plusTrialThenMonth(int days, String price) {
    return '$days dagen gratis, daarna $price per maand';
  }

  @override
  String plusTrialThenYear(int days, String price) {
    return '$days dagen gratis, daarna $price per jaar';
  }

  @override
  String get plusRenews => 'Wordt verlengd tot je opzegt.';

  @override
  String get plusManage => 'Beheren in Google Play';

  @override
  String get plusAfterChange =>
      'Open ZigDash één keer na een wijziging in Google Play.';

  @override
  String get plusOwner => 'Je hebt alles, voorgoed.';

  @override
  String get plusOn => 'ZigDash Plus staat aan.';

  @override
  String get plusAbout => 'Bediening op afstand, langere geschiedenis en meer';

  @override
  String get plusPending =>
      'Je betaling wacht in Google Play. Plus gaat aan zodra die is verwerkt.';

  @override
  String get plusCantSell =>
      'Google Play kan Plus nu niet verkopen op deze telefoon.';

  @override
  String get plusTrialKeep => 'Houden met Plus';

  @override
  String plusEnded(String date) {
    return 'Je abonnement is afgelopen. Alles blijft bewaard tot $date.';
  }

  @override
  String get plusEndedNoDate =>
      'Je abonnement is afgelopen. Voorlopig blijft alles bewaard.';

  @override
  String get plusGet => 'Plus nemen';

  @override
  String get plusSee => 'Plus bekijken';

  @override
  String get plusPaymentFailed => 'Je betaling is niet gelukt.';

  @override
  String get plusFixInPlay => 'Oplossen in Google Play';

  @override
  String get peoplePlanEnded =>
      'Het abonnement van dit huis is afgelopen. Laat het de eigenaar weten.';

  @override
  String get plusHomeBack => 'Dit huis is weer actief.';

  @override
  String get plusHomeTaken => 'Je Plus wordt al voor een ander huis gebruikt.';

  @override
  String get plusHomeFailed =>
      'Dit huis kon niet opnieuw worden geactiveerd. Probeer het later opnieuw.';

  @override
  String get plusHistoryLocked =>
      'Langere geschiedenis hoort bij ZigDash Plus.';

  @override
  String get plusWallNote =>
      'Meetwaarden op de klok, wekken bij beweging, het nachtschema en alarmen horen bij ZigDash Plus.';

  @override
  String get plusAutoCeilingBody =>
      'ZigDash is gratis en open source, gemaakt door één persoon. Plus geeft onbeperkt automatiseringen, geschiedenis van 7 en 30 dagen en de extra\'s voor de wandtablet. Je automatiseringen blijven draaien, wat je ook kiest.';

  @override
  String get plusRemoteNeeds => 'Bediening op afstand hoort bij Plus.';

  @override
  String get plusChatRowNo => 'Onderdeel van ZigDash Plus';

  @override
  String get plusStepNeeded => 'Per maand of per jaar';

  @override
  String get plusWayRelayBody =>
      'Via de versleutelde relay van ZigDash. Geen VPN, niets openzetten op je router. Onderdeel van Plus.';

  @override
  String get plusRemoteSettingsSubtitle => 'Bedien dit huis overal, met Plus';

  @override
  String get plusSetUp => 'Instellen met Plus';

  @override
  String plusFounderEndsOn(String date) {
    return 'Je oprichterspas loopt af op $date. Met ZigDash Plus houd je bediening op afstand en Chat, zonder iets opnieuw in te stellen.';
  }

  @override
  String plusFounderEnded(String date) {
    return 'Je oprichterspas is afgelopen op $date. ZigDash Plus brengt bediening op afstand en Chat terug, zonder iets opnieuw in te stellen.';
  }

  @override
  String get plusFounderEndedNoDate =>
      'Je oprichterspas is afgelopen. ZigDash Plus brengt bediening op afstand en Chat terug, zonder iets opnieuw in te stellen.';

  @override
  String get plusUseTitle => 'Je Plus-aankoop voor dit huis gebruiken?';

  @override
  String get plusUseBody =>
      'Bediening op afstand en Chat van dit huis gaan over op je Plus-aankoop: dezelfde telefoons en Chat-koppelingen, niets opnieuw in te stellen. Eén aankoop dekt één huis.';

  @override
  String get plusUse => 'Plus voor dit huis gebruiken';

  @override
  String get plusTrialStartedTitle => 'Je proef staat 14 dagen aan';

  @override
  String get plusTrialEndingTitle => 'Je proef eindigt over 2 dagen';

  @override
  String get plusTrialAfterEnd =>
      'Daarna blijft alles wat je instelde; de week- en maandweergave en nieuwe automatiseringen na de derde vragen Plus.';

  @override
  String get plusChatFailPurchase =>
      'Google Play bevestigt geen aankoop van ZigDash Plus voor dit huis.';

  @override
  String get plusTerms => 'Gebruiksvoorwaarden';

  @override
  String get alertKindCo => 'Koolmonoxide';

  @override
  String get alertKindLimit => 'Meetlimiet';

  @override
  String alertCo(Object name) {
    return '⚠️ Koolmonoxide — $name';
  }

  @override
  String alertCoValue(Object name, Object value) {
    return '⚠️ Koolmonoxide — $name, $value ppm';
  }

  @override
  String alertCoCleared(Object name) {
    return '✅ Geen koolmonoxide meer bij $name';
  }

  @override
  String alertLimitAbove(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📈 $name — $reading $value (boven $limit)';
  }

  @override
  String alertLimitBelow(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📉 $name — $reading $value (onder $limit)';
  }

  @override
  String alertLimitRuleAbove(Object reading, Object limit) {
    return '$reading boven $limit';
  }

  @override
  String alertLimitRuleBelow(Object reading, Object limit) {
    return '$reading onder $limit';
  }

  @override
  String get alertsReading => 'Meting';

  @override
  String get alertsLimitAbove => 'Boven';

  @override
  String get alertsLimitBelow => 'Onder';

  @override
  String get alertsLimitValue => 'Limiet';

  @override
  String get alertsNeedHome => 'Verbind thuis om meldingen te wijzigen.';

  @override
  String get alertsHubNeedsUpdate =>
      'Werk ZigDash Engine op je hub bij voor koolmonoxide- en meetlimietmeldingen.';

  @override
  String get alertsUpdateHub => 'Hub bijwerken';

  @override
  String get alertsNodeRedRunning =>
      'Meldingen draaien nog in Node-RED. Stop het tabblad ZigDash alerts in Node-RED zodat ZigDash Engine het kan overnemen.';

  @override
  String get alertsHubNotReady =>
      'Stel ZigDash Engine in op je hub om koolmonoxide- en meetlimietmeldingen te gebruiken.';

  @override
  String get deviceCoDetected => 'CO gedetecteerd';

  @override
  String get readingTemperature => 'Temperatuur';

  @override
  String get readingHumidity => 'Luchtvochtigheid';

  @override
  String get readingFormaldehyde => 'Formaldehyde';

  @override
  String get readingPower => 'Vermogen';

  @override
  String get readingEnergy => 'Energie';

  @override
  String get readingPressure => 'Luchtdruk';

  @override
  String get readingLight => 'Licht';

  @override
  String get readingVoltage => 'Spanning';

  @override
  String get readingCurrent => 'Stroom';

  @override
  String get readingSoilMoisture => 'Bodemvochtigheid';

  @override
  String get readingAirQuality => 'Luchtkwaliteit';

  @override
  String get engineUpdateTitle => 'ZigDash Engine bijwerken';

  @override
  String get engineUpdateButton => 'Bijwerken';

  @override
  String get remoteStepEngineUpdate => 'Engine bijwerken';

  @override
  String get remoteNeedsBroker =>
      'Bediening op afstand heeft hier je MQTT-broker nodig';

  @override
  String get alertsNeedBroker => 'Alarmen hebben je MQTT-broker nodig';

  @override
  String get historyNeedsBroker => 'Geschiedenis heeft je MQTT-broker nodig';

  @override
  String get remoteHubNotReached =>
      'Hub niet bereikt. Tik op Hub opnieuw verbinden.';

  @override
  String get remoteOnAtHome => 'Zet bediening op afstand thuis aan';

  @override
  String get remoteOffHubLater => 'De hub stopt vanzelf';

  @override
  String get historyLoadFailed => 'Geschiedenis kon niet worden geladen';

  @override
  String get historyHubNotReached => 'Hub niet bereikt. Probeer het opnieuw.';

  @override
  String get historyAway => 'Geschiedenis is te zien als je thuis bent';

  @override
  String get weatherTitle => 'Weer';

  @override
  String get weatherSource => 'MET Norway';

  @override
  String weatherSourceTown(String town) {
    return '$town · MET Norway';
  }

  @override
  String get weatherTownWhy =>
      'Wordt naar MET Norway gestuurd om het weer op te halen.';

  @override
  String get weatherClear => 'Helder';

  @override
  String get weatherPartlyCloudy => 'Half bewolkt';

  @override
  String get weatherCloudy => 'Bewolkt';

  @override
  String get weatherFog => 'Mist';

  @override
  String get weatherRain => 'Regen';

  @override
  String get weatherSnow => 'Sneeuw';

  @override
  String get weatherSleet => 'Natte sneeuw';

  @override
  String get weatherThunder => 'Onweer';

  @override
  String weatherHumidity(String value) {
    return 'Luchtvochtigheid $value';
  }

  @override
  String weatherTomorrow(String value) {
    return 'Morgen $value';
  }

  @override
  String weatherA11yTown(String town) {
    return 'Weer in $town';
  }

  @override
  String weatherA11y(String town, String details) {
    return 'Weer in $town: $details';
  }

  @override
  String weatherA11yDegrees(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n graden',
      one: '1 graad',
    );
    return '$_temp0';
  }

  @override
  String weatherA11yHumidity(int n) {
    return 'luchtvochtigheid $n procent';
  }

  @override
  String weatherA11yTomorrow(int n) {
    return 'morgen $n';
  }
}
