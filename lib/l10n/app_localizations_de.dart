// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get reliabilityLastKnown => 'Zuletzt bekannt';

  @override
  String get reliabilityControlsUnavailable => 'Steuerung nicht verfügbar';

  @override
  String get appTitle => 'ZigDash';

  @override
  String get onboardingDemo => 'Demo testen';

  @override
  String get navBrokers => 'Broker';

  @override
  String get navDashboards => 'Dashboards';

  @override
  String get navSettings => 'Einstellungen';

  @override
  String get settingsAppearance => 'Darstellung';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Hell';

  @override
  String get themeDark => 'Dunkel';

  @override
  String get settingsDynamicColor => 'Material-You-Farben verwenden';

  @override
  String get settingsDynamicColorSubtitle =>
      'Android 12+; sonst wird die App-Farbe verwendet';

  @override
  String get settingsLanguage => 'Sprache';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'Englisch';

  @override
  String get languageHebrew => 'עברית';

  @override
  String get connectionsTitle => 'Zuhause';

  @override
  String connLoadFailed(Object error) {
    return 'Laden fehlgeschlagen: $error';
  }

  @override
  String get connAddBroker => 'Broker hinzufügen';

  @override
  String get connEmpty =>
      'Noch keine Verbindungen.\nTippe auf „Broker hinzufügen“, um ZigDash mit deinem MQTT-Server zu verbinden.';

  @override
  String get connNew => 'Neue Verbindung';

  @override
  String get connEdit => 'Verbindung bearbeiten';

  @override
  String get save => 'Speichern';

  @override
  String get saving => 'Wird gespeichert…';

  @override
  String get fieldRequired => 'Erforderlich';

  @override
  String get connName => 'Name';

  @override
  String get connNameHint => 'Broker zu Hause';

  @override
  String get connHost => 'Host';

  @override
  String get connHostHint => '192.168.1.10';

  @override
  String get connLocalHost => 'Lokaler Host';

  @override
  String get connFindBrokers => 'Broker suchen';

  @override
  String get connHowToFind => 'Wo finde ich das?';

  @override
  String get connRescan => 'Erneut suchen';

  @override
  String get connBrokerNeedsLogin => 'Anmeldung erforderlich';

  @override
  String connFindBrokersScanning(Object subnet) {
    return 'Suche in $subnet…';
  }

  @override
  String connFindBrokersFound(int count) {
    return '$count Broker gefunden – tippen zum Verwenden';
  }

  @override
  String get connFindBrokersNone => 'Keine Broker in deinem WLAN gefunden.';

  @override
  String get connFindBrokersNoIp =>
      'Deine WLAN-Adresse konnte nicht gelesen werden. Stelle sicher, dass WLAN aktiviert ist, und versuche es erneut.';

  @override
  String get connHelpTitle => 'Die Broker-IP finden';

  @override
  String get connHelpDockerTitle => 'Zigbee2MQTT in Docker';

  @override
  String get connHelpDockerBody =>
      'Die Broker-IP ist die LAN-Adresse des Rechners, auf dem Docker läuft (dein NAS, Raspberry Pi usw.). Finde sie in der Geräteliste deines Routers oder führe auf dem Rechner „hostname -I“ / „ip addr“ aus. Der Port ist normalerweise 1883 (Mosquitto). Verwende die LAN-IP des Hosts – nicht 127.0.0.1 – auch wenn Mosquitto in einem eigenen Container läuft.';

  @override
  String get connHelpSmhubTitle => 'SMLIGHT SMHUB';

  @override
  String get connHelpSmhubBody =>
      'Die Broker-IP ist die IP-Adresse des Hubs. Öffne die Webseite des Hubs (smhub.local): Auf dem Dashboard steht sie im Kasten Network neben IPv4. Auch die App deines Routers zeigt den Hub als SMHUB. Der Port ist 1883, standardmäßig ohne Benutzername/Passwort.';

  @override
  String get connHelpZhaTitle => 'Home Assistant ZHA';

  @override
  String get connHelpZhaBody =>
      'ZHA hat keinen MQTT-Broker – es spricht direkt mit Home Assistant, daher kann ZigDash sich nicht verbinden. Um ZigDash zu nutzen, wechsle zu Zigbee2MQTT (als Home-Assistant-App oder Docker-Container verfügbar), das mit einem MQTT-Broker wie Mosquitto läuft.';

  @override
  String get connHelpSameNetwork =>
      'Dein Telefon und der Broker müssen sich im selben WLAN befinden (kein Gast- oder isoliertes VLAN).';

  @override
  String get connRemoteHost => 'Remote-Host (Tailscale)';

  @override
  String get connRemoteHostHint =>
      'Wird verwendet, wenn der lokale Host nicht erreichbar ist. Bevorzugt die Tailscale-IP des Hubs, z. B. 100.x.y.z';

  @override
  String get connPort => 'Port';

  @override
  String get connPortRange => '1–65535';

  @override
  String get connUsername => 'Benutzername';

  @override
  String get connUsernameOptional => 'Benutzername (optional)';

  @override
  String get connPasswordOptional => 'Passwort (optional)';

  @override
  String get connPasswordKeepHint =>
      'Leer lassen, um das vorhandene zu behalten';

  @override
  String get connAutoConnect => 'Beim App-Start automatisch verbinden';

  @override
  String get advanced => 'Erweitert';

  @override
  String get connKeepAlive => 'Keep-alive (Sekunden)';

  @override
  String get connKeepAliveRange => '5–3600';

  @override
  String get connProtocol => 'Protokoll';

  @override
  String get edit => 'Bearbeiten';

  @override
  String get delete => 'Löschen';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get connDeleteTitle => 'Verbindung löschen?';

  @override
  String connDeleteContent(Object name) {
    return 'Entfernt „$name“ samt Dashboards/Panels und gespeichertem Passwort.';
  }

  @override
  String get statusDisconnected => 'Getrennt';

  @override
  String get statusConnecting => 'Verbinde…';

  @override
  String get statusConnected => 'Verbunden';

  @override
  String get statusReconnecting => 'Verbinde erneut…';

  @override
  String get statusError => 'Fehler';

  @override
  String get statusConnectedRemote => 'Verbunden · Remote';

  @override
  String get dashPlaceholder =>
      'Öffne einen Broker über den Reiter „Broker“, um seine Dashboards zu sehen und zu verwalten.';

  @override
  String get dashAddDashboard => 'Dashboard hinzufügen';

  @override
  String get dashEditDashboard => 'Dashboard bearbeiten';

  @override
  String get dashAddPanel => 'Panel hinzufügen';

  @override
  String get dashEmpty =>
      'Noch keine Dashboards.\nTippe auf „Dashboard hinzufügen“, um eines für diesen Broker zu erstellen.';

  @override
  String dashLoadFailed(Object error) {
    return 'Fehler: $error';
  }

  @override
  String get panelPickerTitle => 'Panel hinzufügen';

  @override
  String get panelPickerSectionControl => 'Steuerung';

  @override
  String get panelPickerSectionState => 'Status';

  @override
  String get panelPickerToggleTitle => 'Schalter';

  @override
  String get panelPickerToggleSubtitle =>
      'Ein/Aus-Schalter für einen Gerätestatus';

  @override
  String get panelPickerSliderBrightnessTitle => 'Regler – Helligkeit';

  @override
  String get panelPickerSliderBrightnessSubtitle =>
      'Licht dimmen (0–254, brightness:N)';

  @override
  String get panelPickerSliderPositionTitle => 'Regler – Position';

  @override
  String get panelPickerSliderPositionSubtitle =>
      'Rollladen (0–100, position:N)';

  @override
  String get panelPickerCoverTitle => 'Rollladen';

  @override
  String get panelPickerCoverSubtitle =>
      'Rollladen: AUF·STOP·ZU + Positionsregler';

  @override
  String get panelPickerScheduleTitle => 'Zeitplan';

  @override
  String get panelPickerScheduleSubtitle =>
      'Tägliche Öffnungs-/Schließzeiten, läuft auf dem Hub (Node-RED)';

  @override
  String get panelPickerAutoCloseTitle => 'Auto-Schließen-Regel';

  @override
  String get panelPickerAutoCloseSubtitle =>
      'Gerät N Sekunden nach dem Einschalten automatisch schließen, läuft auf dem Hub (Node-RED)';

  @override
  String get panelPickerMultiStateTitle => 'Mehrfachstatus';

  @override
  String get panelPickerMultiStateSubtitle =>
      'Segmentierte Schaltflächen für einen Aufzählungstyp (z. B. AUF/STOP/ZU)';

  @override
  String get panelPickerComboTitle => 'Dropdown';

  @override
  String get panelPickerComboSubtitle =>
      'Dropdown-Auswahl für einen Aufzählungstyp';

  @override
  String get panelPickerRadioTitle => 'Radio';

  @override
  String get panelPickerRadioSubtitle =>
      'Optionsliste für einen Aufzählungstyp';

  @override
  String get panelPickerButtonTitle => 'Taste';

  @override
  String get panelPickerButtonSubtitle => 'Einmaligen Befehl senden';

  @override
  String get panelPickerTextInputTitle => 'Texteingabe';

  @override
  String get panelPickerTextInputSubtitle =>
      'Freien Wert oder JSON veröffentlichen';

  @override
  String get panelPickerLedTitle => 'LED';

  @override
  String get panelPickerLedSubtitle =>
      'Farbige Anzeige für einen booleschen Status (Kontakt, Leck)';

  @override
  String get panelPickerNodeStatusTitle => 'Gerätestatus';

  @override
  String get panelPickerNodeStatusSubtitle =>
      'Verfügbarkeit von Z2M-Geräten (online/offline)';

  @override
  String get panelPickerProgressTitle => 'Fortschritt';

  @override
  String get panelPickerProgressSubtitle =>
      'Numerischer Balken für Akku, Verbindungsqualität usw.';

  @override
  String get panelPickerTextLogTitle => 'Textprotokoll';

  @override
  String get panelPickerTextLogSubtitle =>
      'Laufende Nachrichtenhistorie zu einem Thema';

  @override
  String get dashExportMenu => 'Dashboards exportieren';

  @override
  String get dashImportMenu => 'Dashboards importieren';

  @override
  String get dashExportTitle => 'Dashboards exportieren';

  @override
  String get dashExportClose => 'Schließen';

  @override
  String get dashExportCopy => 'Kopieren';

  @override
  String get dashExportCopied => 'In die Zwischenablage kopiert';

  @override
  String get dashImportTitle => 'Dashboards importieren';

  @override
  String get dashImportHint => 'Exportiertes JSON hier einfügen';

  @override
  String get dashImportButton => 'Importieren';

  @override
  String dashImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dashboards importiert',
      one: '1 Dashboard importiert',
    );
    return '$_temp0';
  }

  @override
  String dashImportFailed(Object error) {
    return 'Import fehlgeschlagen: $error';
  }

  @override
  String get dashFormNew => 'Neues Dashboard';

  @override
  String get dashFormEdit => 'Dashboard bearbeiten';

  @override
  String get dashFormName => 'Name';

  @override
  String get dashFormNameHint => 'Büro';

  @override
  String get dashFormTopicPrefix => 'Topic-Präfix (optional)';

  @override
  String get dashFormTopicPrefixHint => 'zigbee2mqtt/wohnzimmer';

  @override
  String get dashFormTopicPrefixHelper =>
      'Wird jedem Panel-Topic in diesem Dashboard vorangestellt';

  @override
  String get dashFormColorSeed => 'Farbbasis';

  @override
  String get dashFormIcon => 'Symbol';

  @override
  String get dashFormLock => 'Bearbeitungssperre';

  @override
  String get dashFormLockSubtitle =>
      'Blendet Bearbeiten für dieses Dashboard aus';

  @override
  String get dashFormDelete => 'Dashboard löschen';

  @override
  String get dashDeleteTitle => 'Dieses Dashboard löschen?';

  @override
  String get dashDeleteContent =>
      'Alle darunter liegenden Panels werden ebenfalls entfernt.';

  @override
  String get dashDeleteConfirm => 'Löschen';

  @override
  String panelFormNew(Object type) {
    return 'Neues $type';
  }

  @override
  String panelFormEdit(Object type) {
    return '$type bearbeiten';
  }

  @override
  String get panelTypeButton => 'Taste';

  @override
  String get panelTypeToggle => 'Schalter';

  @override
  String get panelTypeSlider => 'Regler';

  @override
  String get panelTypeLed => 'LED';

  @override
  String get panelTypeNodeStatus => 'Gerätestatus';

  @override
  String get panelTypeProgress => 'Fortschritt';

  @override
  String get panelTypeMultiState => 'Mehrfachstatus';

  @override
  String get panelTypeCombo => 'Dropdown';

  @override
  String get panelTypeRadio => 'Radio';

  @override
  String get panelTypeCover => 'Rollladen';

  @override
  String get panelTypeTextInput => 'Texteingabe';

  @override
  String get panelTypeTextLog => 'Textprotokoll';

  @override
  String get panelTypeSchedule => 'Zeitplan';

  @override
  String get panelTypeAutoClose => 'Auto-Schließen';

  @override
  String get panelTypeDevice => 'Gerät';

  @override
  String get panelTypeReading => 'Messwert';

  @override
  String get panelFormName => 'Name';

  @override
  String panelFormDashboardPrefix(Object prefix) {
    return 'Dashboard-Präfix: $prefix/ (verwendet, sofern unten nicht überschrieben)';
  }

  @override
  String get panelFormTopicPrefixOverride =>
      'Topic-Präfix-Überschreibung (optional)';

  @override
  String get panelFormTopicPrefixOverrideHint => 'zigbee2mqtt/rollladen';

  @override
  String get panelFormTopicPrefixOverrideHelper =>
      'Ein anderes Gerät in diesem Dashboard verwenden. Leer = Dashboard-Präfix verwenden.';

  @override
  String get panelFormPublishTopic => 'Veröffentlichungs-Topic (Suffix)';

  @override
  String get panelFormPublishTopicHint => 'set';

  @override
  String get panelFormPublishTopicHelper =>
      'Wird an das effektive Präfix angehängt. Leer lassen, um direkt am Präfix zu veröffentlichen.';

  @override
  String get panelFormTopicSuffix => 'Topic (Suffix)';

  @override
  String get panelFormSubscribeTopic => 'Abonnement-Topic (Suffix, optional)';

  @override
  String get panelFormSubscribeTopicHelperReadOnly =>
      'Wird an das Dashboard-Präfix angehängt. Leer = das Präfix selbst abonnieren (Z2M-Status).';

  @override
  String get panelFormSubscribeTopicHelper =>
      'Leer = das Präfix selbst abonnieren (Z2M-Status). Gleich wie Veröffentlichungs-Topic = dieses verwenden.';

  @override
  String get tileSize => 'Größe';

  @override
  String get tileSizeSmall => 'Klein';

  @override
  String get tileSizeWide => 'Breit';

  @override
  String get tileSizeFull => 'Voll';

  @override
  String get panelFormQos => 'QoS';

  @override
  String get panelFormQos0 => '0 – höchstens einmal';

  @override
  String get panelFormQos1 => '1 – mindestens einmal';

  @override
  String get panelFormQos2 => '2 – genau einmal';

  @override
  String get panelFormRetain => 'Retain';

  @override
  String get panelToggleOnPayload => 'On-Payload';

  @override
  String get panelToggleOffPayload => 'Off-Payload';

  @override
  String get panelToggleJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelToggleJsonPathHint => 'state';

  @override
  String get panelToggleOnMatch => 'On-Abgleich';

  @override
  String get panelToggleOnMatchHelper =>
      'Wert am JSON-Pfad, der „an“ bedeutet (z. B. „ON“)';

  @override
  String get panelSliderMin => 'Min';

  @override
  String get panelSliderMax => 'Max';

  @override
  String get panelSliderStep => 'Schritt';

  @override
  String get panelSliderTemplate => 'Wertvorlage';

  @override
  String get panelSliderTemplateHelper =>
      'Verwende das Wort value als Platzhalter – es wird durch den Reglerwert ersetzt';

  @override
  String get panelSliderJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelSliderJsonPathHint => 'brightness';

  @override
  String get panelButtonPayload => 'Payload';

  @override
  String get panelLedJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelLedJsonPathHint => 'contact';

  @override
  String get panelLedJsonPathHelper =>
      'z. B. „contact“, „occupancy“, „water_leak“';

  @override
  String get panelLedOnMatch => 'On-Abgleich';

  @override
  String get panelLedOnMatchHelper =>
      'Wert am JSON-Pfad, der die LED einschaltet (z. B. „true“, „ON“)';

  @override
  String get panelLedOnLabel => 'On-Label (optional)';

  @override
  String get panelLedOnLabelHint => 'ON';

  @override
  String get panelLedOffLabel => 'Off-Label (optional)';

  @override
  String get panelLedOffLabelHint => 'OFF';

  @override
  String get panelNodeOnlinePayload => 'Online-Payload';

  @override
  String get panelNodeOnlinePayloadHelper =>
      'Wert, der „online“ bedeutet (Z2M-Standard: „online“)';

  @override
  String get panelNodeJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelNodeJsonPathHelper =>
      'Für den Z2M-Standard leer lassen (roher „online“/„offline“-String)';

  @override
  String get panelProgressMin => 'Min';

  @override
  String get panelProgressMax => 'Max';

  @override
  String get panelProgressUnit => 'Einheit';

  @override
  String get panelProgressUnitHint => '%';

  @override
  String get panelProgressJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelProgressJsonPathHint => 'battery';

  @override
  String get panelProgressJsonPathHelper => 'z. B. „battery“, „linkquality“';

  @override
  String get panelOptionsJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelOptionsJsonPathHint => 'state';

  @override
  String get panelOptionsJsonPathHelper =>
      'Feld in der empfangenen Nachricht, das den aktuellen Wert enthält';

  @override
  String get panelOptionsHeader => 'Optionen';

  @override
  String get panelOptionsLabel => 'Beschriftung';

  @override
  String get panelOptionsPayload => 'Payload';

  @override
  String get panelOptionsMatch => 'Abgleich (aktueller Wert)';

  @override
  String get panelOptionsAdd => 'Option hinzufügen';

  @override
  String get panelCoverDescription =>
      'AUF-/STOP-/ZU-Tasten plus eine Reihe von Positionsvorgaben. Verwendet die standardmäßigen Z2M-Rollladen-Payloads (state und position).';

  @override
  String get panelCoverPresets => 'Positionsvorgaben';

  @override
  String get panelCoverPresetsHint => '0, 25, 50, 100';

  @override
  String get panelCoverPresetsHelper =>
      'Kommagetrennte Prozentsätze (0–100). Leer = keine Vorgabenreihe.';

  @override
  String get panelCoverShowSlider => 'Positionsregler anzeigen';

  @override
  String get panelTextInputHint => 'Hinweis (optional)';

  @override
  String get panelTextInputHintHint => 'Wert eingeben…';

  @override
  String get panelTextInputTemplate => 'Vorlage';

  @override
  String get panelTextInputTemplateHelper =>
      'Verwende das Wort value als Platzhalter – es wird durch den eingegebenen Text ersetzt. Standardmäßig wird der Rohtext veröffentlicht.';

  @override
  String get panelTextInputClearAfterSend => 'Nach dem Senden leeren';

  @override
  String get panelTextLogMaxLines => 'Max. Zeilen';

  @override
  String get panelTextLogMaxLinesHelper =>
      'Wie viele letzte Nachrichten behalten werden';

  @override
  String get panelTextLogJsonPath => 'JSON-Pfad (optional)';

  @override
  String get panelTextLogJsonPathHelper =>
      'Nur dieses Feld statt der gesamten Nachricht protokollieren';

  @override
  String get panelScheduleDescription =>
      'Läuft über Node-RED auf dem SMHUB – auch wenn dieses Telefon aus ist. Das obige Veröffentlichungs-Topic ist das Ziel für Rollladen-Befehle.';

  @override
  String get panelScheduleOpenTime => 'Öffnungszeit';

  @override
  String get panelScheduleCloseTime => 'Schließzeit';

  @override
  String get panelScheduleOpenPayload => 'Öffnen-Payload';

  @override
  String get panelScheduleClosePayload => 'Schließen-Payload';

  @override
  String get panelScheduleEnabled => 'Aktiviert';

  @override
  String get panelScheduleSavedOffline =>
      'Gespeichert – nicht verbunden; der Zeitplan wird synchronisiert, sobald online.';

  @override
  String get panelAutoCloseDescription =>
      'Läuft über Node-RED auf dem SMHUB – auch wenn dieses Telefon aus ist. Das obige Veröffentlichungs-Topic ist das Befehlsziel des Geräts (z. B. Tür).';

  @override
  String get panelAutoCloseTriggerPath => 'Trigger-JSON-Pfad';

  @override
  String get panelAutoCloseTriggerPathHelper =>
      'Feld im Status-JSON des Geräts, das überwacht werden soll (Standard: state)';

  @override
  String get panelAutoCloseTriggerValue => 'Trigger-Wert';

  @override
  String get panelAutoCloseTriggerValueHelper =>
      'Timer auslösen, wenn das Trigger-Feld diesem Wert entspricht (Standard: ON)';

  @override
  String get panelAutoCloseClosePayload => 'Schließen-Payload';

  @override
  String get panelAutoCloseDelaySeconds => 'Verzögerung (Sekunden)';

  @override
  String get panelAutoCloseDelaySecondsHelper =>
      '1–3600. Wartezeit nach dem Einschalten des Geräts, bevor die Schließen-Payload veröffentlicht wird.';

  @override
  String get panelAutoCloseEnabled => 'Aktiviert';

  @override
  String get panelAutoCloseSavedOffline =>
      'Gespeichert – nicht verbunden; die Regel wird synchronisiert, sobald online.';

  @override
  String get panelTileEdit => 'Panel bearbeiten';

  @override
  String get panelTileDuplicate => 'Panel duplizieren';

  @override
  String get panelTileMoveUp => 'Nach oben';

  @override
  String get panelTileMoveDown => 'Nach unten';

  @override
  String get panelTileDelete => 'Panel löschen';

  @override
  String get panelCoverOpen => 'Öffnen';

  @override
  String get panelCoverStop => 'Stopp';

  @override
  String get panelCoverClose => 'Schließen';

  @override
  String get panelStateOn => 'ON';

  @override
  String get panelStateOff => 'OFF';

  @override
  String get panelNodeStatusOnline => 'online';

  @override
  String get panelNodeStatusOffline => 'offline';

  @override
  String get panelNodeStatusUnknown => 'unbekannt';

  @override
  String get panelNodeStatusError => 'fehler';

  @override
  String get panelMultiStateNoOptions => 'Keine Optionen konfiguriert';

  @override
  String get panelTextInputDefaultHint => 'Wert eingeben…';

  @override
  String get panelTextLogWaiting => 'Warte auf Nachrichten…';

  @override
  String panelScheduleOpensAt(Object time) {
    return 'Öffnet $time';
  }

  @override
  String panelScheduleClosesAt(Object time) {
    return 'Schließt $time';
  }

  @override
  String get panelScheduleOfflineWarning =>
      'Zeitplan offline – wird nicht ausgeführt';

  @override
  String get panelScheduleDisabled => 'Deaktiviert';

  @override
  String panelScheduleNext(Object action, Object at) {
    return 'Nächster: $action um $at';
  }

  @override
  String get panelScheduleActionOpen => 'öffnen';

  @override
  String get panelScheduleActionClose => 'schließen';

  @override
  String get panelAutoCloseIdle => 'Inaktiv';

  @override
  String get panelAutoCloseDisabled => 'Deaktiviert';

  @override
  String get panelAutoCloseOffline =>
      'Automatisierung offline – Regel wird nicht ausgeführt';

  @override
  String panelAutoCloseClosingIn(int seconds) {
    return 'Schließt in ${seconds}s';
  }

  @override
  String get panelAutoCloseClosingNow => 'Schließe jetzt…';

  @override
  String get panelGridEmpty =>
      'Noch keine Kacheln.\nTippe auf „Kachel hinzufügen“, um deine Geräte hier abzulegen.';

  @override
  String get panelsOffline => 'Offline – letzte Werte werden angezeigt';

  @override
  String get connectionConnecting => 'Verbindung wird hergestellt…';

  @override
  String get connectionReconnecting => 'Verbindung wird wiederhergestellt…';

  @override
  String get connectionShowingLastKnownValues =>
      'Letzte bekannte Werte werden angezeigt';

  @override
  String get connectionFailed => 'Verbindung fehlgeschlagen';

  @override
  String get connectionAutomaticRetry =>
      'Automatische Wiederholungsversuche werden fortgesetzt';

  @override
  String get connectionReconnectNow => 'Jetzt neu verbinden';

  @override
  String get settingsAbout => 'Über';

  @override
  String get settingsHelp => 'Hilfe & Anleitung';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsRateApp => 'ZigDash bewerten';

  @override
  String get settingsRateAppSubtitle =>
      'Gefällt sie dir? Eine kurze Bewertung hilft anderen, die App zu finden.';

  @override
  String get settingsFeatureRequest => 'Funktion vorschlagen';

  @override
  String get settingsFeatureRequestSubtitle =>
      'Sag mir, was ZigDash besser machen würde.';

  @override
  String get featureRequestGithub => 'Auf GitHub';

  @override
  String get featureRequestGithubSubtitle =>
      'Öffentlich: Andere können es sehen und dafür stimmen.';

  @override
  String get featureRequestEmail => 'Per E-Mail';

  @override
  String get featureRequestEmailSubtitle => 'Privat, direkt an den Entwickler.';

  @override
  String get featureRequestEmailSubject => 'ZigDash: Funktionswunsch';

  @override
  String get featureRequestEmailPrompt => 'Was soll ZigDash können, und warum?';

  @override
  String get settingsReportProblem => 'Problem melden';

  @override
  String get settingsReportProblemSubtitle =>
      'Etwas kaputt oder unklar? Sag es mir.';

  @override
  String get reportProblemEmailSubject => 'ZigDash: Problembericht';

  @override
  String get reportProblemEmailPrompt =>
      'Was ist passiert, und was hast du erwartet?';

  @override
  String get settingsBuyCoffee => 'Spendiere mir einen Kaffee';

  @override
  String get settingsBuyCoffeeSubtitle =>
      'Kostenlos & Open Source — Trinkgeld hält den Kaffee am Fließen.';

  @override
  String get a11yBackupMenu => 'Sichern & Wiederherstellen';

  @override
  String get a11ySelectColor => 'Farbe auswählen';

  @override
  String get a11ySelectIcon => 'Symbol auswählen';

  @override
  String get a11yDeleteOption => 'Option löschen';

  @override
  String get a11yPanelOptions => 'Panel-Optionen';

  @override
  String get a11yMoreOptions => 'Weitere Optionen';

  @override
  String get a11yRefresh => 'Aktualisieren';

  @override
  String get a11yDeleteConnection => 'Verbindung löschen';

  @override
  String get controlNotConnected => 'Nicht verbunden – Änderung nicht gesendet';

  @override
  String get discoverFromDevice => 'Von einem Gerät hinzufügen…';

  @override
  String get discoverFromDeviceSubtitle =>
      'Ein Zigbee2MQTT-Gerät automatisch erkennen';

  @override
  String get discoverTitle => 'Von Gerät hinzufügen';

  @override
  String get discoverBaseTopic => 'Zigbee2MQTT-Basis-Topic';

  @override
  String get discoverScanning => 'Suche nach Geräten…';

  @override
  String get discoverNone => 'Keine Geräte gefunden.';

  @override
  String get discoverFailed =>
      'Keine Geräteliste gefunden. Überprüfe das Basis-Topic und dass der Broker verbunden ist.';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get previewTitle => 'Live-Vorschau';

  @override
  String previewWaiting(Object topic) {
    return 'Warte auf eine Nachricht zu $topic…';
  }

  @override
  String previewExtracted(Object path, Object value) {
    return 'Extrahiert ($path): $value';
  }

  @override
  String get previewNoValue => '(kein Wert an diesem Pfad)';

  @override
  String get connErrorTitle => 'Verbindungsfehler';

  @override
  String get connErrorUnknown => 'Keine Fehlerdetails verfügbar.';

  @override
  String get connTestButton => 'Verbindung testen';

  @override
  String get connTestOk => 'Verbindung erfolgreich';

  @override
  String connTestFailed(Object error) {
    return 'Verbindung fehlgeschlagen: $error';
  }

  @override
  String get devicesTitle => 'Geräte';

  @override
  String get devicesAddButton => 'Gerät hinzufügen';

  @override
  String get devicesPairingStop => 'Stopp';

  @override
  String get devicesNone => 'Keine Geräte gefunden.';

  @override
  String get devicesListMissing =>
      'Zigbee2MQTT hat seine Geräteliste nicht gesendet. Das kann nach einem Neustart des MQTT-Brokers passieren.';

  @override
  String get devicesRestartZ2m => 'Zigbee2MQTT neu starten';

  @override
  String get devicesRestartingZ2m =>
      'Zigbee2MQTT wird neu gestartet. Deine Geräte sollten in ein paar Sekunden erscheinen.';

  @override
  String get devicesBattery => 'Akku';

  @override
  String get devicesLinkQuality => 'Link';

  @override
  String get devicesOnline => 'Online';

  @override
  String get devicesOffline => 'Offline';

  @override
  String devicesPaired(Object name) {
    return 'Bereit: $name';
  }

  @override
  String get scenesTitle => 'Szenen';

  @override
  String get scenesNone =>
      'Noch keine Szenen. Stelle deine Geräte wie gewünscht ein und speichere sie dann als Szene.';

  @override
  String get scenesNewButton => 'Neue Szene';

  @override
  String scenesActivated(Object name) {
    return '$name aktiviert';
  }

  @override
  String get scenesActivateOffline =>
      'Nicht verbunden – die Szene kann nicht aktiviert werden';

  @override
  String get sceneFormNewTitle => 'Neue Szene';

  @override
  String get sceneFormEditTitle => 'Szene bearbeiten';

  @override
  String get sceneFormNameLabel => 'Szenenname';

  @override
  String get sceneFormDevicesHeader => 'Zu erfassende Geräte';

  @override
  String get sceneFormCaptureHint =>
      'Der aktuelle einstellbare Status jedes ausgewählten Geräts (an/aus, Helligkeit, Farbe, Position usw.) wird gespeichert. Nur-Lese-Werte werden ignoriert.';

  @override
  String get sceneFormNoDevices =>
      'Keine steuerbaren Geräte oder Kacheln gefunden. Stelle sicher, dass sie gekoppelt sind, und tippe dann auf Aktualisieren.';

  @override
  String get sceneFormReadingState => 'Aktuellen Status lesen…';

  @override
  String get sceneCtrlPower => 'Strom';

  @override
  String get sceneCtrlBrightness => 'Helligkeit';

  @override
  String get sceneCtrlPosition => 'Position';

  @override
  String sceneFormSelectedCount(int count) {
    return '$count ausgewählt';
  }

  @override
  String get sceneFormNoDevicesSelected =>
      'Wähle mindestens ein Gerät oder eine Kachel aus.';

  @override
  String get sceneFormNothingCaptured =>
      'Von den ausgewählten Geräten konnte nichts Einstellbares erfasst werden.';

  @override
  String get sceneFormTilesHeader => 'Deine Kacheln';

  @override
  String get sceneFormTilesHint =>
      'Kacheln, die du selbst erstellt hast. Die Szene sendet, was die Kachel sendet.';

  @override
  String get sceneTileHomeOnly =>
      'Läuft nur von diesem Telefon zu Hause: nicht über Automationen und nicht von unterwegs.';

  @override
  String sceneFormKeptActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weitere Aktionen bleiben erhalten',
      one: '1 weitere Aktion bleibt erhalten',
    );
    return '$_temp0';
  }

  @override
  String get sceneFormRemoveKept => 'Entfernen';

  @override
  String get sceneDeleteTitle => 'Szene löschen?';

  @override
  String sceneDeleteMessage(Object name) {
    return '„$name“ wird entfernt. Geräte behalten ihren aktuellen Status.';
  }

  @override
  String get sceneEditAction => 'Bearbeiten';

  @override
  String get sceneDeleteAction => 'Löschen';

  @override
  String get sceneAddToDashboard => 'Zum Dashboard hinzufügen';

  @override
  String sceneAddedToDashboard(Object name) {
    return 'Zu $name hinzugefügt';
  }

  @override
  String sceneActionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aktionen',
      one: '1 Aktion',
    );
    return '$_temp0';
  }

  @override
  String get scenesAllShutters => 'Alle Rollläden';

  @override
  String get sceneCloseAllShutters => 'Alle Rollläden schließen';

  @override
  String get sceneOpenAllShutters => 'Alle Rollläden öffnen';

  @override
  String get sceneStopAllShutters => 'Alle Rollläden stoppen';

  @override
  String sceneShuttersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Rollläden',
      one: '1 Rollladen',
    );
    return '$_temp0';
  }

  @override
  String get sceneWhichShutters => 'Welche Rollläden…';

  @override
  String get sceneWhichShuttersHint =>
      'Alle Rollläden dieses Zuhauses sind dabei. Hake ab, was draußen bleiben soll, etwa ein Garagentor.';

  @override
  String get scenesYours => 'Deine Szenen';

  @override
  String get panelTypeScene => 'Szene';

  @override
  String get panelPickerSceneTitle => 'Szenen-Taste';

  @override
  String get panelPickerSceneSubtitle =>
      'Ein Tipp aktiviert eine gespeicherte Szene';

  @override
  String get panelSceneChoose => 'Szene';

  @override
  String get panelSceneMissing => 'Szene nicht gefunden – neu auswählen';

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
  String get guidedConnectTitle => 'Broker einrichten';

  @override
  String get guidedConnectIntro =>
      'Wir testen jeden Schritt der Verbindung und zeigen Ihre Zigbee-Geräte.';

  @override
  String get guidedBaseTopic => 'Basis-Topic';

  @override
  String get guidedBaseTopicHint => 'zigbee2mqtt';

  @override
  String get guidedConnect => 'Testen & verbinden';

  @override
  String get guidedTesting => 'Verbindung wird getestet …';

  @override
  String get stepResolve => 'Host auflösen';

  @override
  String get stepTcp => 'TCP-Verbindung';

  @override
  String get stepConnack => 'MQTT-Handshake';

  @override
  String get stepAuth => 'Authentifizierung';

  @override
  String get stepDevices => 'Geräte suchen';

  @override
  String get diagResolveFail =>
      'Der Hostname konnte nicht aufgelöst werden. Überprüfen Sie die eingegebene Adresse.';

  @override
  String get diagResolveTimeout =>
      'Das Auflösen des Hosts ist abgelaufen. Prüfen Sie Adresse und Netzwerk.';

  @override
  String get diagTcpFail =>
      'Der Broker hat die Verbindung nicht angenommen. Prüfen Sie, ob Ihr MQTT-Broker (meist Mosquitto) läuft und Verbindungen von anderen Geräten annimmt und ob Adresse und Port (meist 1883) stimmen.';

  @override
  String get diagTcpTimeout =>
      'Zeitüberschreitung beim Verbinden. Der Broker ist möglicherweise offline oder nicht erreichbar.';

  @override
  String get diagConnackFail =>
      'Der Broker hat den MQTT-Handshake nicht abgeschlossen. Stellen Sie sicher, dass es ein MQTT-Broker ist (Mosquitto, Zigbee2MQTT).';

  @override
  String get diagLoginNoAnswer =>
      'Der Broker hat nicht rechtzeitig auf die Anmeldung geantwortet. Home Assistant braucht manchmal ein paar Sekunden zum Prüfen, versuche es noch einmal.';

  @override
  String get diagTlsUntrusted =>
      'Dein Handy vertraut dem Verschlüsselungszertifikat dieses Brokers nicht: Es ist selbst signiert, abgelaufen oder für einen anderen Namen ausgestellt. ZigDash kann es noch nicht verwenden. Nutze im Heimnetz stattdessen den unverschlüsselten Port 1883 des Brokers, oder gib dem Broker ein Zertifikat einer öffentlichen Zertifizierungsstelle.';

  @override
  String get diagTlsFailed =>
      'Die verschlüsselte Verbindung kam nicht zustande. Der Broker verlangt vielleicht ein Client-Zertifikat, das ZigDash nicht unterstützt. Verbinde dich im Heimnetz stattdessen ohne Verschlüsselung: TCP statt TLS, meist auf Port 1883.';

  @override
  String get diagAuthRejected =>
      'Der Broker hat Benutzername oder Passwort abgelehnt. Prüfen Sie Ihre Zugangsdaten.';

  @override
  String get diagAuthRefused =>
      'Der Broker hat die Verbindung abgelehnt. Prüfen Sie die Verbindungseinstellungen.';

  @override
  String get diagResolveLocalName =>
      'Ihr Telefon konnte diesen Namen nicht finden. Android kann Namen mit .local oft nicht auflösen. Geben Sie stattdessen die IP-Adresse ein (Home Assistant zeigt sie unter Einstellungen › System › Netzwerk).';

  @override
  String get diagTcpHaNoBroker =>
      'Das ist dein Home Assistant, aber darauf läuft kein MQTT-Broker. Installiere und starte die App Mosquitto broker (Einstellungen › Apps) und versuche es dann erneut.';

  @override
  String get diagTcpSmlightClosed =>
      'Das ist Ihr SMLIGHT-Hub, aber sein MQTT-Broker nimmt keine Verbindungen von anderen Geräten an. Öffnen Sie auf der Weboberfläche des Hubs Settings › MQTT, schalten Sie Allow External ein, speichern Sie und versuchen Sie es erneut.';

  @override
  String get diagTcpZ2mBrokerElsewhere =>
      'Unter dieser Adresse läuft Zigbee2MQTT, aber es erreicht seinen Broker unter einem anderen Namen (siehe Zigbee2MQTT › Settings › MQTT › Server). Ist das ein anderer Rechner, gib dessen Adresse ein, meist mit Port 1883. Ist es ein Container auf diesem Rechner, veröffentliche seinen Port (ports: \"1883:1883\") und lass ihn im Netzwerk lauschen, dann versuche es erneut.';

  @override
  String get diagTcpZ2mNoBroker =>
      'Unter dieser Adresse läuft Zigbee2MQTT, aber sein MQTT-Broker nimmt keine Verbindungen von anderen Geräten an. Mosquitto lauscht nur auf dem eigenen Rechner, bis Sie die Zeilen „listener 1883“ und „allow_anonymous true“ in mosquitto.conf eintragen (oder ein Passwort einrichten). Starten Sie Mosquitto neu und versuchen Sie es erneut.';

  @override
  String get diagAuthRejectedHa =>
      'Der Broker von Home Assistant hat diese Anmeldung abgelehnt. Verwenden Sie Name und Passwort eines Home-Assistant-Benutzers (Einstellungen › Personen › Benutzer); am besten einen eigenen Benutzer nur für MQTT.';

  @override
  String foundDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte gefunden',
      one: '1 Gerät gefunden',
    );
    return '$_temp0';
  }

  @override
  String get foundDevicesHint =>
      'Ihre Zigbee-Geräte sind sichtbar. Fahren Sie mit Ihrem Dashboard fort.';

  @override
  String get noDevicesTitle => 'Verbunden – noch keine Geräte gefunden';

  @override
  String get noDevicesHint =>
      'ZigDash sieht den Broker, hat aber noch keine Zigbee-Geräte gefunden. Sie können das Pairing starten.';

  @override
  String get startPairing => 'Pairing starten';

  @override
  String get pairingEnabled =>
      'Pairing ist aktiviert. Drücke die Pairing-Taste an deinem Gerät.';

  @override
  String get continueToDashboard => 'Zum Dashboard';

  @override
  String get guidedBackToForm => 'Einstellungen bearbeiten';

  @override
  String get guidedStuckTitle => 'Hängst du fest? Frag einen Menschen';

  @override
  String get guidedStuckBody =>
      'Zwei Versuche ohne Verbindung. Sag uns, welchen Hub du hast und was du eingegeben hast, und wir helfen dir, ihn zu finden.';

  @override
  String ladderTriedHint(Object count) {
    return '$count Adressen versucht';
  }

  @override
  String get guidedSaveFailed =>
      'Die Verbindung konnte nicht gespeichert werden. Bitte versuchen Sie es erneut.';

  @override
  String get setupWelcomeTitle => 'Willkommen bei ZigDash';

  @override
  String get setupWelcomeHeadline => 'Dein Zigbee-Zuhause, auf deinem Handy';

  @override
  String get setupWelcomeBody =>
      'Ein kleiner Hub mit Zigbee2MQTT ist alles, was du brauchst: ein SMLIGHT-Hub, ein Raspberry Pi oder ein beliebiger Linux-Rechner. Kein Home Assistant nötig, und wenn du es hast, funktioniert ZigDash auch damit. Alles bleibt lokal, ohne Cloud.';

  @override
  String get setupFindMySetup => 'Mein Setup finden';

  @override
  String get setupErrPageTitle => 'Die Zigbee2MQTT-Seite hat nicht geantwortet';

  @override
  String get setupErrPageBody =>
      'Unter dieser Adresse hat keine Zigbee2MQTT-Seite geantwortet. Öffne sie im Browser dieses Handys, um sie zu prüfen, und kopiere die Adresse genau (mit Port, oft 8080). Wenn die Seite ein Token verlangt, gib stattdessen deine Broker-Daten ein.';

  @override
  String get setupErrPageAction => 'Noch einmal versuchen';

  @override
  String get setupLookWider => 'Im ganzen Netzwerk suchen';

  @override
  String get setupAsk => 'Was steuert dein Zigbee?';

  @override
  String get setupAskZ2m => 'Zigbee2MQTT';

  @override
  String get setupAskZ2mSub =>
      'Auf einem Raspberry Pi, einem Server oder in Docker';

  @override
  String get setupAskHa => 'Home Assistant';

  @override
  String get setupAskHaSub => 'Mit der Zigbee2MQTT-App oder ZHA';

  @override
  String get setupAskSmlight => 'SMLIGHT';

  @override
  String get setupAskSmlightSub => 'Ein SMHUB oder ein SLZB-Adapter';

  @override
  String get setupAskSmlightWhich => 'Welches SMLIGHT-Gerät hast du?';

  @override
  String get setupAskSmhub => 'SMHUB';

  @override
  String get setupAskSmhubSub => 'Zigbee2MQTT läuft auf dem Hub selbst';

  @override
  String get setupAskSlzb => 'Ein SLZB-Adapter';

  @override
  String get setupAskSlzbSub =>
      'SLZB-06, SLZB-MR und andere: nur das Zigbee-Funkmodul';

  @override
  String get setupSlzbWhere =>
      'Dein SLZB ist das Zigbee-Funkmodul. Zigbee2MQTT läuft auf einem anderen Gerät: auf welchem?';

  @override
  String get setupRunningAsk => 'Läuft Zigbee2MQTT schon?';

  @override
  String get setupRunningYes => 'Ja, es läuft';

  @override
  String get setupRunningNotYet => 'Noch nicht';

  @override
  String get setupRunningNotSure => 'Nicht sicher';

  @override
  String get setupRunningYesNote =>
      'Dann erreicht dieses Handy es von hier aus nicht. Meist ist das Handy in einem Gastnetz oder einem anderen WLAN, oder der Broker nimmt nur Verbindungen vom eigenen Gerät an (Mosquitto 2 tut das, bis seine Konfiguration \"listener 1883\" enthält). Gib unten seine Adresse ein, um sie zu prüfen.';

  @override
  String get setupRunningNotYetNote =>
      'ZigDash verbindet sich mit einem Zigbee2MQTT, das schon läuft. Sieh dir an, was du zum Start brauchst, und probiere solange die Demo aus.';

  @override
  String setupRunningNotSureNote(String button) {
    return 'Zigbee2MQTT hat eine eigene Webseite, auf der du deine Zigbee-Geräte koppelst. Wenn du sie schon geöffnet hast, läuft es: tippe unten auf \"$button\". Wenn du sie noch nie gesehen hast, ist es noch nicht eingerichtet.';
  }

  @override
  String get setupRunningWhatToGet => 'Was du brauchst';

  @override
  String get setupAskNothing => 'Noch nichts';

  @override
  String get setupAskNothingSub =>
      'Noch kein Hub oder Zigbee2MQTT, oder noch am Überlegen';

  @override
  String get noHubTitle => 'Noch nichts';

  @override
  String get noHubHeadline => 'Hol dir einen Hub, auf dem Zigbee2MQTT läuft';

  @override
  String get noHubIntro =>
      'ZigDash braucht zu Hause eine kleine Box, auf der Zigbee2MQTT läuft, die freie Software, die mit Zigbee-Geräten spricht. Wähle einen der drei Wege unten, koppel deine Geräte auf seiner Seite, und ZigDash baut das Dashboard. Keine Cloud, kein Konto.';

  @override
  String get noHubSmhub => 'SMLIGHT SMHUB: der einfache Start';

  @override
  String get noHubSmhubBody =>
      'Eine kleine Box mit eingebautem Zigbee2MQTT und Broker. An den Router stecken und auf ihrer Webseite koppeln. Nichts zu installieren.';

  @override
  String get noHubPi => 'Ein Raspberry Pi oder ein beliebiger Linux-Rechner';

  @override
  String get noHubPiBody =>
      'Zigbee2MQTT und den Mosquitto-Broker selbst installieren. Etwa eine Stunde, mit der Anleitung von Zigbee2MQTT.';

  @override
  String get noHubHa => 'Home Assistant';

  @override
  String get noHubHaBody =>
      'Die Apps Mosquitto-Broker und Zigbee2MQTT hinzufügen (Einstellungen › Apps), dann in ZigDash mit deinem Home-Assistant-Login anmelden.';

  @override
  String get noHubRadio =>
      'Ein Pi oder Home Assistant braucht zusätzlich einen Zigbee-Adapter, etwa einen SLZB-06 oder einen Sonoff-Dongle. Der SMHUB hat einen eingebaut.';

  @override
  String get noHubDemoNote =>
      'Sieh dir inzwischen an, wie ZigDash funktioniert, mit einem Beispiel-Zuhause.';

  @override
  String get noHubRemind => 'In einer Woche erinnern';

  @override
  String get noHubRemindSet =>
      'Wir erinnern dich in einer Woche, auf diesem Telefon.';

  @override
  String get noHubHaveOne => 'Ich habe jetzt einen';

  @override
  String get reminderHubTitle => 'Hub angekommen?';

  @override
  String get reminderHubBody =>
      'ZigDash richtet ihn in etwa einer Minute ein. Öffne die App zu Hause, in deinem WLAN.';

  @override
  String get setupAskHaWhich => 'Wie betreibt dein Home Assistant Zigbee?';

  @override
  String get setupAskHaZ2m => 'Die Zigbee2MQTT-App';

  @override
  String get setupAskHaZ2mSub => 'Mit Home Assistant anmelden';

  @override
  String get setupAskHaZha => 'ZHA, das eigene Zigbee von Home Assistant';

  @override
  String get setupAskHaZhaSub => 'Zigbee Home Automation, ohne Zigbee2MQTT';

  @override
  String get setupZ2mPageEntry => 'Mit meiner Zigbee2MQTT-Seite verbinden';

  @override
  String get setupManualEntryAdvanced =>
      'Broker-Daten eingeben (für Fortgeschrittene)';

  @override
  String get z2mPageTitle => 'Deine Zigbee2MQTT-Seite';

  @override
  String get z2mPageBody =>
      'Die Adresse in deinem Browser, wenn die Zigbee2MQTT-Seite offen ist – die, auf der du Geräte anlernst. Kein MQTT-Benutzername oder -Passwort nötig.';

  @override
  String get z2mPageLabel => 'Adresse der Seite';

  @override
  String get z2mPageConnect => 'Verbinden';

  @override
  String z2mPageFoundName(String host, String ip) {
    return '$host gefunden unter $ip';
  }

  @override
  String z2mPageNoName(String host) {
    return 'Für $host hat in diesem Netzwerk nichts geantwortet';
  }

  @override
  String get engineNeedsBrokerTitle =>
      'Automationen brauchen deinen MQTT-Broker';

  @override
  String get engineNeedsBrokerBody =>
      'Dieses Zuhause verbindet sich über die Zigbee2MQTT-Seite, das reicht für deine Dashboards. Automationen, Alarme und Verlauf laufen in der ZigDash Engine auf deinem Hub, und die spricht über deinen MQTT-Broker. Gib seine Daten einmal ein, dann verbindet sich ZigDash ab dann über den Broker.';

  @override
  String get engineNeedsBrokerButton => 'Broker-Daten eingeben';

  @override
  String get connFromPageNote =>
      'Dieses Zuhause verbindet sich über die Zigbee2MQTT-Seite. Gib deinen MQTT-Broker ein (meist dasselbe Gerät, Port 1883), um Automationen, Alarme und Verlauf einzuschalten. Sobald der Broker deine Geräte hat, wechselt ZigDash zu ihm.';

  @override
  String get connBrokerNoDevices =>
      'Verbunden, aber dieser Broker hat keines deiner Geräte. Wenn du den Broker gerade erst eingeschaltet hast, starte Zigbee2MQTT neu, damit es sich mit ihm verbindet.';

  @override
  String connZ2mUses(String server) {
    return 'Zigbee2MQTT nutzt $server';
  }

  @override
  String get connReadingZ2m => 'Zigbee2MQTT-Einstellungen werden gelesen…';

  @override
  String get connKeepPageTitle => 'Weiter die Zigbee2MQTT-Seite nutzen?';

  @override
  String get connKeepPageBodyEmpty =>
      'Dieser Broker hat geantwortet, hat aber keines deiner Geräte, deine Dashboards wären also leer. Zigbee2MQTT nutzt vielleicht einen anderen Broker oder braucht nach dem Einschalten des Brokers einen Neustart.';

  @override
  String get connKeepPageBodyNoAnswer =>
      'Der Broker hat nicht geantwortet, deine Dashboards wären also leer.';

  @override
  String get connKeepPageBodyRefused =>
      'Der Broker hat die Anmeldung abgelehnt, deine Dashboards wären also leer.';

  @override
  String get connKeepPage => 'Zigbee2MQTT-Seite behalten';

  @override
  String get connSaveAnyway => 'Trotzdem speichern';

  @override
  String get connChecking => 'Broker wird geprüft…';

  @override
  String get setupManualEntry => 'Details manuell eingeben';

  @override
  String get setupScanningTitle => 'Verbindung wird gesucht…';

  @override
  String get setupScanningHint =>
      'Halte dieses Gerät im selben lokalen Netzwerk wie deinen Zigbee2MQTT-Host.';

  @override
  String get setupCandidateFound => 'Mögliche Verbindung gefunden';

  @override
  String get setupNoCandidatesTitle => 'Keine Verbindung gefunden';

  @override
  String get setupNoCandidatesBody => 'Wo läuft Zigbee2MQTT?';

  @override
  String get setupGuideHa =>
      'Home Assistant: Prüfe, dass die Apps Mosquitto broker und Zigbee2MQTT installiert sind und laufen (Einstellungen › Apps).';

  @override
  String get setupGuidePi =>
      'Raspberry Pi / Linux: Prüfe, ob dein Broker (z. B. Mosquitto) und der Zigbee2MQTT-Dienst laufen und Port 1883 erreichbar ist.';

  @override
  String get setupGuideSmlight =>
      'SMLIGHT / SMHUB: Öffne die Weboberfläche, gehe zu Einstellungen > MQTT, aktiviere „Allow External“, damit dein Handy den Broker erreicht, und prüfe, dass Zigbee2MQTT läuft.';

  @override
  String get setupTryAgain => 'Erneut versuchen';

  @override
  String get reminderButton => 'Morgen erinnern';

  @override
  String get reminderSet => 'Wir erinnern dich morgen, auf diesem Telefon.';

  @override
  String get reminderNoPermission =>
      'Benachrichtigungen sind für ZigDash aus, daher gibt es keine Erinnerung. Du kannst sie in den Android-Einstellungen einschalten.';

  @override
  String get reminderChannel => 'Einrichtungserinnerung';

  @override
  String get reminderTitle => 'ZigDash fertig einrichten';

  @override
  String get reminderBody =>
      'Zu Hause in deinem WLAN? Tippe, um es erneut zu versuchen: Es dauert etwa eine Minute.';

  @override
  String get setupWelcomeNoZ2m => 'Noch kein Zigbee2MQTT?';

  @override
  String get setupWelcomeDemo => 'Demo-Zuhause ausprobieren';

  @override
  String get setupWelcomeHubs => 'Welcher Hub passt';

  @override
  String get haConnectTitle => 'Über Home Assistant verbinden';

  @override
  String get haConnectIntro =>
      'Melde dich einmal bei Home Assistant an, und ZigDash spricht darüber mit Zigbee2MQTT: zu Hause oder unterwegs, ohne Broker-Einstellungen.';

  @override
  String get haNoneTitle =>
      'ZigDash hat Home Assistant von diesem Handy aus nicht gefunden';

  @override
  String get haNoneOffWifi =>
      'Dieses Handy ist nicht im WLAN. Verbinde dich mit deinem WLAN zu Hause und tippe auf Erneut suchen, oder nutze die Adresse, mit der du Home Assistant von unterwegs öffnest.';

  @override
  String get haNoneOnWifi =>
      'Es ist vielleicht in einem anderen Netzwerk, oder du öffnest es von außen (Nabu Casa, DuckDNS, eigene Domain).';

  @override
  String get haNoneGetAddress => 'Hol dir die Adresse aus Home Assistant:';

  @override
  String get haNoneOpenApp => 'Home-Assistant-App öffnen';

  @override
  String get haNoneAppStep1 =>
      'Öffne in der App Einstellungen › Companion-App.';

  @override
  String get haNoneAppStep2Share =>
      'Tippe auf deinen Server, dann oben auf das Teilen-Symbol, und wähle ZigDash.';

  @override
  String get haNoneAppStep2Copy =>
      'Tippe auf deinen Server, dann oben auf das Teilen-Symbol, und Link kopieren. Komm zurück und tippe auf Einfügen.';

  @override
  String get haNoneBrowserShare =>
      'Öffne Home Assistant in dem Browser, den du dafür nutzt, dann Teilen › ZigDash.';

  @override
  String get haNoneBrowserCopy =>
      'Öffne Home Assistant in dem Browser, den du dafür nutzt, kopiere die Adresse aus der Adresszeile, komm zurück und tippe auf Einfügen.';

  @override
  String get haNoneTypeLabel => 'Oder gib die Adresse ein';

  @override
  String get haNoneLookAgain => 'Erneut suchen';

  @override
  String get haNoneAssistant => 'Unsicher? Frag den Assistenten';

  @override
  String get haConnectAddressHelp =>
      'Die Adresse, mit der du Home Assistant öffnest: 192.168.1.20:8123 oder eine Fernzugriffsadresse wie deine Nabu-Casa- oder Cloudflare-Adresse';

  @override
  String get haConnectSignInHelp =>
      'Die Anmeldung von Home Assistant öffnet sich in deinem Browser. ZigDash sieht dein Passwort nie.';

  @override
  String get haConnectKeeps =>
      'ZigDash behält diese Anmeldung auf deinem Telefon und handelt in Home Assistant als du, nur für MQTT. Beende das jederzeit in Home Assistant unter Profil › Sicherheit.';

  @override
  String get haConnectTokenHelp =>
      'Öffne in Home Assistant dein Profil, dann Sicherheit › Langlebige Zugangstoken › Token erstellen. Kopiere ihn und füge ihn hier ein. ZigDash behält ihn auf diesem Telefon zum Verbinden; lösche ihn in Home Assistant, wann immer du das beenden willst.';

  @override
  String get haConnectWithToken => 'Mit Token verbinden';

  @override
  String get haConnectChecking => 'Home Assistant wird geprüft…';

  @override
  String get setupStillChecking =>
      'Wird noch geprüft. Das kann bis zu 30 Sekunden dauern.';

  @override
  String get aiHelpTitle => 'Hängst du fest? Frag deinen KI-Assistenten';

  @override
  String get aiHelpBody =>
      'ZigDash fasst zusammen, was es gefunden hat, für ChatGPT, Claude, Gemini oder jede KI-App, ohne Passwörter oder Adressen. Du siehst es, bevor es geteilt wird.';

  @override
  String get aiHelpButton => 'KI fragen';

  @override
  String get aiHelpPreviewTitle => 'Was geteilt wird';

  @override
  String get aiHelpShare => 'An eine KI-App teilen';

  @override
  String get aiHelpCopied =>
      'Kopiert. Füge es in einen beliebigen KI-Chat ein.';

  @override
  String get haConnectWhereAddress =>
      'Nicht sicher, welche? Öffne in der Home-Assistant-App Einstellungen › Companion App und tippe auf deinen Server: Dort steht die Adresse. Am Computer ist es die Adresse, die der Browser bei geöffnetem Home Assistant zeigt.';

  @override
  String get haFindLooking => 'Suche Home Assistant in diesem Netzwerk…';

  @override
  String get haFindSeveral =>
      'Mehr als ein Home Assistant gefunden. Tippe auf den gewünschten:';

  @override
  String get haFindNone =>
      'Dieses Handy sieht Home Assistant in diesem WLAN nicht. Nimm die Adresse, die deine Home-Assistant-App öffnet: oft eine Fernzugriffsadresse wie https://abcd1234.ui.nabu.casa oder https://meinzuhause.duckdns.org.';

  @override
  String get haPaste => 'Einfügen';

  @override
  String get haPasteNothing =>
      'In dem, was du kopiert hast, ist keine Adresse.';

  @override
  String get haSharedNote =>
      'Das ist die Adresse, die du geteilt hast. Melde dich an, um zu verbinden.';

  @override
  String get haShareNothing =>
      'Darin war keine Adresse. Öffne in der Home-Assistant-App Einstellungen › Companion App, tippe auf deinen Server und dann oben auf das Teilen-Symbol.';

  @override
  String get haLinkNote =>
      'Das ist die Adresse aus deinem Link. Melde dich an, um zu verbinden.';

  @override
  String get haLinkReferrerNote =>
      'Das ist die Adresse aus dem Link, den du vor der Installation von ZigDash geöffnet hast. Melde dich an, um zu verbinden.';

  @override
  String get haLinkNothing =>
      'Dieser Link enthielt keine Home-Assistant-Adresse. Erstelle einen neuen auf zigdash.app/connect.';

  @override
  String get haNoneComputer => 'Einen Computer nutzen';

  @override
  String get haComputerTitle => 'Einen Computer nutzen';

  @override
  String get haComputerBody =>
      'Öffne auf einem Computer, auf dem Home Assistant geöffnet ist, diese Seite und füge dort die Adresse von Home Assistant ein. Scanne dann den Code mit der Kamera dieses Handys.';

  @override
  String get haComputerCopy => 'Link kopieren';

  @override
  String get setupLinkPending =>
      'Dein Link hat eine Home-Assistant-Adresse mitgebracht. Tippe auf Home Assistant, um sie zu verwenden.';

  @override
  String get setupLinkPendingNothing =>
      'Dein Link enthielt keine Home-Assistant-Adresse. Erstelle einen neuen auf zigdash.app/connect.';

  @override
  String get haHandoverShare =>
      'Am schnellsten: Öffne in der Home-Assistant-App Einstellungen › Companion App, tippe auf deinen Server, dann oben auf das Teilen-Symbol und wähle ZigDash. Im Browser teilst du die Seite mit ZigDash.';

  @override
  String get haHandoverCopy =>
      'Am schnellsten: Öffne in der Home-Assistant-App Einstellungen › Companion App, tippe auf deinen Server, dann oben auf das Teilen-Symbol und auf Link kopieren. Komm zurück und tippe auf Einfügen.';

  @override
  String haConnectOtherNetwork(String network) {
    return 'Diese Adresse liegt in einem anderen Netzwerk als dieses Handy, das in $network ist. Nimm die Adresse, die deine Home-Assistant-App öffnet, oft eine Fernzugriffsadresse, oder verbinde das Handy mit dem Netzwerk von Home Assistant.';
  }

  @override
  String get haConnectLocalNameUnreachable =>
      'Dieses Handy hat den Namen nicht gefunden: Android kann .local-Namen oft nicht öffnen. Gib die IP-Adresse von Home Assistant ein (z. B. 192.168.1.20:8123) oder seine Fernzugriffsadresse.';

  @override
  String get haConnectRemoteUnreachable =>
      'Unter dieser Fernzugriffsadresse hat nichts geantwortet. Öffne sie im Browser dieses Handys, um zu prüfen, ob sie funktioniert, und kopiere sie genau so, wie deine Home-Assistant-App sie zeigt.';

  @override
  String get setupNoWifiHa => 'Home Assistant? Anmelden';

  @override
  String get haConnectNotAdmin =>
      'Dein Home-Assistant-Benutzer ist kein Administrator. ZigDash braucht einen für das MQTT von Home Assistant. Melde dich als Administrator an oder füge einen Token ein, den ein Administrator erstellt hat.';

  @override
  String get haConnectNoMqtt =>
      'Dieses Home Assistant hat keine MQTT-Integration. Zigbee2MQTT braucht auch eine: Füge in Home Assistant die App Mosquitto broker (Einstellungen › Apps) und die MQTT-Integration hinzu und versuche es dann erneut.';

  @override
  String haConnectZhaFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte',
      one: '1 Gerät',
    );
    return 'Dein Zigbee läuft in ZHA, dem eigenen Zigbee von Home Assistant ($_temp0). ZigDash arbeitet mit Zigbee2MQTT und kann sie daher nicht anzeigen. Der Umzug zu Zigbee2MQTT bedeutet, deine Geräte neu zu koppeln; die Anleitung zeigt zwei Wege.';
  }

  @override
  String get haConnectZhaMove => 'Umzug von ZHA';

  @override
  String get haConnectNoMqttNoApps =>
      'Dieses Home Assistant hat keine MQTT-Integration und keine Apps (es läuft als Container), daher laufen Mosquitto und Zigbee2MQTT als eigene Container daneben. Wenn sie schon laufen, verbinde ZigDash direkt mit Mosquitto. Oder füge in Home Assistant die MQTT-Integration hinzu und versuche es dann erneut.';

  @override
  String get haConnectNoAppsGuide => 'So verbindest du';

  @override
  String get zhaMoveBody =>
      'ZigDash arbeitet mit Zigbee2MQTT. Umziehen heißt, deine Geräte neu zu koppeln. Home Assistant kann sie weiter nutzen, sobald du seine MQTT-Integration hinzufügst.';

  @override
  String get zhaMoveWaySecond =>
      'Zweiter Adapter: Raum für Raum, ZHA läuft weiter';

  @override
  String get zhaMoveWaySame => 'Gleicher Adapter: kostenlos, alles auf einmal';

  @override
  String get zhaMoveReadSteps => 'Schritte lesen';

  @override
  String get zhaMoveImMoving => 'Ich ziehe um';

  @override
  String get zhaMoveNotNow => 'Nicht jetzt';

  @override
  String get zhaMovingNoted =>
      'Notiert. Wenn Zigbee2MQTT läuft, öffne die Einrichtung: ZigDash findet es und bietet dir deine Namen und Räume aus Home Assistant an.';

  @override
  String get setupMovingTitle => 'Mit deinem neuen Zigbee2MQTT verbinden';

  @override
  String get setupMovingBody =>
      'Umzug von ZHA? Sobald Zigbee2MQTT läuft, sucht ZigDash es in deinem Netzwerk.';

  @override
  String get haConnectSignInFailed =>
      'Die Anmeldung wurde nicht abgeschlossen. Versuche es erneut oder nutze einen langlebigen Token.';

  @override
  String get setupHaShortcut =>
      'Zigbee2MQTT läuft in Home Assistant? Broker und MQTT-Login überspringen: mit Ihrem Home-Assistant-Administratorkonto anmelden. Das klappt aus jedem Netzwerk.';

  @override
  String get haConnectButton => 'Über Home Assistant verbinden';

  @override
  String get haConnectManualLink =>
      'Nutzt du Home Assistant? Verbinde dich stattdessen darüber';

  @override
  String get haConnectEmptyNote =>
      'Erreicht dieses Telefon den Broker nicht? Home Assistant kann die Verbindung für dich übernehmen.';

  @override
  String get haHomeConnected => 'Verbunden über Home Assistant';

  @override
  String get haHomeChange =>
      'Wenn die Anmeldung nicht mehr funktioniert, auf einem neuen Telefon oder nachdem du den Token in Home Assistant entfernt hast, melde dich hier erneut an. Beenden kannst du sie auch in Home Assistant unter Profil › Sicherheit.';

  @override
  String get haHomeSignInAgain => 'Erneut anmelden';

  @override
  String get haHomeRemote =>
      'Fernzugriffsadresse von Home Assistant (optional)';

  @override
  String get setupAuthTitle => 'Dieser Broker benötigt einen Login';

  @override
  String setupAuthBody(Object host) {
    return 'Gib den MQTT-Benutzernamen und das Passwort für $host ein.';
  }

  @override
  String get setupAuthRejectedBody =>
      'Benutzername oder Passwort wurden abgelehnt. Prüfe sie und versuche es erneut.';

  @override
  String get setupAuthRejectedZ2m =>
      'Zigbee2MQTT meldet sich bereits bei diesem Broker an: Seine Weboberfläche zeigt den Benutzernamen unter Einstellungen › MQTT. Nutze diesen Benutzer und sein Passwort.';

  @override
  String get setupAuthWhich =>
      'Das ist der MQTT-Login, nicht das Passwort der Weboberfläche deines Hubs.';

  @override
  String get setupAuthHintHa =>
      'Home Assistant: Verwende einen Home-Assistant-Benutzer. Die meisten legen unter Einstellungen › Personen › Benutzer einen nur für MQTT an, und die App Mosquitto broker akzeptiert ihn.';

  @override
  String get setupAuthHintPi =>
      'Raspberry Pi oder Docker: Benutzer und Passwort aus der Passwortdatei von Mosquitto, dieselben wie in der configuration.yaml von Zigbee2MQTT unter mqtt.';

  @override
  String get setupAuthHintSmlight =>
      'SMLIGHT: der Login auf der Weboberfläche des Hubs unter Settings › MQTT. Oder schalte dort Allow Anonymous ein und speichere: dann ist kein Login nötig.';

  @override
  String get setupVerifyingTitle => 'Verbindung wird geprüft…';

  @override
  String get setupReviewTitle => 'Deine Geräte';

  @override
  String setupReviewSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte gefunden.',
      one: '1 Gerät gefunden.',
    );
    return '$_temp0 Wähle, was auf dein erstes Dashboard kommt.';
  }

  @override
  String get setupReviewLastStep =>
      'Letzter Schritt: Hake die gewünschten Geräte an und tippe unten auf Dashboard erstellen.';

  @override
  String get setupLeaveTitle => 'Dashboard erstellen?';

  @override
  String get setupLeaveBody =>
      'Deine Geräte sind gefunden. Erstelle das Dashboard jetzt oder beginne die Einrichtung neu und verliere diese Liste.';

  @override
  String get setupStartOver => 'Neu beginnen';

  @override
  String setupCreateWithCount(Object count) {
    return 'Dashboard mit $count erstellen';
  }

  @override
  String get setupReviewNoneSelected =>
      'Noch nichts ausgewählt. Wähle die Geräte für dein Dashboard aus, oder erstelle es leer und füge Kacheln später hinzu.';

  @override
  String get setupCreateEmpty => 'Leeres Dashboard erstellen';

  @override
  String get setupGroupOther => 'Andere Geräte';

  @override
  String get setupGroupUnsupported => 'Nicht unterstützte Geräte';

  @override
  String get setupCreatingTitle => 'Dein Dashboard wird erstellt…';

  @override
  String get setupReadyTitle => 'Dein Dashboard ist bereit';

  @override
  String setupReadyBody(Object count) {
    return '$count Steuerelemente erstellt.';
  }

  @override
  String get setupOpenDashboard => 'Dashboard öffnen';

  @override
  String get setupErrUnreachableTitle => 'Diese Adresse ist nicht erreichbar';

  @override
  String get setupErrUnreachableBody =>
      'Dieses Gerät und der Zigbee2MQTT-Host können sich gegenseitig nicht erreichen. Prüfe, ob beide im selben lokalen Netzwerk sind.';

  @override
  String get setupErrUnreachableAction => 'Erneut versuchen';

  @override
  String get setupErrPortClosedTitle => 'Auf diesem Port antwortet nichts';

  @override
  String get setupErrPortClosedBody =>
      'Der Host ist erreichbar, aber kein MQTT-Broker hat geantwortet. Prüfe, ob der Broker läuft und der Port stimmt.';

  @override
  String get setupErrPortClosedAction => 'Erneut versuchen';

  @override
  String get setupErrAuthRequiredTitle => 'Login erforderlich';

  @override
  String get setupErrAuthRequiredBody =>
      'Dieser Broker benötigt Benutzername und Passwort.';

  @override
  String get setupErrAuthRequiredAction => 'Login eingeben';

  @override
  String get setupErrAuthRejectedTitle => 'Login abgelehnt';

  @override
  String get setupErrAuthRejectedBody =>
      'Der Broker hat diese Zugangsdaten abgelehnt.';

  @override
  String get setupErrAuthRejectedAction => 'Erneut versuchen';

  @override
  String get setupErrNotZ2mTitle => 'Hier ist kein Zigbee2MQTT';

  @override
  String get setupErrNotZ2mBody =>
      'Hier antwortet ein MQTT-Broker, aber es wurden keine Zigbee2MQTT-Topics gefunden. Es könnte ein anderer Broker sein.';

  @override
  String get setupErrNotZ2mAction => 'Anderen wählen';

  @override
  String get setupErrNoDevicesBody =>
      'Zigbee2MQTT läuft und hat noch keine Geräte. Kopple das erste hier.';

  @override
  String get setupErrNoDevicesAction => 'Erneut prüfen';

  @override
  String get setupErrZ2mStoppedTitle => 'Zigbee2MQTT ist gestoppt';

  @override
  String get setupErrZ2mStoppedBody =>
      'Dein MQTT-Broker antwortet, aber Zigbee2MQTT läuft nicht. Starte Zigbee2MQTT und versuche es dann noch einmal.';

  @override
  String get setupErrListMissingTitle =>
      'Zigbee2MQTT hat seine Geräteliste nicht gesendet';

  @override
  String get setupErrListMissingBody =>
      'Zigbee2MQTT antwortet, aber seine Geräteliste kam nicht. Das passiert meist nach einem Neustart des MQTT-Brokers: Zigbee2MQTT vor 2.14.2 sendet die Liste erst nach einem eigenen Neustart wieder. Starte Zigbee2MQTT neu (oder aktualisiere es) und versuche es dann noch einmal.';

  @override
  String get setupErrListMissingAction => 'Noch einmal versuchen';

  @override
  String get setupErrHaNoZ2mTitle =>
      'Kein Zigbee2MQTT in diesem Home Assistant';

  @override
  String get setupErrHaNoZ2mBody =>
      'Du bist bei Home Assistant angemeldet, aber Zigbee2MQTT sendet nichts über sein MQTT. Wenn deine Zigbee-Geräte in ZHA sind (dem eingebauten Zigbee von Home Assistant), kann ZigDash sie nicht sehen: Es funktioniert mit Zigbee2MQTT. Wenn du die Zigbee2MQTT-App nutzt, öffne sie unter Einstellungen › Apps, prüfe, dass sie gestartet ist, und versuche es dann erneut.';

  @override
  String get setupErrHaNoZ2mAction => 'Noch einmal versuchen';

  @override
  String get setupErrScanFailedTitle => 'Kein lokales Netzwerk';

  @override
  String get setupErrScanFailedBody =>
      'Das lokale Netzwerk dieses Geräts konnte nicht ermittelt werden. Verbinde dich mit WLAN und versuche es erneut.';

  @override
  String get setupErrScanFailedAction => 'Erneut versuchen';

  @override
  String get setupNoWifiTitle => 'Dein Handy ist nicht im WLAN';

  @override
  String get setupNoWifiMobileData =>
      'Es nutzt mobile Daten und sieht deshalb die Geräte zu Hause nicht. Schalte WLAN ein und verbinde dich mit deinem Heimnetz: Die Einrichtung startet dann von selbst neu.';

  @override
  String get setupNoWifiOffline =>
      'Dein Handy hat keine Netzwerkverbindung. Schalte WLAN ein und verbinde dich mit deinem Heimnetz: Die Einrichtung startet dann von selbst neu.';

  @override
  String get setupNoWifiUnknown =>
      'ZigDash findet die WLAN-Adresse deines Handys nicht. Prüfe, ob WLAN an und mit deinem Heimnetz verbunden ist: Die Einrichtung startet dann von selbst neu. Im VPN oder unterwegs? Gib die Daten manuell ein.';

  @override
  String get setupOpenWifiSettings => 'WLAN-Einstellungen öffnen';

  @override
  String get setupWaitingForWifi => 'Warte auf WLAN…';

  @override
  String get setupErrSaveFailedTitle => 'Speichern fehlgeschlagen';

  @override
  String get setupErrSaveFailedBody =>
      'Das Speichern deines Setups ist fehlgeschlagen. Es wurde nichts zur Hälfte gespeichert — du kannst es sicher erneut versuchen.';

  @override
  String get setupErrSaveFailedAction => 'Erneut versuchen';

  @override
  String get setupErrUnknownTitle => 'Etwas ist schiefgelaufen';

  @override
  String get setupErrUnknownBody => 'Ein unerwarteter Fehler ist aufgetreten.';

  @override
  String get setupErrUnknownAction => 'Erneut versuchen';

  @override
  String get setupErrLoginNoAnswerTitle =>
      'Der Broker hat nicht auf die Anmeldung geantwortet';

  @override
  String get setupErrLoginNoAnswerBody =>
      'Dein Broker wurde gefunden, hat aber nicht rechtzeitig auf Benutzername und Passwort geantwortet. Die App Mosquitto broker von Home Assistant prüft Anmeldungen bei Home Assistant, was auf einem Raspberry Pi einige Sekunden dauern kann. Versuche es erneut und prüfe, dass dieser Benutzer in Home Assistant existiert. Auf einem SMLIGHT-Hub schalte stattdessen Allow Anonymous unter Settings › MQTT ein, dann ist kein Login nötig.';

  @override
  String get setupErrLoginNoAnswerAction => 'Erneut versuchen';

  @override
  String get setupErrTlsUntrustedTitle =>
      'Dein Handy vertraut dem Zertifikat dieses Brokers nicht';

  @override
  String get setupErrTlsFailedTitle =>
      'Verschlüsselte Verbindung fehlgeschlagen';

  @override
  String get setupErrTlsAction => 'Einstellungen bearbeiten';

  @override
  String get setupNoZ2mTitle =>
      'Dein Broker funktioniert, aber Zigbee2MQTT veröffentlicht hier nichts';

  @override
  String setupNoZ2mBody(String base) {
    return 'Wir haben auf $base/bridge gelauscht und nichts gehört.';
  }

  @override
  String get setupBaseTopicQuestion => 'Anderes Basis-Topic?';

  @override
  String get setupGuidesTitle => 'Zigbee2MQTT einrichten';

  @override
  String get setupTryDemoMeanwhile => 'Solange die Demo ausprobieren';

  @override
  String get setupPlatformQuestion =>
      'Während wir suchen: Wo läuft Zigbee2MQTT?';

  @override
  String get setupPlatformQuestionDone => 'Wo läuft Zigbee2MQTT?';

  @override
  String get setupScanDoneTitle => 'Wähle eine Verbindung';

  @override
  String get setupScanDoneHint =>
      'Mehr als ein Broker hat geantwortet. Wähle den, den Zigbee2MQTT nutzt.';

  @override
  String get setupPlatformHa => 'Home Assistant';

  @override
  String get setupPlatformSmlight => 'SMHUB';

  @override
  String get setupPlatformPi => 'Raspberry Pi oder Docker';

  @override
  String get setupPlatformZha => 'ZHA, kein Zigbee2MQTT';

  @override
  String get setupZhaNote =>
      'ZigDash zeigt Geräte aus Zigbee2MQTT und sieht daher keine Geräte in ZHA, dem eigenen Zigbee von Home Assistant. Probiere das Demo-Zuhause aus, um zu sehen, wie ZigDash funktioniert.';

  @override
  String get setupPlatformNotSure => 'Weiß nicht';

  @override
  String setupScanProgress(int checked, int total) {
    return '$checked von $total Adressen geprüft';
  }

  @override
  String get setupScanHintHa => 'Suche Home Assistant und seinen MQTT-Broker…';

  @override
  String get setupScanHintSmlight => 'Suche deinen SMHUB…';

  @override
  String get setupScanHintPi => 'Suche einen MQTT-Broker in deinem Netzwerk…';

  @override
  String setupHubSeenHa(String host) {
    return 'Home Assistant unter $host gefunden';
  }

  @override
  String setupHubSeenZ2m(String host) {
    return 'Zigbee2MQTT unter $host gefunden';
  }

  @override
  String setupHubSeenSmlight(String host) {
    return 'Deinen SMLIGHT-Hub unter $host gefunden';
  }

  @override
  String get setupHubSeenHint => 'Suche noch seinen MQTT-Broker…';

  @override
  String get setupNoBrokerHaTitle =>
      'Home Assistant gefunden, aber kein MQTT-Broker';

  @override
  String setupNoBrokerHaBody(String host) {
    return 'Home Assistant läuft unter $host, aber auf MQTT-Port 1883 antwortet nichts. Öffne in Home Assistant Einstellungen › Apps, installiere und starte die App Mosquitto broker und versuche es dann erneut.';
  }

  @override
  String get setupNoBrokerHaZha =>
      'Nutzt du das eingebaute Zigbee von Home Assistant (ZHA) statt Zigbee2MQTT? ZigDash funktioniert nur mit Zigbee2MQTT und sieht ZHA-Geräte daher nicht. Die Demo zeigt, was du bekommen würdest.';

  @override
  String get setupNoBrokerHaDocker =>
      'Keine Apps in den Einstellungen deines Home Assistant? Dann läuft es in Docker (Home Assistant Container), das keine Apps hat: Mosquitto läuft in einem eigenen Container. Gib unten die Adresse des Rechners ein, auf dem er läuft.';

  @override
  String get setupVpnHint =>
      'Ein VPN ist aktiv und kann dein Heimnetz vor der Suche verbergen. Wenn du zu Hause bist, schalte das VPN aus und tippe auf Erneut versuchen. Oder lass es an und erlaube in den Einstellungen der VPN-App den Zugriff aufs lokale Netzwerk (LAN).';

  @override
  String get setupNoBrokerZ2mTitle =>
      'Zigbee2MQTT gefunden, aber sein Broker ist nicht erreichbar';

  @override
  String setupNoBrokerZ2mBody(String host) {
    return 'Zigbee2MQTT läuft unter $host, aber sein MQTT-Broker nimmt keine Verbindungen von deinem Handy an. Mosquitto 2 hört nur auf dem Hub selbst, bis in seiner Konfiguration \'listener 1883\' und \'allow_anonymous true\' (oder ein Login) stehen. Starte ihn neu und versuche es dann erneut.';
  }

  @override
  String get setupNoBrokerSmlightTitle =>
      'SMLIGHT-Hub gefunden, aber MQTT ist aus';

  @override
  String setupNoBrokerSmlightBody(String host) {
    return 'Dein Hub läuft unter $host, aber sein MQTT-Broker ist nicht erreichbar. Öffne in der Web-Oberfläche des Hubs Settings › MQTT, schalte Allow External ein und prüfe, dass Zigbee2MQTT läuft. Dann versuche es erneut.';
  }

  @override
  String get setupZ2mAsking => 'Frage Zigbee2MQTT, wo sein Broker ist…';

  @override
  String get setupZ2mLocalOnlyTitle =>
      'Dein Broker nimmt nur Verbindungen vom eigenen Gerät an';

  @override
  String setupZ2mLocalOnlyBody(String server) {
    return 'Zigbee2MQTT nutzt $server, und von deinem Handy aus antwortet dort nichts. Mosquitto 2 macht das standardmäßig so. Füge diese zwei Zeilen in mosquitto.conf ein, starte Mosquitto neu und versuche es dann erneut:';
  }

  @override
  String get setupZ2mLocalOnlyNote =>
      'Lieber mit Login statt offenem Zugang? Nutze eine password_file statt allow_anonymous.';

  @override
  String get setupZ2mNameOnlyTitle =>
      'Zigbee2MQTT erreicht seinen Broker über einen Namen, den dein Handy nicht nutzen kann';

  @override
  String setupZ2mNameOnlyBody(String server, String name, int port) {
    return 'Zigbee2MQTT nutzt $server. „$name“ ist ein Name, den nur der Rechner von Zigbee2MQTT kennt, ein Docker-Dienst oder ein Hostname. Gib stattdessen die IP-Adresse des Broker-Rechners mit Port $port ein. Läuft der Broker in einem Container, muss sein Port auch auf dem Rechner veröffentlicht sein (ports: \"$port:$port\").';
  }

  @override
  String get setupZ2mTokenRequired =>
      'Die Webseite von Zigbee2MQTT ist mit einem Token geschützt, daher konnte die App nicht lesen, wo ihr Broker ist. Gib die Broker-Adresse aus den Zigbee2MQTT-Einstellungen › MQTT ein.';

  @override
  String setupZ2mUnreachable(String server) {
    return 'Zigbee2MQTT nutzt den Broker unter $server, aber er hat deinem Handy nicht geantwortet. Prüfe, ob der Broker läuft und dein Handy im selben Netzwerk ist.';
  }

  @override
  String setupConnectTo(String host) {
    return 'Mit $host verbinden';
  }

  @override
  String get setupNotFoundHa =>
      'Kein Home Assistant in diesem Netzwerk gefunden. Prüfe, ob dein Handy im selben WLAN wie Home Assistant ist (kein Gast-WLAN), und versuche es erneut. Wenn du die Adresse kennst, gib sie unten ein.';

  @override
  String get setupNotFoundSmlight =>
      'Kein SMLIGHT-Hub in diesem Netzwerk gefunden. Prüfe, ob der Hub eingeschaltet und dein Handy im selben WLAN ist, und versuche es erneut. Wenn du die Adresse kennst, gib sie unten ein.';

  @override
  String get setupNotFoundPi =>
      'Kein MQTT-Broker in diesem Netzwerk gefunden. Prüfe, ob Mosquitto läuft und im Netzwerk lauscht (Port 1883) und ob dein Handy im selben WLAN ist. Dann versuche es erneut.';

  @override
  String get setupAddressQuestionHa => 'Wo öffnest du Home Assistant?';

  @override
  String get setupAddressQuestionSmlight =>
      'Wie lautet die Adresse deines SMLIGHT-Hubs?';

  @override
  String get setupAddressWhereSmlight =>
      'Öffne die Webseite deines Hubs: smhub.local, bei frühen Hubs smhub.local:3000. Auf dem Dashboard zeigt der Kasten Network die Adresse neben IPv4. Gib sie hier ein. Öffnet sich die Seite nicht, zeigt die App deines Routers den Hub als SMHUB mit seiner IP.';

  @override
  String get setupAddressSlzbSmlight =>
      'Ein SLZB-06, MR oder UltimaX ist nur das Zigbee-Funkmodul und hat keinen Broker. Gib stattdessen die Adresse des Computers ein, auf dem Zigbee2MQTT und Mosquitto laufen.';

  @override
  String get setupAddressQuestionPi =>
      'Wie lautet die Adresse des Rechners, auf dem Mosquitto läuft?';

  @override
  String get setupAddressQuestionAny =>
      'Wie lautet die Adresse deines Hubs oder des Rechners, auf dem Zigbee2MQTT läuft?';

  @override
  String get setupAddressHint =>
      'Eine Adresse wie 192.168.1.20, ein Name oder der Link aus deinem Browser';

  @override
  String get setupAddressCheck => 'Diese Adresse prüfen';

  @override
  String setupAddressNothing(String host) {
    return 'Unter $host hat nichts geantwortet. Prüfe die Adresse und ob dein Handy im selben WLAN ist.';
  }

  @override
  String setupAddressNotResolved(String host) {
    return '$host konnte nicht aufgelöst werden. Namen auf .local scheitern unter Android oft; versuche stattdessen die IP-Adresse. Home Assistant zeigt sie unter Einstellungen › System › Netzwerk.';
  }

  @override
  String setupAddressNotResolvedHa(String host, String button) {
    return '$host ist von diesem Telefon aus nicht auffindbar; Android kann .local-Namen oft nicht auflösen. Tippe oben auf $button und nutze die Adresse, mit der du Home Assistant im Browser öffnest, oder gib hier die IP-Adresse ein. Home Assistant zeigt sie unter Einstellungen › System › Netzwerk.';
  }

  @override
  String setupAddressNotLocal(String host) {
    return '$host liegt nicht in deinem Heimnetz. Verwende die Adresse, die in deinem WLAN funktioniert, keinen Fernzugriffslink wie Nabu Casa oder DuckDNS.';
  }

  @override
  String get setupAddressInvalid => 'Gib zuerst eine Adresse ein.';

  @override
  String get setupChoicesTitle => 'Was davon passt zu dir?';

  @override
  String get setupChoiceNoHub => 'Ich habe noch keinen Hub';

  @override
  String get setupChoiceNoHubSub =>
      'Kleine Hubs ansehen, auf denen Zigbee2MQTT läuft';

  @override
  String get setupChoiceHa => 'Ich nutze Home Assistant';

  @override
  String get setupChoiceHaSub => 'Unter homeassistant.local suchen';

  @override
  String get setupChoiceHaNote =>
      'ZigDash verbindet sich mit dem MQTT-Broker von Home Assistant, der App Mosquitto broker unter Einstellungen › Apps, und Zigbee2MQTT muss ihn auch nutzen. Wenn homeassistant.local nicht gefunden wird, gib unten die IP-Adresse von Home Assistant ein. Du findest sie unter Einstellungen › System › Netzwerk.';

  @override
  String get setupChoiceOther => 'Mein Hub ist in einem anderen Netzwerk';

  @override
  String get setupChoiceOtherSub => 'Ein Gast-WLAN oder ein zweiter Router';

  @override
  String get setupChoiceOtherNote =>
      'Dein Handy muss deinen Hub erreichen können. Ein Gast-WLAN oder ein zweiter Router mit eigenem WLAN trennt die beiden. Verbinde dich mit dem WLAN, in dem dein Hub ist, und tippe auf Erneut versuchen. Oder gib unten die IP-Adresse des Hubs ein oder probiere einen dieser üblichen Namen:';

  @override
  String guidedHostYourPhone(String ip, String prefix) {
    return 'Dein Handy hat $ip, der Hub beginnt also meist mit $prefix.';
  }

  @override
  String get guidedHostHa =>
      'Nutzt du Home Assistant? Der Host ist die Adresse, mit der du Home Assistant öffnest, Port 1883.';

  @override
  String get demoBannerText => 'Du bist im Demomodus';

  @override
  String get demoBannerAction => 'Dein Zuhause verbinden';

  @override
  String get deviceOn => 'An';

  @override
  String get deviceOff => 'Aus';

  @override
  String get deviceOpen => 'Offen';

  @override
  String get deviceClosed => 'Geschlossen';

  @override
  String get deviceMotion => 'Bewegung';

  @override
  String get deviceClear => 'Ruhig';

  @override
  String get deviceLeakDetected => 'Leck erkannt';

  @override
  String get deviceSmokeDetected => 'Rauch erkannt';

  @override
  String get deviceGasDetected => 'Gas erkannt';

  @override
  String get deviceWaiting => 'Wartet auf erste Meldung';

  @override
  String deviceEndpointsOnOff(int on, int off) {
    return '$on an · $off aus';
  }

  @override
  String get deviceBrightness => 'Helligkeit';

  @override
  String get deviceWhite => 'Weiß';

  @override
  String get deviceColor => 'Farbe';

  @override
  String get deviceHue => 'Farbton';

  @override
  String get devicePosition => 'Position';

  @override
  String get deviceControls => 'Steuerung';

  @override
  String deviceBattery(int percent) {
    return 'Batterie $percent %';
  }

  @override
  String get deviceToggle => 'Ein- oder ausschalten';

  @override
  String get deviceMore => 'Mehr';

  @override
  String get sectionLights => 'Licht';

  @override
  String get sectionSwitchesCovers => 'Schalter und Rollos';

  @override
  String get sectionSensors => 'Sensoren';

  @override
  String get sectionOther => 'Sonstiges';

  @override
  String get homeFirstName => 'Mein Zuhause';

  @override
  String homeNumberedName(int number) {
    return 'Zuhause $number';
  }

  @override
  String get dashAddTile => 'Kachel hinzufügen';

  @override
  String get addTileSearch => 'Geräte suchen';

  @override
  String get addTileNotOnDashboard => 'Auf keinem Dashboard';

  @override
  String get addTileAllDevices => 'Alle Geräte';

  @override
  String get addTileReading => 'Messwert';

  @override
  String get addTileReadingSubtitle => 'Ein Wert von einem Gerät oder Topic';

  @override
  String get readingShowAs => 'Anzeigen als';

  @override
  String get readingStyleValue => 'Wert';

  @override
  String get readingStyleGauge => 'Messanzeige';

  @override
  String get gaugeBands => 'Farbbereiche';

  @override
  String get gaugeBandsHelper =>
      'Bis zu drei. Der Bereich, in dem der Wert liegt, färbt den Bogen.';

  @override
  String get gaugeBandFrom => 'Von';

  @override
  String get gaugeBandTo => 'Bis';

  @override
  String get gaugeBandAdd => 'Bereich hinzufügen';

  @override
  String get gaugeBandRemove => 'Bereich entfernen';

  @override
  String get gaugeToneNormal => 'Normal';

  @override
  String get gaugeToneGood => 'Gut';

  @override
  String get gaugeToneAttention => 'Achtung';

  @override
  String get addTileCustom => 'Eigene MQTT-Kachel';

  @override
  String get addTileCustomSubtitle => 'Jeder Kacheltyp, per Topic eingerichtet';

  @override
  String get addTileNoDevices =>
      'Keine Geräte. Verbinde dich mit deinem Broker oder kopple ein Gerät in Zigbee2MQTT.';

  @override
  String get addTileAdd => 'Hinzufügen';

  @override
  String get addTileName => 'Name';

  @override
  String addTileNameHint(String model) {
    return 'z. B. $model';
  }

  @override
  String get addTileSection => 'Bereich';

  @override
  String get addTileNoSection => 'Kein Bereich';

  @override
  String get addTileSize => 'Größe';

  @override
  String get deviceClassColorLight => 'Farblicht';

  @override
  String get deviceClassLight => 'Licht';

  @override
  String get deviceClassSwitch => 'Schalter oder Steckdose';

  @override
  String get deviceClassCover => 'Rollo';

  @override
  String get deviceClassLeak => 'Leck oder Rauch';

  @override
  String get deviceClassContact => 'Kontakt';

  @override
  String get deviceClassMotion => 'Bewegung';

  @override
  String get deviceClassClimate => 'Klimasensor';

  @override
  String get deviceClassGeneric => 'Gerät';

  @override
  String get deviceNotResponding => 'Reagiert nicht';

  @override
  String get homeAdd => 'Zuhause hinzufügen';

  @override
  String get homeManage => 'Zuhause verwalten';

  @override
  String get homeSwitch => 'Zuhause wechseln';

  @override
  String get navDevices => 'Geräte';

  @override
  String get navScenes => 'Szenen';

  @override
  String get devicesNewDot => 'Neue Geräte';

  @override
  String get editEditing => 'Bearbeiten';

  @override
  String get editDashboard => 'Dashboard';

  @override
  String get editDone => 'Fertig';

  @override
  String get editAddSection => 'Bereich hinzufügen';

  @override
  String get editSectionName => 'Name des Bereichs';

  @override
  String get editRenameSection => 'Bereich umbenennen';

  @override
  String get editDeleteSection => 'Bereich löschen';

  @override
  String get editDeleteSectionBody => 'Was soll mit seinen Kacheln passieren?';

  @override
  String get editKeepTiles => 'Kacheln behalten, Bereich entfernen';

  @override
  String get editDeleteTiles => 'Kacheln auch löschen';

  @override
  String get editMoveToSection => 'In Bereich verschieben';

  @override
  String get editEditTile => 'Kachel bearbeiten';

  @override
  String get editRemove => 'Vom Dashboard entfernen';

  @override
  String get editRemoved => 'Kachel entfernt';

  @override
  String get editUndo => 'Rückgängig';

  @override
  String get editReplaceWithDevice => 'Durch Gerätekachel ersetzen';

  @override
  String get editMoveEarlier => 'Nach vorne';

  @override
  String get editMoveLater => 'Nach hinten';

  @override
  String editUnassigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte sind auf keinem Dashboard',
      one: '1 Gerät ist auf keinem Dashboard',
    );
    return '$_temp0';
  }

  @override
  String get editTileActions => 'Kacheloptionen';

  @override
  String get editSave => 'Speichern';

  @override
  String get editCancel => 'Abbrechen';

  @override
  String get ageJustNow => 'Gerade eben';

  @override
  String ageMinutes(int n) {
    return 'vor $n Min.';
  }

  @override
  String ageHours(int n) {
    return 'vor $n Std.';
  }

  @override
  String get statusCantReach => 'Broker nicht erreichbar';

  @override
  String get statusWhy => 'Warum?';

  @override
  String get statusWhyTitle => 'Dein Broker antwortet nicht';

  @override
  String get statusWhyBody =>
      'ZigDash versucht es selbst weiter. Bis dahin zeigen die Kacheln ihre letzten bekannten Werte, abgeblendet und mit Alter. Prüfe, ob der Broker läuft und das Handy im selben Netz ist, oder teste die Verbindung in ihren Einstellungen.';

  @override
  String get statusSettings => 'Verbindungseinstellungen';

  @override
  String get deviceAddToDashboard => 'Zu einem Dashboard hinzufügen';

  @override
  String get deviceDismiss => 'Ausblenden';

  @override
  String get devicesFilterAll => 'Alle';

  @override
  String devicesFilterAttention(int count) {
    return 'Braucht Aufmerksamkeit · $count';
  }

  @override
  String devicesFilterUnassigned(int count) {
    return 'Auf keinem Dashboard · $count';
  }

  @override
  String get devicesNoMatch => 'Keine passenden Geräte';

  @override
  String get deviceBatteryLow => 'Akku schwach';

  @override
  String get deviceLinkWeak => 'Schwach';

  @override
  String get deviceUnsupported => 'Von Zigbee2MQTT nicht unterstützt';

  @override
  String get deviceInterviewFailed => 'Kopplung nicht abgeschlossen';

  @override
  String get deviceNoReport => 'Noch keine Meldung';

  @override
  String get devicesAvailabilityOff =>
      'Die Verfügbarkeit in Zigbee2MQTT ist aus, daher werden Offline-Geräte als „Reagiert nicht“ angezeigt.';

  @override
  String get devicesAvailabilityHow => 'So schaltest du sie ein';

  @override
  String get devicesDotBattery => 'Akku schwach';

  @override
  String get deviceDetails => 'Gerätedetails';

  @override
  String get deviceGone => 'Dieses Gerät ist nicht mehr in Zigbee2MQTT.';

  @override
  String get deviceControlTitle => 'Steuerung';

  @override
  String get deviceReadingsTitle => 'Messwerte';

  @override
  String get deviceHealthTitle => 'Zustand';

  @override
  String get deviceOnDashboards => 'Auf Dashboards';

  @override
  String get deviceUnsupportedBody =>
      'Zigbee2MQTT unterstützt dieses Gerät noch nicht, daher gibt es nichts zu steuern.';

  @override
  String get deviceAddReadingTile => 'Als Messwert-Kachel hinzufügen';

  @override
  String get deviceAddReadingTo => 'Zu welchem Dashboard hinzufügen?';

  @override
  String deviceAddedTo(Object dashboard) {
    return 'Zu $dashboard hinzugefügt';
  }

  @override
  String get deviceLinkQuality => 'Linkqualität';

  @override
  String get deviceLinkGood => 'Gut';

  @override
  String get devicePowerSource => 'Stromquelle';

  @override
  String get devicePowerBattery => 'Akku';

  @override
  String get devicePowerMains => 'Netzstrom';

  @override
  String get deviceLastHeard => 'Zuletzt gehört';

  @override
  String get deviceAvailability => 'Verfügbarkeit';

  @override
  String get deviceAvailabilityOff => 'In Zigbee2MQTT aus';

  @override
  String get settingsPrivacy => 'Datenschutzerklärung';

  @override
  String get settingsPrivacySubtitle =>
      'Keine Telemetrie. Alles bleibt auf diesem Handy.';

  @override
  String get homeCurrent => 'Aktuelles Zuhause';

  @override
  String get homeConnection => 'Verbindung';

  @override
  String get homeSwitchTo => 'Zu diesem Zuhause wechseln';

  @override
  String get homeDelete => 'Zuhause löschen';

  @override
  String get devicesSelect => 'Wähle ein Gerät';

  @override
  String get scenesSelect => 'Wähle eine Szene zum Bearbeiten';

  @override
  String get panelFormTopic => 'Topic';

  @override
  String get panelFormPickDevice => 'Gerät auswählen';

  @override
  String get panelFormStateTopic => 'Status-Topic';

  @override
  String get panelFormCommandTopic => 'Befehls-Topic';

  @override
  String get panelFormCommandTopicDerived =>
      'Wird aus dem Status-Topic übernommen, bis du es änderst.';

  @override
  String panelFormLinkedTo(Object device) {
    return 'Verknüpft mit $device';
  }

  @override
  String get panelFormOpenDevice => 'Gerät öffnen';

  @override
  String get panelFormUnlink => 'Verknüpfung lösen';

  @override
  String get panelFormValueChoices => 'Werte von diesem Gerät';

  @override
  String get panelFormAdvanced => 'Erweitert';

  @override
  String get panelFormAdvancedSubtitle => 'Präfix-Überschreibung, QoS, Retain';

  @override
  String get panelFormStateTopicHelper =>
      'Leer = das Präfix selbst (Status eines Zigbee2MQTT-Geräts).';

  @override
  String get dashWallDisplay => 'Wandanzeige';

  @override
  String get analyticsSetupCheckbox =>
      'Anonyme Nutzungsdaten teilen, um die Einrichtung zu verbessern';

  @override
  String get analyticsWhatsShared => 'Was geteilt wird';

  @override
  String get analyticsCardTitle => 'ZigDash verbessern helfen?';

  @override
  String get analyticsCardBody =>
      'Anonyme Nutzungsdaten teilen: welche Einrichtungsschritte scheitern und welche Funktionen genutzt werden. Nie deine Geräte, Topics oder dein Broker.';

  @override
  String get analyticsShare => 'Teilen';

  @override
  String get analyticsNoThanks => 'Nein danke';

  @override
  String get settingsAnalytics => 'Anonyme Nutzungsdaten teilen';

  @override
  String get settingsAnalyticsSubtitle =>
      'Einrichtungsschritte und genutzte Funktionen. Nie deine Geräte, Topics oder dein Broker.';

  @override
  String get settingsPrivacySubtitleOptIn =>
      'Anonyme Nutzungsdaten. Mit dem Schalter oben abschaltbar.';

  @override
  String get dashDefaultName => 'Zuhause';

  @override
  String get dashExportSaveFile => 'Datei speichern';

  @override
  String get dashExportSaved => 'Sicherung gespeichert';

  @override
  String get dashImportChooseFile => 'Datei wählen';

  @override
  String get dashImportFileUnreadable =>
      'Die Datei konnte nicht gelesen werden';

  @override
  String get getHelpTitle => 'Hilfe holen';

  @override
  String get getHelpTryFirst => 'Probier zuerst das';

  @override
  String get getHelpPromise =>
      'Kommst du immer noch nicht weiter? Ich antworte meist innerhalb von 3 Tagen, auf Englisch oder Hebräisch. Ich frage nie nach deinen Passwörtern.';

  @override
  String get getHelpIncluded => 'Was mitgeschickt wird';

  @override
  String get getHelpContact => 'Support kontaktieren';

  @override
  String get getHelpCopy => 'Details kopieren';

  @override
  String get getHelpCopied => 'Details kopiert';

  @override
  String get getHelpLink => 'Kommst du nicht weiter? Hilfe holen';

  @override
  String get getHelpEmailSubject => 'ZigDash: Hilfe, damit es läuft';

  @override
  String get getHelpEmailPrompt => 'Was wolltest du tun, und was ist passiert?';

  @override
  String get settingsHelpSupport => 'Hilfe & Support';

  @override
  String get settingsGetHelp => 'Hilfe holen';

  @override
  String get settingsGetHelpSubtitle =>
      'Klappt es nicht? Erst Tipps, dann Kontakt';

  @override
  String get getHelpWarm => 'Nichts gefunden? Keine Sorge, ich helfe dir';

  @override
  String get getHelpAskRunning =>
      'Läuft Zigbee2MQTT gerade irgendwo bei dir zu Hause?';

  @override
  String get getHelpEmailHint => 'Deine E-Mail, wenn du eine Antwort möchtest';

  @override
  String get getHelpSend => 'Senden';

  @override
  String get getHelpSending => 'Wird gesendet…';

  @override
  String get getHelpSent =>
      'Gesendet. Ich antworte meist innerhalb von 3 Tagen, wenn du eine E-Mail angegeben hast.';

  @override
  String get getHelpSendFailed => 'Senden fehlgeschlagen. Stattdessen teilen';

  @override
  String get getHelpSendFailedNote =>
      'Versuch es in einer Stunde noch einmal oder teile die Details auf anderem Weg.';

  @override
  String get getHelpTooLarge => 'Zu lang zum Senden. Teile es stattdessen.';

  @override
  String get getHelpRetry => 'Noch einmal senden';

  @override
  String get getHelpShare => 'Details teilen';

  @override
  String get haConnectLooking => 'Suche Home Assistant…';

  @override
  String get assistantTitle => 'ZigDash-Assistent';

  @override
  String get assistantNotice =>
      'Diese Antwort kommt von einem KI-Dienst, der deine Support-Details sieht. Er braucht nie deine Passwörter oder Adressen.';

  @override
  String get assistantPrivacy => 'Datenschutz';

  @override
  String assistantOpeningScan(Object network, Object hosts, Object brokers) {
    return 'Dein Scan über $network hat $hosts Adressen geprüft und $brokers Broker gefunden.';
  }

  @override
  String get assistantOpeningRunningYes =>
      'Du hast gesagt, Zigbee2MQTT läuft. Finden wir es.';

  @override
  String get assistantOpeningRunningNotSure =>
      'Du warst nicht sicher, ob Zigbee2MQTT läuft. Finden wir es heraus.';

  @override
  String get assistantOpeningGeneric =>
      'Sag mir, was du versucht hast, und ich helfe dir beim Verbinden.';

  @override
  String get assistantHomeOpeningGeneric => 'Wobei kann ich dir helfen?';

  @override
  String get assistantThinking => 'Denke nach…';

  @override
  String get assistantResting =>
      'Der Assistent pausiert gerade. Ein Mensch ist unten weiterhin erreichbar.';

  @override
  String get assistantRefused =>
      'Das kann der Assistent nicht beantworten. Ein Mensch unten schon.';

  @override
  String get assistantFailed =>
      'Der Assistent war nicht erreichbar. Prüfe deine Verbindung oder frag unten einen Menschen.';

  @override
  String get assistantRetry => 'Noch einmal versuchen';

  @override
  String get assistantTruncated =>
      'Antwort gekürzt. Bitte mich, weiterzumachen.';

  @override
  String get assistantReplyHint => 'Hier fragen oder antworten…';

  @override
  String get assistantTurnsUsed =>
      'Das Gespräch ist hier zu Ende. Ein Mensch kann übernehmen.';

  @override
  String get assistantHelped => 'Hat das geholfen?';

  @override
  String get assistantHelpedYes => 'Ja';

  @override
  String get assistantHelpedNo => 'Nein';

  @override
  String get assistantTalkToPerson => 'Mit einem Menschen sprechen';

  @override
  String assistantHomeOpening(String home, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte melden sich',
      one: '1 Gerät meldet sich',
      zero: 'kein Gerät meldet sich',
    );
    return '$home ist verbunden und $_temp0. Was brauchst du?';
  }

  @override
  String assistantHomeOpeningOffline(String home) {
    return 'ZigDash erreicht $home gerade nicht. Was brauchst du?';
  }

  @override
  String get assistantChipDevice => 'Ein Gerät reagiert nicht mehr';

  @override
  String get assistantChipTile => 'Eine Kachel hinzufügen';

  @override
  String get assistantChipAutomations => 'Automationen';

  @override
  String get assistantChipUnreachable => 'Zuhause nicht erreichbar';

  @override
  String get helpBubbleLabel => 'Hilfe nötig?';

  @override
  String get helpBubbleHide => 'Ausblenden';

  @override
  String get helpBubbleHideSheet => 'Diese Blase ausblenden';

  @override
  String get helpBubbleHidden =>
      'Ausgeblendet. Zurück über Einstellungen › Hilfe & Support.';

  @override
  String get settingsHelpBubble => 'Hilfe-Blase auf dem Startbildschirm';

  @override
  String get settingsHelpBubbleSubtitle =>
      'Den Assistenten von einem Dashboard aus fragen';

  @override
  String get getHelpReportPrompt =>
      'Was war an der Antwort des Assistenten falsch?';

  @override
  String get demoBannerHelp => 'Hilfe holen';

  @override
  String get tipSameWifiTitle => 'Gleiches WLAN wie dein Hub';

  @override
  String get tipSameWifiBody =>
      'Dein Handy muss im selben Netz sein wie der Hub, nicht im Gastnetz. Schalte mobile Daten aus, solange du einrichtest.';

  @override
  String get tipBrokerRunningTitle => 'Der Broker läuft';

  @override
  String get tipBrokerRunningBody =>
      'Home Assistant: Die App Mosquitto broker ist gestartet. Raspberry Pi: Mosquitto läuft. SMLIGHT: Settings › MQTT ist eingeschaltet.';

  @override
  String get tipBrokerAcceptsTitle => 'Der Broker lässt dein Handy zu';

  @override
  String get tipBrokerAcceptsBody =>
      'SMLIGHT: Aktiviere „Allow External“. Mosquitto 2 nimmt nur Verbindungen vom Hub selbst an, bis es so eingestellt ist, dass es im Netzwerk lauscht (Port 1883).';

  @override
  String get tipMeshTitle => 'Mesh-WLAN oder zwei Router?';

  @override
  String get tipMeshBody =>
      'Hängt der Hub an einem zweiten Router, sieht dein Handy ihn vielleicht nicht. Schließ den Hub am Hauptrouter an oder verbinde dich über seine Adresse.';

  @override
  String get tipByAddressTitle => 'Über die Adresse verbinden';

  @override
  String get tipByAddressBody =>
      'Such die Adresse des Hubs in der App deines Routers und tippe dann auf „Details manuell eingeben“.';

  @override
  String get tipSameNetworkTitle => 'Gleiches Netzwerk';

  @override
  String get tipSameNetworkBody =>
      'Handy und Hub müssen im selben WLAN sein. Schalte mobile Daten aus.';

  @override
  String get tipAddressChangedTitle => 'Die Adresse hat sich geändert';

  @override
  String get tipAddressChangedBody =>
      'Hubs können nach einem Neustart eine neue Adresse bekommen. Prüf sie in der App deines Routers und reserviere sie dort, damit sie gleich bleibt.';

  @override
  String get tipRightPortTitle => 'Der richtige Port';

  @override
  String get tipRightPortBody =>
      'MQTT nutzt meist 1883 (8883 mit TLS). 8080 oder 80 ist die Weboberfläche des Hubs, nicht MQTT.';

  @override
  String get tipStartBrokerTitle => 'Der Broker läuft';

  @override
  String get tipStartBrokerBody =>
      'Starte Mosquitto oder die App Mosquitto broker und versuche es dann erneut.';

  @override
  String get tipMosquitto2Title => 'Mosquitto 2';

  @override
  String get tipMosquitto2Body =>
      'Mosquitto 2 nimmt nur Verbindungen vom Hub selbst an, bis es so eingestellt ist, dass es im Netzwerk lauscht (Port 1883).';

  @override
  String get tipMqttLoginTitle => 'Das MQTT-Login, nicht das Web-Login';

  @override
  String get tipMqttLoginBody =>
      'Das Passwort der Weboberfläche deines Hubs ist meist nicht das für MQTT. Home Assistant: Verwende einen Home-Assistant-Benutzer oder die Anmeldung aus der App Mosquitto broker.';

  @override
  String get tipSpacesTitle => 'Auf Leerzeichen prüfen';

  @override
  String get tipSpacesBody =>
      'Beim Kopieren eines Passworts kann am Ende ein Leerzeichen hängen bleiben.';

  @override
  String get tipZ2mBrokerTitle => 'Zigbee2MQTT nutzt diesen Broker';

  @override
  String get tipZ2mBrokerBody =>
      'Prüf in den Einstellungen von Zigbee2MQTT, dass sein MQTT-Server genau dieser Broker ist.';

  @override
  String get tipBaseTopicTitle => 'Basis-Topic';

  @override
  String get tipBaseTopicBody =>
      'Wenn du das Basis-Topic von „zigbee2mqtt“ geändert hast, gib es bei der manuellen Einrichtung ein.';

  @override
  String get tipPairFirstTitle => 'Erst Geräte koppeln';

  @override
  String get tipPairFirstBody =>
      'Öffne die Weboberfläche von Zigbee2MQTT, kopple mindestens ein Gerät und prüf dann noch mal.';

  @override
  String get tipRestartZ2mTitle => 'Zigbee2MQTT neu starten';

  @override
  String get tipRestartZ2mBody =>
      'Wenn Geräte gekoppelt sind, aber keine ankommen, starte Zigbee2MQTT neu, damit es seine Geräteliste sendet.';

  @override
  String get tipNumberAddressTitle => 'Die Zahlenadresse nutzen';

  @override
  String get tipNumberAddressBody =>
      'Namen auf .local funktionieren nicht auf jedem Android-Handy. Versuch die Zahlenadresse des Hubs, etwa 192.168.1.20.';

  @override
  String get tipPortProtocolTitle => 'Port und Protokoll';

  @override
  String get tipPortProtocolBody =>
      'Üblich ist TCP auf 1883. Wähl TLS oder WebSocket nur, wenn dein Broker dafür eingerichtet ist.';

  @override
  String get tipManualLoginTitle => 'Login';

  @override
  String get tipManualLoginBody =>
      'Lass Benutzername und Passwort leer, wenn dein Broker keine hat. Sonst nimm das MQTT-Login, nicht das Web-Login des Hubs.';

  @override
  String get tipHubOnTitle => 'Ist der Hub an?';

  @override
  String get tipHubOnBody =>
      'Ein Stromausfall oder ein Update hat ihn vielleicht neu gestartet. Gib ihm eine Minute, wenn er wieder läuft.';

  @override
  String get tipAwayTitle => 'Bist du zu Hause?';

  @override
  String get tipAwayBody =>
      'Unterwegs braucht die App eine Remote-Adresse (zum Beispiel Tailscale). Trag sie in den Verbindungseinstellungen des Zuhauses ein.';

  @override
  String get tipTailscaleIpTitle => 'Tailscale-IP statt Namen verwenden';

  @override
  String get tipTailscaleIpBody =>
      'Namen, die auf .ts.net enden, werden in Apps oft nicht aufgelöst. Öffne die Tailscale-App auf dem Handy und prüfe, dass sie verbunden ist. Trag dann die 100.x.y.z-Adresse des Hubs als Remote-Host ein.';

  @override
  String get tipHomeAddressChangedTitle => 'Hat sich die Adresse geändert?';

  @override
  String get tipHomeAddressChangedBody =>
      'Nach einem Router-Neustart bekommt der Hub vielleicht eine neue Adresse. Reserviere seine Adresse in der App deines Routers und aktualisiere dann das Zuhause.';

  @override
  String get tipRestartZ2mButtonTitle => 'Zigbee2MQTT neu starten';

  @override
  String get tipRestartZ2mButtonBody =>
      'Wenn der Broker neu gestartet ist, fehlt die Geräteliste von Zigbee2MQTT, bis Zigbee2MQTT neu startet. Nutze die Schaltfläche „Zigbee2MQTT neu starten“ im Reiter „Geräte“.';

  @override
  String get tipZ2mRunningTitle => 'Läuft Zigbee2MQTT?';

  @override
  String get tipZ2mRunningBody =>
      'Öffne seine Weboberfläche. Lädt sie nicht, starte es auf deinem Hub neu.';

  @override
  String get tipCantConnectTitle => 'Keine Verbindung zu meinem Hub';

  @override
  String get tipCantConnectBody =>
      'Gleiches WLAN, Broker läuft, „Allow External“ an oder Mosquitto lauscht im Netzwerk, dann über die Adresse verbinden.';

  @override
  String get tipDeviceWrongTitle =>
      'Ein Gerät zeigt Falsches an oder reagiert nicht';

  @override
  String get tipDeviceWrongBody =>
      'Prüf es zuerst in der Weboberfläche von Zigbee2MQTT. Klappt es dort, nutze „Problem melden“.';

  @override
  String get tipHowDoITitle => 'Wie mache ich …';

  @override
  String get tipHowDoIBody =>
      'Szenen, Wandanzeige, Zeitpläne und Sicherungen findest du unter „Hilfe & Anleitung“.';

  @override
  String get tipRenameHomeTitle => 'Ein Zuhause umbenennen';

  @override
  String get tipRenameHomeBody =>
      'Ein Zuhause heißt wie seine Adresse? Einstellungen › Zuhause, auf das Zuhause tippen, dann auf Name.';

  @override
  String get tipWhatYouNeedTitle => 'Was du brauchst';

  @override
  String get tipWhatYouNeedBody =>
      'Ein kleiner Hub mit Zigbee2MQTT und einem MQTT-Broker (Mosquitto): ein SMLIGHT-Hub, ein Raspberry Pi oder ein beliebiger Linux-Rechner. Home Assistant geht auch, ist aber nicht nötig.';

  @override
  String get tipSetupAtHomeTitle => 'Im selben WLAN';

  @override
  String get tipSetupAtHomeBody =>
      'Richte alles zu Hause ein, mit dem Handy im selben WLAN wie der Hub.';

  @override
  String get tipFindSetupTitle => 'Dann';

  @override
  String get tipFindSetupBody =>
      'Verlass die Demo und tippe auf „Mein Setup finden“. ZigDash sucht deinen Hub von selbst.';

  @override
  String getHelpNoEmailApp(Object email) {
    return 'Keine E-Mail-App gefunden. Kopiere die Angaben und schreib an $email.';
  }

  @override
  String get shortcutWorking => 'läuft…';

  @override
  String get shortcutCantReach => 'Zuhause nicht erreichbar';

  @override
  String get shortcutNotConfirmed => 'Nicht bestätigt';

  @override
  String get shortcutRemoved => 'Entfernt';

  @override
  String get shortcutSceneSent => 'Gesendet';

  @override
  String get shortcutSceneConfirmed => 'Bestätigt';

  @override
  String get shortcutChooseDevice => 'Gerät wählen';

  @override
  String get shortcutChooseScene => 'Szene wählen';

  @override
  String get shortcutOpenAppFirstScene =>
      'Öffne ZigDash und lege zuerst eine Szene an.';

  @override
  String get shortcutChooseGroup => 'Gruppe wählen';

  @override
  String get shortcutPickDevices => 'Geräte auswählen…';

  @override
  String get shortcutGroupName => 'Name der Gruppe';

  @override
  String get shortcutGroupLimit => 'Bis zu 5 Geräte und 3 Szenen';

  @override
  String get shortcutAddTile => 'Zu Schnelleinstellungen hinzufügen';

  @override
  String get shortcutAddShortcut => 'Verknüpfung hinzufügen';

  @override
  String get shortcutAddToHome => 'Zum Startbildschirm hinzufügen';

  @override
  String get shortcutWidgetHowToTitle => 'Widget hinzufügen';

  @override
  String get shortcutWidgetHowTo =>
      'Halte eine freie Stelle auf dem Startbildschirm gedrückt, tippe auf Widgets, suche ZigDash und ziehe das gewünschte Widget.';

  @override
  String shortcutTileReady(Object name, Object slot) {
    return '$name liegt auf der Schnelleinstellungs-Kachel ZigDash $slot';
  }

  @override
  String shortcutTileAlready(Object name, Object slot) {
    return '$name liegt schon auf der Kachel ZigDash $slot';
  }

  @override
  String get shortcutTileHowToTitle => 'Kachel hinzufügen';

  @override
  String shortcutTileHowTo(Object slot) {
    return 'Öffne die Schnelleinstellungen (zweimal nach unten wischen), tippe zum Bearbeiten auf den Stift und ziehe „ZigDash $slot“ zu deinen Kacheln.';
  }

  @override
  String shortcutPickTitle(Object slot) {
    return 'Gerät für ZigDash $slot wählen';
  }

  @override
  String get shortcutPickEmpty =>
      'Noch keine schaltbaren Geräte. Lege zuerst eine Lampe, Steckdose oder einen Rollladen auf ein Dashboard.';

  @override
  String get shortcutSlotsFull =>
      'Alle 4 ZigDash-Kacheln sind belegt. Welche soll stattdessen dieses Gerät zeigen?';

  @override
  String shortcutSlotLabel(Object slot) {
    return 'ZigDash $slot';
  }

  @override
  String get shortcutSlotEmpty => 'Nicht belegt';

  @override
  String get deviceRename => 'Umbenennen';

  @override
  String get deviceRenameTitle => 'Gerät umbenennen';

  @override
  String get deviceRenameHint =>
      'Ein Name für den Raum oder das Gerät, z. B. Schlafzimmer';

  @override
  String deviceRenamed(Object name) {
    return 'Umbenannt in $name';
  }

  @override
  String deviceRenameFailed(Object reason) {
    return 'Umbenennen fehlgeschlagen: $reason';
  }

  @override
  String get deviceRenameNoAnswer => 'Zigbee2MQTT hat nicht geantwortet';

  @override
  String get deviceNamesTitle => 'Namen';

  @override
  String get deviceNamesFailed =>
      'Die Namen konnten nicht gespeichert werden. Versuche es noch einmal.';

  @override
  String get shortcutOpenAppFirst =>
      'Öffne ZigDash und lege zuerst ein Gerät auf ein Dashboard.';

  @override
  String get pollTitle => 'Was soll ZigDash als Nächstes können?';

  @override
  String get pollBody =>
      'Wähle alles, was du nutzen würdest. Die Antworten werden mit deinen anonymen Nutzungsdaten gesendet.';

  @override
  String get pollNotNow => 'Nicht jetzt';

  @override
  String get pollThanks =>
      'Danke! Das hilft bei der Entscheidung, was als Nächstes kommt.';

  @override
  String get pollPair => 'Neue Geräte in ZigDash koppeln';

  @override
  String get pollDeviceSettings => 'Geräteeinstellungen und Firmware-Updates';

  @override
  String get pollZha => 'Mit ZHA arbeiten, ohne Zigbee2MQTT';

  @override
  String get pollAiAssistant =>
      'Mein Zuhause über meinen KI-Assistenten steuern';

  @override
  String get pollOther => 'Etwas anderes';

  @override
  String get pollSend => 'Senden';

  @override
  String get settingsPollSubtitle => 'Stimme ab, was als Nächstes kommt';

  @override
  String get whyTitle => 'Warum hast du ZigDash ausprobiert?';

  @override
  String get whyBody =>
      'Ein Tipp hilft bei der Entscheidung, was als Nächstes kommt. Die Antwort wird mit deinen anonymen Nutzungsdaten gesendet.';

  @override
  String get whyFaster => 'Schneller als meine andere App';

  @override
  String get whyFamily => 'Einfach für die Familie';

  @override
  String get whyWallTablet => 'Ein Wandtablet';

  @override
  String get whyWithoutHa => 'Läuft ohne Home Assistant';

  @override
  String get whyOther => 'Etwas anderes';

  @override
  String get whyThanks => 'Danke für deine Antwort!';

  @override
  String get pollNoAnalytics =>
      'Nutzungsdaten sind aus, daher wird von hier nichts gesendet. Sag es uns stattdessen über Funktion vorschlagen.';

  @override
  String alertLeak(Object name) {
    return '💧 Leck — $name';
  }

  @override
  String alertLeakCleared(Object name) {
    return '✅ $name ist wieder trocken';
  }

  @override
  String alertSmoke(Object name) {
    return '🔥 Rauch — $name';
  }

  @override
  String alertSmokeCleared(Object name) {
    return '✅ Kein Rauch mehr bei $name';
  }

  @override
  String alertOpened(Object name) {
    return '🚪 $name geöffnet';
  }

  @override
  String alertBattery(Object name, Object value) {
    return '🔋 Batterie schwach — $name, $value %';
  }

  @override
  String get alertTest => 'ZigDash-Testbenachrichtigung';

  @override
  String get alertsChannel => 'Alarme';

  @override
  String get alertsChannelDescription => 'Lecks, Rauch und Kohlenmonoxid';

  @override
  String get noticesChannel => 'Hinweise';

  @override
  String get noticesChannelDescription =>
      'Türen, Fenster, Batterien und Grenzwerte';

  @override
  String get alertsTitle => 'Alarme';

  @override
  String get alertsStatusOn => 'Alarme sind an';

  @override
  String get alertsStatusPaused =>
      'Alarme pausiert: ZigDash Engine auf Ihrem Hub meldet sich nicht';

  @override
  String get alertsStatusNotSetUp => 'Nicht eingerichtet';

  @override
  String get alertsStatusPhoneOff =>
      'Dieses Handy bekommt keine Benachrichtigungen';

  @override
  String get alertsIntro =>
      'Erhalte auf diesem Handy eine Benachrichtigung bei Leck, Rauch, Kohlenmonoxid, Grenzwerten, geöffneter Tür oder schwacher Batterie, auch wenn ZigDash geschlossen ist. ZigDash Engine auf deinem Hub überwacht die Geräte; ZigDash richtet es ein.';

  @override
  String get alertsSetUpHub => 'Alarme auf dem Hub einrichten';

  @override
  String get alertsHubInstalled => 'Alarme sind auf Ihrem Hub eingerichtet';

  @override
  String get alertsHubUpdated => 'Der Alarm-Flow auf dem Hub ist aktuell';

  @override
  String get alertsHubNeedsLogin =>
      'Node-RED verlangt eine Anmeldung, importiere den Flow daher von Hand:';

  @override
  String get alertsHubManualSteps =>
      'Öffne Node-RED auf dem Hub, wähle Importieren, füge den kopierten Flow ein, wähle im Broker-Knoten deinen Broker und klicke auf Deploy.';

  @override
  String get alertsCopyFlow => 'Flow kopieren';

  @override
  String get alertsFlowCopied => 'Flow kopiert';

  @override
  String alertsNoNodeRed(Object host) {
    return 'Alarme brauchen Node-RED auf dem Hub, aber auf Port 1880 bei $host antwortet nichts. Auf einem SMLIGHT SMHUB installierst du es unter Apps.';
  }

  @override
  String get alertsHubFailed =>
      'Zigbee2MQTT hat ZigDash Engine nicht angenommen';

  @override
  String get alertsRecent => 'Letzte Alarme';

  @override
  String get alertsRecentNone => 'Noch nichts';

  @override
  String get alertsYourAlerts => 'Deine Alarme';

  @override
  String get alertsAdd => 'Alarm hinzufügen';

  @override
  String get alertsNotificationsOnThisPhone =>
      'Benachrichtigungen auf diesem Handy';

  @override
  String get alertsNoGoogle =>
      'Dieses Handy hat keine Google-Dienste, daher kann ZigDash hier keine Pushes empfangen.';

  @override
  String get alertsSendTest => 'Testbenachrichtigung senden';

  @override
  String get alertsTestSent => 'Test gesendet. Sie sollte jetzt ankommen.';

  @override
  String alertsTestFailed(Object status) {
    return 'Der Hub konnte sie nicht senden ($status)';
  }

  @override
  String get alertsTestTimedOut =>
      'Keine Antwort vom Hub. Läuft der Alarm-Flow?';

  @override
  String get alertsNotConnected => 'Nicht mit dem Hub verbunden';

  @override
  String get alertsTurnOff => 'Alarme ausschalten';

  @override
  String get alertsTurnOffBody =>
      'Alarme stoppen für jedes Handy dieses Zuhauses.';

  @override
  String get alertKindLeak => 'Leck';

  @override
  String get alertKindSmoke => 'Rauch';

  @override
  String get alertKindOpened => 'Tür oder Fenster geöffnet';

  @override
  String get alertKindBattery => 'Batterie schwach';

  @override
  String get alertsEditTitle => 'Alarm';

  @override
  String get alertsKind => 'Was';

  @override
  String get alertsDevices => 'Geräte';

  @override
  String get alertsNoDevicesForKind => 'Kein Gerät dieses Zuhauses meldet das.';

  @override
  String get alertsHours => 'Nur zwischen';

  @override
  String get alertsHoursAny => 'Jederzeit';

  @override
  String get alertsHoursFrom => 'Von';

  @override
  String get alertsHoursTo => 'Bis';

  @override
  String get alertsThreshold => 'Batterie unter';

  @override
  String get alertsDelete => 'Alarm löschen';

  @override
  String get alertsNotifyMe => 'Benachrichtige mich…';

  @override
  String get alertsWhatLeaves =>
      'Alarme an ZigDash sind Ende-zu-Ende verschlüsselt: Googles Push-Dienst überträgt sie, kann sie aber nicht lesen. Sonst verlässt nichts deinen Hub.';

  @override
  String get alertsRestricted =>
      'Android könnte ZigDash im Hintergrund beenden, dann kommen Benachrichtigungen spät oder gar nicht. Erlaube in den Android-Einstellungen das Ausführen im Hintergrund (bei Samsung: Akku › Nie schlafende Apps).';

  @override
  String get alertsOpenSettings => 'Android-Einstellungen öffnen';

  @override
  String get alertsOff => 'Aus';

  @override
  String get alertsSuggested => 'Vorgeschlagene Alarme';

  @override
  String alertsSuggestedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte',
      one: '1 Gerät',
    );
    return '$_temp0';
  }

  @override
  String get alertsTurnOn => 'Einschalten';

  @override
  String get alertsShare => 'Alarme teilen';

  @override
  String get alertsShareBody =>
      'Wer diesen Link hat, bekommt die Alarme dieses Zuhauses in der ntfy-App, ganz ohne ZigDash. Der Alarmtext läuft unverschlüsselt über ntfy.sh.';

  @override
  String get alertsShareLink => 'Link';

  @override
  String get alertsShareNewLink => 'Neuer Link';

  @override
  String get alertsShareCopied => 'Link kopiert';

  @override
  String get alertsShareOff => 'Teilen beenden';

  @override
  String get alertsGetWithNtfy => 'Benachrichtigungen über ntfy erhalten';

  @override
  String get alertsPushover => 'Pushover';

  @override
  String get alertsPushoverBody =>
      'Rauch-, Leck- und Kohlenmonoxid-Alarme wiederholen sich bis zur Bestätigung. Benötigt ein Pushover-Konto (einmalig 4,99 \$ nach Testphase); die Schlüssel bleiben auf deinem Broker.';

  @override
  String get alertsPushoverUser => 'Benutzerschlüssel';

  @override
  String get alertsPushoverToken => 'App-Token';

  @override
  String get alertsHideNames => 'Gerätenamen verbergen';

  @override
  String get alertsNtfyServer => 'ntfy-Server';

  @override
  String get wallSheetTitle => 'Wandanzeige';

  @override
  String get wallSheetSubtitle => 'Für ein Tablet an der Wand.';

  @override
  String get wallKeepOn => 'Bildschirm an lassen und Leisten ausblenden';

  @override
  String get wallKeepOnSubtitle =>
      'Sie kommen bei Berührung zurück und verschwinden nach 10 Sekunden wieder.';

  @override
  String get wallFullscreen => 'Vollbild';

  @override
  String get wallFullscreenSubtitle =>
      'Blendet auch Androids Status- und Navigationsleiste aus.';

  @override
  String get wallDimAfter => 'Abdunkeln nach';

  @override
  String get wallDimOff => 'Aus';

  @override
  String get wallIdleTitle => 'Wenn niemand es berührt';

  @override
  String get wallIdleAfter => 'Nach';

  @override
  String get wallIdleNever => 'Nie';

  @override
  String get wallIdleShow => 'Anzeigen';

  @override
  String get wallIdleShowDim => 'Gedimmt';

  @override
  String get wallIdleShowClock => 'Uhr';

  @override
  String get wallIdleShowBlack => 'Schwarz';

  @override
  String get wallIdleShowReadings => 'Messwerte';

  @override
  String get proBadge => 'Pro';

  @override
  String get wallIdleReadingsNone =>
      'Dieses Dashboard hat noch keine Messwerte. Füge zuerst eine Messwert- oder Sensorkachel hinzu.';

  @override
  String wallIdleReadingsPick(int count) {
    return 'Messwerte auf der Uhr (bis zu $count)';
  }

  @override
  String get wallProNote =>
      'Messwerte auf der Uhr, Aufwecken bei Bewegung, der Nachtplan und Alarme gehören zu ZigDash Pro, einem einmaligen Kauf.';

  @override
  String get wallAlarmLeak => 'Wasserleck';

  @override
  String get wallAlarmSmoke => 'Rauch';

  @override
  String get wallAlarmGas => 'Gas';

  @override
  String get wallAlarmCo => 'Kohlenmonoxid';

  @override
  String get wallAlarmOk => 'OK';

  @override
  String get wallMotionTitle => 'Bei Bewegung aufwecken';

  @override
  String get wallMotionSubtitle =>
      'Ein Sensor, der jemanden bemerkt, weckt den Bildschirm.';

  @override
  String get wallMotionNone =>
      'Keine Bewegungs-, Präsenz- oder Türsensoren in diesem Zuhause.';

  @override
  String get wallAlarmsTitle => 'Alarme füllen den Bildschirm';

  @override
  String get wallAlarmsSubtitle =>
      'Wasserleck, Rauch, Gas oder Kohlenmonoxid füllt den Bildschirm, bis jemand OK tippt. Nur solange ZigDash auf diesem Tablet geöffnet ist; Benachrichtigungen erreichen Handys überall.';

  @override
  String get wallAlarmSound => 'Ton abspielen';

  @override
  String get wallNightTitle => 'Nacht';

  @override
  String get wallNightSubtitle =>
      'Schwarz zwischen diesen Zeiten. Bewegung weckt nur gedimmt, Alarme immer voll.';

  @override
  String get wallNightFrom => 'Von';

  @override
  String get wallNightTo => 'bis';

  @override
  String wallDimMinutes(Object minutes) {
    return '$minutes Min.';
  }

  @override
  String get kioskLock => 'Kiosk-Sperre';

  @override
  String get kioskLockSubtitle =>
      'Nur die Dashboards dieses Zuhauses und ihre Bedienelemente bleiben erreichbar. Titel lange drücken, um zu beenden.';

  @override
  String get kioskPin => 'PIN';

  @override
  String get kioskPinSet => 'Festlegen';

  @override
  String get kioskPinNotSet => 'Nicht festgelegt';

  @override
  String get kioskPinChange => 'Ändern';

  @override
  String get kioskPinRemove => 'Entfernen';

  @override
  String get kioskPinSetTitle => 'PIN festlegen';

  @override
  String get kioskPinEnterTitle => 'PIN eingeben';

  @override
  String get kioskPinHint => '4 Ziffern';

  @override
  String get kioskPinConfirmHint => 'Noch einmal';

  @override
  String get kioskPinMismatch => 'Die beiden PINs sind verschieden.';

  @override
  String get kioskPinWrong => 'Falsche PIN.';

  @override
  String get kioskPinForgot => 'PIN vergessen?';

  @override
  String get kioskPinForgotBody =>
      'Eine vergessene PIN lässt sich nur zurücksetzen, indem du die Daten von ZigDash in den Android-Einstellungen löschst. Das entfernt dieses Zuhause, sofern du kein Backup hast. Exportiere eines, bevor du eine PIN festlegst.';

  @override
  String get kioskExportBackup => 'Backup exportieren';

  @override
  String get kioskOsPin => 'ZigDash auch in Android anheften';

  @override
  String get kioskOsPinSubtitle =>
      'Android blockiert Home und die letzten Apps, bis ZigDash gelöst wird. Ein Tablet ohne Sperrbildschirm löst es mit einer Geste, also ist das nicht die Sperre.';

  @override
  String get kioskOn => 'Kiosk an. Titel lange drücken, um zu beenden.';

  @override
  String get kioskLeaveTitle => 'Kiosk beenden?';

  @override
  String get kioskLeave => 'Beenden';

  @override
  String get kioskStay => 'Bleiben';

  @override
  String get a11yKioskLeave => 'Lange drücken, um den Kiosk zu beenden';

  @override
  String get historyTitle => 'Verlauf';

  @override
  String get historyRangeDay => '24 Stunden';

  @override
  String get historyRangeWeek => '7 Tage';

  @override
  String get historyRangeMonth => '30 Tage';

  @override
  String get historySetupTitle => 'Verlauf auf deinem Hub aufzeichnen';

  @override
  String get historySetupBody =>
      'ZigDash hat keinen Server, also zeichnet ZigDash Engine auf Ihrem Hub die Werte Ihrer Dashboards alle 15 Minuten auf. Es behält 30 Tage, auf Ihrem eigenen Broker.';

  @override
  String get historySetupAction => 'Auf dem Hub einrichten';

  @override
  String get historyInstalled =>
      'Aufzeichnung läuft. Die ersten Werte erscheinen innerhalb von 15 Minuten.';

  @override
  String historyNoNodeRed(String host) {
    return 'Der Verlauf braucht Node-RED auf dem Hub, und unter $host antwortet nichts auf Port 1880. Auf einem SMLIGHT SMHUB installierst du es unter Apps.';
  }

  @override
  String historyRecordingSince(String date) {
    return 'Aufzeichnung seit $date';
  }

  @override
  String get historyEmpty =>
      'Noch keine Werte. Der Recorder speichert alle 15 Minuten.';

  @override
  String get historyRecorderOffline =>
      'Der Recorder auf dem Hub antwortet nicht, daher können neuere Werte fehlen.';

  @override
  String get historyLocked =>
      'Längerer Verlauf ist Teil von ZigDash Pro, einem einmaligen Kauf.';

  @override
  String get historyUnlock => 'Freischalten';

  @override
  String get proTitle => 'ZigDash Pro';

  @override
  String get proAbout =>
      'Unbegrenzte Automationen, längerer Verlauf und Extras fürs Wandtablet. Unterstützt das Open-Source-Projekt.';

  @override
  String get proUnlocked =>
      'Freigeschaltet. Danke, dass du ZigDash unterstützt.';

  @override
  String get proScreenIntro =>
      'ZigDash ist kostenlos und Open Source, gebaut von einer Person in ihrer Freizeit. Pro ist ein einmaliger Kauf, der das Projekt am Laufen hält.';

  @override
  String get proWhatYouGet => 'Was Sie bekommen';

  @override
  String get proGetHistory => 'Verlauf für 7 und 30 Tage, nicht nur für heute';

  @override
  String get proGetWall =>
      'Wandtablet: Messwerte auf der Uhr, Aufwecken bei Bewegung, ein Nachtplan und Alarme';

  @override
  String get proGetFuture => 'Jede spätere Pro-Funktion ohne Aufpreis';

  @override
  String get proFreeTitle => 'Für immer kostenlos';

  @override
  String get proFreeBody =>
      'Einrichtung, Dashboards, jede Gerätesteuerung, Widgets, Schnelleinstellungen-Kacheln, Warnungen, drei Automationen pro Zuhause und das Wandtablet selbst bleiben kostenlos. Nichts, was heute kostenlos ist, wird kostenpflichtig.';

  @override
  String get proBuy => 'Pro holen';

  @override
  String proBuyPrice(String price) {
    return 'Pro holen · $price';
  }

  @override
  String get proOnce =>
      'Eine Zahlung, kein Abo. Auf einem anderen Telefon mit demselben Google-Konto gekauft? Es wird automatisch freigeschaltet.';

  @override
  String get proRestore => 'Kauf wiederherstellen';

  @override
  String get proRestored => 'Pro ist auf diesem Telefon freigeschaltet.';

  @override
  String get proRestoreNone =>
      'Google Play hat für dieses Google-Konto keinen Pro-Kauf. Mit einem anderen Konto gekauft? Wechsle im Play Store das Konto und versuch es noch einmal.';

  @override
  String get proRestoreFailed =>
      'Google Play war nicht erreichbar. Versuch es gleich noch einmal.';

  @override
  String get proPending =>
      'Deine Zahlung wartet bei Google Play. Pro wird freigeschaltet, sobald sie durch ist.';

  @override
  String get proPlayCantSell =>
      'Google Play kann Pro auf diesem Telefon gerade nicht verkaufen.';

  @override
  String get proPlayUnreachable => 'Google Play war nicht erreichbar.';

  @override
  String get historyNotRecorded =>
      'Aufgezeichnet werden nur Zahlen, die auf einem Dashboard stehen. Füge diesen Wert als Kachel hinzu, um seinen Verlauf zu starten.';

  @override
  String get historyRecordHere => 'Auf diesem Gerät aufzeichnen';

  @override
  String get historyRecordHereHint =>
      'ZigDash Engine auf dem Hub nicht möglich? ZigDash kann auf einem Telefon oder Tablet aufzeichnen, das offen bleibt, etwa einem Wandtablet. Jedes Telefon dieses Zuhauses sieht den Verlauf.';

  @override
  String get historyRecordingHere =>
      'Dieses Gerät zeichnet den Verlauf auf, solange ZigDash geöffnet ist. Die ersten Werte erscheinen innerhalb von 15 Minuten.';

  @override
  String get wallRecordHistory => 'Verlauf auf diesem Gerät aufzeichnen';

  @override
  String get wallRecordHistorySubtitle =>
      'Alle 15 Minuten, solange ZigDash offen ist, für jedes Telefon dieses Zuhauses. Nicht nötig, wenn ZigDash Engine auf Ihrem Hub aufzeichnet.';

  @override
  String historyNeedsPassword(String host) {
    return 'Noch ein Schritt: Dein Broker verlangt eine Anmeldung. Öffne Node-RED unter $host:1880, doppelklicke auf „ZigDash history broker“, gib im Tab Security das MQTT-Passwort ein und klicke auf Deploy. ZigDash schickt dein Passwort nie an den Hub.';
  }

  @override
  String get historyNotConnected =>
      'Die Aufzeichnung meldet sich nicht. Öffnen Sie Automationen, um ZigDash Engine auf Ihrem Hub zu prüfen.';

  @override
  String get historyPersistence =>
      'Der Verlauf liegt auf deinem Broker. Betreibst du Mosquitto selbst, achte darauf, dass seine Konfiguration \"persistence true\" enthält, sonst geht der Verlauf beim Neustart des Brokers verloren.';

  @override
  String get haImportTitle => 'Aus Home Assistant importieren';

  @override
  String get haImportSettingsSubtitle => 'Namen und Räume aus Home Assistant';

  @override
  String get haImportIntro =>
      'Übernimm die Namen und Räume, die du in Home Assistant eingerichtet hast. ZigDash liest sie einmal und behält sonst nichts aus Home Assistant.';

  @override
  String get haImportAddress => 'Adresse von Home Assistant';

  @override
  String get haImportAddressHelp =>
      'Die Adresse, mit der du Home Assistant öffnest, z. B. 192.168.1.20:8123';

  @override
  String get haImportToken => 'Langlebiges Zugriffstoken';

  @override
  String get haImportTokenHelp =>
      'Öffne in Home Assistant dein Profil, dann Sicherheit › Langlebige Zugriffstoken › Token erstellen. Kopiere es und füge es hier ein. ZigDash nutzt es einmal und behält es nicht; danach kannst du es in Home Assistant löschen.';

  @override
  String get haImportRead => 'Aus Home Assistant lesen';

  @override
  String get haImportReading => 'Lese Home Assistant…';

  @override
  String get haImportApplying => 'Importiere…';

  @override
  String get haImportNoAddress =>
      'Gib die Adresse ein, mit der du Home Assistant öffnest.';

  @override
  String get haImportNoToken => 'Füge ein langlebiges Zugriffstoken ein.';

  @override
  String get haImportUnreachable =>
      'Unter dieser Adresse antwortet nichts. Prüfe sie und ob dein Handy im Heimnetz ist. Es ist die Adresse, mit der du Home Assistant im Browser öffnest, nicht unbedingt die deines Brokers.';

  @override
  String get haImportNotHa =>
      'Unter dieser Adresse antwortet etwas, aber nicht Home Assistant.';

  @override
  String get haImportBadToken =>
      'Home Assistant hat das Token abgelehnt. Erstelle ein neues und füge es erneut ein.';

  @override
  String get haImportCertificate =>
      'Dein Handy vertraut dem Zertifikat dieses Home Assistant nicht. Versuche die http://-Adresse im Heimnetz.';

  @override
  String get haImportFailed =>
      'Home Assistant hat geantwortet, aber das Lesen ist fehlgeschlagen. Versuche es erneut.';

  @override
  String get haImportNoDevices =>
      'ZigDash sieht die Geräte dieses Zuhauses gerade nicht. Verbinde dich mit dem Zuhause und versuche es erneut.';

  @override
  String get haImportAutomations =>
      'Deine Automationen bleiben in Home Assistant und laufen weiter.';

  @override
  String haImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte in Home Assistant gefunden',
      one: '1 Gerät in Home Assistant gefunden',
    );
    return '$_temp0';
  }

  @override
  String get haImportRenameNote =>
      'Kacheln, die noch den Namen ihres Geräts tragen, bekommen den Namen aus Home Assistant. Deine eigenen Dashboards bleiben, wie sie sind.';

  @override
  String get haImportMakeDashboards =>
      'Auch Dashboards aus deinen Etagen und Räumen anlegen';

  @override
  String get haImportOtherRooms => 'Weitere Räume';

  @override
  String get haImportNoRoom => 'Kein Raum';

  @override
  String get haImportApply => 'Importieren';

  @override
  String get haImportBack => 'Zurück';

  @override
  String get haImportZhaOnly =>
      'Diese Geräte laufen über ZHA, das eigene Zigbee von Home Assistant, nicht über Zigbee2MQTT. ZigDash kann sie nicht anzeigen.';

  @override
  String get haImportNothing =>
      'Keines der Zigbee2MQTT-Geräte dieses Zuhauses ist in Home Assistant.';

  @override
  String haImportDone(int renamed, int dashboards) {
    return 'Fertig. Umbenannte Kacheln: $renamed. Neue Dashboards: $dashboards.';
  }

  @override
  String get haImportOpen => 'Dashboards öffnen';

  @override
  String get haImportOfferTitle =>
      'Namen und Räume aus Home Assistant übernehmen?';

  @override
  String get haImportOfferBody =>
      'Home Assistant ist in deinem Netzwerk. ZigDash kann deine Kacheln benennen und ein Dashboard pro Etage und Raum anlegen, so wie du sie dort eingerichtet hast.';

  @override
  String get haImportOfferBodyZha =>
      'ZigDash kann deine Kacheln benennen und ein Dashboard pro Etage und Raum anlegen, mit den Namen und Räumen deiner Geräte in Home Assistant, auch denen aus ZHA.';

  @override
  String get haImportNoZ2mDevices =>
      'Zigbee2MQTT hat noch keine Geräte. Kopple deine Geräte zuerst dort, dann öffne „Aus Home Assistant importieren“ in den Einstellungen dieses Zuhauses.';

  @override
  String get haImportOfferLater => 'Nicht jetzt';

  @override
  String get haImportOfferGo => 'Importieren';

  @override
  String get haImportSignIn => 'Mit Home Assistant anmelden';

  @override
  String get haImportSignInHelp =>
      'Die Anmeldung von Home Assistant öffnet sich in deinem Browser. ZigDash sieht dein Passwort nie und meldet sich nach dem Lesen wieder ab.';

  @override
  String get haImportOrToken => 'Oder ein langlebiges Zugriffstoken nutzen';

  @override
  String get haImportReadToken => 'Mit Token lesen';

  @override
  String get haImportSignInRefused =>
      'Home Assistant hat die Anmeldung nicht angenommen. Das passiert, wenn Home Assistant keinen Internetzugang hat. Nutze stattdessen unten ein langlebiges Zugriffstoken.';

  @override
  String get haImportSignInUnfinished =>
      'Die Anmeldung wurde nicht abgeschlossen. Wenn sich die Seite nicht geöffnet hat, prüfe die Adresse: Es ist die, mit der du Home Assistant im Browser öffnest, nicht unbedingt die deines Brokers. Oder nutze unten einen langlebigen Token.';

  @override
  String get setupIsolatedHint =>
      'Dein Handy sieht in diesem WLAN fast nichts anderes. Es ist vielleicht in einem Gastnetz, oder der Router hält Geräte voneinander getrennt (oft Client- oder AP-Isolation genannt). Verbinde dich mit deinem Haupt-WLAN oder schalte das aus und versuche es erneut.';

  @override
  String get setupAuthTrust =>
      'Dein Login bleibt auf diesem Handy und geht nur an deinen eigenen Broker. ZigDash hat keinen Server und kein Konto, und jede MQTT-App meldet sich so an. Am sichersten: ein eigener MQTT-Benutzer nur für ZigDash, den du jederzeit entfernen kannst.';

  @override
  String get setupAuthWhatKept => 'Was ZigDash speichert';

  @override
  String get setupAuthDemoFirst => 'Erst die Demo ansehen';

  @override
  String get automationsTitle => 'Automationen';

  @override
  String get engineRunningOnHub => 'Läuft auf dem Hub';

  @override
  String get engineChecking => 'Hub wird geprüft…';

  @override
  String get engineAwayNoHubTitle => 'Dein Hub ist gerade nicht erreichbar';

  @override
  String get engineAwayNoHubBody =>
      'Du bist unterwegs, und dein Hub ist nicht mit dem Fernzugriff von ZigDash verbunden, oder sein Internet ist weg. Deine Automationen laufen auf dem Hub weiter.';

  @override
  String get engineDemoHub => 'Automationen laufen auf deinem eigenen Hub.';

  @override
  String get engineAwayReinstallAtHome =>
      'Du kannst die Engine neu installieren, wenn du zu Hause bist.';

  @override
  String get engineNoConnection =>
      'ZigDash erreicht den Broker dieses Zuhauses gerade nicht. Automationen richten Sie zu Hause mit Verbindung ein.';

  @override
  String get engineCheckNoBrokerTitle =>
      'Der Broker deines Hubs ist nicht erreichbar';

  @override
  String get engineCheckNoBrokerBody =>
      'ZigDash kann sich nicht mit deinem Broker verbinden. Bist du in deinem WLAN zu Hause? Unterwegs brauchen Automationen die Fernsteuerung.';

  @override
  String get engineCheckNoZ2mTitle => 'Zigbee2MQTT antwortet nicht';

  @override
  String engineCheckNoZ2mBody(String base) {
    return 'ZigDash ist mit deinem Broker verbunden, hört aber nichts von Zigbee2MQTT auf „$base“. Prüfe, ob Zigbee2MQTT läuft und diesen Broker nutzt, und starte es dann neu.';
  }

  @override
  String get engineCheckNoExtensionsTitle =>
      'Zigbee2MQTT hat nicht fertig geantwortet';

  @override
  String get engineCheckNoExtensionsBody =>
      'Starte Zigbee2MQTT neu und versuche es dann erneut. Passiert es wieder, aktualisiere Zigbee2MQTT.';

  @override
  String get engineCheckNoAnswerTitle => 'Dein Hub hat nicht geantwortet';

  @override
  String get engineCheckNoAnswerBody =>
      'Starte Zigbee2MQTT neu und versuche es dann erneut.';

  @override
  String get engineCheckBrokerSettings => 'Broker-Einstellungen';

  @override
  String get engineRestarting =>
      'Zigbee2MQTT wird neu gestartet… Ihre Geräte sind in etwa 30 Sekunden zurück.';

  @override
  String get engineInstalling => 'Wird auf dem Hub installiert…';

  @override
  String get engineTooOldTitle => 'Zigbee2MQTT braucht ein Update';

  @override
  String engineTooOldBody(Object version) {
    return 'Ihr Zigbee2MQTT hat Version $version. Automationen brauchen 2.4 oder neuer. Aktualisieren Sie Zigbee2MQTT auf dem Hub und kommen Sie dann hierher zurück.';
  }

  @override
  String get engineInstall => 'Auf dem Hub installieren';

  @override
  String get engineDeclinedTitle => 'Keine Automationen auf diesem Hub';

  @override
  String get engineDeclinedBody =>
      'Zigbee2MQTT auf Ihrem Hub erlaubt keine Erweiterungen, also kann nichts Ihre Regeln ausführen, wenn Ihr Telefon weg ist. Szenen, Alarme und das Dashboard funktionieren wie bisher.';

  @override
  String get engineAllowAfterAll => 'Erweiterungen doch erlauben';

  @override
  String get engineConsentTitle =>
      'Zigbee2MQTT braucht eine geänderte Einstellung';

  @override
  String get engineConsentBody =>
      'Ihr Zigbee2MQTT blockiert Erweiterungen wie ZigDash Engine, wie es neue Installationen tun. Damit Automationen auf dem Hub laufen, würde ZigDash in Zigbee2MQTT „Externes JavaScript erlauben“ einschalten und es neu starten.';

  @override
  String get engineConsentOutage =>
      'Zigbee2MQTT startet einmal neu. Lichter und Sensoren sind etwa 30 Sekunden nicht erreichbar.';

  @override
  String get engineConsentOpen =>
      'ZigDash Engine ist Open Source. Sie können es auf der Zigbee2MQTT-Seite unter Erweiterungen lesen.';

  @override
  String get engineConsentUndo =>
      'Sie können die Einstellung später wieder ausschalten. Dann stoppen die Automationen.';

  @override
  String get engineConsentYes => 'Einstellung ändern und neu starten';

  @override
  String get engineConsentNo => 'Nicht jetzt';

  @override
  String get automationsPausedTitle => 'Automationen pausiert';

  @override
  String get automationsPausedBody =>
      'Ihr Hub hat sich seit über einer Minute nicht gemeldet, deshalb kann keine Automation laufen, bis er es tut. Ihre Regeln bleiben erhalten.';

  @override
  String get engineReinstall => 'Auf dem Hub neu installieren';

  @override
  String get engineStoppedTitle =>
      'Automationen pausiert: ZigDash Engine hat sich selbst gestoppt';

  @override
  String get engineStoppedBody =>
      'Er hatte dreimal in einer Stunde Fehler und hat sich abgeschaltet, damit Zigbee2MQTT weiterläuft. Ihre Regeln bleiben erhalten.';

  @override
  String get engineStartAgain => 'Neu starten';

  @override
  String get engineReportProblem => 'Problem melden';

  @override
  String get engineRunningTitle => 'Ihr Hub ist bereit für Automationen';

  @override
  String engineRunningBody(Object count) {
    return 'Regeln auf dem Hub geladen: $count. Das Erstellen von Automationen kommt im nächsten Schritt dieser Version.';
  }

  @override
  String get engineClockOff =>
      'Die Uhr Ihres Hubs geht mehr als fünf Minuten falsch. Zeitgesteuerte Automationen laufen zur falschen Zeit, bis das behoben ist.';

  @override
  String engineRulesUnknown(Object count) {
    return 'Regeln, die ZigDash Engine auf Ihrem Hub noch nicht ausführen kann: $count. Installieren Sie es neu, um es zu aktualisieren.';
  }

  @override
  String engineInstallRefused(Object error) {
    return 'Zigbee2MQTT hat ZigDash Engine abgelehnt: $error';
  }

  @override
  String get engineInstallNoAnswer =>
      'Zigbee2MQTT hat nicht geantwortet. Prüfen Sie, ob das Zuhause verbunden ist, und versuchen Sie es erneut.';

  @override
  String get engineConsentFailed =>
      'Zigbee2MQTT hat die Änderung nicht übernommen oder ist nicht zurückgekommen. Prüfen Sie Ihren Hub und versuchen Sie es erneut.';

  @override
  String get autoValMotion => 'Bewegung';

  @override
  String get autoValNoMotion => 'keine Bewegung';

  @override
  String get autoValClosed => 'geschlossen';

  @override
  String get autoValOpened => 'geöffnet';

  @override
  String get autoValLeak => 'Leck';

  @override
  String get autoValDry => 'trocken';

  @override
  String get autoValSmoke => 'Rauch';

  @override
  String get autoValNoSmoke => 'kein Rauch';

  @override
  String get autoValOn => 'an';

  @override
  String get autoValOff => 'aus';

  @override
  String get autoValToggle => 'umschalten';

  @override
  String get autoValOpen => 'öffnen';

  @override
  String get autoValClose => 'schließen';

  @override
  String get autoValStop => 'stopp';

  @override
  String autoWhenAbove(Object device, Object property, Object value) {
    return 'Wenn $device: $property über $value';
  }

  @override
  String autoWhenBelow(Object device, Object property, Object value) {
    return 'Wenn $device: $property unter $value';
  }

  @override
  String autoWhenDevice(Object device, Object what) {
    return 'Wenn $device: $what';
  }

  @override
  String autoAtTime(Object time) {
    return 'Um $time';
  }

  @override
  String get autoSunrise => 'Sonnenaufgang';

  @override
  String get autoSunset => 'Sonnenuntergang';

  @override
  String autoAfterSun(Object minutes, Object sun) {
    return '$minutes Min. nach $sun';
  }

  @override
  String autoBeforeSun(Object minutes, Object sun) {
    return '$minutes Min. vor $sun';
  }

  @override
  String autoAtSun(Object sun) {
    return 'Bei $sun';
  }

  @override
  String get autoEveryDay => 'jeden Tag';

  @override
  String get autoWeekdays => 'werktags';

  @override
  String get autoWeekends => 'am Wochenende';

  @override
  String autoBetween(Object from, Object to) {
    return 'zwischen $from und $to';
  }

  @override
  String autoDeviceIs(Object device, Object value) {
    return '$device ist $value';
  }

  @override
  String autoRunScene(Object scene) {
    return '„$scene“ ausführen';
  }

  @override
  String autoSetDevice(Object device, Object state) {
    return '$device: $state';
  }

  @override
  String autoOffAfter(Object action, Object minutes) {
    return '$action, nach $minutes Min. wieder aus';
  }

  @override
  String get autoErrPickTrigger => 'Wählen Sie ein Gerät und was es tut.';

  @override
  String get autoErrValue => 'Geben Sie eine Zahl für den Messwert ein.';

  @override
  String get autoErrDays => 'Wählen Sie mindestens einen Tag.';

  @override
  String get autoErrTown =>
      'Legen Sie Ihren Ort für Sonnenauf- und -untergang fest.';

  @override
  String get autoErrPickAction => 'Wählen Sie, was passieren soll.';

  @override
  String get autoErrEmptyScene => 'Diese Szene sendet nichts.';

  @override
  String autoSceneTilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Aktionen dieser Szene laufen nur von diesem Telefon zu Hause, nicht über Automationen.',
      one:
          '1 Aktion dieser Szene läuft nur von diesem Telefon zu Hause, nicht über Automationen.',
    );
    return '$_temp0';
  }

  @override
  String get autoErrNotConnected =>
      'ZigDash ist nicht mit diesem Zuhause verbunden. Versuchen Sie es zu Hause erneut.';

  @override
  String get autoNewTitle => 'Neue Automation';

  @override
  String get autoEditTitle => 'Automation bearbeiten';

  @override
  String get autoName => 'Name';

  @override
  String get autoNameHint => 'Was sie tut (optional)';

  @override
  String get autoWhen => 'Wenn';

  @override
  String get autoOnlyIf => 'Nur wenn';

  @override
  String get autoThen => 'Dann';

  @override
  String get autoEnabled => 'Aktiviert';

  @override
  String get autoDelete => 'Automation löschen';

  @override
  String get autoSave => 'Speichern';

  @override
  String get autoDeviceChanges => 'Ein Gerät ändert sich';

  @override
  String get autoTimeComes => 'Eine Uhrzeit kommt';

  @override
  String get autoDevice => 'Gerät';

  @override
  String get autoAbove => 'über';

  @override
  String get autoBelow => 'unter';

  @override
  String get autoClockTime => 'Uhrzeit';

  @override
  String get autoAt => 'Um';

  @override
  String get autoShift => 'Verschiebung in Minuten (minus ist davor)';

  @override
  String get autoTownNone => 'Kein Ort festgelegt';

  @override
  String autoTownIs(Object town) {
    return 'Sonnenzeiten für $town';
  }

  @override
  String get autoTownSet => 'Ort festlegen';

  @override
  String get autoTownChange => 'Ort ändern';

  @override
  String get autoDays => 'Tage';

  @override
  String get autoNoConditions => 'Keine Bedingungen. Sie läuft jedes Mal.';

  @override
  String get autoAddHours => 'Zwischen Uhrzeiten';

  @override
  String get autoFrom => 'Von';

  @override
  String get autoTo => 'Bis';

  @override
  String get autoAddDeviceCondition => 'Ein Gerät ist …';

  @override
  String get autoRunASceneOption => 'Szene ausführen';

  @override
  String get autoSetADevice => 'Gerät schalten';

  @override
  String get autoScene => 'Szene';

  @override
  String get autoTurnOffAgain => 'Wieder ausschalten';

  @override
  String get autoStaysAsSet => 'Bleibt so';

  @override
  String autoOffAfterMinutes(Object minutes) {
    return '$minutes Minuten danach';
  }

  @override
  String get autoTownSearch => 'Ort';

  @override
  String get autoTownWhy =>
      'Nur für Sonnenauf- und -untergang. Auf Ihrem Hub gespeichert, nie Ihr Standort.';

  @override
  String get autoNewButton => 'Neue Automation';

  @override
  String get autoEmptyBody =>
      'Noch läuft nichts. Tippen Sie auf Neue Automation für die erste.';

  @override
  String autoOnlyIfList(Object list) {
    return 'nur wenn $list';
  }

  @override
  String get autoEdit => 'Bearbeiten';

  @override
  String get autoNeverRan => 'noch nie gelaufen';

  @override
  String autoRanAt(Object time) {
    return 'lief $time';
  }

  @override
  String autoFreeCount(Object count, Object max) {
    return '$count von $max kostenlosen Automationen';
  }

  @override
  String get autoRecentRuns => 'Letzte Ausführungen';

  @override
  String get autoDeleted => '(gelöscht)';

  @override
  String autoCeilingTitle(Object count) {
    return '$count Automationen sind kostenlos. Mehr gewünscht?';
  }

  @override
  String get autoCeilingBody =>
      'ZigDash ist kostenlos und Open Source, gebaut von einer Person. Pro ist ein Einmalkauf: unbegrenzte Automationen, Verlauf für 7 und 30 Tage und die Extras für Wandtablets. Ihre Automationen laufen weiter, wie auch immer Sie sich entscheiden.';

  @override
  String get autoCeilingSeePro => 'Pro ansehen';

  @override
  String get engineRemove => 'Vom Hub entfernen';

  @override
  String get engineRemoveTitle => 'ZigDash Engine vom Hub entfernen?';

  @override
  String get engineRemoveBody =>
      'Automationen laufen nicht mehr. Ihre Regeln bleiben auf dem Hub, eine Neuinstallation von ZigDash Engine bringt sie zurück.';

  @override
  String get autoNoTargets =>
      'Dieses Zuhause hat noch kein Licht, keine Steckdose, keinen Schalter und keinen Rollladen zum Steuern.';

  @override
  String get proGetAutomations =>
      'Unbegrenzte Automationen; drei pro Zuhause sind kostenlos';

  @override
  String get proGetRemote =>
      'Fernsteuerung von überall, über das ZigDash-Relay, ohne monatliche Gebühr';

  @override
  String get proRemoteFair =>
      'Fernzugriff ist enthalten, solange das ZigDash-Relay läuft, für ein Zuhause, bis zu fünf Telefone und normale Nutzung im Haushalt. Er kann sich mit Vorankündigung ändern oder enden.';

  @override
  String get autoDeleteConfirm =>
      'Diese Automation löschen? Sie läuft dann nicht mehr auf Ihrem Hub.';

  @override
  String get statusConnectedRelay => 'Verbunden · Unterwegs über ZigDash';

  @override
  String get shareHomeTitle => 'Mit einem anderen Handy teilen';

  @override
  String get shareHomeSubtitle =>
      'Dieses Zuhause mit einem QR-Code zu einem anderen Handy hinzufügen';

  @override
  String get shareHomeIntro =>
      'Scanne den Code auf dem anderen Handy zu Hause im selben WLAN mit der Kamera. ZigDash fügt dieses Zuhause mit Login und deinen Dashboards hinzu.';

  @override
  String get shareHomeLoginWarning =>
      'Der Code enthält den Broker-Login dieses Zuhauses. Er wird 2 Minuten angezeigt; zeig ihn nur Leuten, denen du vertraust.';

  @override
  String get shareHomeShow => 'Code anzeigen';

  @override
  String get shareHomeAtHome =>
      'Verbinde dich zuerst zu Hause: Teilen geht nur im Heimnetz.';

  @override
  String get shareHomeScanHint =>
      'Mit der Kamera des anderen Handys scannen. Der Code verschwindet nach 2 Minuten.';

  @override
  String get shareHomeHide => 'Code ausblenden';

  @override
  String get shareHomeViaHa =>
      'Dieses Zuhause verbindet sich über Home Assistant. Installiere ZigDash auf dem anderen Handy und melde dich mit Home Assistant an.';

  @override
  String get joinHomeTitle => 'Geteiltes Zuhause hinzufügen';

  @override
  String get joinHomeInvalid =>
      'Dieser Code ist keine ZigDash-Einladung oder beschädigt.';

  @override
  String joinHomeAlready(String name) {
    return '$name ist schon auf diesem Handy.';
  }

  @override
  String get joinHomeOpen => 'Öffnen';

  @override
  String joinHomeAsk(String name) {
    return '$name zu diesem Handy hinzufügen?';
  }

  @override
  String get joinHomeBody =>
      'ZigDash fügt das Zuhause mit derselben Verbindung und demselben Login hinzu und übernimmt die Dashboards vom anderen Handy. Lass dieses Handy im WLAN zu Hause.';

  @override
  String get joinHomeAdd => 'Zuhause hinzufügen';

  @override
  String get joinHomeNoDashboards =>
      'Zuhause hinzugefügt. Die Dashboards kamen nicht an; deine Geräte findest du im Tab Geräte.';

  @override
  String get remoteTitle => 'Fernsteuerung';

  @override
  String get remoteSettingsSubtitle =>
      'Dieses Zuhause von überall steuern, mit Pro';

  @override
  String get remoteIntroTitle => 'Steuern Sie Ihr Zuhause von überall';

  @override
  String get remoteIntroBody =>
      'Ihr Hub hält eine Verbindung zum Relay von ZigDash. Unterwegs erreicht dieses Telefon Ihre Geräte darüber. Alles wird auf Hub und Telefon verschlüsselt, das Relay kann Ihre Geräte und was sie tun nicht lesen.';

  @override
  String get remoteNeedsEngine =>
      'Die Fernsteuerung läuft in ZigDash Engine. Installieren Sie es zuerst unter Automationen.';

  @override
  String get remoteSetUp => 'Fernsteuerung einschalten';

  @override
  String get remoteNeedsPro => 'Die Fernsteuerung gehört zu Pro.';

  @override
  String get remoteNotAtHome =>
      'Schalten Sie das zu Hause ein, mit Verbindung zu Ihrem Broker.';

  @override
  String get remoteUnreachable =>
      'Das Relay von ZigDash hat nicht geantwortet. Versuchen Sie es später erneut.';

  @override
  String get remoteRefused =>
      'Das Relay hat abgelehnt. Versuchen Sie es erneut oder melden Sie ein Problem.';

  @override
  String get remoteOnTitle => 'Die Fernsteuerung ist an';

  @override
  String get remoteOnBody =>
      'Unterwegs verbindet sich ZigDash von selbst über das Relay.';

  @override
  String get remoteHubOnline => 'Ihr Hub ist mit dem Relay verbunden';

  @override
  String get remoteHubOffline => 'Ihr Hub ist nicht mit dem Relay verbunden';

  @override
  String get remoteTurnOff => 'Fernsteuerung ausschalten';

  @override
  String get remoteViaRelayNow =>
      'Dieses Telefon ist gerade über das Relay verbunden.';

  @override
  String get remotePhones => 'Telefone mit Fernzugriff';

  @override
  String get remoteThisPhone => 'Dieses Telefon';

  @override
  String get remoteOtherPhone => 'Ein anderes Telefon';

  @override
  String remotePhoneAdded(Object date) {
    return 'Hinzugefügt am $date';
  }

  @override
  String get remoteRemovePhone => 'Entfernen';

  @override
  String get remoteRemovePhoneConfirm =>
      'Dieses Telefon entfernen? Es erreicht dieses Zuhause dann nicht mehr von unterwegs.';

  @override
  String get remoteAddPhone => 'Telefon hinzufügen';

  @override
  String get remoteAddPhoneHint =>
      'Scannen Sie das zu Hause mit der Kamera des anderen Telefons. Es öffnet ZigDash und richtet dort die Fernsteuerung ein. Zeigen Sie es nur Ihren eigenen Telefonen.';

  @override
  String get remoteAddPhoneFailed =>
      'Das Relay hat keinen Zugang für ein weiteres Telefon vergeben. Ein Zuhause kann bis zu fünf haben.';

  @override
  String get remoteBackupSave => 'Schlüssel-Backup speichern';

  @override
  String get remoteBackupRestore => 'Aus Schlüssel-Backup wiederherstellen';

  @override
  String get remoteBackupPassphrase => 'Backup-Passphrase';

  @override
  String get remoteBackupPassphraseHint =>
      'Geht dieses Telefon verloren, bringen Backup und Passphrase die Fernsteuerung auf ein neues. Mindestens 8 Zeichen, und bewahren Sie die Passphrase woanders auf als die Datei.';

  @override
  String get remoteBackupPassphraseAsk =>
      'Die Passphrase, die Sie beim Speichern gewählt haben.';

  @override
  String get remoteBackupPassphraseAgain => 'Passphrase wiederholen';

  @override
  String get remoteBackupSaved => 'Schlüssel-Backup gespeichert';

  @override
  String get remoteBackupWrong => 'Diese Passphrase öffnet das Backup nicht.';

  @override
  String get remoteBackupWrongFile =>
      'Das ist kein Schlüssel-Backup von ZigDash.';

  @override
  String get remotePlayOnly =>
      'Die Fernsteuerung gibt es vorerst in der Google-Play-Version von ZigDash.';

  @override
  String get remotePairTitle => 'Fernsteuerung hinzufügen';

  @override
  String get remotePairBody =>
      'Welches Zuhause ist das? ZigDash speichert den Fernzugang dafür.';

  @override
  String get remotePairNoHomes =>
      'Richten Sie dieses Zuhause zuerst auf diesem Telefon ein, zu Hause. Scannen Sie den Code dann erneut.';

  @override
  String get remotePairInvalid =>
      'Das ist kein Fernsteuerungs-Code von ZigDash, oder er wurde abgeschnitten.';

  @override
  String remotePairDone(Object home) {
    return 'Fernsteuerung ist an für $home';
  }

  @override
  String get remoteReconnectHub => 'Hub neu verbinden';

  @override
  String get remoteTurnOffConfirm =>
      'Dieses Telefon verlässt die Fernsteuerung, und Ihr Hub trennt sich vom Relay. Ein von diesem Telefon gespeichertes Schlüssel-Backup funktioniert dann nicht mehr; andere Telefone behalten ihren Zugang, bis Sie sie entfernen.';

  @override
  String remoteHomeId(Object id) {
    return 'Zuhause-ID $id';
  }

  @override
  String get alertsHintTitle => 'Benachrichtigungen auf diesem Telefon';

  @override
  String get alertsHintBody =>
      'Ein Leck, Rauch, Kohlenmonoxid, ein Grenzwert, eine geöffnete Tür oder eine schwache Batterie können eine Benachrichtigung an dieses Handy senden, auch wenn ZigDash geschlossen ist.';

  @override
  String get alertsHintButton => 'Alarme einrichten';

  @override
  String get alertsHintNotNow => 'Nicht jetzt';

  @override
  String get guidedNoZ2mBody =>
      'Hier antwortet ein MQTT-Broker, aber Zigbee2MQTT sendet nichts darüber. Prüfen Sie, ob Zigbee2MQTT gestartet ist und diesen Broker nutzt und ob das Basis-Topic zu seinen Einstellungen passt. Wenn Ihre Zigbee-Geräte in ZHA von Home Assistant sind, kann ZigDash sie nicht sehen: Es arbeitet mit Zigbee2MQTT.';

  @override
  String devicesOtherBaseBody(String found, String current) {
    return 'Zigbee2MQTT ist auf diesem Broker mit dem Basis-Topic „$found“, dieses Zuhause sucht aber „$current“.';
  }

  @override
  String devicesUseBase(String found) {
    return '„$found“ verwenden';
  }

  @override
  String get devicesChangeConnection => 'Verbindung ändern';

  @override
  String get updateAvailableTitle => 'Eine neue Version von ZigDash ist da';

  @override
  String get updateAvailableBody =>
      'Sie wird geladen, während du ZigDash weiter nutzt.';

  @override
  String get updateAvailableButton => 'Aktualisieren';

  @override
  String get updateDownloading => 'Update wird geladen …';

  @override
  String get updateReadyTitle => 'Update geladen';

  @override
  String get updateReadyButton => 'Zum Abschließen neu starten';

  @override
  String get nfcWriteTag => 'Auf NFC-Tag schreiben';

  @override
  String get nfcHoldTitle => 'Tag ans Handy halten';

  @override
  String nfcHoldBody(String name) {
    return 'Halte einen leeren NFC-Sticker an die Rückseite deines Handys. Später startet ein Antippen $name.';
  }

  @override
  String get nfcWrittenTitle => 'Tag fertig';

  @override
  String nfcWrittenBody(String name) {
    return 'Tippe mit dem Handy auf diesen Tag, um $name zu starten. Das klappt auch bei geschlossener App.';
  }

  @override
  String get nfcFailedTitle => 'Tag konnte nicht beschrieben werden';

  @override
  String get nfcReadonlyBody =>
      'Dieser Tag ist gesperrt und lässt sich nicht ändern. Versuch einen anderen.';

  @override
  String get nfcTooSmallBody =>
      'Dieser Tag ist zu klein. Nimm einen NTAG213-Sticker oder größer.';

  @override
  String get nfcFailedBody =>
      'Halte den Tag ruhig an die Rückseite des Handys und versuch es noch einmal.';

  @override
  String get nfcOffTitle => 'NFC ist aus';

  @override
  String get nfcOffBody =>
      'Schalte NFC in den Android-Einstellungen ein und versuch es dann noch einmal.';

  @override
  String get nfcNoneTitle => 'Kein NFC auf diesem Handy';

  @override
  String get nfcNoneBody =>
      'Dieses Handy kann keine NFC-Tags lesen oder schreiben.';

  @override
  String get nfcWriteAnother => 'Weiteren Tag schreiben';

  @override
  String get nfcUnsupportedBody =>
      'Diese Art Tag kann dieses Handy nicht beschreiben (oft MIFARE Classic). Nimm einen NTAG213-, 215- oder 216-Sticker.';

  @override
  String get nfcTagsTitle => 'NFC-Tags';

  @override
  String get nfcTagsSubtitle =>
      'Tags, die eine Szene starten oder ein Gerät schalten';

  @override
  String get nfcTagsEmpty =>
      'Noch keine Tags. Halte eine Szenen-, Licht-, Steckdosen- oder Rollladen-Kachel gedrückt und wähle Auf NFC-Tag schreiben.';

  @override
  String get nfcTagRunsScene => 'Startet die Szene';

  @override
  String get nfcTagSwitches => 'Schaltet ein und aus';

  @override
  String nfcTagWritten(String when) {
    return 'geschrieben $when';
  }

  @override
  String nfcTagLastTap(String when) {
    return 'zuletzt angetippt $when';
  }

  @override
  String get nfcTagNeverTapped => 'noch nicht angetippt';

  @override
  String get nfcTagOffLabel => 'Aus';

  @override
  String get nfcTagRewrite => 'Neu schreiben';

  @override
  String get nfcTagForget => 'Aus der Liste entfernen';

  @override
  String get nfcTagOffToast => 'Dieser Tag ist in ZigDash ausgeschaltet';

  @override
  String get nfcTagsNote =>
      'Ein ausgeschalteter Tag bewirkt auf diesem Handy nichts. Tags, die vor dieser Liste geschrieben wurden, fehlen hier: schreib sie einmal neu.';

  @override
  String get nfcPopupHeader => 'ZigDash-Tag';

  @override
  String get nfcPopupRunning => 'Läuft …';

  @override
  String get nfcPopupSwitching => 'Schaltet …';

  @override
  String get nfcPopupDone => 'Erledigt';

  @override
  String get nfcPopupClosing => 'Schließt in 2 Sekunden';

  @override
  String get nfcPopupUnreachable =>
      'Dieses Handy erreicht das Zuhause gerade nicht. Prüfe das WLAN oder schalte den Fernzugriff ein.';

  @override
  String get nfcPopupOffBody =>
      'Nichts wurde geschaltet. Schalte ihn in den Einstellungen des Zuhauses unter NFC-Tags wieder ein.';

  @override
  String get nfcPopupOpenApp => 'ZigDash öffnen';

  @override
  String get hubBackupTitle => 'Hub-Backup';

  @override
  String get hubBackupSettingsSubtitle =>
      'Eine tägliche Kopie von Netzwerk und Gerätenamen aus Zigbee2MQTT';

  @override
  String get hubBackupIntro =>
      'ZigDash bewahrt eine Kopie der Einstellungen, des Zigbee-Netzwerks und der Gerätenamen von Zigbee2MQTT auf deinem Hub auf, damit ein zurückgesetzter oder gelöschter Hub sein Netzwerk zurückbekommt. Jeden Tag, an dem du ZigDash zu Hause öffnest, entsteht eine neue Kopie; die letzten 7 bleiben auf diesem Handy.';

  @override
  String get hubBackupNone => 'Noch kein Backup';

  @override
  String hubBackupLast(String when) {
    return 'Letztes Backup: $when';
  }

  @override
  String get hubBackupNow => 'Jetzt sichern';

  @override
  String get hubBackupMade => 'Gesichert.';

  @override
  String get hubBackupRefused =>
      'Zigbee2MQTT auf diesem Hub kann keine Backups erstellen.';

  @override
  String get hubBackupNoAnswer =>
      'Zigbee2MQTT hat nicht geantwortet. Prüfe, ob es läuft, und versuche es erneut.';

  @override
  String get hubBackupOffline =>
      'Dieses Zuhause ist gerade nicht verbunden. Verbinde dich und versuche es erneut.';

  @override
  String get hubBackupAway =>
      'Backups entstehen zu Hause: Das Relay überträgt sie nicht.';

  @override
  String get hubBackupNoBroker =>
      'Dieses Zuhause verbindet sich über die Webseite von Zigbee2MQTT. Backups brauchen seinen MQTT-Broker.';

  @override
  String get hubBackupKept => 'Auf diesem Handy gespeichert';

  @override
  String get hubBackupSaveCopy => 'Kopie speichern';

  @override
  String get hubBackupSaved => 'Kopie gespeichert.';

  @override
  String get hubBackupUnreadable =>
      'Dieses Backup lässt sich auf diesem Handy nicht öffnen.';

  @override
  String get hubBackupRestoreNote =>
      'Wiederherstellen spielt ein Backup zurück auf den Hub und startet Zigbee2MQTT neu. Kopie speichern gibt dir das eigene Backup-Zip von Zigbee2MQTT, um es woanders aufzubewahren.';

  @override
  String get hubBackupPrivate =>
      'Ein Backup enthält den Schlüssel deines Zigbee-Netzwerks. Bewahre gespeicherte Kopien privat auf.';

  @override
  String get hubBackupRestore => 'Wiederherstellen';

  @override
  String get hubBackupRestoreTitle => 'Dieses Backup wiederherstellen?';

  @override
  String hubBackupRestoreBody(String when) {
    return 'Einstellungen, Zigbee-Netzwerk und Geräteliste von Zigbee2MQTT gehen zurück auf den Stand vom $when. Zigbee2MQTT startet neu, das dauert etwa eine Minute. Geräte, die nach diesem Backup gekoppelt wurden, müssen neu gekoppelt werden.';
  }

  @override
  String get hubBackupRestoreExtensions =>
      'Um das Backup zu schreiben, fügt ZigDash Zigbee2MQTT eine kleine, einmalige Erweiterung hinzu. Sind Erweiterungen aus, schaltet es sie zuerst ein, was Zigbee2MQTT ein weiteres Mal neu startet.';

  @override
  String get hubBackupRestoreStageAllow =>
      'Erweiterungen werden erlaubt und Zigbee2MQTT neu gestartet…';

  @override
  String get hubBackupRestoreStageSend => 'Backup wird an den Hub gesendet…';

  @override
  String get hubBackupRestoreStageRestart =>
      'Zigbee2MQTT startet mit dem Backup neu…';

  @override
  String get hubBackupRestored =>
      'Wiederhergestellt. Zigbee2MQTT läuft mit dem Backup.';

  @override
  String get hubBackupRestoreNotWritten =>
      'Die Wiederherstellung ist nicht durchgelaufen, am Hub wurde nichts geändert. Versuche es erneut.';

  @override
  String get hubBackupRestoreRefused =>
      'Zigbee2MQTT hat die Wiederherstellungs-Erweiterung von ZigDash nicht angenommen. Am Hub wurde nichts geändert.';

  @override
  String get hubBackupRestoreNotBack =>
      'Das Backup wurde geschrieben, aber Zigbee2MQTT ist nicht wieder gestartet. Starte es am Hub neu und prüfe es dann hier.';

  @override
  String get guideIntro => 'Wir finden es gemeinsam, Schritt für Schritt.';

  @override
  String guideStep(int step, int total) {
    return 'Schritt $step von $total';
  }

  @override
  String get guideNotHelped => 'Hat nicht geholfen';

  @override
  String get guideBack => 'Zurück';

  @override
  String get guideSkipToHelp => 'Direkt zur Hilfe';

  @override
  String get guideVpnTitle => 'VPN ausschalten';

  @override
  String get guideIsolatedTitle => 'Mit dem Haupt-WLAN verbinden';

  @override
  String get guideHubTitle => 'Dein Hub ist da';

  @override
  String get guideWhichTitle =>
      'Was öffnest du, um ein Zigbee-Gerät hinzuzufügen?';

  @override
  String get guideWhichHa => 'Home Assistant';

  @override
  String get guideWhichZ2m => 'Die Seite von Zigbee2MQTT';

  @override
  String get guideWhichSmlight => 'Die Seite meines SMLIGHT-Hubs';

  @override
  String get guideWhichNothing => 'Noch nichts';

  @override
  String get guideHaTitle => 'Bei Home Assistant anmelden';

  @override
  String get guideHaBody =>
      'ZigDash kann sich über Home Assistant verbinden, mit der Anmeldung, die du dort schon nutzt. Kein Broker-Passwort nötig.';

  @override
  String get guideZhaTitle => 'Nutzt du ZHA?';

  @override
  String get guideRunningTitle => 'Läuft Zigbee2MQTT?';

  @override
  String get guideNotYetTitle => 'Richte zuerst Zigbee2MQTT ein';

  @override
  String get guideZ2mPageTitle => 'Seite von Zigbee2MQTT öffnen';

  @override
  String get guideZ2mPageBody =>
      'ZigDash fragt Zigbee2MQTT, wo sein Broker ist. Gib die Adresse der Seite so ein, wie dein Browser sie zeigt, zum Beispiel 192.168.1.20:8080.';

  @override
  String get guideWiderTitle => 'Im ganzen Netzwerk suchen';

  @override
  String get guideWiderBody =>
      'ZigDash hat die Adressen rund um dein Handy durchsucht. Mesh-WLAN und größere Router nutzen mehr davon. Alle zu durchsuchen dauert etwa eine Minute.';

  @override
  String get guideAddressTitle => 'Adresse selbst eingeben';

  @override
  String get guideHelpTitle => 'Wir helfen dir weiter';

  @override
  String get guideHelpBody =>
      'Immer noch nichts? Gib hier nicht auf. Frag deinen KI-Assistenten mit der Zusammenfassung, die ZigDash vorbereitet, oder frag uns: Jede Nachricht bekommt eine Antwort.';

  @override
  String get loginGuideTitle => 'Kein MQTT-Login? Leg einen an';

  @override
  String get loginGuidePick => 'Wo läuft dein Broker?';

  @override
  String get loginGuideHa1 =>
      'Öffne in Home Assistant dein Profil (dein Name unten in der Seitenleiste) und schalte den Erweiterten Modus ein.';

  @override
  String get loginGuideHa2 =>
      'Geh zu Einstellungen › Personen, öffne den Tab Benutzer und tippe auf Benutzer hinzufügen.';

  @override
  String get loginGuideHa3 =>
      'Gib ihm einen Namen, zum Beispiel zigdash, setze ein Passwort und leg ihn an. Er muss kein Administrator sein.';

  @override
  String get loginGuideHa4 =>
      'Gib hier seinen Benutzernamen ein (den unter Benutzername, in Kleinbuchstaben, nicht den Anzeigenamen) und sein Passwort. Die Namen homeassistant und addons funktionieren nicht.';

  @override
  String get loginGuidePi1 =>
      'Zigbee2MQTT meldet sich schon an: In seiner configuration.yaml stehen Benutzer und Passwort unter mqtt. Die kannst du nehmen.';

  @override
  String get loginGuidePi2 =>
      'Oder leg einen neuen Benutzer auf dem Rechner an, auf dem Mosquitto läuft. Das Passwort wird zweimal abgefragt:';

  @override
  String get loginGuidePi3 => 'Dann starte Mosquitto neu:';

  @override
  String get loginGuidePi4 =>
      'Unter Docker führst du beides im Container aus, mit der Datei, die mosquitto.conf unter password_file nennt:';

  @override
  String get loginGuideSmlight1 =>
      'Öffne die Webseite des Hubs und geh zu Settings › MQTT.';

  @override
  String get loginGuideSmlight2 =>
      'Kopiere den dort angezeigten Benutzernamen und das Passwort, oder schalte Allow Anonymous ein und speichere.';

  @override
  String get loginGuideSmlight3 => 'Mit Allow Anonymous ist kein Login nötig:';

  @override
  String get loginTryAnonymous => 'Ohne Login versuchen';

  @override
  String get loginCopied => 'Kopiert';

  @override
  String shortcutNudge(Object name) {
    return '$name schalten, ohne ZigDash zu öffnen';
  }

  @override
  String get shortcutNudgeLater => 'Nicht jetzt';

  @override
  String get shortcutNudgeTile => 'Schnelleinstellungen';

  @override
  String get shortcutNudgeWidget => 'Startbildschirm';

  @override
  String get haWhereAsk => 'Wo öffnest du Home Assistant?';

  @override
  String get haWhereHome => 'Zu Hause';

  @override
  String get haWhereNabuCasa => 'Nabu Casa';

  @override
  String get haWhereDuckDns => 'DuckDNS';

  @override
  String get haWhereOwnDomain => 'Eigene Domain / Cloudflare';

  @override
  String get haWhereHomeHelp =>
      'Zu Hause sieht die Adresse so aus: 192.168.1.20:8123. Du findest sie in Home Assistant unter Einstellungen › System › Netzwerk oder in der Home-Assistant-App unter Einstellungen › Companion-App › dein Server. Dieses Handy muss im selben WLAN sein.';

  @override
  String get haWhereNabuCasaHelp =>
      'Öffne in Home Assistant Einstellungen › Home Assistant Cloud und kopiere die Adresse unter Fernzugriff: https://….ui.nabu.casa. Sie funktioniert überall.';

  @override
  String get haWhereDuckDnsHelp =>
      'Der Name, den du auf duckdns.org gewählt hast, mit dem Port von Home Assistant: myhome.duckdns.org:8123. Er funktioniert überall.';

  @override
  String get haWhereOwnDomainHelp =>
      'Die Adresse, mit der du Home Assistant unterwegs öffnest, z. B. ha.example.com. Bei einem Cloudflare-Tunnel ist es der Hostname, den du in Cloudflare für Home Assistant festgelegt hast. Sie funktioniert überall.';

  @override
  String get remoteNowTitle => 'So erreicht dieses Telefon Ihr Zuhause';

  @override
  String remoteNowHome(String address) {
    return 'Zu Hause, direkt mit Ihrem Broker unter $address';
  }

  @override
  String remoteNowHomePage(String address) {
    return 'Zu Hause, über die Zigbee2MQTT-Seite unter $address';
  }

  @override
  String remoteNowHomeHa(String address) {
    return 'Zu Hause, über Home Assistant unter $address';
  }

  @override
  String remoteNowOwn(String address) {
    return 'Unterwegs, über Ihre eigene Adresse $address';
  }

  @override
  String get remoteNowRelay => 'Unterwegs, über das ZigDash-Relay';

  @override
  String get remoteNowOffline => 'Gerade nicht mit Ihrem Zuhause verbunden';

  @override
  String get remoteWaysTitle =>
      'Zwei Wege, Ihr Zuhause von unterwegs zu erreichen';

  @override
  String get remoteWayOwnTitle => 'Ihre eigene Adresse';

  @override
  String remoteWayOwnSet(String address) {
    return 'Kostenlos. Eingestellt: $address.';
  }

  @override
  String get remoteWayOwnUnset =>
      'Kostenlos. Tailscale, ein VPN oder eine Portweiterleitung: Tragen Sie die Adresse in der Verbindung dieses Zuhauses ein.';

  @override
  String get remoteWayRelayBody =>
      'Über das verschlüsselte ZigDash-Relay. Kein VPN, nichts am Router zu öffnen. Teil von Pro.';

  @override
  String get remoteStepsTitle => 'Was es braucht';

  @override
  String get remoteStepEngine => 'ZigDash Engine auf Ihrem Hub (kostenlos)';

  @override
  String get remoteStepEngineInstall =>
      'Noch nicht installiert. Installieren Sie es unter Automationen.';

  @override
  String get remoteStepEngineTooOld =>
      'Das Zigbee2MQTT dieses Hubs ist dafür zu alt. Aktualisieren Sie zuerst Zigbee2MQTT.';

  @override
  String get remoteStepEngineLater => 'Wird geprüft, wenn Sie zu Hause sind';

  @override
  String get remoteStepEngineSeen =>
      'Installiert, als dieses Telefon Ihren Hub zuletzt gesehen hat';

  @override
  String get remoteStepDone => 'Erledigt';

  @override
  String get remoteStepProNeeded => 'Eine Zahlung, keine monatliche Gebühr';

  @override
  String get remoteStepOnLater => 'Einschalten, wenn Sie zu Hause sind';

  @override
  String remoteSeePro(String price) {
    return 'Pro ansehen · $price';
  }

  @override
  String get remoteUnfitHa =>
      'Dieses Zuhause wird über Home Assistant erreicht. Unterwegs funktioniert es, wenn Ihre Home-Assistant-Adresse es tut.';

  @override
  String get remoteUnfitZ2m =>
      'Dieses Zuhause wird über die eigene Seite von Zigbee2MQTT erreicht. Die Fernsteuerung braucht ein Zuhause, das mit seinem Broker verbunden ist.';

  @override
  String proSale(int percent, String date) {
    return 'Angebot: $percent % Rabatt bis $date';
  }

  @override
  String proSaleNoEnd(int percent) {
    return 'Angebot: $percent % Rabatt';
  }

  @override
  String get proSaleEnded =>
      'Das Angebot ist beendet. Das ist jetzt der Preis.';

  @override
  String get saleCardRemote =>
      'ZigDash Pro: Steuere dein Zuhause von überall und mehr.';

  @override
  String get saleCardHomeAssistant =>
      'ZigDash Pro: längerer Verlauf, mehr Automationen und mehr.';

  @override
  String get historyOnTitle => 'Dein Zuhause über Tage sehen';

  @override
  String get historyOnBody =>
      'Schalte den Verlauf ein, um Temperaturen, Strom und Türen über Tage und Wochen zu sehen, nicht nur jetzt. ZigDash Engine zeichnet auf deinem Hub auf, auch wenn dein Handy aus ist.';

  @override
  String get historyOnTurnOn => 'Verlauf einschalten';

  @override
  String get historyOnLater => 'Nicht jetzt';

  @override
  String get historyOnWorking => 'Verlauf wird eingeschaltet…';

  @override
  String get historyOnConsentBody =>
      'ZigDash Engine zeichnet den Verlauf auf deinem Hub auf, also auch, wenn dein Handy aus ist. Dein Zigbee2MQTT blockiert Erweiterungen, wie bei neuen Installationen üblich: ZigDash würde „Externes JavaScript erlauben“ einschalten und es neu starten.';

  @override
  String get historyOnAllow => 'Erlauben und neu starten';

  @override
  String get historyOnBrokerBody =>
      'Der Verlauf wird über deinen MQTT-Broker aufgezeichnet. ZigDash erreicht dieses Zuhause über die Zigbee2MQTT-Seite, füge also zuerst den Broker hinzu.';

  @override
  String get historyOnAddBroker => 'Broker hinzufügen';

  @override
  String get historyOnPhoneBody =>
      'Dein Hub kann ZigDash Engine nicht ausführen. Stattdessen kann dieses Handy aufzeichnen, solange ZigDash geöffnet ist: am besten ein Wandtablet, das an bleibt.';

  @override
  String get historyOnPhone => 'Auf diesem Handy aufzeichnen';

  @override
  String get proTrialStartedTitle => 'Pro ist 14 Tage lang an';

  @override
  String get proTrialOfferTitle => 'ZigDash Pro 14 Tage kostenlos testen';

  @override
  String get proTrialWhat =>
      'Verlauf für 7 und 30 Tage, die Extras fürs Wandtablet und mehr als drei Automationen.';

  @override
  String get proTrialNoPayment => 'Keine Zahlung, nichts verlängert sich.';

  @override
  String get proTrialStart => 'Test starten';

  @override
  String get proTrialEndingTitle => 'Dein Pro-Test endet in 2 Tagen';

  @override
  String proTrialKeep(String price) {
    return 'Pro behalten · $price';
  }

  @override
  String get proTrialUsedHistory => 'den Wochen- und Monatsverlauf';

  @override
  String get proTrialUsedWall => 'die Wandtablet-Extras';

  @override
  String get proTrialUsedAutomation => 'mehr als drei Automationen';

  @override
  String proTrialYouUsed(String features) {
    return 'Du hast $features genutzt.';
  }

  @override
  String get proTrialAfterEnd =>
      'Danach bleibt alles, was du eingerichtet hast; Wochen- und Monatsansicht und neue Automationen ab der vierten brauchen Pro.';

  @override
  String proTrialDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Test: noch $days Tage',
      one: 'Test: noch 1 Tag',
    );
    return '$_temp0';
  }

  @override
  String get proTrialEnded =>
      'Dein Test ist vorbei. Alles, was du eingerichtet hast, ist noch da.';

  @override
  String get engineSlimCard =>
      'Automationen laufen mit ZigDash Engine auf Ihrem Hub. ZigDash legt es dort ab, wenn Sie Ihre erste speichern.';

  @override
  String get engineAwayMakeAtHome =>
      'Erstellen Sie Automationen zu Hause: ZigDash legt seine Engine dann über Ihr Heimnetz auf Ihren Hub.';

  @override
  String get engineSheetSource => 'Quellcode auf GitHub ansehen';

  @override
  String get engineSheetTitle => 'ZigDash Engine führt Ihre Automationen aus';

  @override
  String get engineSheetBody =>
      'ZigDash Engine ist eine einzelne Open-Source-Datei, die ZigDash in den Zigbee2MQTT-Ordner auf Ihrem Hub legt. Sie führt Ihre Automationen dort aus, auch bei ausgeschaltetem Telefon. Jederzeit im Tab Automationen entfernbar.';

  @override
  String get engineSheetInstallSave => 'Installieren und speichern';

  @override
  String get engineSheetSaveOnly => 'Speichern, ohne auszuführen';

  @override
  String get engineSheetSave => 'Speichern';

  @override
  String get engineSheetNoAnswer =>
      'Zigbee2MQTT auf Ihrem Hub hat nicht rechtzeitig geantwortet, daher kann ZigDash seine Engine jetzt nicht installieren. Jetzt speichern und im Tab Automationen installieren, sobald der Hub antwortet.';

  @override
  String get engineSheetSavedNotRunning =>
      'Ihre Automation ist gespeichert. Sie läuft, sobald ZigDash Engine auf Ihrem Hub ist.';

  @override
  String get engineWaitingTitle =>
      'Früher gespeichert, warten auf ZigDash Engine';

  @override
  String get engineWaitingRun => 'Läuft nach der Installation';

  @override
  String get engineWaitingPaused => 'Bleibt pausiert';

  @override
  String get autoNotRunTitle => 'Noch läuft keine davon';

  @override
  String get autoNotRunBody =>
      'Läuft nicht: ZigDash Engine ist nicht auf Ihrem Hub. Bis dahin bewahrt Ihr MQTT-Broker sie auf, und ein Broker ohne Persistenz verliert sie beim Neustart.';

  @override
  String get autoNotRunning => 'Läuft nicht';

  @override
  String get historyUsePhoneInstead => 'Stattdessen dieses Telefon nutzen';

  @override
  String get chatTitle => 'Chat (Beta)';

  @override
  String get chatRowReady => 'Mit deinem Zuhause über Telegram schreiben';

  @override
  String get chatRowNoPro =>
      'Teil von ZigDash Pro (nicht in der Testphase enthalten)';

  @override
  String get chatRowNoRemote => 'Schalte zuerst die Fernsteuerung ein';

  @override
  String get chatRowNoEngine => 'Braucht ZigDash Engine auf deinem Hub';

  @override
  String get chatIntroTitle => 'Mit deinem Zuhause über Telegram schreiben';

  @override
  String get chatIntroBody =>
      'Schreib dem ZigDash-Home-Bot in Telegram etwa „Ist die Hintertür offen?“ oder „Schließ den Rollladen im Büro“, und dein Zuhause antwortet. Er liest, was deine Geräte melden, und ihren Verlauf; mit „Lesen und steuern“ schaltet er auch die Lampen, Rollläden, Schalter, Steckdosen und Thermostate, die du auswählst.';

  @override
  String get chatIntroNever =>
      'Schlösser, Ventile und Sirenen öffnet, schließt oder ändert er nie, und Automationen oder Einstellungen ändert er nie: Dafür sagt er dir, ZigDash zu öffnen.';

  @override
  String get chatIntroBeta =>
      'Kostenlos während der Beta: bis zu 300 Nachrichten im Monat für dieses Zuhause.';

  @override
  String get chatIntroWho =>
      'Wer die Nachrichten liest: Telegram, das sie überträgt; unser Server in der EU, der das Gespräch 24 Stunden aufbewahrt; und Anthropic (Claude) in den USA, das die Antworten schreibt. Was Chat über dein Zuhause liest, geht denselben Weg.';

  @override
  String get chatPolicy => 'Wie Chat mit deinen Daten umgeht';

  @override
  String get chatLinkedTitle => 'Verknüpfte Konten';

  @override
  String get chatLinkedNone => 'Noch kein Telegram-Konto verknüpft.';

  @override
  String get chatLinkedLoadFailed =>
      'Die verknüpften Konten konnten nicht geladen werden. Prüfe die Internetverbindung.';

  @override
  String chatLinkedLine(String scope, String when) {
    return '$scope · zuletzt genutzt $when';
  }

  @override
  String chatLinkedNeverUsed(String scope) {
    return '$scope · noch nicht genutzt';
  }

  @override
  String get chatRemove => 'Entfernen';

  @override
  String chatRemoveTitle(String name) {
    return '$name entfernen?';
  }

  @override
  String get chatRemoveBody =>
      'Dieses Telegram-Konto erreicht dein Zuhause dann nicht mehr, und sein Gespräch wird gelöscht.';

  @override
  String get chatRemovedLater =>
      'Entfernt. Dein Hub vergisst es, sobald ZigDash das nächste Mal zu Hause geöffnet ist.';

  @override
  String get chatAuditTitle => 'Was Chat getan hat';

  @override
  String get chatAuditShow => 'Anzeigen';

  @override
  String get chatAuditEmpty => 'Noch nichts.';

  @override
  String get chatAuditFailed =>
      'Dein Hub hat nicht geantwortet. Versuch es später noch einmal.';

  @override
  String chatAuditSent(String what) {
    return 'gesetzt: $what';
  }

  @override
  String get chatAuditNotSent => 'nicht gesendet';

  @override
  String get chatLinkNew => 'Ein Telegram-Konto verknüpfen';

  @override
  String get chatLinkAnother => 'Ein weiteres Telegram-Konto verknüpfen';

  @override
  String get chatScopeRead => 'Lesen';

  @override
  String get chatScopeReadHelp => 'Beantwortet Fragen. Ändert nichts.';

  @override
  String get chatScopeControl => 'Lesen und steuern';

  @override
  String get chatScopeControlHelp =>
      'Schaltet auch die Geräte, die du unten auswählst.';

  @override
  String get chatControlsTitle => 'Was Chat schalten darf';

  @override
  String get chatControlsHelp =>
      'Anfangs an: Lampen und Rollläden auf deinen Dashboards. Anfangs aus: Schalter und Steckdosen (sie können eine Heizung, einen Boiler oder eine Pumpe betreiben), Thermostate, Tore und Garagentore. Schlösser, Ventile und Sirenen werden nie aufgeführt.';

  @override
  String get chatControlsEmpty => 'Noch keine Geräte zur Auswahl.';

  @override
  String get chatKindLight => 'Lampe';

  @override
  String get chatKindCover => 'Rollladen';

  @override
  String get chatKindSwitch => 'Schalter oder Steckdose';

  @override
  String get chatKindThermostat => 'Thermostat';

  @override
  String get chatGateNote => 'Tor oder Tür, anfangs aus';

  @override
  String get chatAgeAndAccount =>
      'Jede Person verknüpft ihr eigenes Telegram-Konto, mit eigenem Umfang. Verknüpfte Personen müssen mindestens 16 Jahre alt sein. Wer ein verknüpftes Telegram-Konto benutzt, kann tun, was sein Umfang erlaubt. Schon „Lesen“ zeigt, ob jemand zu Hause ist und welche Türen und Fenster offen sind.';

  @override
  String get chatEngineOld =>
      'ZigDash Engine auf deinem Hub wird auf die Version mit Chat aktualisiert. Versuch es in einer Minute noch einmal.';

  @override
  String get chatLinkButton => 'Telegram verknüpfen';

  @override
  String get chatLinkAway =>
      'Zu Hause verknüpfen: ZigDash richtet das über dein Heimnetz auf deinem Hub ein.';

  @override
  String get chatCodeTitle => 'In Telegram abschließen';

  @override
  String get chatCodeBody =>
      'Tippe in Telegram beim ZigDash-Home-Bot auf Starten. Er schickt dir einen 4-stelligen Code: Gib ihn hier innerhalb von 10 Minuten ein.';

  @override
  String get chatCodeHint => '4-stelliger Code';

  @override
  String get chatCodeConfirm => 'Bestätigen';

  @override
  String get chatOpenTelegram => 'Telegram erneut öffnen';

  @override
  String get chatLinkedDone =>
      'Verknüpft. Schreib dem Bot eine Nachricht, um es auszuprobieren.';

  @override
  String get chatFailUnreachable =>
      'Die ZigDash-Server waren nicht erreichbar. Prüfe die Internetverbindung und versuch es noch einmal.';

  @override
  String get chatFailLogin =>
      'Das Relay hat die Fernzugriffs-Anmeldung dieses Telefons nicht angenommen. Öffne Fernsteuerung und schalte sie aus und wieder ein.';

  @override
  String get chatFailPurchase =>
      'Google Play bestätigt keinen Kauf von ZigDash Pro für dieses Zuhause.';

  @override
  String get chatFailTooMany =>
      'Zu viele Versuche. Versuch es in einer Stunde noch einmal.';

  @override
  String get chatFailExpired => 'Der Code ist abgelaufen. Fang noch einmal an.';

  @override
  String get chatFailWrongCode =>
      'Das ist nicht der Code vom Bot. Prüfe ihn und versuch es noch einmal.';

  @override
  String get chatFailRefused =>
      'Das hat nicht geklappt. Versuch es später noch einmal.';

  @override
  String get chatFailNotClaimed =>
      'Der Bot hat den Code noch nicht bekommen. Öffne Telegram, tippe beim ZigDash-Home-Bot auf Starten und gib dann den Code ein, den er schickt.';

  @override
  String chatFailWrongCodeLeft(int count) {
    return 'Das ist nicht der Code vom Bot. Verbleibende Versuche: $count.';
  }

  @override
  String get founderCodeAsk => 'Hast du einen Gründer-Code?';

  @override
  String get founderCodeLabel => 'Gründer-Code';

  @override
  String get founderCodeUse => 'Code verwenden';

  @override
  String get founderCodeAtHome =>
      'Gib ihn zu Hause ein, mit ZigDash Engine auf deinem Hub: ZigDash richtet die Fernsteuerung über dein Heimnetz ein.';

  @override
  String get founderCodeWrong =>
      'Das ist kein Gründer-Code. Prüf ihn und versuch es noch einmal.';

  @override
  String get founderCodeUsed =>
      'Dieser Code wurde schon verwendet. Jeder Code gilt einmal.';

  @override
  String get founderCodeDeadline =>
      'Die Frist für diesen Code ist abgelaufen. Bitte über „Hilfe holen“ um mehr Zeit.';

  @override
  String get founderCodeRevoked => 'Dieser Code wurde zurückgezogen.';

  @override
  String founderCodeDone(String date) {
    return 'Dein Gründer-Pass ist aktiv: Fernsteuerung und Chat für dieses Zuhause bis $date.';
  }

  @override
  String founderEndsOn(String date) {
    return 'Dein Gründer-Pass endet am $date. Mit ZigDash Pro bleiben Fernsteuerung und Chat, ohne etwas neu einzurichten.';
  }

  @override
  String get founderGetPro => 'Pro holen';

  @override
  String founderEnded(String date) {
    return 'Dein Gründer-Pass ist am $date abgelaufen. ZigDash Pro bringt Fernsteuerung und Chat zurück, ohne etwas neu einzurichten.';
  }

  @override
  String get founderEndedNoDate =>
      'Dein Gründer-Pass ist abgelaufen. ZigDash Pro bringt Fernsteuerung und Chat zurück, ohne etwas neu einzurichten.';

  @override
  String get founderDeleted =>
      'Der Gründer-Pass dieses Zuhauses ist abgelaufen und seine Fernsteuerung wurde entfernt.';

  @override
  String get remoteRemoved =>
      'Die Fernsteuerung dieses Zuhauses wurde vom Relay entfernt.';

  @override
  String get founderSetUpWithPro => 'Mit Pro einrichten';

  @override
  String get founderUseProTitle =>
      'Deinen Pro-Kauf für dieses Zuhause verwenden?';

  @override
  String get founderUseProBody =>
      'Fernsteuerung und Chat dieses Zuhauses gehen auf deinen Pro-Kauf über: dieselben Telefone und Chat-Verknüpfungen, nichts neu einzurichten. Ein Kauf gilt für ein Zuhause.';

  @override
  String get founderUsePro => 'Pro für dieses Zuhause verwenden';

  @override
  String get founderUpgraded =>
      'Dieses Zuhause läuft jetzt mit deinem Pro-Kauf.';

  @override
  String get founderUpgradeTaken =>
      'Dieser Kauf gehört schon zu einem anderen Zuhause.';

  @override
  String get founderUpgradeFailed =>
      'Das Zuhause konnte nicht auf deinen Pro-Kauf umgestellt werden. Versuch es später noch einmal.';

  @override
  String get remoteHubRefused =>
      'Das Relay hat die Anmeldung des Hubs abgelehnt';

  @override
  String get chatRowPassEnded =>
      'Gründer-Pass abgelaufen: Verknüpfungen lassen sich noch entfernen';

  @override
  String get chatFailPassEnded =>
      'Der Gründer-Pass dieses Zuhauses ist abgelaufen, daher kann kein neues Telegram-Konto verknüpft werden.';

  @override
  String get gateChipClosed => 'Zu';

  @override
  String get gateChipOpen => 'Offen';

  @override
  String get gateChipOpening => 'Öffnet';

  @override
  String get gateChipNoSensor => 'Kein Sensor';

  @override
  String get gateChipUnknown => 'Unbekannt';

  @override
  String get gateChipNotPressed => 'Nicht gedrückt';

  @override
  String get gateChipCantReach => 'Tor nicht erreichbar';

  @override
  String get gateChipNotResponding => 'Keine Antwort';

  @override
  String get gateChipUpdateApp => 'ZigDash aktualisieren';

  @override
  String get gateChipChecking => 'Wird geprüft…';

  @override
  String get gateActionOpen => 'Tor öffnen';

  @override
  String get gateActionHold => 'Zum Drücken halten';

  @override
  String get gateActionPressed => 'Gedrückt';

  @override
  String get gateActionTryAgain => 'Erneut versuchen';

  @override
  String get gateActionPressing => 'Wird gedrückt…';

  @override
  String get gateWarnMayClose => 'Kann das Tor stoppen oder schließen';

  @override
  String gateHoldSemantics(String warning) {
    return 'Lange drücken, um das Tor auszulösen. $warning';
  }

  @override
  String get gateActionPress => 'Drücken';

  @override
  String gatePressSemantics(String warning) {
    return 'Löst das Tor aus. $warning';
  }

  @override
  String get gateOneTap => 'Drücken ohne Halten';

  @override
  String get gatePinWrong => 'Falsche PIN';

  @override
  String get gateSetupBack => 'Zurück';

  @override
  String get gateSetupNext => 'Weiter';

  @override
  String get gateSetupDone => 'Fertig';

  @override
  String get gateSetupEnterPin => 'Tor-PIN eingeben';

  @override
  String get gateSetupPinLabel => 'PIN';

  @override
  String get gateSetupTestTitle => 'Relais testen';

  @override
  String get gateSetupTestBody =>
      'Zuerst den Draht des Relais von der Torsteuerung abklemmen.';

  @override
  String get gateSetupTestButton => 'Draht ist ab: Testen';

  @override
  String get gateSetupTestAgain => 'Erneut testen';

  @override
  String gateSetupTestWorks(String seconds) {
    return 'Funktioniert: nach $seconds s von selbst aus';
  }

  @override
  String get gateSetupTestDidNotEnd =>
      'Das Relais hat den Druck nicht von selbst beendet';

  @override
  String get gateSetupTestNoAnswer => 'Keine Antwort vom Relais';

  @override
  String get gateSetupTestSettings =>
      'Das Relais hat seine Einschalt-Einstellungen nicht behalten';

  @override
  String get gateSetupInputTitle => 'Zweimal drücken';

  @override
  String get gateSetupInputBody =>
      'Draht anschließen. Tor zu, niemand in der Nähe.';

  @override
  String get gateSetupPress => 'Drücken';

  @override
  String get gateSetupPressAgain => 'Nochmal drücken';

  @override
  String gateSetupPressAgainIn(int seconds) {
    return 'Nochmal drücken in $seconds s';
  }

  @override
  String get gateSetupPress1Done =>
      'Druck 1: gedrückt. Nochmal drücken, während es fährt.';

  @override
  String get gateSetupAfterSecond =>
      'Was hat das Tor nach dem zweiten Druck gemacht?';

  @override
  String get gateSetupStopped => 'Angehalten oder umgekehrt';

  @override
  String get gateSetupKeptOpening => 'Weiter aufgegangen';

  @override
  String get gateSetupDidNotMove => 'Nicht bewegt: Verkabelung prüfen';

  @override
  String get gateSetupFullyOpenBody =>
      'Warten, bis es ganz offen ist, dann noch einmal drücken.';

  @override
  String get gateSetupAfterFullyOpen => 'Nach diesem Druck ist das Tor…';

  @override
  String get gateSetupStayedOpen => 'Offen geblieben';

  @override
  String get gateSetupInputOpen => 'AUF-Eingang: ein Tippen öffnet';

  @override
  String get gateSetupInputStep => 'Impulseingang (Schrittbetrieb)';

  @override
  String get gateSetupSensorTitle => 'Türsensor';

  @override
  String get gateSetupSensorBody => 'Warten, bis das Tor ganz zu ist.';

  @override
  String get gateSetupNoSensor => 'Kein Sensor';

  @override
  String get gateSetupNoSensorStep => 'Jeden Druck 1 s halten';

  @override
  String get gateSetupSensorWaiting => 'Wartet';

  @override
  String get gateSetupSensorReady => 'Bereit';

  @override
  String get gateSetupSaveFailed => 'Speichern auf dem Hub fehlgeschlagen';

  @override
  String get gateSetupBlockersTitle => 'Vor dem Start';

  @override
  String get gateSetupCheckAgain => 'Erneut prüfen';

  @override
  String get gateSetupBlockEngineOff => 'ZigDash Engine einschalten';

  @override
  String get gateSetupBlockNotHome => 'Mit dem WLAN zu Hause verbinden';

  @override
  String get gateSetupBlockRule =>
      'Regeln, Zeitpläne und Auto-Schließen entfernen, die dieses Relais nutzen';

  @override
  String get gateSetupBlockGroup =>
      'Dieses Relais aus seinen Zigbee-Gruppen nehmen';

  @override
  String get gateSetupErrExpired =>
      'Zu lange gewartet: nochmal zweimal drücken';

  @override
  String get gateSetupErrNoAnswer => 'Der Hub hat nicht geantwortet';

  @override
  String get gateSetupRewire =>
      'Verkabelung prüfen, dann nochmal zweimal drücken.';

  @override
  String get gateSetupFullyOpenPress => 'Ganz offen: Drücken';

  @override
  String get gateSetupSensorClosedButton => 'Ganz zu';

  @override
  String get gateSetupSensorCycle =>
      'Jetzt mit der eigenen Fernbedienung öffnen und wieder schließen.';

  @override
  String get gateSetupSensorClosedAgain => 'Wieder zu';

  @override
  String get gateSetupSensorMismatch =>
      'Der Sensor passte nicht. Tor ganz schließen und neu beginnen.';

  @override
  String get gateSetupSensorNoReading => 'Noch kein Wert vom Sensor';

  @override
  String get gateSetupErrPinExists =>
      'Dieses Zuhause hat schon eine Tor-PIN: bitte eingeben';

  @override
  String get gateSetupStartAgain => 'Neu beginnen';

  @override
  String get gateSetupStillOpen =>
      'Noch als AUF-Eingang gespeichert: erneut versuchen';

  @override
  String get shortcutGateOpenApp => 'Zum Drücken ZigDash öffnen';

  @override
  String get shortcutGateJustPressed => 'Gerade gedrückt';

  @override
  String get shortcutAppOnly => 'Nur in der App';

  @override
  String get scenesGatesSkipped => 'Tore sind von Szenen ausgenommen';

  @override
  String get controlGateRefused => 'Tore öffnest du über ihre Tor-Kachel';

  @override
  String get controlNotSent =>
      'Änderung nicht gesendet, versuch es noch einmal';

  @override
  String get panelFormGateTopic => 'Dieses Topic kann ein Tor schalten';

  @override
  String get gateSetupEntry => 'Dieses Relais öffnet ein Tor';

  @override
  String get pairChipDevice => 'Gerät';

  @override
  String get pairChipGate => 'Tor';

  @override
  String get gatePairSetUp => 'Einrichten';

  @override
  String get gatePairSettingUp => 'Wird eingerichtet…';

  @override
  String get gatePairAlreadyGate => 'Schon ein Tor';

  @override
  String get gatePairNotRelay => 'Kein Torschalter';

  @override
  String get pairFailed => 'Koppeln fehlgeschlagen';

  @override
  String get pairNothingJoined => 'Nichts gekoppelt';

  @override
  String get gateDefaultName => 'Tor';

  @override
  String get gatePageSetup => 'Tor einrichten';

  @override
  String get gatePageSettings => 'Tor-Einstellungen';

  @override
  String get gateNotifications => 'Tor-Alarme';

  @override
  String get gateNotificationsSetUp => 'Alarme einrichten';

  @override
  String gateLastSeen(String age) {
    return 'Zuletzt gesehen $age';
  }

  @override
  String get gateCauseHubOff => 'Hub ist aus';

  @override
  String get gateCauseHubOutdated => 'Hub braucht ein Update';

  @override
  String get gateCauseHubNotSetUp => 'Hub muss eingerichtet werden';

  @override
  String get gateCauseSettingsMissing => 'Tor-Einstellungen fehlen auf dem Hub';

  @override
  String get gateSetupInputBodyAgain => 'Tor zu, niemand in der Nähe.';

  @override
  String get gateEngineTurnOn => 'Einschalten';

  @override
  String get gateEngineUpdate => 'Aktualisieren';

  @override
  String get gateChipAtHomeOnly => 'Nur zu Hause';

  @override
  String get gateOpenAutomations => 'Automationen öffnen';

  @override
  String get gateHistoryOpened => 'Geöffnet';

  @override
  String get gateHistoryLeftOpen => 'Offen gelassen';

  @override
  String gateHistoryMinutes(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get gateHistoryRemote => 'Fernbedienung oder Torknopf';

  @override
  String get gateHistoryMayBeOpen => 'Tor evtl. offen';

  @override
  String gateHistoryNameAway(String name) {
    return '$name · unterwegs';
  }

  @override
  String get gateHistoryAPhone => 'ein Telefon';

  @override
  String get settingsPhoneName => 'Name dieses Telefons';

  @override
  String alertGateOpened(String name, String by) {
    return '🚪 $name von $by geöffnet';
  }

  @override
  String alertGatePressed(String name, String by) {
    return '🚪 $name von $by gedrückt';
  }

  @override
  String alertGateLeftOpen(String name) {
    return '🚪 $name steht offen';
  }

  @override
  String get topBarAdd => 'Hinzufügen';

  @override
  String get topBarManage => 'Verwalten';

  @override
  String get addMenuScene => 'Szene hinzufügen';

  @override
  String get addMenuAutomation => 'Automation hinzufügen';

  @override
  String get addMenuShareHome => 'Dieses Zuhause teilen';

  @override
  String get moreMenuExportImport => 'Export und Import';

  @override
  String get topBarCloseMenu => 'Menü schließen';

  @override
  String get pairPressButton => 'Drücke die Taste am Gerät';

  @override
  String get pairJoining => 'Wird gekoppelt…';

  @override
  String get pairSearching => 'Suche…';

  @override
  String get pairAddToDashboard => 'Zum Dashboard hinzufügen';

  @override
  String get pairAdded => 'Hinzugefügt';

  @override
  String get pairOnDashboard => 'Auf einem Dashboard';

  @override
  String alertGateButtonBattery(String name) {
    return '🔋 Der Taster für $name braucht eine neue Batterie';
  }

  @override
  String get gateHistoryJustPressed => 'Nicht gedrückt: gerade erst gedrückt';

  @override
  String get gateHistoryTooLate => 'Nicht gedrückt: kam zu spät an';

  @override
  String get gateHistoryTooMany =>
      'Nicht gedrückt: zu viele Drücke in dieser Stunde';

  @override
  String get gateButtonsTitle => 'Taster';

  @override
  String get gateButtonsNone => 'Keine';

  @override
  String gateButtonsCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Taster',
      one: '1 Taster',
    );
    return '$_temp0';
  }

  @override
  String get gateButtonsAdd => 'Taster hinzufügen';

  @override
  String get gateButtonsRemove => 'Entfernen';

  @override
  String get gateButtonsPick => 'Welcher Taster?';

  @override
  String get gateButtonsPairFirst => 'Zuerst einen SONOFF SNZB-01P koppeln.';

  @override
  String get gateButtonsPressOnce => 'Einmal auf den Taster drücken';

  @override
  String get gateButtonsAnyone => 'Wer ihn hat, kann das Tor öffnen.';

  @override
  String get gateButtonsTest =>
      'Jetzt 3-mal drücken, von dort, wo du ihn nutzt';

  @override
  String gateButtonsTestCount(int n) {
    return '$n von 3';
  }

  @override
  String get gateButtonsWorks => 'Funktioniert von dort';

  @override
  String get gateButtonsHowTo =>
      'Ein Druck wirkt wie die Fernbedienung des Tors.';

  @override
  String get gateButtonsDone => 'Fertig';

  @override
  String get gateButtonsLater => 'Später';

  @override
  String get gateButtonsAtHome =>
      'Taster werden zu Hause im Heim-WLAN eingerichtet.';

  @override
  String get gateButtonsNotSaved => 'Nicht gespeichert. Noch einmal versuchen.';

  @override
  String gatePeopleStopped(String gate) {
    return '$gate öffnet sich nicht mehr für People.';
  }

  @override
  String gatePeopleWillStop(String gate) {
    return '$gate öffnet sich danach nicht mehr für People.';
  }

  @override
  String get peopleTitle => 'People';

  @override
  String get peopleCheckingBroker => 'Ihr Broker wird geprüft…';

  @override
  String get peopleBrokerNoAnswer =>
      'Ihr Broker hat nicht geantwortet. Versuchen Sie es zu Hause erneut.';

  @override
  String get peopleAgree => 'Zustimmen';

  @override
  String get peopleNumber => 'Ihre Handynummer';

  @override
  String get peopleEmail => 'Ihre E-Mail-Adresse';

  @override
  String get peopleEmailCode => 'Code aus der E-Mail';

  @override
  String get peopleBadEmail => 'E-Mail-Adresse eingeben';

  @override
  String get peopleSendCode => 'Code senden';

  @override
  String get peopleCodeAgain => 'Neuen Code senden';

  @override
  String get peopleCode => 'Code aus der SMS';

  @override
  String get peopleSignIn => 'Anmelden';

  @override
  String get peopleBadNumber =>
      'Geben Sie eine israelische Handynummer ein (05…).';

  @override
  String get peopleTooMany => 'Zu viele Codes. Versuchen Sie es später erneut.';

  @override
  String get peopleSendDown =>
      'Codes können gerade nicht gesendet werden. Versuchen Sie es später erneut.';

  @override
  String get peopleWrongCode => 'Falscher Code.';

  @override
  String get peopleDeviceTaken =>
      'Dieses Telefon braucht einen neuen Code. Senden Sie ihn noch einmal.';

  @override
  String get peopleUnreachable =>
      'ZigDash ist nicht erreichbar. Versuchen Sie es erneut.';

  @override
  String get peopleRefused =>
      'Das hat nicht geklappt. Versuchen Sie es erneut.';

  @override
  String get peopleOwned => 'Dieses Zuhause hat schon einen Eigentümer.';

  @override
  String get peopleNotOffered =>
      'People wird vorerst von einem Installateur eingerichtet.';

  @override
  String get peopleTurningOn => 'People wird eingeschaltet…';

  @override
  String get peopleHubNoAnswer =>
      'Der Hub hat nicht geantwortet. Versuchen Sie es erneut.';

  @override
  String peopleAutoClose(String gate) {
    return 'Schließt $gate von selbst?';
  }

  @override
  String get peopleYes => 'Ja';

  @override
  String get peopleNo => 'Nein';

  @override
  String get peopleEveryone => 'Sind das alle?';

  @override
  String get peopleEveryoneNone => 'Noch kein Telefon bekommt Tor-Alarme.';

  @override
  String get peopleEveryoneYes => 'Das sind alle';

  @override
  String get peopleTurnOff => 'People ausschalten?';

  @override
  String get peopleTurnOffYes => 'Ausschalten';

  @override
  String get peopleBrokerWarning =>
      'Ihr Broker lässt jeden herein. Schalten Sie ein Passwort ein.';

  @override
  String get peopleWaiting => 'Dieses Telefon wartet auf Freigabe.';

  @override
  String get peopleRevoked => 'Dieses Telefon wurde entfernt.';

  @override
  String peopleSignedInAs(String contact) {
    return 'Angemeldet als $contact';
  }

  @override
  String get peopleContinue => 'Weiter';

  @override
  String get peopleNotYou => 'Nicht Sie? Neu anmelden';

  @override
  String get peopleDropLater =>
      'Server nicht erreicht; wird später abgeschlossen';

  @override
  String get peopleInviteTitle => 'Einladung';

  @override
  String get peopleInviteGone => 'Diese Einladung gilt nicht mehr';

  @override
  String get setupGateSignIn => 'Zu einem Tor eingeladen? Anmelden';

  @override
  String get peopleSignInNone =>
      'Für Sie ist hier kein Tor freigegeben. Wenn Sie eine Einladung haben, öffnen Sie deren Link.';

  @override
  String get peopleSignInEmailHint => 'Die Adresse, an die Ihre Einladung ging';

  @override
  String get peopleHomePending => 'Wartet auf Freigabe durch den Eigentümer';

  @override
  String get peoplePressBusy => 'Gerade gedrückt';

  @override
  String get peoplePressMayBeOpen => 'Vielleicht schon offen';

  @override
  String get peoplePressLate => 'Zu spät. Erneut versuchen';

  @override
  String get peoplePressLimit => 'Vorerst zu oft gedrückt';

  @override
  String get peoplePressNotPeople => 'Nicht für Sie freigegeben';

  @override
  String get peoplePressRefused => 'Nicht gedrückt';

  @override
  String get peoplePressNotConfirmed => 'Nicht bestätigt, Tor prüfen';

  @override
  String get peoplePressWait => 'Einen Moment';

  @override
  String get peopleGateAccess => 'Torzugang';

  @override
  String get peopleSignOut => 'Abmelden';

  @override
  String get peopleDeleteAccount => 'Mein Konto löschen';

  @override
  String get peopleDeleteConfirm => 'Ihr Torkonto löschen?';

  @override
  String get peopleDeletePending => 'Erst dieses Telefon freigeben';

  @override
  String get peopleDeleteOwner => 'Ihnen gehört ein Zuhause; erst übertragen';

  @override
  String get peopleDeleteOwnerConfirm =>
      'People wird für jedes Ihrer Zuhause ausgeschaltet, und alle, die Sie eingeladen haben, verlieren den Zugang.';

  @override
  String get peopleDeleteSignedOut => 'Abgemeldet. Erst neu anmelden';

  @override
  String peopleNoticePhoneWaiting(String name) {
    return 'Neues Telefon von $name wartet auf Freigabe';
  }

  @override
  String get peopleNoticePhoneWaitingAnon =>
      'Ein neues Telefon wartet auf Freigabe';

  @override
  String peopleNoticeInviteAccepted(String name) {
    return '$name hat Ihre Einladung angenommen';
  }

  @override
  String get peopleNoticeInviteAcceptedAnon =>
      'Ihre Einladung wurde angenommen';

  @override
  String get peopleNoticeLink => 'Ein Link';

  @override
  String peopleNoticeLinkOpened(String label, String gate) {
    return '$label hat $gate geöffnet';
  }

  @override
  String peopleNoticeLinkUnconfirmed(String label, String gate) {
    return '$label hat $gate gedrückt, nicht bestätigt';
  }

  @override
  String peopleNoticeLinkRefused(String label, String gate) {
    return '$label konnte $gate nicht öffnen';
  }

  @override
  String peopleNoticeMovePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Der Eigentümer des Zuhauses wechselt am $dateString';
  }

  @override
  String get peopleNoticeMovePendingSoon =>
      'Der Eigentümer des Zuhauses wechselt bald';

  @override
  String peopleNoticePhonePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Ein neues Telefon wird am $dateString zum Telefon des Eigentümers';
  }

  @override
  String get peopleNoticePhonePendingSoon =>
      'Ein neues Telefon wird zum Telefon des Eigentümers';

  @override
  String get peopleNoticesChannel => 'Torzugang';

  @override
  String get peopleNoticesChannelDescription =>
      'Wartende Telefone, Einladungen, Links und Wechsel';

  @override
  String get peopleInviteIntro => 'Sie sind eingeladen, ein Tor zu öffnen';

  @override
  String get peopleInviteAccept => 'Einladung annehmen';

  @override
  String get peopleHomeNameEmpty => 'Zuhause benennen';

  @override
  String get peopleHomeName => 'Name des Zuhauses';

  @override
  String get peopleWaitingList => 'Ausstehend';

  @override
  String get peopleMembersList => 'Personen';

  @override
  String get peopleSearch => 'Suchen';

  @override
  String get peopleSearchNone => 'Niemand gefunden';

  @override
  String get peopleLinksEnded => 'Beendete Tor-Links';

  @override
  String get peopleInvitedList => 'Eingeladen';

  @override
  String get peopleApprove => 'Freigeben';

  @override
  String get peopleReject => 'Ablehnen';

  @override
  String peopleSaysModel(String model) {
    return 'Angabe: $model';
  }

  @override
  String peopleApproveConfirm(String name, String model) {
    return 'Darf das Telefon von $name ($model) Ihre Tore öffnen?';
  }

  @override
  String peopleApproveConfirmNoModel(String name) {
    return 'Darf das Telefon von $name Ihre Tore öffnen?';
  }

  @override
  String get peopleOwnerRole => 'Eigentümer';

  @override
  String get peopleMemberRole => 'Mitglied';

  @override
  String get peopleNoName => 'Kein Name';

  @override
  String get peopleMemberName => 'Name ändern';

  @override
  String get peopleRemove => 'Entfernen';

  @override
  String peopleRemoveConfirm(String name) {
    return '$name entfernen?';
  }

  @override
  String get peopleCancelInvite => 'Einladung zurückziehen';

  @override
  String peopleInviteUntil(String when) {
    return 'Bis $when';
  }

  @override
  String get peopleInviteAdd => 'Einladen';

  @override
  String get peopleInviteName => 'Name der Person';

  @override
  String get peopleInviteNumber => 'Handynummer der Person';

  @override
  String get peopleInviteEmail => 'E-Mail-Adresse der Person';

  @override
  String get peopleNext => 'Weiter';

  @override
  String get peopleInviteSend => 'Einladung senden';

  @override
  String get peopleInviteBadName => 'Namen eingeben';

  @override
  String get peopleInviteMember => 'Schon in diesem Zuhause';

  @override
  String get peopleInviteTooMany => 'Heute zu viele Einladungen';

  @override
  String get peopleInviteSendDown =>
      'Einladung kann gerade nicht gesendet werden';

  @override
  String get peopleSignedOut => 'Abgemeldet. Neu anmelden';

  @override
  String get peopleWaitMoment => 'Einen Moment';

  @override
  String get peopleLinksList => 'Tor-Links';

  @override
  String get peopleLinkNew => 'Neuer Link';

  @override
  String get peopleLinkGate => 'Welches Tor?';

  @override
  String get peopleLinkGateNoName => 'Tor';

  @override
  String get peopleLinkLabel => 'Bezeichnung';

  @override
  String get peopleLinkBadLabel => 'Buchstaben, Ziffern und Leerzeichen';

  @override
  String get peopleLinkDays => 'Tage';

  @override
  String get peopleLinkPresses => 'Drücke';

  @override
  String get peopleLinkMake => 'Link erstellen';

  @override
  String get peopleLinkAnyone => 'Jeder mit diesem Link kann das Tor öffnen';

  @override
  String get peopleLinkSendBy =>
      'Per WhatsApp oder SMS senden, nicht per E-Mail';

  @override
  String get peopleLinkShare => 'Teilen';

  @override
  String get peopleLinkEnded => 'Beendet';

  @override
  String get peopleLinkRevoke => 'Widerrufen';

  @override
  String get peopleLinkNotPeopleGate =>
      'Dieses Tor ist nicht für People freigegeben';

  @override
  String get peopleLinkOffline => 'Der Hub ist nicht erreichbar';

  @override
  String get peopleLinkTooManyLive => 'Zu viele aktive Links';

  @override
  String get peopleLinkTooMany => 'Zu viele Links in dieser Stunde';

  @override
  String peopleLinkPressesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Noch $count Drücke',
      one: 'Noch 1 Druck',
    );
    return '$_temp0';
  }

  @override
  String peopleLinkRevokeConfirm(String label) {
    return '$label widerrufen?';
  }

  @override
  String get peopleLinkCopied => 'Link kopiert';

  @override
  String peopleLinkUntil(String when) {
    return 'Bis $when';
  }

  @override
  String get peopleTryLater => 'Später erneut versuchen';

  @override
  String alertGateOpenedViaPeople(String name) {
    return '🚪 $name über People geöffnet';
  }

  @override
  String alertPeopleCapReached(String name) {
    return '🚪 $name: People-Obergrenze erreicht';
  }

  @override
  String alertPeopleDigestPresses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Heute: $count-mal über People gedrückt',
      one: 'Heute: einmal über People gedrückt',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestCapHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Heute: People-Obergrenze $count-mal erreicht',
      one: 'Heute: People-Obergrenze einmal erreicht',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestStateAnswers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Heute: Torstatus $count-mal abgefragt',
      one: 'Heute: Torstatus einmal abgefragt',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleOwnerMove(String masked, DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Eigentümerwechsel zu $masked am $dateString';
  }

  @override
  String alertPeopleOwnerMoveSoon(String masked) {
    return 'Eigentümerwechsel zu $masked';
  }

  @override
  String alertPeopleOwnerPhone(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Neues Eigentümer-Telefon am $dateString';
  }

  @override
  String get alertPeopleMoveCancelled => 'Eigentümerwechsel abgebrochen';

  @override
  String get peopleMoveTitle => 'Eigentümerwechsel';

  @override
  String get peopleMoveCancel => 'Abbrechen';

  @override
  String get peopleMoveCancelConfirm => 'Diesen Wechsel abbrechen?';

  @override
  String get peopleMoveKeep => 'Beibehalten';

  @override
  String get peopleMoveCancelled => 'Abgebrochen';

  @override
  String get peopleMoveNothing => 'Nichts abzubrechen';

  @override
  String get peopleMoveNotPhone => 'Kein Telefon dieses Zuhauses';

  @override
  String get peopleLimits => 'Obergrenzen';

  @override
  String peopleLimitsChip(int hour, int day) {
    return '$hour/Std. · $day/Tag';
  }

  @override
  String get peopleLimitsSaved => 'Gespeichert';

  @override
  String get peopleLimitsNotSaved => 'Nicht gespeichert';

  @override
  String get peopleLimitsSent => 'Gesendet';

  @override
  String get gateHistoryPeople => 'People';

  @override
  String gateHistoryNamePeople(String name) {
    return '$name · People';
  }

  @override
  String gateHistoryToday(int count) {
    return '$count heute';
  }

  @override
  String get peopleBrokerAddLogin =>
      'Ihr Hub lässt jeden herein. Legen Sie auf dem Hub einen Benutzer mit Passwort an und geben Sie beides hier ein.';

  @override
  String get peopleBrokerAddLoginSmlight =>
      'SMLIGHT: Settings › MQTT › MQTT User Settings, dann Save';

  @override
  String get peopleBrokerPassword => 'Passwort';

  @override
  String get peopleBrokerAnonOff =>
      'Schalten Sie jetzt auf dem Hub Allow Anonymous aus.';

  @override
  String get peopleBrokerAnonOffSmlight =>
      'SMLIGHT: Settings › MQTT › Mosquitto MQTT Broker';

  @override
  String get peopleBrokerCheckAgain => 'Erneut prüfen';

  @override
  String get peopleBrokerOneMoment => 'Einen Moment…';

  @override
  String get peopleBrokerNotChecked =>
      'Ihr Hub prüft noch keine Passwörter. Speichern Sie zuerst den Benutzer auf dem Hub.';

  @override
  String get peopleBrokerLoginRefused =>
      'Diese Anmeldung hat nicht funktioniert.';

  @override
  String get peopleZ2mUnreached => 'Zigbee2MQTT nicht erreicht.';

  @override
  String get peopleZ2mRefused =>
      'Zigbee2MQTT hat die Anmeldung nicht übernommen.';

  @override
  String get peopleZ2mNotKept =>
      'Zigbee2MQTT hat die Anmeldung nicht behalten. Tragen Sie sie in Zigbee2MQTT › Settings › MQTT ein.';

  @override
  String get peopleZ2mNotBack =>
      'Zigbee2MQTT ist nicht zurückgekommen. Prüfen Sie den Benutzer in Zigbee2MQTT › Settings › MQTT.';

  @override
  String get peopleBrokerStillOpen => 'Lässt immer noch jeden herein.';

  @override
  String get joinHomeUpdateLogin => 'Anmeldung aktualisieren';

  @override
  String get peopleHomeOffline => 'Das Zuhause ist offline.';

  @override
  String get peopleHomeNoGateReady =>
      'Noch ist kein Tor bereit. Fragen Sie den Eigentümer des Zuhauses.';

  @override
  String get peopleNoGateShareable => 'Noch kein Tor kann geteilt werden.';

  @override
  String peopleNoGateSetUp(String gate) {
    return 'Noch kein Tor kann geteilt werden. Richten Sie $gate ein.';
  }

  @override
  String remoteAlready(String remote, String add) {
    return 'Dieses Zuhause hat schon eine Fernsteuerung. Auf einem Telefon, das sie hat: $remote → $add.';
  }

  @override
  String get remoteStartOver => 'Neu beginnen';

  @override
  String get remoteStartOverAsk =>
      'Andere Telefone verlieren die Fernsteuerung. People wird ausgeschaltet.';

  @override
  String get networkMapTitle => 'Netzwerkkarte';

  @override
  String get networkMapReading => 'Dein Zigbee-Netzwerk wird gelesen';

  @override
  String get networkMapReadingHint => 'Das kann ein paar Minuten dauern.';

  @override
  String get networkMapFailed =>
      'Das Netzwerk konnte nicht gelesen werden. Versuch es noch einmal.';

  @override
  String get networkMapAway => 'Öffne das zu Hause, um das Netzwerk zu lesen.';

  @override
  String networkMapDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geräte',
      one: '1 Gerät',
    );
    return '$_temp0';
  }

  @override
  String get networkMapHub => 'Hub';

  @override
  String get networkMapThrough => 'Verbunden über';

  @override
  String get networkMapSignal => 'Signal';

  @override
  String get networkMapLastSeen => 'Zuletzt gesehen';

  @override
  String get networkMapWeak => 'Schwaches Signal';

  @override
  String get networkMapNoReply => 'Hat nicht geantwortet';

  @override
  String get networkMapNotSeen => 'In diesem Scan nicht gefunden';

  @override
  String get networkMapNoPath => 'Kein Weg zum Hub';

  @override
  String get networkMapShare => 'Bild teilen';

  @override
  String get networkMapShareTitle => 'Mein Zigbee-Netzwerk';

  @override
  String networkMapShareDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Geräte',
      one: 'Gerät',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareRouters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Router',
      one: 'Router',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareWeak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'schwache Verbindungen',
      one: 'schwache Verbindung',
    );
    return '$_temp0';
  }

  @override
  String get networkMapDemo => 'Demo';

  @override
  String networkMapShareText(String link) {
    return 'Mein Zigbee-Netzwerk, erstellt mit ZigDash $link';
  }

  @override
  String get networkMapShareFailed => 'Das Bild konnte nicht geteilt werden.';

  @override
  String get networkMapStarAsk =>
      'Gefällt dir ZigDash? Gib ihm einen Stern auf GitHub.';

  @override
  String get networkMapStar => 'Stern';

  @override
  String get networkMapRouter => 'Router';

  @override
  String get networkMapDevice => 'Gerät';

  @override
  String get proRestoreNoneIos =>
      'Für diese Apple-ID wurde kein Kauf von ZigDash Pro gefunden.';

  @override
  String get proRestoreFailedIos =>
      'Der App Store war nicht erreichbar. Versuch es gleich noch einmal.';

  @override
  String get panelToggleNoState => '(kein Status)';

  @override
  String get panelToggleError => 'Fehler';

  @override
  String get diagResolveLocalNameIos =>
      'Dein Telefon konnte diesen Namen nicht finden. Prüfe die Schreibweise oder gib stattdessen die IP-Adresse ein (Home Assistant zeigt sie unter Einstellungen › System › Netzwerk).';

  @override
  String get reminderNoPermissionIos =>
      'Mitteilungen sind für ZigDash aus, daher gibt es keine Erinnerung. Du kannst sie unter Einstellungen › ZigDash › Mitteilungen einschalten.';

  @override
  String get setupLocalNetworkIos =>
      'ZigDash braucht Zugriff auf das lokale Netzwerk, um deinen Hub zu finden. Falls du abgelehnt hast, erlaube ihn unter Einstellungen › Datenschutz & Sicherheit › Lokales Netzwerk.';

  @override
  String setupAddressNotResolvedHaIos(String host, String button) {
    return '$host ist von diesem Telefon aus nicht auffindbar. Tippe oben auf $button und nutze die Adresse, mit der du Home Assistant im Browser öffnest, oder gib hier die IP-Adresse ein. Home Assistant zeigt sie unter Einstellungen › System › Netzwerk.';
  }

  @override
  String setupAddressNotResolvedIos(String host) {
    return '$host konnte nicht aufgelöst werden. Prüfe den Namen oder versuche stattdessen die IP-Adresse. Home Assistant zeigt sie unter Einstellungen › System › Netzwerk.';
  }

  @override
  String get tipNumberAddressBodyIos =>
      'Wenn der Name nicht funktioniert, versuch die Zahlenadresse des Hubs, etwa 192.168.1.20.';

  @override
  String get wallFullscreenSubtitleIos =>
      'Blendet auch die Statusleiste aus; der Home-Indikator wird gedimmt.';

  @override
  String get kioskPinForgotBodyIos =>
      'Eine vergessene PIN lässt sich nur zurücksetzen, indem du ZigDash löschst und neu installierst. Das entfernt dieses Zuhause, sofern du kein Backup hast. Exportiere eines, bevor du eine PIN festlegst.';

  @override
  String get kioskGuidedAccessTitle =>
      'Mit Geführtem Zugriff an ZigDash binden';

  @override
  String get kioskGuidedAccess =>
      'iOS lässt ZigDash auf dem Bildschirm, bis du den Geführten Zugriff beendest: Schalte ihn unter Einstellungen › Bedienungshilfen › Geführter Zugriff ein und drücke dann in ZigDash dreimal die Seitentaste.';

  @override
  String get proFreeBodyIos =>
      'Einrichtung, Dashboards, jede Gerätesteuerung, drei Automationen pro Zuhause und das Wandtablet selbst bleiben kostenlos. Nichts, was Sie heute nutzen, wird gesperrt.';

  @override
  String get proOnceIos =>
      'Eine Zahlung, kein Abo. Auf einem anderen iPhone oder iPad mit demselben Apple Account gekauft? Es wird automatisch freigeschaltet, oder tippe auf Kauf wiederherstellen.';

  @override
  String get engineIntroTitle =>
      'Automationen laufen auf Ihrem Hub, nicht auf dem Telefon';

  @override
  String get engineIntroBody =>
      'ZigDash legt ZigDash Engine in Zigbee2MQTT auf Ihrem Hub. Es beobachtet Ihre Geräte und führt Ihre Regeln aus, damit das Licht angeht, wenn die Tür aufgeht, auch bei ausgeschaltetem Telefon und ohne Internet.';

  @override
  String get engineIntroNothingByHand =>
      'Nichts von Hand zu installieren. ZigDash erledigt das über Ihr Heimnetz.';

  @override
  String engineIntroVersion(Object version) {
    return 'Ihr Zigbee2MQTT hat Version $version.';
  }

  @override
  String get engineIntroRemove =>
      'Sie können ihn jederzeit auf diesem Bildschirm entfernen.';

  @override
  String get proPendingIos =>
      'Dein Kauf wartet auf Genehmigung. Pro wird freigeschaltet, sobald er durch ist.';

  @override
  String get proPlayCantSellIos =>
      'Der App Store kann Pro auf diesem Gerät gerade nicht verkaufen.';

  @override
  String get proPlayUnreachableIos => 'Der App Store war nicht erreichbar.';

  @override
  String get plusTitle => 'ZigDash Plus';

  @override
  String get plusBadge => 'Plus';

  @override
  String get plusIntro =>
      'ZigDash ist kostenlos und Open Source, entwickelt von einer Person. Plus hält die App und ihre Server am Laufen.';

  @override
  String get plusGetRemote => 'Fernzugriff von überall, über das ZigDash-Relay';

  @override
  String get plusGetChat => 'Chat';

  @override
  String plusMonthPrice(String price) {
    return '$price pro Monat';
  }

  @override
  String plusYearPrice(String price) {
    return '$price pro Jahr';
  }

  @override
  String plusTrialThenMonth(int days, String price) {
    return '$days Tage kostenlos, danach $price pro Monat';
  }

  @override
  String plusTrialThenYear(int days, String price) {
    return '$days Tage kostenlos, danach $price pro Jahr';
  }

  @override
  String get plusRenews => 'Verlängert sich, bis du kündigst.';

  @override
  String get plusManage => 'In Google Play verwalten';

  @override
  String get plusAfterChange =>
      'Öffne ZigDash nach einer Änderung in Google Play einmal.';

  @override
  String get plusOwner => 'Du hast alles, für immer.';

  @override
  String get plusOn => 'ZigDash Plus ist aktiv.';

  @override
  String get plusAbout => 'Fernzugriff, längerer Verlauf und mehr';

  @override
  String get plusPending =>
      'Deine Zahlung wartet in Google Play. Plus wird aktiv, sobald sie durchgeht.';

  @override
  String get plusCantSell =>
      'Google Play kann Plus auf diesem Handy gerade nicht verkaufen.';

  @override
  String get plusTrialKeep => 'Mit Plus behalten';

  @override
  String plusEnded(String date) {
    return 'Dein Abo ist beendet. Alles bleibt bis $date erhalten.';
  }

  @override
  String get plusEndedNoDate =>
      'Dein Abo ist beendet. Vorerst bleibt alles erhalten.';

  @override
  String get plusGet => 'Plus holen';

  @override
  String get plusSee => 'Plus ansehen';

  @override
  String get plusPaymentFailed => 'Deine Zahlung ist nicht durchgegangen.';

  @override
  String get plusFixInPlay => 'In Google Play beheben';

  @override
  String get peoplePlanEnded =>
      'Das Abo dieses Zuhauses ist beendet. Sag dem Besitzer Bescheid.';

  @override
  String get plusHomeBack => 'Dieses Zuhause ist wieder aktiv.';

  @override
  String get plusHomeTaken => 'Dein Plus läuft schon für ein anderes Zuhause.';

  @override
  String get plusHomeFailed =>
      'Dieses Zuhause konnte nicht reaktiviert werden. Versuche es später erneut.';

  @override
  String get plusHistoryLocked => 'Längerer Verlauf gehört zu ZigDash Plus.';

  @override
  String get plusWallNote =>
      'Messwerte auf der Uhr, Aufwachen bei Bewegung, der Nachtplan und Alarme gehören zu ZigDash Plus.';

  @override
  String get plusAutoCeilingBody =>
      'ZigDash ist kostenlos und Open Source, entwickelt von einer Person. Plus bringt unbegrenzte Automationen, Verlauf für 7 und 30 Tage und die Extras fürs Wand-Tablet. Deine Automationen laufen weiter, egal wie du dich entscheidest.';

  @override
  String get plusRemoteNeeds => 'Der Fernzugriff gehört zu Plus.';

  @override
  String get plusChatRowNo => 'Teil von ZigDash Plus';

  @override
  String get plusStepNeeded => 'Monatlich oder jährlich';

  @override
  String get plusWayRelayBody =>
      'Über das verschlüsselte ZigDash-Relay. Kein VPN, nichts am Router zu öffnen. Teil von Plus.';

  @override
  String get plusRemoteSettingsSubtitle =>
      'Dieses Zuhause von überall steuern, mit Plus';

  @override
  String get plusSetUp => 'Mit Plus einrichten';

  @override
  String plusFounderEndsOn(String date) {
    return 'Dein Gründer-Pass endet am $date. Mit ZigDash Plus bleiben Fernsteuerung und Chat, ohne etwas neu einzurichten.';
  }

  @override
  String plusFounderEnded(String date) {
    return 'Dein Gründer-Pass ist am $date abgelaufen. ZigDash Plus bringt Fernsteuerung und Chat zurück, ohne etwas neu einzurichten.';
  }

  @override
  String get plusFounderEndedNoDate =>
      'Dein Gründer-Pass ist abgelaufen. ZigDash Plus bringt Fernsteuerung und Chat zurück, ohne etwas neu einzurichten.';

  @override
  String get plusUseTitle => 'Deinen Plus-Kauf für dieses Zuhause verwenden?';

  @override
  String get plusUseBody =>
      'Fernsteuerung und Chat dieses Zuhauses gehen auf deinen Plus-Kauf über: dieselben Telefone und Chat-Verknüpfungen, nichts neu einzurichten. Ein Kauf gilt für ein Zuhause.';

  @override
  String get plusUse => 'Plus für dieses Zuhause verwenden';

  @override
  String get plusTrialStartedTitle => 'Dein Test läuft 14 Tage';

  @override
  String get plusTrialEndingTitle => 'Dein Test endet in 2 Tagen';

  @override
  String get plusTrialAfterEnd =>
      'Danach bleibt alles, was du eingerichtet hast; Wochen- und Monatsansicht und neue Automationen ab der vierten brauchen Plus.';

  @override
  String get plusChatFailPurchase =>
      'Google Play bestätigt keinen Kauf von ZigDash Plus für dieses Zuhause.';

  @override
  String get plusTerms => 'Nutzungsbedingungen';

  @override
  String get alertKindCo => 'Kohlenmonoxid';

  @override
  String get alertKindLimit => 'Grenzwert';

  @override
  String alertCo(Object name) {
    return '⚠️ Kohlenmonoxid — $name';
  }

  @override
  String alertCoValue(Object name, Object value) {
    return '⚠️ Kohlenmonoxid — $name, $value ppm';
  }

  @override
  String alertCoCleared(Object name) {
    return '✅ Kein Kohlenmonoxid mehr bei $name';
  }

  @override
  String alertLimitAbove(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📈 $name — $reading $value (über $limit)';
  }

  @override
  String alertLimitBelow(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📉 $name — $reading $value (unter $limit)';
  }

  @override
  String alertLimitRuleAbove(Object reading, Object limit) {
    return '$reading über $limit';
  }

  @override
  String alertLimitRuleBelow(Object reading, Object limit) {
    return '$reading unter $limit';
  }

  @override
  String get alertsReading => 'Messwert';

  @override
  String get alertsLimitAbove => 'Über';

  @override
  String get alertsLimitBelow => 'Unter';

  @override
  String get alertsLimitValue => 'Grenzwert';

  @override
  String get alertsNeedHome => 'Verbinde dich zu Hause, um Alarme zu ändern.';

  @override
  String get alertsHubNeedsUpdate =>
      'Aktualisiere ZigDash Engine auf deinem Hub für Kohlenmonoxid- und Grenzwert-Alarme.';

  @override
  String get alertsUpdateHub => 'Hub aktualisieren';

  @override
  String get alertsNodeRedRunning =>
      'Alarme laufen noch in Node-RED. Stoppe den Tab „ZigDash alerts“ in Node-RED, damit ZigDash Engine übernehmen kann.';

  @override
  String get alertsHubNotReady =>
      'Richte ZigDash Engine auf deinem Hub ein, um Kohlenmonoxid- und Grenzwert-Alarme zu nutzen.';

  @override
  String get deviceCoDetected => 'CO erkannt';

  @override
  String get readingTemperature => 'Temperatur';

  @override
  String get readingHumidity => 'Luftfeuchtigkeit';

  @override
  String get readingFormaldehyde => 'Formaldehyd';

  @override
  String get readingPower => 'Leistung';

  @override
  String get readingEnergy => 'Energie';

  @override
  String get readingPressure => 'Luftdruck';

  @override
  String get readingLight => 'Helligkeit';

  @override
  String get readingVoltage => 'Spannung';

  @override
  String get readingCurrent => 'Stromstärke';

  @override
  String get readingSoilMoisture => 'Bodenfeuchte';

  @override
  String get readingAirQuality => 'Luftqualität';

  @override
  String get engineUpdateTitle => 'ZigDash Engine aktualisieren';

  @override
  String get engineUpdateButton => 'Aktualisieren';

  @override
  String get remoteStepEngineUpdate => 'Engine aktualisieren';

  @override
  String get remoteNeedsBroker =>
      'Die Fernsteuerung braucht hier deinen MQTT-Broker';

  @override
  String get alertsNeedBroker => 'Alarme brauchen deinen MQTT-Broker';

  @override
  String get historyNeedsBroker => 'Der Verlauf braucht deinen MQTT-Broker';

  @override
  String get remoteHubNotReached =>
      'Hub nicht erreicht. Tippe auf „Hub neu verbinden“.';

  @override
  String get remoteOnAtHome => 'Fernsteuerung zu Hause einschalten';

  @override
  String get remoteOffHubLater => 'Der Hub hört von selbst auf';

  @override
  String get historyLoadFailed => 'Verlauf konnte nicht geladen werden';

  @override
  String get historyHubNotReached => 'Hub nicht erreicht. Versuche es erneut.';

  @override
  String get historyAway => 'Der Verlauf erscheint, wenn du zu Hause bist';

  @override
  String get weatherTitle => 'Wetter';

  @override
  String get weatherSource => 'MET Norway';

  @override
  String weatherSourceTown(String town) {
    return '$town · MET Norway';
  }

  @override
  String get weatherTownWhy =>
      'Wird an MET Norway gesendet, um das Wetter abzurufen.';

  @override
  String get weatherClear => 'Klar';

  @override
  String get weatherPartlyCloudy => 'Teils bewölkt';

  @override
  String get weatherCloudy => 'Bewölkt';

  @override
  String get weatherFog => 'Nebel';

  @override
  String get weatherRain => 'Regen';

  @override
  String get weatherSnow => 'Schnee';

  @override
  String get weatherSleet => 'Schneeregen';

  @override
  String get weatherThunder => 'Gewitter';

  @override
  String weatherHumidity(String value) {
    return 'Luftfeuchtigkeit $value';
  }

  @override
  String weatherTomorrow(String value) {
    return 'Morgen $value';
  }

  @override
  String weatherA11yTown(String town) {
    return 'Wetter in $town';
  }

  @override
  String weatherA11y(String town, String details) {
    return 'Wetter in $town: $details';
  }

  @override
  String weatherA11yDegrees(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Grad',
      one: '1 Grad',
    );
    return '$_temp0';
  }

  @override
  String weatherA11yHumidity(int n) {
    return 'Luftfeuchtigkeit $n Prozent';
  }

  @override
  String weatherA11yTomorrow(int n) {
    return 'morgen $n';
  }
}
