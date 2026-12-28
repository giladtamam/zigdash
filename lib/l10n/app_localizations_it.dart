// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get reliabilityLastKnown => 'Ultimo valore noto';

  @override
  String get reliabilityControlsUnavailable => 'Controlli non disponibili';

  @override
  String get appTitle => 'ZigDash';

  @override
  String get onboardingDemo => 'Prova la demo';

  @override
  String get navBrokers => 'Broker';

  @override
  String get navDashboards => 'Dashboard';

  @override
  String get navSettings => 'Impostazioni';

  @override
  String get settingsAppearance => 'Aspetto';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get themeLight => 'Chiaro';

  @override
  String get themeDark => 'Scuro';

  @override
  String get settingsDynamicColor => 'Usa i colori Material You';

  @override
  String get settingsDynamicColorSubtitle =>
      'Android 12+; altrimenti usa il colore dell\'app';

  @override
  String get settingsLanguage => 'Lingua';

  @override
  String get languageSystem => 'Sistema';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageHebrew => 'עברית';

  @override
  String get connectionsTitle => 'Case';

  @override
  String connLoadFailed(Object error) {
    return 'Caricamento non riuscito: $error';
  }

  @override
  String get connAddBroker => 'Aggiungi broker';

  @override
  String get connEmpty =>
      'Ancora nessuna connessione.\nTocca \"Aggiungi broker\" per collegare ZigDash al tuo server MQTT.';

  @override
  String get connNew => 'Nuova connessione';

  @override
  String get connEdit => 'Modifica connessione';

  @override
  String get save => 'Salva';

  @override
  String get saving => 'Salvataggio…';

  @override
  String get fieldRequired => 'Obbligatorio';

  @override
  String get connName => 'Nome';

  @override
  String get connNameHint => 'Broker di casa';

  @override
  String get connHost => 'Host';

  @override
  String get connHostHint => '192.168.1.10';

  @override
  String get connLocalHost => 'Host locale';

  @override
  String get connFindBrokers => 'Trova broker';

  @override
  String get connHowToFind => 'Come lo trovo?';

  @override
  String get connRescan => 'Cerca di nuovo';

  @override
  String get connBrokerNeedsLogin => 'Serve il login';

  @override
  String connFindBrokersScanning(Object subnet) {
    return 'Scansione di $subnet…';
  }

  @override
  String connFindBrokersFound(int count) {
    return '$count broker trovati: tocca per usarne uno';
  }

  @override
  String get connFindBrokersNone => 'Nessun broker trovato sul tuo Wi-Fi.';

  @override
  String get connFindBrokersNoIp =>
      'Impossibile leggere il tuo indirizzo Wi-Fi. Controlla che il Wi-Fi sia attivo e riprova.';

  @override
  String get connHelpTitle => 'Trovare l\'IP del broker';

  @override
  String get connHelpDockerTitle => 'Zigbee2MQTT in Docker';

  @override
  String get connHelpDockerBody =>
      'L\'IP del broker è l\'indirizzo LAN della macchina che esegue Docker (il tuo NAS, Raspberry Pi, ecc.). Lo trovi nell\'elenco dei dispositivi del router, oppure esegui \'hostname -I\' / \'ip addr\' su quella macchina. La porta di solito è 1883 (Mosquitto). Usa l\'IP LAN dell\'host, non 127.0.0.1, anche se Mosquitto gira in un suo container.';

  @override
  String get connHelpSmhubTitle => 'SMLIGHT SMHUB';

  @override
  String get connHelpSmhubBody =>
      'L\'IP del broker è l\'indirizzo IP dell\'hub. Apri la pagina web dell\'hub (smhub.local): nella Dashboard, il riquadro Network lo mostra accanto a IPv4. Anche l\'app del router mostra l\'hub come SMHUB. La porta è 1883, senza nome utente né password di default.';

  @override
  String get connHelpZhaTitle => 'Home Assistant ZHA';

  @override
  String get connHelpZhaBody =>
      'ZHA non ha un broker MQTT: parla direttamente con Home Assistant, quindi ZigDash non può collegarsi. Per usare ZigDash, passa a Zigbee2MQTT (disponibile come applicazione di Home Assistant o container Docker), che funziona con un broker MQTT come Mosquitto.';

  @override
  String get connHelpSameNetwork =>
      'Il telefono e il broker devono essere sulla stessa rete Wi-Fi (non una rete ospiti o una VLAN isolata).';

  @override
  String get connRemoteHost => 'Host remoto (Tailscale)';

  @override
  String get connRemoteHostHint =>
      'Usato quando l\'host locale non è raggiungibile. Meglio l\'IP Tailscale dell\'hub, es. 100.x.y.z';

  @override
  String get connPort => 'Porta';

  @override
  String get connPortRange => '1–65535';

  @override
  String get connUsername => 'Nome utente';

  @override
  String get connUsernameOptional => 'Nome utente (facoltativo)';

  @override
  String get connPasswordOptional => 'Password (facoltativa)';

  @override
  String get connPasswordKeepHint =>
      'Lascia vuoto per mantenere quella attuale';

  @override
  String get connAutoConnect => 'Connetti all\'avvio dell\'app';

  @override
  String get advanced => 'Avanzate';

  @override
  String get connKeepAlive => 'Keep-alive (secondi)';

  @override
  String get connKeepAliveRange => '5–3600';

  @override
  String get connProtocol => 'Protocollo';

  @override
  String get edit => 'Modifica';

  @override
  String get delete => 'Elimina';

  @override
  String get cancel => 'Annulla';

  @override
  String get connDeleteTitle => 'Eliminare la connessione?';

  @override
  String connDeleteContent(Object name) {
    return 'Rimuove \"$name\", le sue dashboard/pannelli e la password salvata.';
  }

  @override
  String get statusDisconnected => 'Disconnesso';

  @override
  String get statusConnecting => 'Connessione in corso';

  @override
  String get statusConnected => 'Connesso';

  @override
  String get statusReconnecting => 'Riconnessione in corso';

  @override
  String get statusError => 'Errore';

  @override
  String get statusConnectedRemote => 'Connesso · Remoto';

  @override
  String get dashPlaceholder =>
      'Apri un broker dalla scheda Broker per vedere e gestire le sue dashboard.';

  @override
  String get dashAddDashboard => 'Aggiungi dashboard';

  @override
  String get dashEditDashboard => 'Modifica dashboard';

  @override
  String get dashAddPanel => 'Aggiungi pannello';

  @override
  String get dashEmpty =>
      'Ancora nessuna dashboard.\nTocca \"Aggiungi dashboard\" per crearne una per questo broker.';

  @override
  String dashLoadFailed(Object error) {
    return 'Non riuscito: $error';
  }

  @override
  String get panelPickerTitle => 'Aggiungi un pannello';

  @override
  String get panelPickerSectionControl => 'Controllo';

  @override
  String get panelPickerSectionState => 'Stato';

  @override
  String get panelPickerToggleTitle => 'Interruttore';

  @override
  String get panelPickerToggleSubtitle =>
      'Interruttore on/off per lo stato di un dispositivo';

  @override
  String get panelPickerSliderBrightnessTitle => 'Cursore — Luminosità';

  @override
  String get panelPickerSliderBrightnessSubtitle =>
      'Regolazione luce (0–254, brightness:N)';

  @override
  String get panelPickerSliderPositionTitle => 'Cursore — Posizione';

  @override
  String get panelPickerSliderPositionSubtitle =>
      'Tapparella / tenda (0–100, position:N)';

  @override
  String get panelPickerCoverTitle => 'Tapparella';

  @override
  String get panelPickerCoverSubtitle =>
      'Tapparella/tenda: APRI·STOP·CHIUDI + cursore di posizione';

  @override
  String get panelPickerScheduleTitle => 'Programma';

  @override
  String get panelPickerScheduleSubtitle =>
      'Orari giornalieri di apertura/chiusura, eseguiti sull\'hub (Node-RED)';

  @override
  String get panelPickerAutoCloseTitle => 'Regola di chiusura automatica';

  @override
  String get panelPickerAutoCloseSubtitle =>
      'Chiude un dispositivo in automatico N secondi dopo l\'accensione, eseguita sull\'hub (Node-RED)';

  @override
  String get panelPickerMultiStateTitle => 'Multi-stato';

  @override
  String get panelPickerMultiStateSubtitle =>
      'Pulsanti segmentati per un enum (es. OPEN/STOP/CLOSE)';

  @override
  String get panelPickerComboTitle => 'Combo';

  @override
  String get panelPickerComboSubtitle => 'Menu a tendina per un enum';

  @override
  String get panelPickerRadioTitle => 'Radio';

  @override
  String get panelPickerRadioSubtitle => 'Elenco di pulsanti radio per un enum';

  @override
  String get panelPickerButtonTitle => 'Pulsante';

  @override
  String get panelPickerButtonSubtitle => 'Invia un comando singolo';

  @override
  String get panelPickerTextInputTitle => 'Input di testo';

  @override
  String get panelPickerTextInputSubtitle => 'Pubblica un valore libero o JSON';

  @override
  String get panelPickerLedTitle => 'LED';

  @override
  String get panelPickerLedSubtitle =>
      'Indicatore colorato per uno stato booleano (contatto, perdita)';

  @override
  String get panelPickerNodeStatusTitle => 'Stato nodo';

  @override
  String get panelPickerNodeStatusSubtitle =>
      'Disponibilità del dispositivo Z2M (online/offline)';

  @override
  String get panelPickerProgressTitle => 'Barra';

  @override
  String get panelPickerProgressSubtitle =>
      'Barra numerica per batteria, qualità del collegamento, ecc.';

  @override
  String get panelPickerTextLogTitle => 'Log di testo';

  @override
  String get panelPickerTextLogSubtitle =>
      'Cronologia scorrevole dei messaggi su un topic';

  @override
  String get dashExportMenu => 'Esporta dashboard';

  @override
  String get dashImportMenu => 'Importa dashboard';

  @override
  String get dashExportTitle => 'Esporta dashboard';

  @override
  String get dashExportClose => 'Chiudi';

  @override
  String get dashExportCopy => 'Copia';

  @override
  String get dashExportCopied => 'Copiato negli appunti';

  @override
  String get dashImportTitle => 'Importa dashboard';

  @override
  String get dashImportHint => 'Incolla qui il JSON esportato';

  @override
  String get dashImportButton => 'Importa';

  @override
  String dashImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Importate $count dashboard',
      one: 'Importata 1 dashboard',
    );
    return '$_temp0';
  }

  @override
  String dashImportFailed(Object error) {
    return 'Importazione non riuscita: $error';
  }

  @override
  String get dashFormNew => 'Nuova dashboard';

  @override
  String get dashFormEdit => 'Modifica dashboard';

  @override
  String get dashFormName => 'Nome';

  @override
  String get dashFormNameHint => 'Ufficio';

  @override
  String get dashFormTopicPrefix => 'Prefisso topic (facoltativo)';

  @override
  String get dashFormTopicPrefixHint => 'zigbee2mqtt/living-room';

  @override
  String get dashFormTopicPrefixHelper =>
      'Aggiunto davanti al topic di ogni pannello di questa dashboard';

  @override
  String get dashFormColorSeed => 'Colore di base';

  @override
  String get dashFormIcon => 'Icona';

  @override
  String get dashFormLock => 'Blocco modifica';

  @override
  String get dashFormLockSubtitle => 'Nasconde Modifica per questa dashboard';

  @override
  String get dashFormDelete => 'Elimina dashboard';

  @override
  String get dashDeleteTitle => 'Eliminare questa dashboard?';

  @override
  String get dashDeleteContent =>
      'Verranno rimossi anche tutti i suoi pannelli.';

  @override
  String get dashDeleteConfirm => 'Elimina';

  @override
  String panelFormNew(Object type) {
    return 'Nuovo $type';
  }

  @override
  String panelFormEdit(Object type) {
    return 'Modifica $type';
  }

  @override
  String get panelTypeButton => 'Pulsante';

  @override
  String get panelTypeToggle => 'Interruttore';

  @override
  String get panelTypeSlider => 'Cursore';

  @override
  String get panelTypeLed => 'LED';

  @override
  String get panelTypeNodeStatus => 'Stato nodo';

  @override
  String get panelTypeProgress => 'Barra';

  @override
  String get panelTypeMultiState => 'Multi-stato';

  @override
  String get panelTypeCombo => 'Combo';

  @override
  String get panelTypeRadio => 'Radio';

  @override
  String get panelTypeCover => 'Tapparella';

  @override
  String get panelTypeTextInput => 'Input di testo';

  @override
  String get panelTypeTextLog => 'Log di testo';

  @override
  String get panelTypeSchedule => 'Programma';

  @override
  String get panelTypeAutoClose => 'Chiusura automatica';

  @override
  String get panelTypeDevice => 'Dispositivo';

  @override
  String get panelTypeReading => 'Lettura';

  @override
  String get panelFormName => 'Nome';

  @override
  String panelFormDashboardPrefix(Object prefix) {
    return 'Prefisso della dashboard: $prefix/ (usato se non lo sostituisci qui sotto)';
  }

  @override
  String get panelFormTopicPrefixOverride =>
      'Prefisso topic alternativo (facoltativo)';

  @override
  String get panelFormTopicPrefixOverrideHint => 'zigbee2mqtt/shutter';

  @override
  String get panelFormTopicPrefixOverrideHelper =>
      'Usa un altro dispositivo in questa dashboard. Vuoto = usa il prefisso della dashboard.';

  @override
  String get panelFormPublishTopic => 'Topic di pubblicazione (suffisso)';

  @override
  String get panelFormPublishTopicHint => 'set';

  @override
  String get panelFormPublishTopicHelper =>
      'Aggiunto al prefisso effettivo. Lascia vuoto per pubblicare sul prefisso stesso.';

  @override
  String get panelFormTopicSuffix => 'Topic (suffisso)';

  @override
  String get panelFormSubscribeTopic =>
      'Topic di sottoscrizione (suffisso, facoltativo)';

  @override
  String get panelFormSubscribeTopicHelperReadOnly =>
      'Aggiunto al prefisso della dashboard. Vuoto = sottoscrivi il prefisso stesso (stato Z2M).';

  @override
  String get panelFormSubscribeTopicHelper =>
      'Vuoto = sottoscrivi il prefisso stesso (stato Z2M). Uguale al topic di pubblicazione = usa quello.';

  @override
  String get tileSize => 'Dimensione';

  @override
  String get tileSizeSmall => 'Piccola';

  @override
  String get tileSizeWide => 'Larga';

  @override
  String get tileSizeFull => 'Intera';

  @override
  String get panelFormQos => 'QoS';

  @override
  String get panelFormQos0 => '0 — al massimo una volta';

  @override
  String get panelFormQos1 => '1 — almeno una volta';

  @override
  String get panelFormQos2 => '2 — esattamente una volta';

  @override
  String get panelFormRetain => 'Retain';

  @override
  String get panelToggleOnPayload => 'Payload acceso';

  @override
  String get panelToggleOffPayload => 'Payload spento';

  @override
  String get panelToggleJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelToggleJsonPathHint => 'state';

  @override
  String get panelToggleOnMatch => 'Valore acceso';

  @override
  String get panelToggleOnMatchHelper =>
      'Valore nel percorso JSON che significa \"acceso\" (es. \"ON\")';

  @override
  String get panelSliderMin => 'Min';

  @override
  String get panelSliderMax => 'Max';

  @override
  String get panelSliderStep => 'Passo';

  @override
  String get panelSliderTemplate => 'Modello del valore';

  @override
  String get panelSliderTemplateHelper =>
      'Usa la parola value come segnaposto: viene sostituita con il valore del cursore';

  @override
  String get panelSliderJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelSliderJsonPathHint => 'brightness';

  @override
  String get panelButtonPayload => 'Payload';

  @override
  String get panelLedJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelLedJsonPathHint => 'contact';

  @override
  String get panelLedJsonPathHelper =>
      'es. \"contact\", \"occupancy\", \"water_leak\"';

  @override
  String get panelLedOnMatch => 'Valore acceso';

  @override
  String get panelLedOnMatchHelper =>
      'Valore nel percorso JSON che accende il LED (es. \"true\", \"ON\")';

  @override
  String get panelLedOnLabel => 'Etichetta acceso (facoltativa)';

  @override
  String get panelLedOnLabelHint => 'ON';

  @override
  String get panelLedOffLabel => 'Etichetta spento (facoltativa)';

  @override
  String get panelLedOffLabelHint => 'OFF';

  @override
  String get panelNodeOnlinePayload => 'Payload online';

  @override
  String get panelNodeOnlinePayloadHelper =>
      'Valore che significa \"online\" (default Z2M: \"online\")';

  @override
  String get panelNodeJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelNodeJsonPathHelper =>
      'Lascia vuoto per il default Z2M (stringa semplice \"online\"/\"offline\")';

  @override
  String get panelProgressMin => 'Min';

  @override
  String get panelProgressMax => 'Max';

  @override
  String get panelProgressUnit => 'Unità';

  @override
  String get panelProgressUnitHint => '%';

  @override
  String get panelProgressJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelProgressJsonPathHint => 'battery';

  @override
  String get panelProgressJsonPathHelper => 'es. \"battery\", \"linkquality\"';

  @override
  String get panelOptionsJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelOptionsJsonPathHint => 'state';

  @override
  String get panelOptionsJsonPathHelper =>
      'Campo del payload ricevuto che contiene il valore attuale';

  @override
  String get panelOptionsHeader => 'Opzioni';

  @override
  String get panelOptionsLabel => 'Etichetta';

  @override
  String get panelOptionsPayload => 'Payload';

  @override
  String get panelOptionsMatch => 'Corrispondenza (valore attuale)';

  @override
  String get panelOptionsAdd => 'Aggiungi opzione';

  @override
  String get panelCoverDescription =>
      'Pulsanti APRI / STOP / CHIUDI più una fila di posizioni predefinite. Usa i payload standard Z2M per tapparelle (state e position).';

  @override
  String get panelCoverPresets => 'Posizioni predefinite';

  @override
  String get panelCoverPresetsHint => '0, 25, 50, 100';

  @override
  String get panelCoverPresetsHelper =>
      'Percentuali separate da virgole (0–100). Vuoto = nessuna fila di posizioni.';

  @override
  String get panelCoverShowSlider => 'Mostra il cursore di posizione';

  @override
  String get panelTextInputHint => 'Suggerimento (facoltativo)';

  @override
  String get panelTextInputHintHint => 'Scrivi un valore…';

  @override
  String get panelTextInputTemplate => 'Modello';

  @override
  String get panelTextInputTemplateHelper =>
      'Usa la parola value come segnaposto: viene sostituita con il testo digitato. Di default pubblica il testo così com\'è.';

  @override
  String get panelTextInputClearAfterSend => 'Svuota dopo l\'invio';

  @override
  String get panelTextLogMaxLines => 'Righe massime';

  @override
  String get panelTextLogMaxLinesHelper => 'Quanti messaggi recenti conservare';

  @override
  String get panelTextLogJsonPath => 'Percorso JSON (facoltativo)';

  @override
  String get panelTextLogJsonPathHelper =>
      'Registra solo questo campo invece dell\'intero payload';

  @override
  String get panelScheduleDescription =>
      'Gira sullo SMHUB tramite Node-RED: scatta anche quando il telefono è spento. Il topic di pubblicazione qui sopra è la destinazione del comando della tapparella.';

  @override
  String get panelScheduleOpenTime => 'Ora di apertura';

  @override
  String get panelScheduleCloseTime => 'Ora di chiusura';

  @override
  String get panelScheduleOpenPayload => 'Payload di apertura';

  @override
  String get panelScheduleClosePayload => 'Payload di chiusura';

  @override
  String get panelScheduleEnabled => 'Attivo';

  @override
  String get panelScheduleSavedOffline =>
      'Salvato, ma non connesso: il programma si sincronizzerà quando sarai online.';

  @override
  String get panelAutoCloseDescription =>
      'Gira sullo SMHUB tramite Node-RED: scatta anche quando il telefono è spento. Il topic di pubblicazione qui sopra è la destinazione del comando del dispositivo (es. porta).';

  @override
  String get panelAutoCloseTriggerPath => 'Percorso JSON di attivazione';

  @override
  String get panelAutoCloseTriggerPathHelper =>
      'Campo del JSON di stato del dispositivo da osservare (default: state)';

  @override
  String get panelAutoCloseTriggerValue => 'Valore di attivazione';

  @override
  String get panelAutoCloseTriggerValueHelper =>
      'Avvia il timer quando il campo di attivazione è uguale a questo valore (default: ON)';

  @override
  String get panelAutoCloseClosePayload => 'Payload di chiusura';

  @override
  String get panelAutoCloseDelaySeconds => 'Ritardo (secondi)';

  @override
  String get panelAutoCloseDelaySecondsHelper =>
      '1-3600. Tempo di attesa dopo l\'accensione del dispositivo prima di pubblicare il payload di chiusura.';

  @override
  String get panelAutoCloseEnabled => 'Attiva';

  @override
  String get panelAutoCloseSavedOffline =>
      'Salvata, ma non connesso: la regola si sincronizzerà quando sarai online.';

  @override
  String get panelTileEdit => 'Modifica pannello';

  @override
  String get panelTileDuplicate => 'Duplica pannello';

  @override
  String get panelTileMoveUp => 'Sposta su';

  @override
  String get panelTileMoveDown => 'Sposta giù';

  @override
  String get panelTileDelete => 'Elimina pannello';

  @override
  String get panelCoverOpen => 'Apri';

  @override
  String get panelCoverStop => 'Stop';

  @override
  String get panelCoverClose => 'Chiudi';

  @override
  String get panelStateOn => 'ON';

  @override
  String get panelStateOff => 'OFF';

  @override
  String get panelNodeStatusOnline => 'online';

  @override
  String get panelNodeStatusOffline => 'offline';

  @override
  String get panelNodeStatusUnknown => 'sconosciuto';

  @override
  String get panelNodeStatusError => 'errore';

  @override
  String get panelMultiStateNoOptions => 'Nessuna opzione configurata';

  @override
  String get panelTextInputDefaultHint => 'Scrivi un valore…';

  @override
  String get panelTextLogWaiting => 'In attesa di messaggi…';

  @override
  String panelScheduleOpensAt(Object time) {
    return 'Apre alle $time';
  }

  @override
  String panelScheduleClosesAt(Object time) {
    return 'Chiude alle $time';
  }

  @override
  String get panelScheduleOfflineWarning =>
      'Programmatore offline: non verrà eseguito';

  @override
  String get panelScheduleDisabled => 'Disattivato';

  @override
  String panelScheduleNext(Object action, Object at) {
    return 'Prossimo: $action alle $at';
  }

  @override
  String get panelScheduleActionOpen => 'apertura';

  @override
  String get panelScheduleActionClose => 'chiusura';

  @override
  String get panelAutoCloseIdle => 'In attesa';

  @override
  String get panelAutoCloseDisabled => 'Disattivata';

  @override
  String get panelAutoCloseOffline =>
      'Automazione offline: la regola non verrà eseguita';

  @override
  String panelAutoCloseClosingIn(int seconds) {
    return 'Chiusura tra ${seconds}s';
  }

  @override
  String get panelAutoCloseClosingNow => 'Chiusura in corso…';

  @override
  String get panelGridEmpty =>
      'Ancora nessun riquadro.\nTocca Aggiungi riquadro per mettere qui i tuoi dispositivi.';

  @override
  String get panelsOffline => 'Offline: mostro gli ultimi valori';

  @override
  String get connectionConnecting => 'Connessione in corso…';

  @override
  String get connectionReconnecting => 'Riconnessione in corso…';

  @override
  String get connectionShowingLastKnownValues =>
      'Mostro gli ultimi valori noti';

  @override
  String get connectionFailed => 'Connessione non riuscita';

  @override
  String get connectionAutomaticRetry => 'Continuerò a riprovare in automatico';

  @override
  String get connectionReconnectNow => 'Riconnetti ora';

  @override
  String get settingsAbout => 'Informazioni';

  @override
  String get settingsHelp => 'Aiuto e guida';

  @override
  String get settingsVersion => 'Versione';

  @override
  String get settingsRateApp => 'Valuta ZigDash';

  @override
  String get settingsRateAppSubtitle =>
      'Ti piace? Una breve recensione aiuta altri a trovarla.';

  @override
  String get settingsFeatureRequest => 'Proponi una funzione';

  @override
  String get settingsFeatureRequestSubtitle =>
      'Dimmi cosa renderebbe ZigDash migliore.';

  @override
  String get featureRequestGithub => 'Su GitHub';

  @override
  String get featureRequestGithubSubtitle =>
      'Pubblica: altri possono vederla e votarla.';

  @override
  String get featureRequestEmail => 'Via email';

  @override
  String get featureRequestEmailSubtitle =>
      'Privata, direttamente allo sviluppatore.';

  @override
  String get featureRequestEmailSubject => 'Richiesta di funzione ZigDash';

  @override
  String get featureRequestEmailPrompt =>
      'Cosa vorresti che facesse ZigDash, e perché?';

  @override
  String get settingsReportProblem => 'Segnala un problema';

  @override
  String get settingsReportProblemSubtitle =>
      'Qualcosa non funziona o non è chiaro? Dimmelo.';

  @override
  String get reportProblemEmailSubject => 'Segnalazione di problema ZigDash';

  @override
  String get reportProblemEmailPrompt =>
      'Cos\'è successo, e cosa ti aspettavi?';

  @override
  String get settingsBuyCoffee => 'Offrimi un caffè';

  @override
  String get settingsBuyCoffeeSubtitle =>
      'Gratis e open source: le mance tengono accesa la moka.';

  @override
  String get a11yBackupMenu => 'Backup e ripristino';

  @override
  String get a11ySelectColor => 'Scegli colore';

  @override
  String get a11ySelectIcon => 'Scegli icona';

  @override
  String get a11yDeleteOption => 'Elimina opzione';

  @override
  String get a11yPanelOptions => 'Opzioni pannello';

  @override
  String get a11yMoreOptions => 'Altre opzioni';

  @override
  String get a11yRefresh => 'Aggiorna';

  @override
  String get a11yDeleteConnection => 'Elimina connessione';

  @override
  String get controlNotConnected => 'Non connesso: modifica non inviata';

  @override
  String get discoverFromDevice => 'Aggiungi da un dispositivo…';

  @override
  String get discoverFromDeviceSubtitle =>
      'Rileva in automatico un dispositivo Zigbee2MQTT';

  @override
  String get discoverTitle => 'Aggiungi da dispositivo';

  @override
  String get discoverBaseTopic => 'Topic base di Zigbee2MQTT';

  @override
  String get discoverScanning => 'Ricerca dispositivi…';

  @override
  String get discoverNone => 'Nessun dispositivo trovato.';

  @override
  String get discoverFailed =>
      'Nessun elenco dispositivi trovato. Controlla il topic base e che il broker sia connesso.';

  @override
  String get retry => 'Riprova';

  @override
  String get previewTitle => 'Anteprima dal vivo';

  @override
  String previewWaiting(Object topic) {
    return 'In attesa di un messaggio su $topic…';
  }

  @override
  String previewExtracted(Object path, Object value) {
    return 'Estratto ($path): $value';
  }

  @override
  String get previewNoValue => '(nessun valore in questo percorso)';

  @override
  String get connErrorTitle => 'Errore di connessione';

  @override
  String get connErrorUnknown => 'Nessun dettaglio sull\'errore disponibile.';

  @override
  String get connTestButton => 'Prova connessione';

  @override
  String get connTestOk => 'Connessione riuscita';

  @override
  String connTestFailed(Object error) {
    return 'Connessione non riuscita: $error';
  }

  @override
  String get devicesTitle => 'Dispositivi';

  @override
  String get devicesAddButton => 'Aggiungi dispositivo';

  @override
  String get devicesPairingStop => 'Stop';

  @override
  String get devicesNone => 'Nessun dispositivo trovato.';

  @override
  String get devicesListMissing =>
      'Zigbee2MQTT non ha inviato l\'elenco dei dispositivi. Può succedere dopo il riavvio del broker MQTT.';

  @override
  String get devicesRestartZ2m => 'Riavvia Zigbee2MQTT';

  @override
  String get devicesRestartingZ2m =>
      'Riavvio di Zigbee2MQTT. I tuoi dispositivi dovrebbero comparire tra qualche secondo.';

  @override
  String get devicesBattery => 'Batteria';

  @override
  String get devicesLinkQuality => 'Segnale';

  @override
  String get devicesOnline => 'Online';

  @override
  String get devicesOffline => 'Offline';

  @override
  String devicesPaired(Object name) {
    return 'Pronto: $name';
  }

  @override
  String get scenesTitle => 'Scene';

  @override
  String get scenesNone =>
      'Ancora nessuna scena. Imposta i dispositivi come preferisci, poi salvali come scena.';

  @override
  String get scenesNewButton => 'Nuova scena';

  @override
  String scenesActivated(Object name) {
    return '$name attivata';
  }

  @override
  String get scenesActivateOffline =>
      'Non connesso: impossibile attivare la scena';

  @override
  String get sceneFormNewTitle => 'Nuova scena';

  @override
  String get sceneFormEditTitle => 'Modifica scena';

  @override
  String get sceneFormNameLabel => 'Nome della scena';

  @override
  String get sceneFormDevicesHeader => 'Dispositivi da salvare';

  @override
  String get sceneFormCaptureHint =>
      'Viene salvato lo stato impostabile attuale di ogni dispositivo selezionato (acceso/spento, luminosità, colore, posizione…). I valori di sola lettura vengono ignorati.';

  @override
  String get sceneFormNoDevices =>
      'Nessun dispositivo o riquadro controllabile trovato. Controlla che siano abbinati, poi tocca aggiorna.';

  @override
  String get sceneFormReadingState => 'Lettura dello stato attuale…';

  @override
  String get sceneCtrlPower => 'Accensione';

  @override
  String get sceneCtrlBrightness => 'Luminosità';

  @override
  String get sceneCtrlPosition => 'Posizione';

  @override
  String sceneFormSelectedCount(int count) {
    return '$count selezionati';
  }

  @override
  String get sceneFormNoDevicesSelected =>
      'Seleziona almeno un dispositivo o un riquadro.';

  @override
  String get sceneFormNothingCaptured =>
      'Non è stato salvato nulla di impostabile dai dispositivi selezionati.';

  @override
  String get sceneFormTilesHeader => 'I tuoi riquadri';

  @override
  String get sceneFormTilesHint =>
      'Riquadri che hai creato tu. La scena invia quello che invia il riquadro.';

  @override
  String get sceneTileHomeOnly =>
      'Funziona solo da questo telefono a casa: non dalle Automazioni né da fuori.';

  @override
  String sceneFormKeptActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count altre azioni vengono mantenute',
      one: '1 altra azione viene mantenuta',
    );
    return '$_temp0';
  }

  @override
  String get sceneFormRemoveKept => 'Rimuovi';

  @override
  String get sceneDeleteTitle => 'Eliminare la scena?';

  @override
  String sceneDeleteMessage(Object name) {
    return '\"$name\" verrà rimossa. I dispositivi mantengono lo stato attuale.';
  }

  @override
  String get sceneEditAction => 'Modifica';

  @override
  String get sceneDeleteAction => 'Elimina';

  @override
  String get sceneAddToDashboard => 'Aggiungi alla dashboard';

  @override
  String sceneAddedToDashboard(Object name) {
    return 'Aggiunta a $name';
  }

  @override
  String sceneActionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count azioni',
      one: '1 azione',
    );
    return '$_temp0';
  }

  @override
  String get scenesAllShutters => 'Tutte le tapparelle';

  @override
  String get sceneCloseAllShutters => 'Chiudi tutte le tapparelle';

  @override
  String get sceneOpenAllShutters => 'Apri tutte le tapparelle';

  @override
  String get sceneStopAllShutters => 'Ferma tutte le tapparelle';

  @override
  String sceneShuttersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tapparelle',
      one: '1 tapparella',
    );
    return '$_temp0';
  }

  @override
  String get sceneWhichShutters => 'Quali tapparelle…';

  @override
  String get sceneWhichShuttersHint =>
      'Sono incluse tutte le tapparelle di questa casa. Togli la spunta a quelle da escludere, come la porta del garage.';

  @override
  String get scenesYours => 'Le tue scene';

  @override
  String get panelTypeScene => 'Scena';

  @override
  String get panelPickerSceneTitle => 'Pulsante scena';

  @override
  String get panelPickerSceneSubtitle => 'Un tocco attiva una scena salvata';

  @override
  String get panelSceneChoose => 'Scena';

  @override
  String get panelSceneMissing => 'Scena non trovata: sceglila di nuovo';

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
  String get guidedConnectTitle => 'Configura il tuo broker';

  @override
  String get guidedConnectIntro =>
      'Proveremo ogni passaggio della connessione e mostreremo i tuoi dispositivi Zigbee.';

  @override
  String get guidedBaseTopic => 'Topic base';

  @override
  String get guidedBaseTopicHint => 'zigbee2mqtt';

  @override
  String get guidedConnect => 'Prova e connetti';

  @override
  String get guidedTesting => 'Prova della connessione…';

  @override
  String get stepResolve => 'Risoluzione dell\'host';

  @override
  String get stepTcp => 'Connessione TCP';

  @override
  String get stepConnack => 'Handshake MQTT';

  @override
  String get stepAuth => 'Autenticazione';

  @override
  String get stepDevices => 'Ricerca dispositivi';

  @override
  String get diagResolveFail =>
      'Impossibile risolvere il nome host. Controlla l\'indirizzo che hai inserito.';

  @override
  String get diagResolveTimeout =>
      'Tempo scaduto per la risoluzione dell\'host. Controlla l\'indirizzo e la tua rete.';

  @override
  String get diagTcpFail =>
      'Impossibile raggiungere il broker. Zigbee2MQTT è in esecuzione? Controlla indirizzo e porta.';

  @override
  String get diagTcpTimeout =>
      'Tempo scaduto per la connessione al broker. Potrebbe essere offline o non raggiungibile.';

  @override
  String get diagConnackFail =>
      'Il broker non ha completato l\'handshake MQTT. Controlla che sia un broker MQTT (Mosquitto, Zigbee2MQTT).';

  @override
  String get diagLoginNoAnswer =>
      'Il broker non ha risposto al login in tempo. Home Assistant può impiegare qualche secondo per verificarlo, quindi riprova.';

  @override
  String get diagTlsUntrusted =>
      'Il tuo telefono non si fida del certificato di crittografia di questo broker: è autofirmato, scaduto o fatto per un altro nome. ZigDash non può ancora usarlo. Sulla rete di casa usa invece la porta non cifrata 1883 del broker, oppure dai al broker un certificato di un\'autorità pubblica.';

  @override
  String get diagTlsFailed =>
      'La connessione cifrata non è partita. Il broker potrebbe chiedere un certificato client, che ZigDash non supporta. Sulla rete di casa collegati invece senza crittografia: TCP invece di TLS, di solito sulla porta 1883.';

  @override
  String get diagAuthRejected =>
      'Il broker ha rifiutato nome utente o password. Controlla le credenziali.';

  @override
  String get diagAuthRefused =>
      'Il broker ha rifiutato la connessione. Controlla le impostazioni di connessione.';

  @override
  String get diagResolveLocalName =>
      'Il telefono non ha trovato questo nome. Android spesso non riesce a risolvere i nomi che finiscono in .local, quindi inserisci l\'indirizzo IP (Home Assistant lo mostra in Impostazioni › Sistema › Rete).';

  @override
  String get diagTcpHaNoBroker =>
      'Questo è il tuo Home Assistant, ma non ha nessun broker MQTT in esecuzione. Installa e avvia l\'applicazione Mosquitto broker (Impostazioni › Applicazioni), poi riprova.';

  @override
  String get diagTcpSmlightClosed =>
      'Questo è il tuo hub SMLIGHT, ma il suo broker MQTT non accetta connessioni da altri dispositivi. Nella pagina web dell\'hub apri Settings › MQTT, attiva Allow External, salva e riprova.';

  @override
  String get diagTcpZ2mBrokerElsewhere =>
      'A questo indirizzo gira Zigbee2MQTT, ma raggiunge il suo broker con un altro nome (vedi Zigbee2MQTT › Settings › MQTT › Server). Se è un\'altra macchina, scrivi il suo indirizzo, di solito con la porta 1883. Se è un container su questa macchina, pubblica la sua porta (ports: \"1883:1883\") e lascialo in ascolto sulla rete, poi riprova.';

  @override
  String get diagTcpZ2mNoBroker =>
      'Zigbee2MQTT gira a questo indirizzo, ma il suo broker MQTT non accetta connessioni da altri dispositivi. Mosquitto ascolta solo sulla propria macchina finché non aggiungi le righe \"listener 1883\" e \"allow_anonymous true\" a mosquitto.conf (o imposti una password). Riavvia Mosquitto e riprova.';

  @override
  String get diagAuthRejectedHa =>
      'Il broker di Home Assistant ha rifiutato questo login. Usa nome e password di un utente di Home Assistant (Impostazioni › Persone › Utenti); un utente separato solo per MQTT è la scelta migliore.';

  @override
  String foundDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Trovati $count dispositivi',
      one: 'Trovato 1 dispositivo',
    );
    return '$_temp0';
  }

  @override
  String get foundDevicesHint =>
      'I tuoi dispositivi Zigbee sono visibili. Continua per creare la tua dashboard.';

  @override
  String get noDevicesTitle => 'Connesso, ma ancora nessun dispositivo';

  @override
  String get noDevicesHint =>
      'ZigDash vede il tuo broker, ma non ha ancora trovato dispositivi Zigbee. Puoi avviare l\'abbinamento per aggiungerli.';

  @override
  String get startPairing => 'Avvia abbinamento';

  @override
  String get pairingEnabled =>
      'L\'abbinamento è attivo. Premi il pulsante di abbinamento sul dispositivo per collegarlo.';

  @override
  String get continueToDashboard => 'Continua alla dashboard';

  @override
  String get guidedBackToForm => 'Modifica impostazioni';

  @override
  String get guidedStuckTitle => 'Bloccato? Chiedi a una persona';

  @override
  String get guidedStuckBody =>
      'Due tentativi senza connessione. Dicci che hub hai e cosa hai scritto, e ti aiutiamo a trovarlo.';

  @override
  String ladderTriedHint(Object count) {
    return 'Provati $count indirizzi';
  }

  @override
  String get guidedSaveFailed => 'Impossibile salvare la connessione. Riprova.';

  @override
  String get setupWelcomeTitle => 'Benvenuto in ZigDash';

  @override
  String get setupWelcomeHeadline => 'La tua casa Zigbee, sul tuo telefono';

  @override
  String get setupWelcomeBody =>
      'Ti basta un piccolo hub con Zigbee2MQTT: un hub SMLIGHT, un Raspberry Pi o qualsiasi macchina Linux. Home Assistant non serve, e se ce l\'hai, ZigDash funziona anche con quello. Tutto resta in locale, senza cloud.';

  @override
  String get setupFindMySetup => 'Trova la mia configurazione';

  @override
  String get setupErrPageTitle => 'La pagina Zigbee2MQTT non ha risposto';

  @override
  String get setupErrPageBody =>
      'Nessuna pagina Zigbee2MQTT ha risposto a quell\'indirizzo. Aprilo nel browser di questo telefono per controllarlo e copia l\'indirizzo esatto (con la porta, spesso 8080). Se la pagina chiede un token, inserisci invece i dati del broker.';

  @override
  String get setupErrPageAction => 'Riprova';

  @override
  String get setupLookWider => 'Cerca su tutta la rete';

  @override
  String get setupAsk => 'Cosa fa funzionare il tuo Zigbee?';

  @override
  String get setupAskZ2m => 'Zigbee2MQTT';

  @override
  String get setupAskZ2mSub => 'Su un Raspberry Pi, un server o Docker';

  @override
  String get setupAskHa => 'Home Assistant';

  @override
  String get setupAskHaSub => 'Con l\'applicazione Zigbee2MQTT, o ZHA';

  @override
  String get setupAskSmlight => 'SMLIGHT';

  @override
  String get setupAskSmlightSub => 'Un SMHUB o un adattatore SLZB';

  @override
  String get setupAskSmlightWhich => 'Quale dispositivo SMLIGHT hai?';

  @override
  String get setupAskSmhub => 'SMHUB';

  @override
  String get setupAskSmhubSub => 'Zigbee2MQTT gira sull\'hub stesso';

  @override
  String get setupAskSlzb => 'Un adattatore SLZB';

  @override
  String get setupAskSlzbSub =>
      'SLZB-06, SLZB-MR e altri: solo la radio Zigbee';

  @override
  String get setupSlzbWhere =>
      'Il tuo SLZB è la radio Zigbee. Zigbee2MQTT gira su un\'altra macchina: quale?';

  @override
  String get setupRunningAsk => 'Zigbee2MQTT è già in funzione?';

  @override
  String get setupRunningYes => 'Sì, funziona';

  @override
  String get setupRunningNotYet => 'Non ancora';

  @override
  String get setupRunningNotSure => 'Non so';

  @override
  String get setupRunningYesNote =>
      'Allora questo telefono non lo raggiunge da qui. Di solito il telefono è su una rete ospiti o su un altro Wi-Fi, oppure il broker accetta connessioni solo dalla propria macchina (Mosquitto 2 lo fa finché la sua configurazione non ha \"listener 1883\"). Inserisci il suo indirizzo qui sotto per verificarlo.';

  @override
  String get setupRunningNotYetNote =>
      'ZigDash si collega a uno Zigbee2MQTT già in funzione. Guarda cosa ti serve per iniziare e intanto prova la demo.';

  @override
  String setupRunningNotSureNote(String button) {
    return 'Zigbee2MQTT ha una sua pagina web, dove associ i dispositivi Zigbee. Se l\'hai già aperta, funziona: tocca \"$button\" qui sotto. Se non l\'hai mai vista, non è ancora configurato.';
  }

  @override
  String get setupRunningWhatToGet => 'Cosa ti serve';

  @override
  String get setupAskNothing => 'Ancora niente';

  @override
  String get setupAskNothingSub =>
      'Nessun hub o Zigbee2MQTT per ora, o stai ancora scegliendo';

  @override
  String get noHubTitle => 'Ancora niente';

  @override
  String get noHubHeadline => 'Procurati un hub che esegua Zigbee2MQTT';

  @override
  String get noHubIntro =>
      'ZigDash ha bisogno di una piccola scatola in casa che esegua Zigbee2MQTT, il software libero che parla con i dispositivi Zigbee. Scegli una delle tre strade qui sotto, associa i dispositivi dalla sua pagina e ZigDash costruisce la dashboard. Niente cloud, nessun account.';

  @override
  String get noHubSmhub => 'SMLIGHT SMHUB: la partenza facile';

  @override
  String get noHubSmhubBody =>
      'Una piccola scatola con Zigbee2MQTT e il broker integrati. Collegala al router e associa i dispositivi dalla sua pagina web. Niente da installare.';

  @override
  String get noHubPi => 'Un Raspberry Pi o qualsiasi macchina Linux';

  @override
  String get noHubPiBody =>
      'Installa da solo Zigbee2MQTT e il broker Mosquitto. Circa un\'ora, con la guida di Zigbee2MQTT.';

  @override
  String get noHubHa => 'Home Assistant';

  @override
  String get noHubHaBody =>
      'Aggiungi le applicazioni Mosquitto broker e Zigbee2MQTT (Impostazioni › Applicazioni), poi accedi da ZigDash con il tuo utente Home Assistant.';

  @override
  String get noHubRadio =>
      'Un Pi o Home Assistant ha bisogno anche di un adattatore Zigbee, come un SLZB-06 o una chiavetta Sonoff. L\'SMHUB ne ha uno integrato.';

  @override
  String get noHubDemoNote =>
      'Nel frattempo guarda come funziona ZigDash, con una casa di prova.';

  @override
  String get noHubRemind => 'Ricordamelo tra una settimana';

  @override
  String get noHubRemindSet =>
      'Te lo ricorderemo tra una settimana, su questo telefono.';

  @override
  String get noHubHaveOne => 'Ora ne ho uno';

  @override
  String get reminderHubTitle => 'È arrivato il tuo hub?';

  @override
  String get reminderHubBody =>
      'ZigDash lo configura in circa un minuto. Apri l\'app a casa, sul tuo Wi-Fi.';

  @override
  String get setupAskHaWhich => 'Come gestisce Zigbee il tuo Home Assistant?';

  @override
  String get setupAskHaZ2m => 'L\'applicazione Zigbee2MQTT';

  @override
  String get setupAskHaZ2mSub => 'Accedi con Home Assistant';

  @override
  String get setupAskHaZha => 'ZHA, lo Zigbee integrato di Home Assistant';

  @override
  String get setupAskHaZhaSub => 'Zigbee Home Automation, senza Zigbee2MQTT';

  @override
  String get setupZ2mPageEntry => 'Collegati alla mia pagina Zigbee2MQTT';

  @override
  String get setupManualEntryAdvanced => 'Dati del broker (avanzato)';

  @override
  String get z2mPageTitle => 'La tua pagina Zigbee2MQTT';

  @override
  String get z2mPageBody =>
      'L\'indirizzo nel browser quando la pagina Zigbee2MQTT è aperta, quella dove abbini i dispositivi. Non servono nome utente né password MQTT.';

  @override
  String get z2mPageLabel => 'Indirizzo della pagina';

  @override
  String get z2mPageConnect => 'Collega';

  @override
  String z2mPageFoundName(String host, String ip) {
    return '$host trovato a $ip';
  }

  @override
  String z2mPageNoName(String host) {
    return 'Nessuna risposta per $host su questa rete';
  }

  @override
  String get engineNeedsBrokerTitle =>
      'Le automazioni hanno bisogno del tuo broker MQTT';

  @override
  String get engineNeedsBrokerBody =>
      'Questa casa si collega tramite la pagina Zigbee2MQTT, che basta per le dashboard. Automazioni, avvisi e cronologia funzionano nel ZigDash Engine sul tuo hub, che comunica tramite il broker MQTT. Inserisci i suoi dati una volta e da allora ZigDash si collegherà tramite il broker.';

  @override
  String get engineNeedsBrokerButton => 'Inserisci i dati del broker';

  @override
  String get connFromPageNote =>
      'Questa casa si collega tramite la pagina Zigbee2MQTT. Inserisci il tuo broker MQTT (di solito la stessa macchina, porta 1883) per attivare automazioni, avvisi e cronologia. Quando il broker ha i tuoi dispositivi, ZigDash passa a esso.';

  @override
  String get connBrokerNoDevices =>
      'Connesso, ma questo broker non ha nessuno dei tuoi dispositivi. Se hai appena attivato il broker, riavvia Zigbee2MQTT perché si colleghi a esso.';

  @override
  String connZ2mUses(String server) {
    return 'Zigbee2MQTT usa $server';
  }

  @override
  String get connReadingZ2m => 'Lettura delle impostazioni di Zigbee2MQTT…';

  @override
  String get connKeepPageTitle => 'Continuare con la pagina Zigbee2MQTT?';

  @override
  String get connKeepPageBodyEmpty =>
      'Questo broker ha risposto, ma non ha nessuno dei tuoi dispositivi, quindi le tue dashboard sarebbero vuote. Zigbee2MQTT forse usa un altro broker, o va riavviato dopo l\'attivazione del broker.';

  @override
  String get connKeepPageBodyNoAnswer =>
      'Il broker non ha risposto, quindi le tue dashboard sarebbero vuote.';

  @override
  String get connKeepPageBodyRefused =>
      'Il broker ha rifiutato l\'accesso, quindi le tue dashboard sarebbero vuote.';

  @override
  String get connKeepPage => 'Tieni la pagina Zigbee2MQTT';

  @override
  String get connSaveAnyway => 'Salva comunque';

  @override
  String get connChecking => 'Verifica del broker…';

  @override
  String get setupManualEntry => 'Inserisci i dati a mano';

  @override
  String get setupScanningTitle => 'Ricerca di una connessione…';

  @override
  String get setupScanningHint =>
      'Tieni questo dispositivo sulla stessa rete locale dell\'host di Zigbee2MQTT.';

  @override
  String get setupCandidateFound => 'Possibile connessione trovata';

  @override
  String get setupNoCandidatesTitle => 'Nessuna connessione trovata';

  @override
  String get setupNoCandidatesBody => 'Dove gira Zigbee2MQTT?';

  @override
  String get setupGuideHa =>
      'Home Assistant: verifica che le applicazioni Mosquitto broker e Zigbee2MQTT siano installate e in esecuzione (Impostazioni › Applicazioni).';

  @override
  String get setupGuidePi =>
      'Raspberry Pi / Linux: controlla che il broker (es. Mosquitto) e il servizio Zigbee2MQTT siano in esecuzione e che la porta 1883 sia raggiungibile.';

  @override
  String get setupGuideSmlight =>
      'SMLIGHT / SMHUB: apri l\'interfaccia web del dispositivo, vai in Settings > MQTT, attiva Allow External così il telefono può raggiungere il broker, e controlla che Zigbee2MQTT risulti in esecuzione.';

  @override
  String get setupTryAgain => 'Riprova';

  @override
  String get reminderButton => 'Ricordamelo domani';

  @override
  String get reminderSet => 'Te lo ricorderemo domani, su questo telefono.';

  @override
  String get reminderNoPermission =>
      'Le notifiche di ZigDash sono disattivate, quindi niente promemoria. Puoi attivarle nelle impostazioni di Android.';

  @override
  String get reminderChannel => 'Promemoria configurazione';

  @override
  String get reminderTitle => 'Completa la configurazione di ZigDash';

  @override
  String get reminderBody =>
      'A casa sul tuo Wi-Fi? Tocca per riprovare: ci vuole circa un minuto.';

  @override
  String get setupWelcomeNoZ2m => 'Non hai ancora Zigbee2MQTT?';

  @override
  String get setupWelcomeDemo => 'Prova la casa demo';

  @override
  String get setupWelcomeHubs => 'Quale hub scegliere';

  @override
  String get haConnectTitle => 'Connetti tramite Home Assistant';

  @override
  String get haConnectIntro =>
      'Accedi una volta con Home Assistant e ZigDash parla con Zigbee2MQTT attraverso di esso: a casa o fuori, senza impostazioni del broker.';

  @override
  String get haNoneTitle =>
      'ZigDash non ha trovato Home Assistant da questo telefono';

  @override
  String get haNoneOffWifi =>
      'Questo telefono non è sul Wi-Fi. Collegati al Wi-Fi di casa e tocca Cerca di nuovo, oppure usa l\'indirizzo con cui apri Home Assistant da fuori.';

  @override
  String get haNoneOnWifi =>
      'Potrebbe essere su un\'altra rete, oppure lo apri da fuori (Nabu Casa, DuckDNS, il tuo dominio).';

  @override
  String get haNoneGetAddress => 'Prendi il suo indirizzo da Home Assistant:';

  @override
  String get haNoneOpenApp => 'Apri l\'app Home Assistant';

  @override
  String get haNoneAppStep1 =>
      'Nell\'app, apri Impostazioni › App complementare.';

  @override
  String get haNoneAppStep2Share =>
      'Tocca il tuo server, poi l\'icona di condivisione in alto, e scegli ZigDash.';

  @override
  String get haNoneAppStep2Copy =>
      'Tocca il tuo server, poi l\'icona di condivisione in alto, e Copia link. Torna qui e tocca Incolla.';

  @override
  String get haNoneBrowserShare =>
      'Apri Home Assistant nel browser che usi per esso, poi Condividi › ZigDash.';

  @override
  String get haNoneBrowserCopy =>
      'Apri Home Assistant nel browser che usi per esso, copia l\'indirizzo dalla barra degli indirizzi, torna qui e tocca Incolla.';

  @override
  String get haNoneTypeLabel => 'Oppure scrivi l\'indirizzo';

  @override
  String get haNoneLookAgain => 'Cerca di nuovo';

  @override
  String get haNoneAssistant => 'Non sei sicuro? Chiedi all\'assistente';

  @override
  String get haConnectAddressHelp =>
      'L\'indirizzo con cui apri Home Assistant: 192.168.1.20:8123, oppure un indirizzo remoto come quello di Nabu Casa o Cloudflare';

  @override
  String get haConnectSignInHelp =>
      'L\'accesso di Home Assistant si apre nel tuo browser. ZigDash non vede mai la tua password.';

  @override
  String get haConnectKeeps =>
      'ZigDash conserva questo accesso sul tuo telefono e agisce come te in Home Assistant, solo per MQTT. Puoi terminarlo in qualsiasi momento in Home Assistant, in Profilo › Sicurezza.';

  @override
  String get haConnectTokenHelp =>
      'In Home Assistant apri il tuo profilo, poi Sicurezza › Token di accesso a lunga durata › Crea token. Copialo e incollalo qui. ZigDash lo conserva su questo telefono per connettersi; eliminalo in Home Assistant quando vuoi terminare.';

  @override
  String get haConnectWithToken => 'Connetti con token';

  @override
  String get haConnectChecking => 'Controllo di Home Assistant…';

  @override
  String get setupStillChecking =>
      'Verifica in corso. Può richiedere fino a 30 secondi.';

  @override
  String get aiHelpTitle => 'Bloccato? Chiedi al tuo assistente IA';

  @override
  String get aiHelpBody =>
      'ZigDash riassume ciò che ha trovato per ChatGPT, Claude, Gemini o qualsiasi app di IA, senza password né indirizzi. Lo vedi prima di condividerlo.';

  @override
  String get aiHelpButton => 'Chiedi a un\'IA';

  @override
  String get aiHelpPreviewTitle => 'Cosa verrà condiviso';

  @override
  String get aiHelpShare => 'Condividi con un\'app di IA';

  @override
  String get aiHelpCopied => 'Copiato. Incollalo in qualsiasi chat di IA.';

  @override
  String get haConnectWhereAddress =>
      'Non sai qual è? Nell\'app Home Assistant apri Impostazioni › App companion e tocca il tuo server: l\'indirizzo è lì. Sul computer, è quello che il browser mostra con Home Assistant aperto.';

  @override
  String get haFindLooking => 'Ricerca di Home Assistant su questa rete…';

  @override
  String get haFindSeveral =>
      'Trovato più di un Home Assistant. Tocca quello da usare:';

  @override
  String get haFindNone =>
      'Questo telefono non vede Home Assistant su questa rete Wi-Fi. Usa l\'indirizzo che apre la tua app Home Assistant: spesso uno remoto, come https://abcd1234.ui.nabu.casa o https://casamia.duckdns.org.';

  @override
  String get haPaste => 'Incolla';

  @override
  String get haPasteNothing => 'Nessun indirizzo in quello che hai copiato.';

  @override
  String get haSharedNote =>
      'Questo è l\'indirizzo che hai condiviso. Accedi per connetterti.';

  @override
  String get haShareNothing =>
      'Non conteneva un indirizzo. Nell\'app Home Assistant apri Impostazioni › App companion, tocca il tuo server e poi l\'icona di condivisione in alto.';

  @override
  String get haLinkNote =>
      'Questo è l\'indirizzo del tuo link. Accedi per collegarti.';

  @override
  String get haLinkReferrerNote =>
      'Questo è l\'indirizzo del link che hai aperto prima di installare ZigDash. Accedi per collegarti.';

  @override
  String get haLinkNothing =>
      'Quel link non conteneva un indirizzo di Home Assistant. Creane uno nuovo su zigdash.app/connect.';

  @override
  String get haNoneComputer => 'Usa un computer';

  @override
  String get haComputerTitle => 'Usa un computer';

  @override
  String get haComputerBody =>
      'Su un computer con Home Assistant aperto, vai a questa pagina e incolla lì l\'indirizzo di Home Assistant. Poi scansiona il codice con la fotocamera di questo telefono.';

  @override
  String get haComputerCopy => 'Copia link';

  @override
  String get setupLinkPending =>
      'Il tuo link ha portato un indirizzo di Home Assistant. Tocca Home Assistant per usarlo.';

  @override
  String get setupLinkPendingNothing =>
      'Il tuo link non conteneva un indirizzo di Home Assistant. Creane uno nuovo su zigdash.app/connect.';

  @override
  String get haHandoverShare =>
      'Il modo più rapido: nell\'app Home Assistant apri Impostazioni › App companion, tocca il tuo server, poi l\'icona di condivisione in alto, e scegli ZigDash. Da un browser, condividi la pagina con ZigDash.';

  @override
  String get haHandoverCopy =>
      'Il modo più rapido: nell\'app Home Assistant apri Impostazioni › App companion, tocca il tuo server, poi l\'icona di condivisione in alto e Copia link. Torna qui e tocca Incolla.';

  @override
  String haConnectOtherNetwork(String network) {
    return 'Quell\'indirizzo è su una rete diversa da quella di questo telefono, che è su $network. Usa l\'indirizzo che apre la tua app Home Assistant, spesso uno remoto, oppure collega il telefono alla rete di Home Assistant.';
  }

  @override
  String get haConnectLocalNameUnreachable =>
      'Questo telefono non ha trovato quel nome: Android spesso non apre i nomi .local. Digita l\'indirizzo IP di Home Assistant (come 192.168.1.20:8123) o il suo indirizzo remoto.';

  @override
  String get haConnectRemoteUnreachable =>
      'Non ha risposto nulla a quell\'indirizzo remoto. Aprilo nel browser di questo telefono per controllare che funzioni, e copialo esattamente come lo mostra la tua app Home Assistant.';

  @override
  String get setupNoWifiHa => 'Usi Home Assistant? Accedi';

  @override
  String get haConnectNotAdmin =>
      'Il tuo utente Home Assistant non è amministratore. ZigDash ne ha bisogno per l\'MQTT di Home Assistant. Accedi come amministratore, oppure incolla un token creato da un amministratore.';

  @override
  String get haConnectNoMqtt =>
      'Questo Home Assistant non ha l\'integrazione MQTT. Serve anche a Zigbee2MQTT: in Home Assistant aggiungi l\'applicazione Mosquitto broker (Impostazioni › Applicazioni) e l\'integrazione MQTT, poi riprova.';

  @override
  String haConnectZhaFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivi',
      one: '1 dispositivo',
    );
    return 'Il tuo Zigbee funziona in ZHA, lo Zigbee integrato di Home Assistant ($_temp0). ZigDash funziona con Zigbee2MQTT, quindi non può mostrarli. Passare a Zigbee2MQTT significa associare di nuovo i dispositivi; la guida mostra due modi.';
  }

  @override
  String get haConnectZhaMove => 'Passare da ZHA';

  @override
  String get haConnectNoMqttNoApps =>
      'Questo Home Assistant non ha l\'integrazione MQTT né app (funziona come container), quindi Mosquitto e Zigbee2MQTT girano come container propri accanto a esso. Se girano già, collega ZigDash direttamente a Mosquitto. Oppure aggiungi l\'integrazione MQTT in Home Assistant e riprova.';

  @override
  String get haConnectNoAppsGuide => 'Come collegarsi';

  @override
  String get zhaMoveBody =>
      'ZigDash funziona con Zigbee2MQTT. Passare significa associare di nuovo i dispositivi. Home Assistant può continuare a usarli dopo che aggiungi la sua integrazione MQTT.';

  @override
  String get zhaMoveWaySecond =>
      'Secondo adattatore: stanza per stanza, ZHA continua a funzionare';

  @override
  String get zhaMoveWaySame => 'Stesso adattatore: gratis, tutto in una volta';

  @override
  String get zhaMoveReadSteps => 'Leggi i passaggi';

  @override
  String get zhaMoveImMoving => 'Sto passando';

  @override
  String get zhaMoveNotNow => 'Non ora';

  @override
  String get zhaMovingNoted =>
      'Fatto. Quando Zigbee2MQTT è attivo, apri la configurazione: ZigDash lo trova e ti propone nomi e stanze da Home Assistant.';

  @override
  String get setupMovingTitle => 'Collegati al tuo nuovo Zigbee2MQTT';

  @override
  String get setupMovingBody =>
      'Stai lasciando ZHA? Quando Zigbee2MQTT è attivo, ZigDash lo cerca nella tua rete.';

  @override
  String get haConnectSignInFailed =>
      'L\'accesso non è stato completato. Riprova, oppure usa un token a lunga durata.';

  @override
  String get setupHaShortcut =>
      'Zigbee2MQTT gira in Home Assistant? Salta il broker e il suo login: accedi con il tuo account amministratore di Home Assistant. Funziona da qualsiasi rete.';

  @override
  String get haConnectButton => 'Connetti tramite Home Assistant';

  @override
  String get haConnectManualLink =>
      'Usi Home Assistant? Connettiti tramite esso';

  @override
  String get haConnectEmptyNote =>
      'Questo telefono non raggiunge il broker? Home Assistant può portare la connessione per te.';

  @override
  String get haHomeConnected => 'Connesso tramite Home Assistant';

  @override
  String get haHomeChange =>
      'Se l\'accesso smette di funzionare, su un nuovo telefono o dopo aver rimosso il token in Home Assistant, accedi di nuovo qui. Puoi anche terminarlo in Home Assistant, in Profilo › Sicurezza.';

  @override
  String get haHomeSignInAgain => 'Accedi di nuovo';

  @override
  String get haHomeRemote => 'Indirizzo remoto di Home Assistant (facoltativo)';

  @override
  String get setupAuthTitle => 'Questo broker richiede un login';

  @override
  String setupAuthBody(Object host) {
    return 'Inserisci nome utente e password MQTT per $host.';
  }

  @override
  String get setupAuthRejectedBody =>
      'Nome utente o password rifiutati. Controllali e riprova.';

  @override
  String get setupAuthRejectedZ2m =>
      'Zigbee2MQTT accede già a questo broker: la sua pagina web mostra il nome utente in Settings › MQTT. Usa quell\'utente e la sua password.';

  @override
  String get setupAuthWhich =>
      'Questo è il login MQTT, non la password della pagina web del tuo hub.';

  @override
  String get setupAuthHintHa =>
      'Home Assistant: usa un utente di Home Assistant. Quasi tutti ne creano uno solo per MQTT in Impostazioni › Persone › Utenti, e l\'applicazione Mosquitto broker lo accetta.';

  @override
  String get setupAuthHintPi =>
      'Raspberry Pi o Docker: utente e password dal file delle password di Mosquitto, gli stessi che trovi nel configuration.yaml di Zigbee2MQTT sotto mqtt.';

  @override
  String get setupAuthHintSmlight =>
      'SMLIGHT: il login mostrato nella pagina web dell\'hub in Settings › MQTT. Oppure attiva lì Allow Anonymous e salva: così non serve alcun login.';

  @override
  String get setupVerifyingTitle => 'Verifica della connessione…';

  @override
  String get setupReviewTitle => 'I tuoi dispositivi';

  @override
  String setupReviewSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Trovati $count dispositivi.',
      one: 'Trovato 1 dispositivo.',
    );
    return '$_temp0 Scegli cosa mettere nella tua prima dashboard.';
  }

  @override
  String get setupReviewLastStep =>
      'Ultimo passo: spunta i dispositivi che vuoi, poi tocca Crea dashboard in basso.';

  @override
  String get setupLeaveTitle => 'Creare la dashboard?';

  @override
  String get setupLeaveBody =>
      'I tuoi dispositivi sono stati trovati. Crea la dashboard ora, oppure ricomincia la configurazione e perdi questo elenco.';

  @override
  String get setupStartOver => 'Ricomincia';

  @override
  String setupCreateWithCount(Object count) {
    return 'Crea la dashboard con $count';
  }

  @override
  String get setupReviewNoneSelected =>
      'Non è ancora selezionato nulla. Seleziona i dispositivi che vuoi nella dashboard, oppure creala vuota e aggiungi i riquadri più tardi.';

  @override
  String get setupCreateEmpty => 'Crea una dashboard vuota';

  @override
  String get setupGroupOther => 'Altri dispositivi';

  @override
  String get setupGroupUnsupported => 'Dispositivi non supportati';

  @override
  String get setupCreatingTitle => 'Creazione della dashboard…';

  @override
  String get setupReadyTitle => 'La tua dashboard è pronta';

  @override
  String setupReadyBody(Object count) {
    return '$count controlli creati.';
  }

  @override
  String get setupOpenDashboard => 'Apri la dashboard';

  @override
  String get setupErrUnreachableTitle =>
      'Impossibile raggiungere questo indirizzo';

  @override
  String get setupErrUnreachableBody =>
      'Questo dispositivo e l\'host di Zigbee2MQTT non riescono a comunicare. Controlla che siano sulla stessa rete locale.';

  @override
  String get setupErrUnreachableAction => 'Riprova';

  @override
  String get setupErrPortClosedTitle => 'Nessuna risposta su questa porta';

  @override
  String get setupErrPortClosedBody =>
      'L\'host è raggiungibile, ma nessun broker MQTT ha risposto. Controlla che il broker sia in esecuzione e che la porta sia giusta.';

  @override
  String get setupErrPortClosedAction => 'Riprova';

  @override
  String get setupErrAuthRequiredTitle => 'Login richiesto';

  @override
  String get setupErrAuthRequiredBody =>
      'Questo broker richiede nome utente e password.';

  @override
  String get setupErrAuthRequiredAction => 'Inserisci login';

  @override
  String get setupErrAuthRejectedTitle => 'Login rifiutato';

  @override
  String get setupErrAuthRejectedBody =>
      'Il broker ha rifiutato queste credenziali.';

  @override
  String get setupErrAuthRejectedAction => 'Riprova';

  @override
  String get setupErrNotZ2mTitle => 'Qui non c\'è Zigbee2MQTT';

  @override
  String get setupErrNotZ2mBody =>
      'Qui risponde un broker MQTT, ma non sono stati trovati topic di Zigbee2MQTT. Potrebbe essere un altro broker.';

  @override
  String get setupErrNotZ2mAction => 'Scegline un altro';

  @override
  String get setupErrNoDevicesBody =>
      'Zigbee2MQTT è in esecuzione e non ha ancora dispositivi. Abbina il primo qui.';

  @override
  String get setupErrNoDevicesAction => 'Controlla di nuovo';

  @override
  String get setupErrZ2mStoppedTitle => 'Zigbee2MQTT è fermo';

  @override
  String get setupErrZ2mStoppedBody =>
      'Il tuo broker MQTT risponde, ma Zigbee2MQTT non è in esecuzione. Avvia Zigbee2MQTT e riprova.';

  @override
  String get setupErrListMissingTitle =>
      'Zigbee2MQTT non ha inviato l\'elenco dei dispositivi';

  @override
  String get setupErrListMissingBody =>
      'Zigbee2MQTT risponde, ma l\'elenco dei dispositivi non è arrivato. Succede di solito dopo il riavvio del broker MQTT: prima della 2.14.2, Zigbee2MQTT invia di nuovo l\'elenco solo quando si riavvia. Riavvia Zigbee2MQTT (o aggiornalo), poi riprova.';

  @override
  String get setupErrListMissingAction => 'Riprova';

  @override
  String get setupErrHaNoZ2mTitle =>
      'Nessun Zigbee2MQTT in questo Home Assistant';

  @override
  String get setupErrHaNoZ2mBody =>
      'Hai effettuato l\'accesso a Home Assistant, ma Zigbee2MQTT non invia nulla sul suo MQTT. Se i tuoi dispositivi Zigbee sono in ZHA (lo Zigbee integrato di Home Assistant), ZigDash non può vederli: funziona con Zigbee2MQTT. Se usi l\'applicazione Zigbee2MQTT, aprila in Impostazioni › Applicazioni, verifica che sia avviata, poi riprova.';

  @override
  String get setupErrHaNoZ2mAction => 'Riprova';

  @override
  String get setupErrScanFailedTitle => 'Nessuna rete locale';

  @override
  String get setupErrScanFailedBody =>
      'Impossibile determinare la rete locale di questo dispositivo. Connettiti al Wi-Fi e riprova.';

  @override
  String get setupErrScanFailedAction => 'Riprova';

  @override
  String get setupNoWifiTitle => 'Il tuo telefono non è sul Wi-Fi';

  @override
  String get setupNoWifiMobileData =>
      'Sta usando i dati mobili, quindi non vede i dispositivi di casa. Attiva il Wi-Fi e collegati alla rete di casa: la configurazione ripartirà da sola.';

  @override
  String get setupNoWifiOffline =>
      'Il tuo telefono non ha connessione di rete. Attiva il Wi-Fi e collegati alla rete di casa: la configurazione ripartirà da sola.';

  @override
  String get setupNoWifiUnknown =>
      'ZigDash non trova l\'indirizzo Wi-Fi del tuo telefono. Controlla che il Wi-Fi sia attivo e collegato alla rete di casa: la configurazione ripartirà da sola. Usi una VPN o sei fuori casa? Inserisci i dati a mano.';

  @override
  String get setupOpenWifiSettings => 'Apri impostazioni Wi-Fi';

  @override
  String get setupWaitingForWifi => 'In attesa del Wi-Fi…';

  @override
  String get setupErrSaveFailedTitle => 'Impossibile salvare';

  @override
  String get setupErrSaveFailedBody =>
      'Salvataggio della configurazione non riuscito. Niente è stato salvato a metà: puoi riprovare tranquillamente.';

  @override
  String get setupErrSaveFailedAction => 'Riprova';

  @override
  String get setupErrUnknownTitle => 'Qualcosa è andato storto';

  @override
  String get setupErrUnknownBody => 'Si è verificato un errore imprevisto.';

  @override
  String get setupErrUnknownAction => 'Riprova';

  @override
  String get setupErrLoginNoAnswerTitle => 'Il broker non ha risposto al login';

  @override
  String get setupErrLoginNoAnswerBody =>
      'Il broker è stato trovato, ma non ha risposto in tempo a nome utente e password. L\'applicazione Mosquitto broker di Home Assistant verifica gli accessi con Home Assistant, e su un Raspberry Pi può volerci qualche secondo. Riprova e verifica che questo utente esista in Home Assistant. Su un hub SMLIGHT, attiva invece Allow Anonymous in Settings › MQTT e non servirà alcun login.';

  @override
  String get setupErrLoginNoAnswerAction => 'Riprova';

  @override
  String get setupErrTlsUntrustedTitle =>
      'Il tuo telefono non si fida del certificato di questo broker';

  @override
  String get setupErrTlsFailedTitle => 'Connessione cifrata non riuscita';

  @override
  String get setupErrTlsAction => 'Modifica impostazioni';

  @override
  String get setupNoZ2mTitle =>
      'Il tuo broker funziona, ma Zigbee2MQTT non pubblica qui';

  @override
  String setupNoZ2mBody(String base) {
    return 'Abbiamo ascoltato su $base/bridge e non abbiamo sentito nulla.';
  }

  @override
  String get setupBaseTopicQuestion => 'Usi un topic base diverso?';

  @override
  String get setupGuidesTitle => 'Configura Zigbee2MQTT';

  @override
  String get setupTryDemoMeanwhile => 'Intanto prova la demo';

  @override
  String get setupPlatformQuestion =>
      'Mentre cerchiamo: dove gira Zigbee2MQTT?';

  @override
  String get setupPlatformQuestionDone => 'Dove gira Zigbee2MQTT?';

  @override
  String get setupScanDoneTitle => 'Scegli una connessione';

  @override
  String get setupScanDoneHint =>
      'Ha risposto più di un broker. Scegli quello usato da Zigbee2MQTT.';

  @override
  String get setupPlatformHa => 'Home Assistant';

  @override
  String get setupPlatformSmlight => 'SMHUB';

  @override
  String get setupPlatformPi => 'Raspberry Pi o Docker';

  @override
  String get setupPlatformZha => 'ZHA, senza Zigbee2MQTT';

  @override
  String get setupZhaNote =>
      'ZigDash mostra i dispositivi di Zigbee2MQTT, quindi non vede i dispositivi di ZHA, lo Zigbee integrato di Home Assistant. Puoi provare la casa demo per vedere come funziona ZigDash.';

  @override
  String get setupPlatformNotSure => 'Non so';

  @override
  String setupScanProgress(int checked, int total) {
    return 'Controllati $checked indirizzi su $total';
  }

  @override
  String get setupScanHintHa =>
      'Ricerca di Home Assistant e del suo broker MQTT…';

  @override
  String get setupScanHintSmlight => 'Cerco il tuo SMHUB…';

  @override
  String get setupScanHintPi => 'Ricerca di un broker MQTT nella tua rete…';

  @override
  String setupHubSeenHa(String host) {
    return 'Home Assistant trovato su $host';
  }

  @override
  String setupHubSeenZ2m(String host) {
    return 'Zigbee2MQTT trovato su $host';
  }

  @override
  String setupHubSeenSmlight(String host) {
    return 'Hub SMLIGHT trovato su $host';
  }

  @override
  String get setupHubSeenHint => 'Sto ancora cercando il suo broker MQTT…';

  @override
  String get setupNoBrokerHaTitle =>
      'Home Assistant trovato, ma nessun broker MQTT';

  @override
  String setupNoBrokerHaBody(String host) {
    return 'Home Assistant è all\'indirizzo $host, ma nulla risponde sulla porta MQTT 1883. In Home Assistant apri Impostazioni › Applicazioni, installa e avvia l\'applicazione Mosquitto broker, poi riprova.';
  }

  @override
  String get setupNoBrokerHaZha =>
      'Usi lo Zigbee integrato di Home Assistant (ZHA) invece di Zigbee2MQTT? ZigDash funziona solo con Zigbee2MQTT, quindi non vede i dispositivi ZHA. La demo ti mostra cosa otterresti.';

  @override
  String get setupNoBrokerHaDocker =>
      'Nessuna voce Applicazioni nelle Impostazioni del tuo Home Assistant? Allora gira in Docker (Home Assistant Container), che non ha applicazioni: Mosquitto gira in un suo container. Inserisci qui sotto l\'indirizzo della macchina su cui gira.';

  @override
  String get setupVpnHint =>
      'C\'è una VPN attiva, e può nascondere la rete di casa alla scansione. Se sei a casa, disattiva la VPN e tocca Riprova. Oppure lasciala attiva e consenti l\'accesso alla rete locale (LAN) nelle impostazioni dell\'app VPN.';

  @override
  String get setupNoBrokerZ2mTitle =>
      'Zigbee2MQTT trovato, ma il suo broker non è raggiungibile';

  @override
  String setupNoBrokerZ2mBody(String host) {
    return 'Zigbee2MQTT è su $host, ma il suo broker MQTT non accetta connessioni dal tuo telefono. Mosquitto 2 ascolta solo sull\'hub stesso finché la sua configurazione non contiene \'listener 1883\' e \'allow_anonymous true\' (o un login). Riavvialo, poi riprova.';
  }

  @override
  String get setupNoBrokerSmlightTitle =>
      'Hub SMLIGHT trovato, ma MQTT è spento';

  @override
  String setupNoBrokerSmlightBody(String host) {
    return 'Il tuo hub è su $host, ma il suo broker MQTT non è raggiungibile. Nell\'interfaccia web dell\'hub apri Settings › MQTT, attiva Allow External e controlla che Zigbee2MQTT sia in esecuzione, poi riprova.';
  }

  @override
  String get setupZ2mAsking => 'Chiedo a Zigbee2MQTT dov\'è il suo broker…';

  @override
  String get setupZ2mLocalOnlyTitle =>
      'Il tuo broker accetta connessioni solo dalla sua macchina';

  @override
  String setupZ2mLocalOnlyBody(String server) {
    return 'Zigbee2MQTT usa $server, e da lì nessuno risponde al tuo telefono. Mosquitto 2 fa così di default. Aggiungi queste due righe a mosquitto.conf, riavvia Mosquitto, poi riprova:';
  }

  @override
  String get setupZ2mLocalOnlyNote =>
      'Preferisci un login all\'accesso libero? Usa un password_file al posto di allow_anonymous.';

  @override
  String get setupZ2mNameOnlyTitle =>
      'Zigbee2MQTT raggiunge il suo broker con un nome che il tuo telefono non può usare';

  @override
  String setupZ2mNameOnlyBody(String server, String name, int port) {
    return 'Zigbee2MQTT usa $server. \"$name\" è un nome che conosce solo la macchina di Zigbee2MQTT, un servizio Docker o un nome host. Scrivi invece l\'indirizzo IP della macchina del broker con la porta $port. Se il broker gira in un container, la sua porta deve anche essere pubblicata sulla macchina (ports: \"$port:$port\").';
  }

  @override
  String get setupZ2mTokenRequired =>
      'La pagina web di Zigbee2MQTT è protetta da un token, quindi l\'app non ha potuto leggere dove si trova il suo broker. Scrivi l\'indirizzo del broker da Zigbee2MQTT › Settings › MQTT.';

  @override
  String setupZ2mUnreachable(String server) {
    return 'Zigbee2MQTT usa il broker su $server, ma non ha risposto al tuo telefono. Controlla che il broker sia in esecuzione e che il telefono sia sulla stessa rete.';
  }

  @override
  String setupConnectTo(String host) {
    return 'Connetti a $host';
  }

  @override
  String get setupNotFoundHa =>
      'Nessun Home Assistant trovato in questa rete. Controlla che il telefono sia sullo stesso Wi-Fi di Home Assistant (non una rete ospiti), poi riprova. Se conosci il suo indirizzo, inseriscilo qui sotto.';

  @override
  String get setupNotFoundSmlight =>
      'Nessun hub SMLIGHT trovato in questa rete. Controlla che l\'hub sia acceso e che il telefono sia sullo stesso Wi-Fi, poi riprova. Se conosci il suo indirizzo, inseriscilo qui sotto.';

  @override
  String get setupNotFoundPi =>
      'Nessun broker MQTT trovato in questa rete. Controlla che Mosquitto sia in esecuzione e in ascolto sulla rete (porta 1883), e che il telefono sia sullo stesso Wi-Fi, poi riprova.';

  @override
  String get setupAddressQuestionHa => 'Da dove apri Home Assistant?';

  @override
  String get setupAddressQuestionSmlight =>
      'Qual è l\'indirizzo del tuo hub SMLIGHT?';

  @override
  String get setupAddressWhereSmlight =>
      'Apri la pagina web del tuo hub: smhub.local, oppure smhub.local:3000 sui primi hub. Nella Dashboard, il riquadro Network mostra l\'indirizzo accanto a IPv4. Scrivilo qui. Se la pagina non si apre, l\'app del router mostra l\'hub come SMHUB, con il suo IP.';

  @override
  String get setupAddressSlzbSmlight =>
      'Un SLZB-06, MR o UltimaX è solo la radio Zigbee e non ha un broker. Scrivi invece l\'indirizzo del computer su cui girano Zigbee2MQTT e Mosquitto.';

  @override
  String get setupAddressQuestionPi =>
      'Qual è l\'indirizzo della macchina su cui gira Mosquitto?';

  @override
  String get setupAddressQuestionAny =>
      'Qual è l\'indirizzo del tuo hub, o della macchina su cui gira Zigbee2MQTT?';

  @override
  String get setupAddressHint =>
      'Un indirizzo come 192.168.1.20, un nome o il link dal browser';

  @override
  String get setupAddressCheck => 'Controlla questo indirizzo';

  @override
  String setupAddressNothing(String host) {
    return 'Nessuna risposta da $host. Controlla l\'indirizzo e che il telefono sia sul suo stesso Wi-Fi.';
  }

  @override
  String setupAddressNotResolved(String host) {
    return 'Impossibile risolvere $host. I nomi che finiscono in .local spesso non funzionano su Android; prova invece con l\'indirizzo IP. Home Assistant lo mostra in Impostazioni › Sistema › Rete.';
  }

  @override
  String setupAddressNotResolvedHa(String host, String button) {
    return '$host non si trova da questo telefono; spesso Android non riesce a risolvere i nomi .local. Tocca $button qui sopra e usa l\'indirizzo con cui apri Home Assistant nel browser, oppure scrivi qui il suo indirizzo IP. Home Assistant lo mostra in Impostazioni › Sistema › Rete.';
  }

  @override
  String setupAddressNotLocal(String host) {
    return '$host non è nella rete di casa. Usa l\'indirizzo che funziona sul tuo Wi-Fi, non un link remoto come Nabu Casa o DuckDNS.';
  }

  @override
  String get setupAddressInvalid => 'Prima inserisci un indirizzo.';

  @override
  String get setupChoicesTitle => 'Quale di queste fa per te?';

  @override
  String get setupChoiceNoHub => 'Non ho ancora un hub';

  @override
  String get setupChoiceNoHubSub =>
      'Guarda i piccoli hub che fanno girare Zigbee2MQTT';

  @override
  String get setupChoiceHa => 'Uso Home Assistant';

  @override
  String get setupChoiceHaSub => 'Cercalo su homeassistant.local';

  @override
  String get setupChoiceHaNote =>
      'ZigDash si collega al broker MQTT di Home Assistant, l\'applicazione Mosquitto broker in Impostazioni › Applicazioni, e anche Zigbee2MQTT deve usarlo. Se homeassistant.local non viene trovato, inserisci qui sotto l\'indirizzo IP di Home Assistant. Lo trovi in Impostazioni › Sistema › Rete.';

  @override
  String get setupChoiceOther => 'Il mio hub è su un\'altra rete';

  @override
  String get setupChoiceOtherSub => 'Un Wi-Fi ospiti o un secondo router';

  @override
  String get setupChoiceOtherNote =>
      'Il telefono deve poter raggiungere l\'hub. Un Wi-Fi ospiti, o un secondo router con il suo Wi-Fi, li tiene separati. Collegati al Wi-Fi dell\'hub e tocca Riprova. Oppure inserisci qui sotto l\'indirizzo IP dell\'hub, o prova uno di questi nomi comuni:';

  @override
  String guidedHostYourPhone(String ip, String prefix) {
    return 'Il tuo telefono è $ip, quindi l\'hub di solito inizia con $prefix.';
  }

  @override
  String get guidedHostHa =>
      'Usi Home Assistant? L\'host è l\'indirizzo con cui apri Home Assistant, porta 1883.';

  @override
  String get demoBannerText => 'Sei in modalità demo';

  @override
  String get demoBannerAction => 'Collega la tua casa';

  @override
  String get deviceOn => 'Acceso';

  @override
  String get deviceOff => 'Spento';

  @override
  String get deviceOpen => 'Aperto';

  @override
  String get deviceClosed => 'Chiuso';

  @override
  String get deviceMotion => 'Movimento';

  @override
  String get deviceClear => 'Libero';

  @override
  String get deviceLeakDetected => 'Perdita rilevata';

  @override
  String get deviceSmokeDetected => 'Fumo rilevato';

  @override
  String get deviceGasDetected => 'Gas rilevato';

  @override
  String get deviceWaiting => 'In attesa del primo dato';

  @override
  String deviceEndpointsOnOff(int on, int off) {
    return '$on accesi · $off spenti';
  }

  @override
  String get deviceBrightness => 'Luminosità';

  @override
  String get deviceWhite => 'Bianco';

  @override
  String get deviceColor => 'Colore';

  @override
  String get deviceHue => 'Tonalità';

  @override
  String get devicePosition => 'Posizione';

  @override
  String get deviceControls => 'Controlli';

  @override
  String deviceBattery(int percent) {
    return 'Batteria $percent%';
  }

  @override
  String get deviceToggle => 'Accendi o spegni';

  @override
  String get deviceMore => 'Altro';

  @override
  String get sectionLights => 'Luci';

  @override
  String get sectionSwitchesCovers => 'Interruttori e tapparelle';

  @override
  String get sectionSensors => 'Sensori';

  @override
  String get sectionOther => 'Altro';

  @override
  String get homeFirstName => 'Casa mia';

  @override
  String homeNumberedName(int number) {
    return 'Casa $number';
  }

  @override
  String get dashAddTile => 'Aggiungi riquadro';

  @override
  String get addTileSearch => 'Cerca dispositivi';

  @override
  String get addTileNotOnDashboard => 'Non in una dashboard';

  @override
  String get addTileAllDevices => 'Tutti i dispositivi';

  @override
  String get addTileReading => 'Lettura';

  @override
  String get addTileReadingSubtitle =>
      'Un valore da un dispositivo o da un topic';

  @override
  String get readingShowAs => 'Mostra come';

  @override
  String get readingStyleValue => 'Valore';

  @override
  String get readingStyleGauge => 'Indicatore';

  @override
  String get gaugeBands => 'Fasce di colore';

  @override
  String get gaugeBandsHelper =>
      'Fino a tre. La fascia in cui cade il valore colora l\'arco.';

  @override
  String get gaugeBandFrom => 'Da';

  @override
  String get gaugeBandTo => 'A';

  @override
  String get gaugeBandAdd => 'Aggiungi fascia';

  @override
  String get gaugeBandRemove => 'Rimuovi fascia';

  @override
  String get gaugeToneNormal => 'Normale';

  @override
  String get gaugeToneGood => 'Buono';

  @override
  String get gaugeToneAttention => 'Attenzione';

  @override
  String get addTileCustom => 'Riquadro MQTT personalizzato';

  @override
  String get addTileCustomSubtitle =>
      'Qualsiasi tipo di riquadro, configurato per topic';

  @override
  String get addTileNoDevices =>
      'Nessun dispositivo da mostrare. Connettiti al broker, o abbina un dispositivo in Zigbee2MQTT.';

  @override
  String get addTileAdd => 'Aggiungi';

  @override
  String get addTileName => 'Nome';

  @override
  String addTileNameHint(String model) {
    return 'es. $model';
  }

  @override
  String get addTileSection => 'Sezione';

  @override
  String get addTileNoSection => 'Nessuna sezione';

  @override
  String get addTileSize => 'Dimensione';

  @override
  String get deviceClassColorLight => 'Luce colorata';

  @override
  String get deviceClassLight => 'Luce';

  @override
  String get deviceClassSwitch => 'Interruttore o presa';

  @override
  String get deviceClassCover => 'Tapparella';

  @override
  String get deviceClassLeak => 'Perdita o fumo';

  @override
  String get deviceClassContact => 'Contatto';

  @override
  String get deviceClassMotion => 'Movimento';

  @override
  String get deviceClassClimate => 'Sensore clima';

  @override
  String get deviceClassGeneric => 'Dispositivo';

  @override
  String get deviceNotResponding => 'Non risponde';

  @override
  String get homeAdd => 'Aggiungi una casa';

  @override
  String get homeManage => 'Gestisci case';

  @override
  String get homeSwitch => 'Cambia casa';

  @override
  String get navDevices => 'Dispositivi';

  @override
  String get navScenes => 'Scene';

  @override
  String get devicesNewDot => 'Nuovi dispositivi';

  @override
  String get editEditing => 'Modifica in corso';

  @override
  String get editDashboard => 'Dashboard';

  @override
  String get editDone => 'Fatto';

  @override
  String get editAddSection => 'Aggiungi sezione';

  @override
  String get editSectionName => 'Nome della sezione';

  @override
  String get editRenameSection => 'Rinomina sezione';

  @override
  String get editDeleteSection => 'Elimina sezione';

  @override
  String get editDeleteSectionBody => 'Cosa vuoi fare con i suoi riquadri?';

  @override
  String get editKeepTiles => 'Tieni i riquadri, rimuovi la sezione';

  @override
  String get editDeleteTiles => 'Elimina anche i riquadri';

  @override
  String get editMoveToSection => 'Sposta nella sezione';

  @override
  String get editEditTile => 'Modifica riquadro';

  @override
  String get editRemove => 'Rimuovi dalla dashboard';

  @override
  String get editRemoved => 'Riquadro rimosso';

  @override
  String get editUndo => 'Annulla';

  @override
  String get editReplaceWithDevice => 'Sostituisci con un riquadro dispositivo';

  @override
  String get editMoveEarlier => 'Sposta prima';

  @override
  String get editMoveLater => 'Sposta dopo';

  @override
  String editUnassigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivi non sono in nessuna dashboard',
      one: '1 dispositivo non è in nessuna dashboard',
    );
    return '$_temp0';
  }

  @override
  String get editTileActions => 'Opzioni riquadro';

  @override
  String get editSave => 'Salva';

  @override
  String get editCancel => 'Annulla';

  @override
  String get ageJustNow => 'Proprio ora';

  @override
  String ageMinutes(int n) {
    return '$n min fa';
  }

  @override
  String ageHours(int n) {
    return '$n h fa';
  }

  @override
  String get statusCantReach => 'Impossibile raggiungere il broker';

  @override
  String get statusWhy => 'Perché?';

  @override
  String get statusWhyTitle => 'Il tuo broker non risponde';

  @override
  String get statusWhyBody =>
      'ZigDash continua a riprovare da solo. Finché non torna, i riquadri mostrano gli ultimi valori noti, attenuati, con la loro età. Controlla che il broker sia acceso e che questo telefono sia sulla stessa rete, oppure prova la connessione nelle sue impostazioni.';

  @override
  String get statusSettings => 'Impostazioni di connessione';

  @override
  String get deviceAddToDashboard => 'Aggiungi a una dashboard';

  @override
  String get deviceDismiss => 'Ignora';

  @override
  String get devicesFilterAll => 'Tutti';

  @override
  String devicesFilterAttention(int count) {
    return 'Da controllare · $count';
  }

  @override
  String devicesFilterUnassigned(int count) {
    return 'Non in una dashboard · $count';
  }

  @override
  String get devicesNoMatch => 'Nessun dispositivo corrisponde';

  @override
  String get deviceBatteryLow => 'Batteria scarica';

  @override
  String get deviceLinkWeak => 'Debole';

  @override
  String get deviceUnsupported => 'Non supportato da Zigbee2MQTT';

  @override
  String get deviceInterviewFailed => 'L\'abbinamento non è terminato';

  @override
  String get deviceNoReport => 'Ancora nessun dato';

  @override
  String get devicesAvailabilityOff =>
      'La disponibilità di Zigbee2MQTT è disattivata, quindi i dispositivi offline risultano come Non risponde.';

  @override
  String get devicesAvailabilityHow => 'Come attivarla';

  @override
  String get devicesDotBattery => 'Batteria scarica';

  @override
  String get deviceDetails => 'Dettagli dispositivo';

  @override
  String get deviceGone => 'Questo dispositivo non è più in Zigbee2MQTT.';

  @override
  String get deviceControlTitle => 'Controllo';

  @override
  String get deviceReadingsTitle => 'Letture';

  @override
  String get deviceHealthTitle => 'Stato di salute';

  @override
  String get deviceOnDashboards => 'Nelle dashboard';

  @override
  String get deviceUnsupportedBody =>
      'Zigbee2MQTT non supporta ancora questo dispositivo, quindi non c\'è niente da controllare.';

  @override
  String get deviceAddReadingTile => 'Aggiungi come riquadro di lettura';

  @override
  String get deviceAddReadingTo => 'A quale dashboard aggiungerlo?';

  @override
  String deviceAddedTo(Object dashboard) {
    return 'Aggiunto a $dashboard';
  }

  @override
  String get deviceLinkQuality => 'Qualità del collegamento';

  @override
  String get deviceLinkGood => 'Buona';

  @override
  String get devicePowerSource => 'Alimentazione';

  @override
  String get devicePowerBattery => 'Batteria';

  @override
  String get devicePowerMains => 'Rete elettrica';

  @override
  String get deviceLastHeard => 'Ultimo contatto';

  @override
  String get deviceAvailability => 'Disponibilità';

  @override
  String get deviceAvailabilityOff => 'Disattivata in Zigbee2MQTT';

  @override
  String get settingsPrivacy => 'Informativa sulla privacy';

  @override
  String get settingsPrivacySubtitle =>
      'Nessuna telemetria. Tutto resta su questo telefono.';

  @override
  String get homeCurrent => 'Casa attuale';

  @override
  String get homeConnection => 'Connessione';

  @override
  String get homeSwitchTo => 'Passa a questa casa';

  @override
  String get homeDelete => 'Elimina casa';

  @override
  String get devicesSelect => 'Seleziona un dispositivo';

  @override
  String get scenesSelect => 'Seleziona una scena da modificare';

  @override
  String get panelFormTopic => 'Topic';

  @override
  String get panelFormPickDevice => 'Scegli un dispositivo';

  @override
  String get panelFormStateTopic => 'Topic di stato';

  @override
  String get panelFormCommandTopic => 'Topic di comando';

  @override
  String get panelFormCommandTopicDerived =>
      'Compilato dal topic di stato finché non lo cambi.';

  @override
  String panelFormLinkedTo(Object device) {
    return 'Collegato a $device';
  }

  @override
  String get panelFormOpenDevice => 'Apri dispositivo';

  @override
  String get panelFormUnlink => 'Scollega';

  @override
  String get panelFormValueChoices => 'Valori da questo dispositivo';

  @override
  String get panelFormAdvanced => 'Avanzate';

  @override
  String get panelFormAdvancedSubtitle => 'Prefisso alternativo, QoS, retain';

  @override
  String get panelFormStateTopicHelper =>
      'Vuoto = il prefisso stesso (lo stato di un dispositivo Zigbee2MQTT).';

  @override
  String get dashWallDisplay => 'Schermo a parete';

  @override
  String get analyticsSetupCheckbox =>
      'Condividi dati di utilizzo anonimi per migliorare la configurazione';

  @override
  String get analyticsWhatsShared => 'Cosa viene condiviso';

  @override
  String get analyticsCardTitle => 'Ci aiuti a migliorare ZigDash?';

  @override
  String get analyticsCardBody =>
      'Condividi dati di utilizzo anonimi: quali passaggi della configurazione falliscono e quali funzioni vengono usate. Mai i tuoi dispositivi, topic o broker.';

  @override
  String get analyticsShare => 'Condividi';

  @override
  String get analyticsNoThanks => 'No, grazie';

  @override
  String get settingsAnalytics => 'Condividi dati di utilizzo anonimi';

  @override
  String get settingsAnalyticsSubtitle =>
      'Passaggi della configurazione e funzioni usate. Mai i tuoi dispositivi, topic o broker.';

  @override
  String get settingsPrivacySubtitleOptIn =>
      'Dati di utilizzo anonimi. Disattivali con l\'interruttore qui sopra.';

  @override
  String get dashDefaultName => 'Casa';

  @override
  String get dashExportSaveFile => 'Salva file';

  @override
  String get dashExportSaved => 'Backup salvato';

  @override
  String get dashImportChooseFile => 'Scegli file';

  @override
  String get dashImportFileUnreadable => 'Impossibile leggere quel file';

  @override
  String get getHelpTitle => 'Ottieni aiuto';

  @override
  String get getHelpTryFirst => 'Prova prima questi';

  @override
  String get getHelpPromise =>
      'Ancora bloccato? Di solito rispondo entro 3 giorni, in inglese o ebraico. Non ti chiederò mai le tue password.';

  @override
  String get getHelpIncluded => 'Cosa è incluso';

  @override
  String get getHelpContact => 'Contatta l\'assistenza';

  @override
  String get getHelpCopy => 'Copia i dettagli';

  @override
  String get getHelpCopied => 'Dettagli copiati';

  @override
  String get getHelpLink => 'Ancora bloccato? Ottieni aiuto';

  @override
  String get getHelpEmailSubject => 'ZigDash: aiuto per farlo funzionare';

  @override
  String get getHelpEmailPrompt =>
      'Cosa stavi cercando di fare, e cos\'è successo?';

  @override
  String get settingsHelpSupport => 'Aiuto e assistenza';

  @override
  String get settingsGetHelp => 'Ottieni aiuto';

  @override
  String get settingsGetHelpSubtitle =>
      'Non riesci a farlo funzionare? Prima i consigli, poi il contatto';

  @override
  String get getHelpWarm => 'Non trovato nulla? Tranquillo, ti aiuto io';

  @override
  String get getHelpAskRunning =>
      'Zigbee2MQTT è in funzione adesso da qualche parte in casa tua?';

  @override
  String get getHelpEmailHint => 'La tua email, se vuoi una risposta';

  @override
  String get getHelpSend => 'Invia';

  @override
  String get getHelpSending => 'Invio…';

  @override
  String get getHelpSent =>
      'Inviato. Di solito rispondo entro 3 giorni se hai lasciato un\'email.';

  @override
  String get getHelpSendFailed => 'Invio non riuscito. Condividi invece';

  @override
  String get getHelpSendFailedNote =>
      'Riprova tra un\'ora, oppure condividi i dettagli in altro modo.';

  @override
  String get getHelpTooLarge => 'Troppo lungo da inviare. Condividilo.';

  @override
  String get getHelpRetry => 'Riprova a inviare';

  @override
  String get getHelpShare => 'Condividi dettagli';

  @override
  String get haConnectLooking => 'Ricerca di Home Assistant…';

  @override
  String get assistantTitle => 'Assistente ZigDash';

  @override
  String get assistantNotice =>
      'Questa risposta arriva da un servizio IA che vede i tuoi dettagli di supporto. Non ha mai bisogno di password o indirizzi.';

  @override
  String get assistantPrivacy => 'Privacy';

  @override
  String assistantOpeningScan(Object network, Object hosts, Object brokers) {
    return 'La ricerca su $network ha provato $hosts indirizzi e trovato $brokers broker.';
  }

  @override
  String get assistantOpeningRunningYes =>
      'Hai detto che Zigbee2MQTT è in funzione. Troviamolo.';

  @override
  String get assistantOpeningRunningNotSure =>
      'Non eri sicuro che Zigbee2MQTT fosse in funzione. Scopriamolo.';

  @override
  String get assistantOpeningGeneric =>
      'Dimmi cosa stavi cercando di fare e ti aiuto a connetterti.';

  @override
  String get assistantHomeOpeningGeneric => 'Con cosa ti posso aiutare?';

  @override
  String get assistantThinking => 'Sto pensando…';

  @override
  String get assistantResting =>
      'L\'assistente è in pausa. Una persona resta raggiungibile qui sotto.';

  @override
  String get assistantRefused =>
      'L\'assistente non può rispondere a questo. Una persona sì, qui sotto.';

  @override
  String get assistantFailed =>
      'Impossibile raggiungere l\'assistente. Controlla la connessione o chiedi a una persona qui sotto.';

  @override
  String get assistantRetry => 'Riprova';

  @override
  String get assistantTruncated =>
      'Risposta interrotta. Chiedimi di continuare.';

  @override
  String get assistantReplyHint => 'Chiedi o rispondi qui…';

  @override
  String get assistantTurnsUsed =>
      'La conversazione finisce qui. Una persona può proseguire.';

  @override
  String get assistantHelped => 'È stato utile?';

  @override
  String get assistantHelpedYes => 'Sì';

  @override
  String get assistantHelpedNo => 'No';

  @override
  String get assistantTalkToPerson => 'Parla con una persona';

  @override
  String assistantHomeOpening(String home, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivi rispondono',
      one: '1 dispositivo risponde',
      zero: 'nessun dispositivo risponde',
    );
    return '$home è connessa e $_temp0. Di cosa hai bisogno?';
  }

  @override
  String assistantHomeOpeningOffline(String home) {
    return 'ZigDash non raggiunge $home in questo momento. Di cosa hai bisogno?';
  }

  @override
  String get assistantChipDevice => 'Un dispositivo non risponde più';

  @override
  String get assistantChipTile => 'Aggiungere un riquadro';

  @override
  String get assistantChipAutomations => 'Automazioni';

  @override
  String get assistantChipUnreachable => 'Casa non raggiungibile';

  @override
  String get helpBubbleLabel => 'Serve aiuto?';

  @override
  String get helpBubbleHide => 'Nascondi';

  @override
  String get helpBubbleHideSheet => 'Nascondi questa bolla';

  @override
  String get helpBubbleHidden =>
      'Nascosta. La ritrovi in Impostazioni › Aiuto e assistenza.';

  @override
  String get settingsHelpBubble => 'Bolla di aiuto nella schermata iniziale';

  @override
  String get settingsHelpBubbleSubtitle =>
      'Chiedi all\'assistente da una dashboard';

  @override
  String get getHelpReportPrompt =>
      'Cosa c\'era di sbagliato nella risposta dell\'assistente?';

  @override
  String get demoBannerHelp => 'Ottieni aiuto';

  @override
  String get tipSameWifiTitle => 'Stesso Wi-Fi del tuo hub';

  @override
  String get tipSameWifiBody =>
      'Il telefono deve essere sulla stessa rete dell\'hub, non su una rete ospiti. Disattiva i dati mobili durante la configurazione.';

  @override
  String get tipBrokerRunningTitle => 'Il broker è in esecuzione';

  @override
  String get tipBrokerRunningBody =>
      'Home Assistant: l\'applicazione Mosquitto broker è avviata. Raspberry Pi: Mosquitto è in esecuzione. SMLIGHT: Settings › MQTT è attivo.';

  @override
  String get tipBrokerAcceptsTitle => 'Il broker accetta il tuo telefono';

  @override
  String get tipBrokerAcceptsBody =>
      'SMLIGHT: attiva Allow External. Mosquitto 2 accetta connessioni solo dall\'hub stesso finché non lo imposti per ascoltare sulla rete (porta 1883).';

  @override
  String get tipMeshTitle => 'Wi-Fi mesh o due router?';

  @override
  String get tipMeshBody =>
      'Se l\'hub è collegato a un secondo router, il telefono potrebbe non vederlo. Collega l\'hub al router principale, oppure connettiti con il suo indirizzo.';

  @override
  String get tipByAddressTitle => 'Connettiti con l\'indirizzo';

  @override
  String get tipByAddressBody =>
      'Trova l\'indirizzo dell\'hub nell\'app del router, poi tocca Inserisci i dati a mano.';

  @override
  String get tipSameNetworkTitle => 'Stessa rete';

  @override
  String get tipSameNetworkBody =>
      'Telefono e hub devono essere sullo stesso Wi-Fi. Disattiva i dati mobili.';

  @override
  String get tipAddressChangedTitle => 'L\'indirizzo è cambiato';

  @override
  String get tipAddressChangedBody =>
      'Gli hub possono ricevere un nuovo indirizzo dopo un riavvio. Controllalo nell\'app del router, e riservalo lì perché resti sempre lo stesso.';

  @override
  String get tipRightPortTitle => 'La porta giusta';

  @override
  String get tipRightPortBody =>
      'MQTT di solito è 1883 (8883 con TLS). 8080 o 80 è la pagina web dell\'hub, non MQTT.';

  @override
  String get tipStartBrokerTitle => 'Il broker è in esecuzione';

  @override
  String get tipStartBrokerBody =>
      'Avvia Mosquitto o l\'applicazione Mosquitto broker, poi riprova.';

  @override
  String get tipMosquitto2Title => 'Mosquitto 2';

  @override
  String get tipMosquitto2Body =>
      'Mosquitto 2 accetta connessioni solo dall\'hub stesso finché non lo imposti per ascoltare sulla rete (porta 1883).';

  @override
  String get tipMqttLoginTitle => 'Il login MQTT, non quello web';

  @override
  String get tipMqttLoginBody =>
      'La password della pagina web del tuo hub di solito non è quella di MQTT. Home Assistant: usa un utente di Home Assistant, o l\'accesso impostato nell\'applicazione Mosquitto broker.';

  @override
  String get tipSpacesTitle => 'Controlla gli spazi';

  @override
  String get tipSpacesBody =>
      'Copiando una password può aggiungersi uno spazio alla fine.';

  @override
  String get tipZ2mBrokerTitle => 'Zigbee2MQTT usa questo broker';

  @override
  String get tipZ2mBrokerBody =>
      'Nelle impostazioni di Zigbee2MQTT, controlla che il suo server MQTT sia proprio questo broker.';

  @override
  String get tipBaseTopicTitle => 'Topic base';

  @override
  String get tipBaseTopicBody =>
      'Se hai cambiato il topic base da \"zigbee2mqtt\", inseriscilo nella configurazione manuale.';

  @override
  String get tipPairFirstTitle => 'Prima abbina i dispositivi';

  @override
  String get tipPairFirstBody =>
      'Apri la pagina web di Zigbee2MQTT e abbina almeno un dispositivo, poi controlla di nuovo.';

  @override
  String get tipRestartZ2mTitle => 'Riavvia Zigbee2MQTT';

  @override
  String get tipRestartZ2mBody =>
      'Se i dispositivi sono abbinati ma non ne arriva nessuno, riavvia Zigbee2MQTT così pubblica l\'elenco dei dispositivi.';

  @override
  String get tipNumberAddressTitle => 'Usa l\'indirizzo numerico';

  @override
  String get tipNumberAddressBody =>
      'I nomi che finiscono in .local non funzionano su tutti i telefoni Android. Prova l\'indirizzo numerico dell\'hub, come 192.168.1.20.';

  @override
  String get tipPortProtocolTitle => 'Porta e protocollo';

  @override
  String get tipPortProtocolBody =>
      'Di solito si usa TCP sulla 1883. Scegli TLS o WebSocket solo se il tuo broker è configurato così.';

  @override
  String get tipManualLoginTitle => 'Login';

  @override
  String get tipManualLoginBody =>
      'Lascia vuoti nome utente e password se il tuo broker non li usa. Altrimenti usa il login MQTT, non quello web dell\'hub.';

  @override
  String get tipHubOnTitle => 'L\'hub è acceso?';

  @override
  String get tipHubOnBody =>
      'Un blackout o un aggiornamento potrebbe averlo riavviato. Dagli un minuto dopo che è tornato.';

  @override
  String get tipAwayTitle => 'Sei a casa?';

  @override
  String get tipAwayBody =>
      'Fuori casa, l\'app ha bisogno di un indirizzo remoto (per esempio Tailscale). Impostalo nelle impostazioni di connessione della casa.';

  @override
  String get tipTailscaleIpTitle => 'Usa l\'IP Tailscale, non il nome';

  @override
  String get tipTailscaleIpBody =>
      'I nomi che finiscono in .ts.net spesso non vengono risolti dentro le app. Apri l\'app Tailscale sul telefono e controlla che sia connessa, poi usa l\'indirizzo 100.x.y.z dell\'hub come Host remoto.';

  @override
  String get tipHomeAddressChangedTitle => 'L\'indirizzo è cambiato?';

  @override
  String get tipHomeAddressChangedBody =>
      'Dopo un riavvio del router l\'hub può ricevere un nuovo indirizzo. Riserva il suo indirizzo nell\'app del router, poi aggiorna la casa.';

  @override
  String get tipRestartZ2mButtonTitle => 'Riavvia Zigbee2MQTT';

  @override
  String get tipRestartZ2mButtonBody =>
      'Se il broker si è riavviato, l\'elenco dispositivi di Zigbee2MQTT sparisce finché Zigbee2MQTT non si riavvia. Usa il pulsante Riavvia Zigbee2MQTT nella scheda Dispositivi.';

  @override
  String get tipZ2mRunningTitle => 'Zigbee2MQTT è in esecuzione?';

  @override
  String get tipZ2mRunningBody =>
      'Apri la sua pagina web. Se non si carica, riavvialo sull\'hub.';

  @override
  String get tipCantConnectTitle => 'Non riesco a collegarmi al mio hub';

  @override
  String get tipCantConnectBody =>
      'Stesso Wi-Fi, broker in esecuzione, Allow External o Mosquitto in ascolto sulla rete, poi connettiti con l\'indirizzo.';

  @override
  String get tipDeviceWrongTitle =>
      'Un dispositivo si vede male o non risponde';

  @override
  String get tipDeviceWrongBody =>
      'Controllalo prima nella pagina web di Zigbee2MQTT. Se lì funziona, usa Segnala un problema.';

  @override
  String get tipHowDoITitle => 'Come faccio a…';

  @override
  String get tipHowDoIBody =>
      'Scene, Schermo a parete, programmi e backup sono in Aiuto e guida.';

  @override
  String get tipRenameHomeTitle => 'Rinomina una casa';

  @override
  String get tipRenameHomeBody =>
      'Una casa che ha per nome il suo indirizzo? Impostazioni › Case, tocca la casa, poi tocca Nome.';

  @override
  String get tipWhatYouNeedTitle => 'Cosa ti serve';

  @override
  String get tipWhatYouNeedBody =>
      'Un piccolo hub con Zigbee2MQTT e un broker MQTT (Mosquitto): un hub SMLIGHT, un Raspberry Pi o qualsiasi macchina Linux. Funziona anche Home Assistant, ma non è necessario.';

  @override
  String get tipSetupAtHomeTitle => 'Sullo stesso Wi-Fi';

  @override
  String get tipSetupAtHomeBody =>
      'Fai la configurazione a casa, con il telefono sullo stesso Wi-Fi dell\'hub.';

  @override
  String get tipFindSetupTitle => 'Poi';

  @override
  String get tipFindSetupBody =>
      'Esci dalla demo e tocca Trova la mia configurazione. ZigDash cerca il tuo hub da solo.';

  @override
  String getHelpNoEmailApp(Object email) {
    return 'Nessuna app email trovata. Copia i dettagli e scrivi a $email.';
  }

  @override
  String get shortcutWorking => 'in corso…';

  @override
  String get shortcutCantReach => 'Casa non raggiungibile';

  @override
  String get shortcutNotConfirmed => 'Non confermato';

  @override
  String get shortcutRemoved => 'Rimosso';

  @override
  String get shortcutSceneSent => 'Inviata';

  @override
  String get shortcutSceneConfirmed => 'Confermata';

  @override
  String get shortcutChooseDevice => 'Scegli un dispositivo';

  @override
  String get shortcutChooseScene => 'Scegli una scena';

  @override
  String get shortcutOpenAppFirstScene =>
      'Apri ZigDash e crea prima una scena.';

  @override
  String get shortcutChooseGroup => 'Scegli un gruppo';

  @override
  String get shortcutPickDevices => 'Scegli dispositivi…';

  @override
  String get shortcutGroupName => 'Nome del gruppo';

  @override
  String get shortcutGroupLimit => 'Fino a 5 dispositivi e 3 scene';

  @override
  String get shortcutAddTile => 'Aggiungi a Impostazioni rapide';

  @override
  String get shortcutAddShortcut => 'Aggiungi scorciatoia';

  @override
  String get shortcutAddToHome => 'Aggiungi alla schermata Home';

  @override
  String get shortcutWidgetHowToTitle => 'Aggiungi il widget';

  @override
  String get shortcutWidgetHowTo =>
      'Tieni premuto un punto vuoto della schermata Home, tocca Widget, trova ZigDash e trascina il widget che vuoi.';

  @override
  String shortcutTileReady(Object name, Object slot) {
    return '$name è nel riquadro ZigDash $slot delle Impostazioni rapide';
  }

  @override
  String shortcutTileAlready(Object name, Object slot) {
    return '$name è già nel riquadro ZigDash $slot';
  }

  @override
  String get shortcutTileHowToTitle => 'Aggiungi il riquadro';

  @override
  String shortcutTileHowTo(Object slot) {
    return 'Apri le Impostazioni rapide (scorri giù due volte), tocca la matita per modificare e trascina “ZigDash $slot” tra i tuoi riquadri.';
  }

  @override
  String shortcutPickTitle(Object slot) {
    return 'Scegli un dispositivo per ZigDash $slot';
  }

  @override
  String get shortcutPickEmpty =>
      'Ancora nessun dispositivo da comandare. Prima metti una luce, una presa o una tapparella su una dashboard.';

  @override
  String get shortcutSlotsFull =>
      'Tutti e 4 i riquadri ZigDash sono in uso. Quale deve mostrare invece questo dispositivo?';

  @override
  String shortcutSlotLabel(Object slot) {
    return 'ZigDash $slot';
  }

  @override
  String get shortcutSlotEmpty => 'Non usato';

  @override
  String get deviceRename => 'Rinomina';

  @override
  String get deviceRenameTitle => 'Rinomina dispositivo';

  @override
  String get deviceRenameHint =>
      'Un nome per la stanza o il dispositivo, come Camera da letto';

  @override
  String deviceRenamed(Object name) {
    return 'Rinominato in $name';
  }

  @override
  String deviceRenameFailed(Object reason) {
    return 'Impossibile rinominare: $reason';
  }

  @override
  String get deviceRenameNoAnswer => 'Zigbee2MQTT non ha risposto';

  @override
  String get deviceNamesTitle => 'Nomi';

  @override
  String get deviceNamesFailed => 'Impossibile salvare i nomi. Riprova.';

  @override
  String get shortcutOpenAppFirst =>
      'Apri ZigDash e metti prima un dispositivo su una dashboard.';

  @override
  String get pollTitle => 'Cosa dovrebbe fare ZigDash adesso?';

  @override
  String get pollBody =>
      'Scegli tutto ciò che useresti. Le risposte vengono inviate con i tuoi dati di utilizzo anonimi.';

  @override
  String get pollNotNow => 'Non ora';

  @override
  String get pollThanks =>
      'Grazie! Questo aiuta a decidere cosa arriverà dopo.';

  @override
  String get pollPair => 'Associare nuovi dispositivi da ZigDash';

  @override
  String get pollDeviceSettings =>
      'Impostazioni dei dispositivi e aggiornamenti firmware';

  @override
  String get pollZha => 'Funzionare con ZHA, senza Zigbee2MQTT';

  @override
  String get pollAiAssistant => 'Controllare la casa dal mio assistente IA';

  @override
  String get pollOther => 'Altro';

  @override
  String get pollSend => 'Invia';

  @override
  String get settingsPollSubtitle => 'Vota cosa arriva dopo';

  @override
  String get whyTitle => 'Perché hai provato ZigDash?';

  @override
  String get whyBody =>
      'Un tocco aiuta a decidere cosa costruire. La tua risposta viene inviata con i tuoi dati di utilizzo anonimi.';

  @override
  String get whyFaster => 'Più veloce della mia altra app';

  @override
  String get whyFamily => 'Semplice per la famiglia';

  @override
  String get whyWallTablet => 'Un tablet a parete';

  @override
  String get whyWithoutHa => 'Funziona senza Home Assistant';

  @override
  String get whyOther => 'Altro';

  @override
  String get whyThanks => 'Grazie per avercelo detto!';

  @override
  String get pollNoAnalytics =>
      'I dati di utilizzo sono disattivati, quindi da qui non viene inviato nulla. Faccelo sapere invece con Proponi una funzione.';

  @override
  String alertLeak(Object name) {
    return '💧 Perdita — $name';
  }

  @override
  String alertLeakCleared(Object name) {
    return '✅ $name è di nuovo asciutto';
  }

  @override
  String alertSmoke(Object name) {
    return '🔥 Fumo — $name';
  }

  @override
  String alertSmokeCleared(Object name) {
    return '✅ Niente più fumo in $name';
  }

  @override
  String alertOpened(Object name) {
    return '🚪 $name aperto';
  }

  @override
  String alertBattery(Object name, Object value) {
    return '🔋 Batteria scarica — $name, $value%';
  }

  @override
  String get alertTest => 'Avviso di prova ZigDash';

  @override
  String get alertsChannel => 'Avvisi';

  @override
  String get alertsChannelDescription =>
      'Perdite, fumo e monossido di carbonio';

  @override
  String get noticesChannel => 'Notifiche';

  @override
  String get noticesChannelDescription =>
      'Porte, finestre, batterie e limiti di lettura';

  @override
  String get alertsTitle => 'Avvisi';

  @override
  String get alertsStatusOn => 'Gli avvisi sono attivi';

  @override
  String get alertsStatusPaused =>
      'Avvisi in pausa: ZigDash Engine sull\'hub non dà notizie';

  @override
  String get alertsStatusNotSetUp => 'Non configurati';

  @override
  String get alertsStatusPhoneOff => 'Questo telefono non riceve notifiche';

  @override
  String get alertsIntro =>
      'Ricevi una notifica su questo telefono in caso di perdita, fumo, monossido di carbonio, limite di lettura, porta aperta o batteria scarica, anche con ZigDash chiuso. ZigDash Engine sul tuo hub controlla i dispositivi; ZigDash lo configura.';

  @override
  String get alertsSetUpHub => 'Configura gli avvisi sull\'hub';

  @override
  String get alertsHubInstalled => 'Gli avvisi sono configurati sull\'hub';

  @override
  String get alertsHubUpdated => 'Il flow degli avvisi sull\'hub è aggiornato';

  @override
  String get alertsHubNeedsLogin =>
      'Node-RED chiede un login, quindi importa il flow a mano:';

  @override
  String get alertsHubManualSteps =>
      'Apri Node-RED sull\'hub, scegli Import, incolla il flow copiato, scegli il tuo broker nel nodo broker e fai Deploy.';

  @override
  String get alertsCopyFlow => 'Copia il flow';

  @override
  String get alertsFlowCopied => 'Flow copiato';

  @override
  String alertsNoNodeRed(Object host) {
    return 'Gli avvisi richiedono Node-RED sull\'hub, e nessuno risponde sulla porta 1880 di $host. Su uno SMLIGHT SMHUB, installalo da Apps.';
  }

  @override
  String get alertsHubFailed => 'Zigbee2MQTT non ha accettato ZigDash Engine';

  @override
  String get alertsRecent => 'Avvisi recenti';

  @override
  String get alertsRecentNone => 'Ancora niente';

  @override
  String get alertsYourAlerts => 'I tuoi avvisi';

  @override
  String get alertsAdd => 'Aggiungi avviso';

  @override
  String get alertsNotificationsOnThisPhone => 'Notifiche su questo telefono';

  @override
  String get alertsNoGoogle =>
      'Questo telefono non ha i servizi Google, quindi ZigDash non può ricevere notifiche push qui.';

  @override
  String get alertsSendTest => 'Invia notifica di prova';

  @override
  String get alertsTestSent => 'Prova inviata. Dovrebbe arrivare a momenti.';

  @override
  String alertsTestFailed(Object status) {
    return 'L\'hub non è riuscito a inviarla ($status)';
  }

  @override
  String get alertsTestTimedOut =>
      'Nessuna risposta dall\'hub. Il flow degli avvisi è in esecuzione?';

  @override
  String get alertsNotConnected => 'Non connesso all\'hub';

  @override
  String get alertsTurnOff => 'Disattiva gli avvisi';

  @override
  String get alertsTurnOffBody =>
      'Gli avvisi si fermano per tutti i telefoni di questa casa.';

  @override
  String get alertKindLeak => 'Perdita';

  @override
  String get alertKindSmoke => 'Fumo';

  @override
  String get alertKindOpened => 'Porta o finestra aperta';

  @override
  String get alertKindBattery => 'Batteria scarica';

  @override
  String get alertsEditTitle => 'Avviso';

  @override
  String get alertsKind => 'Cosa';

  @override
  String get alertsDevices => 'Dispositivi';

  @override
  String get alertsNoDevicesForKind =>
      'Nessun dispositivo di questa casa lo segnala.';

  @override
  String get alertsHours => 'Solo tra';

  @override
  String get alertsHoursAny => 'Sempre';

  @override
  String get alertsHoursFrom => 'Dalle';

  @override
  String get alertsHoursTo => 'Alle';

  @override
  String get alertsThreshold => 'Batteria sotto';

  @override
  String get alertsDelete => 'Elimina avviso';

  @override
  String get alertsNotifyMe => 'Avvisami…';

  @override
  String get alertsWhatLeaves =>
      'Gli avvisi verso ZigDash sono cifrati end-to-end: il servizio push di Google li trasporta ma non può leggerli. Nient\'altro esce dal tuo hub.';

  @override
  String get alertsRestricted =>
      'Android potrebbe fermare ZigDash in background, quindi le notifiche potrebbero arrivare in ritardo o andare perse. Consentigli di funzionare in background nelle impostazioni di Android (su Samsung: Batteria › App mai in sospensione).';

  @override
  String get alertsOpenSettings => 'Apri le impostazioni di Android';

  @override
  String get alertsOff => 'Disattivati';

  @override
  String get alertsSuggested => 'Avvisi suggeriti';

  @override
  String alertsSuggestedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivi',
      one: '1 dispositivo',
    );
    return '$_temp0';
  }

  @override
  String get alertsTurnOn => 'Attiva';

  @override
  String get alertsShare => 'Condividi avvisi';

  @override
  String get alertsShareBody =>
      'Chiunque abbia questo link riceve gli avvisi di questa casa nell\'app ntfy, senza bisogno di ZigDash. Il testo degli avvisi passa da ntfy.sh senza cifratura.';

  @override
  String get alertsShareLink => 'Link';

  @override
  String get alertsShareNewLink => 'Nuovo link';

  @override
  String get alertsShareCopied => 'Link copiato';

  @override
  String get alertsShareOff => 'Smetti di condividere';

  @override
  String get alertsGetWithNtfy => 'Ricevi le notifiche con ntfy';

  @override
  String get alertsPushover => 'Pushover';

  @override
  String get alertsPushoverBody =>
      'Gli avvisi di fumo, perdita e monossido di carbonio si ripetono fino alla conferma. Richiede un account Pushover (4,99 \$ una tantum dopo la prova); le chiavi restano sul tuo broker.';

  @override
  String get alertsPushoverUser => 'Chiave utente';

  @override
  String get alertsPushoverToken => 'Token dell\'app';

  @override
  String get alertsHideNames => 'Nascondi i nomi dei dispositivi';

  @override
  String get alertsNtfyServer => 'Server ntfy';

  @override
  String get wallSheetTitle => 'Schermo a parete';

  @override
  String get wallSheetSubtitle => 'Per un tablet a parete.';

  @override
  String get wallKeepOn => 'Tieni lo schermo acceso e nascondi le barre';

  @override
  String get wallKeepOnSubtitle =>
      'Ricompaiono con un tocco e si nascondono di nuovo dopo 10 secondi.';

  @override
  String get wallFullscreen => 'Schermo intero';

  @override
  String get wallFullscreenSubtitle =>
      'Nasconde anche la barra di stato e quella di navigazione di Android.';

  @override
  String get wallDimAfter => 'Attenua dopo';

  @override
  String get wallDimOff => 'Mai';

  @override
  String get wallIdleTitle => 'Quando nessuno lo tocca';

  @override
  String get wallIdleAfter => 'Dopo';

  @override
  String get wallIdleNever => 'Mai';

  @override
  String get wallIdleShow => 'Mostra';

  @override
  String get wallIdleShowDim => 'Attenuato';

  @override
  String get wallIdleShowClock => 'Orologio';

  @override
  String get wallIdleShowBlack => 'Nero';

  @override
  String get wallIdleShowReadings => 'Letture';

  @override
  String get proBadge => 'Pro';

  @override
  String get wallIdleReadingsNone =>
      'Questa dashboard non ha ancora letture. Prima aggiungi un riquadro di lettura o di un sensore.';

  @override
  String wallIdleReadingsPick(int count) {
    return 'Letture sull\'orologio (fino a $count)';
  }

  @override
  String get wallProNote =>
      'Letture sull\'orologio, risveglio con il movimento, programma notturno e allarmi fanno parte di ZigDash Pro, un acquisto una tantum.';

  @override
  String get wallAlarmLeak => 'Perdita d\'acqua';

  @override
  String get wallAlarmSmoke => 'Fumo';

  @override
  String get wallAlarmGas => 'Gas';

  @override
  String get wallAlarmCo => 'Monossido di carbonio';

  @override
  String get wallAlarmOk => 'OK';

  @override
  String get wallMotionTitle => 'Risveglio con il movimento';

  @override
  String get wallMotionSubtitle =>
      'Un sensore che vede qualcuno riattiva lo schermo.';

  @override
  String get wallMotionNone =>
      'Nessun sensore di movimento, presenza o porta in questa casa.';

  @override
  String get wallAlarmsTitle => 'Gli allarmi occupano lo schermo';

  @override
  String get wallAlarmsSubtitle =>
      'Perdita, fumo, gas o monossido di carbonio riempiono lo schermo finché qualcuno non tocca OK. Solo mentre ZigDash è aperto su questo tablet; gli Avvisi raggiungono i telefoni ovunque.';

  @override
  String get wallAlarmSound => 'Riproduci un suono';

  @override
  String get wallNightTitle => 'Notte';

  @override
  String get wallNightSubtitle =>
      'Nero in queste ore. Il movimento lo riattiva solo attenuato; gli allarmi sempre a piena luminosità.';

  @override
  String get wallNightFrom => 'Dalle';

  @override
  String get wallNightTo => 'alle';

  @override
  String wallDimMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String get kioskLock => 'Blocco kiosk';

  @override
  String get kioskLockSubtitle =>
      'Restano raggiungibili solo le dashboard di questa casa e i loro controlli. Tieni premuto il titolo per uscire.';

  @override
  String get kioskPin => 'PIN';

  @override
  String get kioskPinSet => 'Imposta';

  @override
  String get kioskPinNotSet => 'Non impostato';

  @override
  String get kioskPinChange => 'Cambia';

  @override
  String get kioskPinRemove => 'Rimuovi';

  @override
  String get kioskPinSetTitle => 'Imposta un PIN';

  @override
  String get kioskPinEnterTitle => 'Inserisci il PIN';

  @override
  String get kioskPinHint => '4 cifre';

  @override
  String get kioskPinConfirmHint => 'Di nuovo';

  @override
  String get kioskPinMismatch => 'I due PIN sono diversi.';

  @override
  String get kioskPinWrong => 'PIN errato.';

  @override
  String get kioskPinForgot => 'PIN dimenticato?';

  @override
  String get kioskPinForgotBody =>
      'Un PIN dimenticato si può reimpostare solo cancellando i dati di ZigDash nelle impostazioni di Android, il che rimuove questa casa se non hai un backup. Esportane uno prima di impostare un PIN.';

  @override
  String get kioskExportBackup => 'Esporta backup';

  @override
  String get kioskOsPin => 'Blocca anche ZigDash su Android';

  @override
  String get kioskOsPinSubtitle =>
      'Android blocca Home e le app recenti finché ZigDash non viene sbloccato. Un tablet senza blocco schermo si sblocca con un gesto, quindi questo non è il blocco vero e proprio.';

  @override
  String get kioskOn => 'Kiosk attivo. Tieni premuto il titolo per uscire.';

  @override
  String get kioskLeaveTitle => 'Uscire dal kiosk?';

  @override
  String get kioskLeave => 'Esci';

  @override
  String get kioskStay => 'Resta';

  @override
  String get a11yKioskLeave => 'Tieni premuto per uscire dal kiosk';

  @override
  String get historyTitle => 'Cronologia';

  @override
  String get historyRangeDay => '24 ore';

  @override
  String get historyRangeWeek => '7 giorni';

  @override
  String get historyRangeMonth => '30 giorni';

  @override
  String get historySetupTitle => 'Registra la cronologia sul tuo hub';

  @override
  String get historySetupBody =>
      'ZigDash non ha un server, quindi ZigDash Engine sull\'hub registra i valori delle tue dashboard ogni 15 minuti. Conserva 30 giorni, sul tuo broker.';

  @override
  String get historySetupAction => 'Configura sull\'hub';

  @override
  String get historyInstalled =>
      'Registrazione in corso. I primi valori compaiono entro 15 minuti.';

  @override
  String historyNoNodeRed(String host) {
    return 'La cronologia richiede Node-RED sull\'hub, e nessuno risponde sulla porta 1880 di $host. Su uno SMLIGHT SMHUB, installalo da Apps.';
  }

  @override
  String historyRecordingSince(String date) {
    return 'Registrazione dal $date';
  }

  @override
  String get historyEmpty =>
      'Ancora nessun valore. Il registratore salva ogni 15 minuti.';

  @override
  String get historyRecorderOffline =>
      'Il registratore sull\'hub non risponde, quindi potrebbero mancare i valori recenti.';

  @override
  String get historyLocked =>
      'La cronologia più lunga fa parte di ZigDash Pro, un acquisto una tantum.';

  @override
  String get historyUnlock => 'Sblocca';

  @override
  String get proTitle => 'ZigDash Pro';

  @override
  String get proAbout =>
      'Automazioni illimitate, cronologia più lunga ed extra per lo schermo a parete. Sostiene il progetto open source.';

  @override
  String get proUnlocked => 'Sbloccato. Grazie per sostenere ZigDash.';

  @override
  String get proScreenIntro =>
      'ZigDash è gratuita e open source, creata da una sola persona nel tempo libero. Pro è un acquisto una tantum che la fa andare avanti.';

  @override
  String get proWhatYouGet => 'Cosa ottieni';

  @override
  String get proGetHistory => 'Cronologia di 7 e 30 giorni, non solo di oggi';

  @override
  String get proGetWall =>
      'Schermo a parete: letture sull\'orologio, risveglio al movimento, orario notturno e allarmi';

  @override
  String get proGetFuture =>
      'Ogni funzione Pro che arriverà in futuro, senza costi aggiuntivi';

  @override
  String get proFreeTitle => 'Gratis per sempre';

  @override
  String get proFreeBody =>
      'Configurazione, dashboard, il controllo di ogni dispositivo, i widget, i riquadri delle impostazioni rapide, gli avvisi, tre automazioni per casa e lo schermo a parete restano gratuiti. Niente di ciò che oggi è gratuito diventerà a pagamento.';

  @override
  String get proBuy => 'Ottieni Pro';

  @override
  String proBuyPrice(String price) {
    return 'Ottieni Pro · $price';
  }

  @override
  String get proOnce =>
      'Un solo pagamento, nessun abbonamento. L\'hai acquistato su un altro telefono con lo stesso account Google? Si sblocca da solo.';

  @override
  String get proRestore => 'Ripristina acquisto';

  @override
  String get proRestored => 'Pro è sbloccato su questo telefono.';

  @override
  String get proRestoreNone =>
      'Google Play non ha acquisti di Pro per questo account Google. L\'hai acquistato con un altro account? Cambia account nel Play Store e riprova.';

  @override
  String get proRestoreFailed =>
      'Impossibile raggiungere Google Play. Riprova tra un momento.';

  @override
  String get proPending =>
      'Il pagamento è in attesa su Google Play. Pro si sblocca quando va a buon fine.';

  @override
  String get proPlayCantSell =>
      'Google Play non può vendere Pro su questo telefono al momento.';

  @override
  String get proPlayUnreachable => 'Impossibile raggiungere Google Play.';

  @override
  String get historyNotRecorded =>
      'Vengono registrati solo i numeri mostrati su una dashboard. Aggiungi questo come riquadro per iniziare la sua cronologia.';

  @override
  String get historyRecordHere => 'Registra su questo dispositivo';

  @override
  String get historyRecordHereHint =>
      'Non puoi usare ZigDash Engine sull\'hub? ZigDash può registrare su un telefono o tablet che resta aperto, come un tablet a parete. Tutti i telefoni di questa casa vedono la cronologia.';

  @override
  String get historyRecordingHere =>
      'Questo dispositivo registra la cronologia mentre ZigDash è aperto. I primi valori compaiono entro 15 minuti.';

  @override
  String get wallRecordHistory =>
      'Registra la cronologia su questo dispositivo';

  @override
  String get wallRecordHistorySubtitle =>
      'Ogni 15 minuti mentre ZigDash è aperto, per tutti i telefoni di questa casa. Non serve se registra ZigDash Engine sull\'hub.';

  @override
  String historyNeedsPassword(String host) {
    return 'Ancora un passaggio: il tuo broker chiede un login. Apri Node-RED su $host:1880, fai doppio clic su \"ZigDash history broker\", scrivi la password MQTT nella scheda Security, poi fai Deploy. ZigDash non invia mai la tua password all\'hub.';
  }

  @override
  String get historyNotConnected =>
      'La registrazione non dà notizie. Apri Automazioni per controllare ZigDash Engine sull\'hub.';

  @override
  String get historyPersistence =>
      'La cronologia vive sul tuo broker. Se gestisci Mosquitto da solo, controlla che la sua configurazione contenga \"persistence true\", altrimenti la cronologia si perde quando il broker si riavvia.';

  @override
  String get haImportTitle => 'Importa da Home Assistant';

  @override
  String get haImportSettingsSubtitle =>
      'Nomi e stanze che hai impostato in Home Assistant';

  @override
  String get haImportIntro =>
      'Porta qui i nomi e le stanze che hai impostato in Home Assistant. ZigDash li legge una volta e non conserva nient\'altro di Home Assistant.';

  @override
  String get haImportAddress => 'Indirizzo di Home Assistant';

  @override
  String get haImportAddressHelp =>
      'L\'indirizzo con cui apri Home Assistant, come 192.168.1.20:8123';

  @override
  String get haImportToken => 'Token di accesso a lunga durata';

  @override
  String get haImportTokenHelp =>
      'In Home Assistant apri il tuo profilo, poi Sicurezza › Token di accesso a lunga durata › Crea token. Copialo e incollalo qui. ZigDash lo usa una volta e non lo conserva; dopo puoi eliminarlo in Home Assistant.';

  @override
  String get haImportRead => 'Leggi da Home Assistant';

  @override
  String get haImportReading => 'Lettura di Home Assistant…';

  @override
  String get haImportApplying => 'Importazione…';

  @override
  String get haImportNoAddress =>
      'Scrivi l\'indirizzo con cui apri Home Assistant.';

  @override
  String get haImportNoToken => 'Incolla un token di accesso a lunga durata.';

  @override
  String get haImportUnreachable =>
      'Nessuna risposta a quell\'indirizzo. Controllalo, e controlla che il telefono sia sulla rete di casa. È l\'indirizzo con cui apri Home Assistant nel browser, che può essere diverso da quello del broker.';

  @override
  String get haImportNotHa =>
      'A quell\'indirizzo ha risposto qualcosa, ma non è Home Assistant.';

  @override
  String get haImportBadToken =>
      'Home Assistant ha rifiutato quel token. Creane uno nuovo e incollalo di nuovo.';

  @override
  String get haImportCertificate =>
      'Il tuo telefono non si fida del certificato di questo Home Assistant. Prova il suo indirizzo http:// sulla rete di casa.';

  @override
  String get haImportFailed =>
      'Home Assistant ha risposto, ma la lettura non è riuscita. Riprova.';

  @override
  String get haImportNoDevices =>
      'ZigDash al momento non vede i dispositivi di questa casa. Connettiti alla casa, poi riprova.';

  @override
  String get haImportAutomations =>
      'Le tue automazioni restano in Home Assistant e continuano a funzionare.';

  @override
  String haImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivi trovati in Home Assistant',
      one: '1 dispositivo trovato in Home Assistant',
    );
    return '$_temp0';
  }

  @override
  String get haImportRenameNote =>
      'I riquadri che hanno ancora il nome del dispositivo prendono il nome da Home Assistant. Le dashboard che hai creato restano come sono.';

  @override
  String get haImportMakeDashboards =>
      'Aggiungi anche dashboard dai tuoi piani e stanze';

  @override
  String get haImportOtherRooms => 'Altre stanze';

  @override
  String get haImportNoRoom => 'Nessuna stanza';

  @override
  String get haImportApply => 'Importa';

  @override
  String get haImportBack => 'Indietro';

  @override
  String get haImportZhaOnly =>
      'Questi dispositivi funzionano con ZHA, lo Zigbee integrato di Home Assistant, non con Zigbee2MQTT, quindi ZigDash non può mostrarli.';

  @override
  String get haImportNothing =>
      'Nessuno dei dispositivi Zigbee2MQTT di questa casa è in Home Assistant.';

  @override
  String haImportDone(int renamed, int dashboards) {
    return 'Fatto. Riquadri rinominati: $renamed. Dashboard aggiunte: $dashboards.';
  }

  @override
  String get haImportOpen => 'Apri le dashboard';

  @override
  String get haImportOfferTitle =>
      'Vuoi portare qui nomi e stanze da Home Assistant?';

  @override
  String get haImportOfferBody =>
      'Home Assistant è nella tua rete. ZigDash può dare un nome ai tuoi riquadri e aggiungere una dashboard per ogni piano e stanza, come li hai impostati lì.';

  @override
  String get haImportOfferBodyZha =>
      'ZigDash può dare un nome ai riquadri e aggiungere una dashboard per piano e stanza, con i nomi e le stanze dei dispositivi in Home Assistant, compresi quelli di ZHA.';

  @override
  String get haImportNoZ2mDevices =>
      'Zigbee2MQTT non ha ancora dispositivi. Associa prima lì i dispositivi, poi apri Importa da Home Assistant nelle impostazioni di questa casa.';

  @override
  String get haImportOfferLater => 'Non ora';

  @override
  String get haImportOfferGo => 'Importa';

  @override
  String get haImportSignIn => 'Accedi con Home Assistant';

  @override
  String get haImportSignInHelp =>
      'Il login di Home Assistant si apre nel browser. ZigDash non vede mai la tua password e si disconnette di nuovo dopo la lettura.';

  @override
  String get haImportOrToken => 'Oppure usa un token a lunga durata';

  @override
  String get haImportReadToken => 'Leggi con il token';

  @override
  String get haImportSignInRefused =>
      'Home Assistant non ha accettato l\'accesso. Succede quando Home Assistant non ha accesso a internet. Usa invece un token a lunga durata qui sotto.';

  @override
  String get haImportSignInUnfinished =>
      'L\'accesso non è stato completato. Se la pagina non si è aperta, controlla l\'indirizzo: è quello con cui apri Home Assistant nel browser, che può essere diverso da quello del broker. Oppure usa un token di lunga durata qui sotto.';

  @override
  String get setupIsolatedHint =>
      'Il tuo telefono non vede quasi nient\'altro su questo Wi-Fi. Potrebbe essere su una rete ospiti, oppure il router tiene separati i dispositivi (spesso si chiama isolamento client o AP). Collegati al Wi-Fi principale, o disattiva l\'isolamento, poi riprova.';

  @override
  String get setupAuthTrust =>
      'Il tuo login resta su questo telefono e va solo al tuo broker. ZigDash non ha server né account, e ogni app MQTT accede così. La scelta più sicura: un utente MQTT separato solo per ZigDash, che puoi rimuovere quando vuoi.';

  @override
  String get setupAuthWhatKept => 'Cosa conserva ZigDash';

  @override
  String get setupAuthDemoFirst => 'Prima prova la demo';

  @override
  String get automationsTitle => 'Automazioni';

  @override
  String get engineRunningOnHub => 'Sull\'hub';

  @override
  String get engineChecking => 'Controllo dell\'hub…';

  @override
  String get engineAwayNoHubTitle =>
      'Al momento il tuo hub non è raggiungibile';

  @override
  String get engineAwayNoHubBody =>
      'Sei fuori casa e il tuo hub non è collegato all\'accesso remoto di ZigDash, oppure è senza internet. Le tue automazioni continuano a funzionare sull\'hub.';

  @override
  String get engineDemoHub => 'Le automazioni funzionano sul tuo hub.';

  @override
  String get engineAwayReinstallAtHome =>
      'Potrai reinstallare l\'Engine quando sei a casa.';

  @override
  String get engineNoConnection =>
      'ZigDash ora non raggiunge il broker di questa casa. Le automazioni si configurano da connessi, a casa.';

  @override
  String get engineCheckNoBrokerTitle =>
      'Impossibile raggiungere il broker del tuo hub';

  @override
  String get engineCheckNoBrokerBody =>
      'ZigDash non riesce a connettersi al tuo broker. Sei sul Wi-Fi di casa? Fuori casa, le automazioni richiedono il controllo remoto.';

  @override
  String get engineCheckNoZ2mTitle => 'Zigbee2MQTT non risponde';

  @override
  String engineCheckNoZ2mBody(String base) {
    return 'ZigDash è connesso al tuo broker ma non sente nulla da Zigbee2MQTT su \"$base\". Controlla che Zigbee2MQTT sia in esecuzione e usi questo broker, poi riavvialo.';
  }

  @override
  String get engineCheckNoExtensionsTitle =>
      'Zigbee2MQTT non ha finito di rispondere';

  @override
  String get engineCheckNoExtensionsBody =>
      'Riavvia Zigbee2MQTT, poi riprova. Se succede di nuovo, aggiorna Zigbee2MQTT.';

  @override
  String get engineCheckNoAnswerTitle => 'Il tuo hub non ha risposto';

  @override
  String get engineCheckNoAnswerBody => 'Riavvia Zigbee2MQTT, poi riprova.';

  @override
  String get engineCheckBrokerSettings => 'Impostazioni del broker';

  @override
  String get engineRestarting =>
      'Riavvio di Zigbee2MQTT… I dispositivi tornano in circa 30 secondi.';

  @override
  String get engineInstalling => 'Installazione sull\'hub…';

  @override
  String get engineTooOldTitle => 'Zigbee2MQTT va aggiornato';

  @override
  String engineTooOldBody(Object version) {
    return 'Il tuo Zigbee2MQTT è la versione $version. Le automazioni richiedono la 2.4 o successiva. Aggiorna Zigbee2MQTT sull\'hub, poi torna qui.';
  }

  @override
  String get engineInstall => 'Installa sull\'hub';

  @override
  String get engineDeclinedTitle => 'Nessuna automazione su questo hub';

  @override
  String get engineDeclinedBody =>
      'Zigbee2MQTT sul tuo hub non consente estensioni, quindi niente può eseguire le tue regole quando il telefono è lontano. Scene, avvisi e dashboard funzionano come prima.';

  @override
  String get engineAllowAfterAll => 'Consenti le estensioni';

  @override
  String get engineConsentTitle => 'Zigbee2MQTT deve cambiare un\'impostazione';

  @override
  String get engineConsentBody =>
      'Il tuo Zigbee2MQTT blocca estensioni come ZigDash Engine, come fanno le nuove installazioni. Per eseguire automazioni sull\'hub, ZigDash attiverebbe «Consenti JavaScript esterno» in Zigbee2MQTT e lo riavvierebbe.';

  @override
  String get engineConsentOutage =>
      'Zigbee2MQTT si riavvia una volta. Luci e sensori non sono raggiungibili per circa 30 secondi.';

  @override
  String get engineConsentOpen =>
      'ZigDash Engine è open source. Puoi leggerlo nella pagina di Zigbee2MQTT, in Estensioni.';

  @override
  String get engineConsentUndo =>
      'Puoi disattivare l\'impostazione più tardi. Le automazioni allora si fermano.';

  @override
  String get engineConsentYes => 'Cambia l\'impostazione e riavvia';

  @override
  String get engineConsentNo => 'Non ora';

  @override
  String get automationsPausedTitle => 'Automazioni in pausa';

  @override
  String get automationsPausedBody =>
      'Il tuo hub non dà notizie da oltre un minuto, quindi nessuna automazione può partire finché non torna. Le tue regole restano.';

  @override
  String get engineReinstall => 'Reinstalla sull\'hub';

  @override
  String get engineStoppedTitle =>
      'Automazioni in pausa: ZigDash Engine si è fermato';

  @override
  String get engineStoppedBody =>
      'Ha avuto errori tre volte in un\'ora e si è spento perché Zigbee2MQTT continui a funzionare. Le tue regole restano.';

  @override
  String get engineStartAgain => 'Avvia di nuovo';

  @override
  String get engineReportProblem => 'Segnala un problema';

  @override
  String get engineRunningTitle => 'Il tuo hub è pronto per le automazioni';

  @override
  String engineRunningBody(Object count) {
    return 'Regole caricate sull\'hub: $count. La creazione delle automazioni arriva nel prossimo passo di questa versione.';
  }

  @override
  String get engineClockOff =>
      'L\'orologio del tuo hub sbaglia di oltre cinque minuti. Le automazioni a orario partiranno all\'ora sbagliata finché non viene corretto.';

  @override
  String engineRulesUnknown(Object count) {
    return 'Regole che ZigDash Engine sull\'hub non sa ancora eseguire: $count. Reinstallalo per aggiornarlo.';
  }

  @override
  String engineInstallRefused(Object error) {
    return 'Zigbee2MQTT ha rifiutato ZigDash Engine: $error';
  }

  @override
  String get engineInstallNoAnswer =>
      'Zigbee2MQTT non ha risposto. Controlla che la casa sia connessa e riprova.';

  @override
  String get engineConsentFailed =>
      'Zigbee2MQTT non ha accettato la modifica o non è tornato. Controlla l\'hub e riprova.';

  @override
  String get autoValMotion => 'movimento';

  @override
  String get autoValNoMotion => 'nessun movimento';

  @override
  String get autoValClosed => 'chiuso';

  @override
  String get autoValOpened => 'aperto';

  @override
  String get autoValLeak => 'perdita';

  @override
  String get autoValDry => 'asciutto';

  @override
  String get autoValSmoke => 'fumo';

  @override
  String get autoValNoSmoke => 'nessun fumo';

  @override
  String get autoValOn => 'acceso';

  @override
  String get autoValOff => 'spento';

  @override
  String get autoValToggle => 'commuta';

  @override
  String get autoValOpen => 'apri';

  @override
  String get autoValClose => 'chiudi';

  @override
  String get autoValStop => 'ferma';

  @override
  String autoWhenAbove(Object device, Object property, Object value) {
    return 'Quando $device: $property sopra $value';
  }

  @override
  String autoWhenBelow(Object device, Object property, Object value) {
    return 'Quando $device: $property sotto $value';
  }

  @override
  String autoWhenDevice(Object device, Object what) {
    return 'Quando $device: $what';
  }

  @override
  String autoAtTime(Object time) {
    return 'Alle $time';
  }

  @override
  String get autoSunrise => 'alba';

  @override
  String get autoSunset => 'tramonto';

  @override
  String autoAfterSun(Object minutes, Object sun) {
    return '$minutes min dopo $sun';
  }

  @override
  String autoBeforeSun(Object minutes, Object sun) {
    return '$minutes min prima di $sun';
  }

  @override
  String autoAtSun(Object sun) {
    return 'All\'$sun';
  }

  @override
  String get autoEveryDay => 'ogni giorno';

  @override
  String get autoWeekdays => 'giorni feriali';

  @override
  String get autoWeekends => 'weekend';

  @override
  String autoBetween(Object from, Object to) {
    return 'tra $from e $to';
  }

  @override
  String autoDeviceIs(Object device, Object value) {
    return '$device è $value';
  }

  @override
  String autoRunScene(Object scene) {
    return 'Esegui «$scene»';
  }

  @override
  String autoSetDevice(Object device, Object state) {
    return '$device: $state';
  }

  @override
  String autoOffAfter(Object action, Object minutes) {
    return '$action, si spegne dopo $minutes min';
  }

  @override
  String get autoErrPickTrigger => 'Scegli un dispositivo e cosa fa.';

  @override
  String get autoErrValue => 'Scrivi un numero per la lettura.';

  @override
  String get autoErrDays => 'Scegli almeno un giorno.';

  @override
  String get autoErrTown => 'Imposta la tua città per alba e tramonto.';

  @override
  String get autoErrPickAction => 'Scegli cosa deve succedere.';

  @override
  String get autoErrEmptyScene => 'Questa scena non ha niente da inviare.';

  @override
  String autoSceneTilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count azioni di questa scena funzionano solo da questo telefono a casa, non dalle Automazioni.',
      one:
          '1 azione di questa scena funziona solo da questo telefono a casa, non dalle Automazioni.',
    );
    return '$_temp0';
  }

  @override
  String get autoErrNotConnected =>
      'ZigDash non è connesso a questa casa. Riprova da casa.';

  @override
  String get autoNewTitle => 'Nuova automazione';

  @override
  String get autoEditTitle => 'Modifica automazione';

  @override
  String get autoName => 'Nome';

  @override
  String get autoNameHint => 'Cosa fa (facoltativo)';

  @override
  String get autoWhen => 'Quando';

  @override
  String get autoOnlyIf => 'Solo se';

  @override
  String get autoThen => 'Allora';

  @override
  String get autoEnabled => 'Attiva';

  @override
  String get autoDelete => 'Elimina automazione';

  @override
  String get autoSave => 'Salva';

  @override
  String get autoDeviceChanges => 'Un dispositivo cambia';

  @override
  String get autoTimeComes => 'Arriva un orario';

  @override
  String get autoDevice => 'Dispositivo';

  @override
  String get autoAbove => 'sopra';

  @override
  String get autoBelow => 'sotto';

  @override
  String get autoClockTime => 'Orario';

  @override
  String get autoAt => 'Alle';

  @override
  String get autoShift => 'Spostamento in minuti (meno è prima)';

  @override
  String get autoTownNone => 'Nessuna città';

  @override
  String autoTownIs(Object town) {
    return 'Orari del sole per $town';
  }

  @override
  String get autoTownSet => 'Imposta città';

  @override
  String get autoTownChange => 'Cambia città';

  @override
  String get autoDays => 'Giorni';

  @override
  String get autoNoConditions => 'Nessuna condizione. Si esegue ogni volta.';

  @override
  String get autoAddHours => 'Tra due orari';

  @override
  String get autoFrom => 'Da';

  @override
  String get autoTo => 'A';

  @override
  String get autoAddDeviceCondition => 'Un dispositivo è…';

  @override
  String get autoRunASceneOption => 'Esegui una scena';

  @override
  String get autoSetADevice => 'Imposta un dispositivo';

  @override
  String get autoScene => 'Scena';

  @override
  String get autoTurnOffAgain => 'Spegni di nuovo';

  @override
  String get autoStaysAsSet => 'Resta così';

  @override
  String autoOffAfterMinutes(Object minutes) {
    return '$minutes minuti dopo';
  }

  @override
  String get autoTownSearch => 'Città';

  @override
  String get autoTownWhy =>
      'Usata solo per alba e tramonto. Salvata sull\'hub, mai la tua posizione.';

  @override
  String get autoNewButton => 'Nuova automazione';

  @override
  String get autoEmptyBody =>
      'Non gira ancora niente. Tocca Nuova automazione per creare la prima.';

  @override
  String autoOnlyIfList(Object list) {
    return 'solo se $list';
  }

  @override
  String get autoEdit => 'Modifica';

  @override
  String get autoNeverRan => 'mai eseguita';

  @override
  String autoRanAt(Object time) {
    return 'eseguita alle $time';
  }

  @override
  String autoFreeCount(Object count, Object max) {
    return '$count di $max automazioni gratuite';
  }

  @override
  String get autoRecentRuns => 'Ultime esecuzioni';

  @override
  String get autoDeleted => '(eliminata)';

  @override
  String autoCeilingTitle(Object count) {
    return '$count automazioni sono gratuite. Ne vuoi di più?';
  }

  @override
  String get autoCeilingBody =>
      'ZigDash è gratuito e open source, fatto da una persona. Pro è un acquisto unico: automazioni illimitate, cronologia di 7 e 30 giorni e gli extra per tablet a parete. Le tue automazioni continuano qualunque cosa tu scelga.';

  @override
  String get autoCeilingSeePro => 'Vedi Pro';

  @override
  String get engineRemove => 'Rimuovi dall\'hub';

  @override
  String get engineRemoveTitle => 'Rimuovere ZigDash Engine dall\'hub?';

  @override
  String get engineRemoveBody =>
      'Le automazioni smettono di girare. Le regole restano sull\'hub, quindi reinstallando ZigDash Engine tornano.';

  @override
  String get autoNoTargets =>
      'Questa casa non ha ancora luci, prese, interruttori o tapparelle da comandare.';

  @override
  String get proGetAutomations =>
      'Automazioni illimitate; tre per casa sono gratuite';

  @override
  String get proGetRemote =>
      'Controllo remoto ovunque, tramite il relay di ZigDash, senza canone mensile';

  @override
  String get proRemoteFair =>
      'L\'accesso remoto è incluso finché il relay di ZigDash è attivo, per una casa, fino a cinque telefoni e un normale uso domestico. Può cambiare o terminare con preavviso.';

  @override
  String get autoDeleteConfirm =>
      'Eliminare questa automazione? Smette di girare sull\'hub.';

  @override
  String get statusConnectedRelay => 'Connesso · Fuori casa via ZigDash';

  @override
  String get shareHomeTitle => 'Condividi con un altro telefono';

  @override
  String get shareHomeSubtitle =>
      'Aggiungi questa casa a un altro telefono con un codice QR';

  @override
  String get shareHomeIntro =>
      'Sull\'altro telefono, a casa sulla stessa Wi-Fi, inquadra il codice con la fotocamera. ZigDash aggiunge questa casa con il suo accesso e le tue dashboard.';

  @override
  String get shareHomeLoginWarning =>
      'Il codice contiene l\'accesso al broker di questa casa. Resta visibile 2 minuti; mostralo solo a persone di cui ti fidi.';

  @override
  String get shareHomeShow => 'Mostra il codice';

  @override
  String get shareHomeAtHome =>
      'Collegati prima da casa: la condivisione funziona solo sulla rete di casa.';

  @override
  String get shareHomeScanHint =>
      'Inquadralo con la fotocamera dell\'altro telefono. Il codice si nasconde tra 2 minuti.';

  @override
  String get shareHomeHide => 'Nascondi il codice';

  @override
  String get shareHomeViaHa =>
      'Questa casa si collega tramite Home Assistant. Sull\'altro telefono installa ZigDash e accedi con Home Assistant.';

  @override
  String get joinHomeTitle => 'Aggiungi una casa condivisa';

  @override
  String get joinHomeInvalid =>
      'Questo codice non è un invito di ZigDash, oppure è danneggiato.';

  @override
  String joinHomeAlready(String name) {
    return '$name è già su questo telefono.';
  }

  @override
  String get joinHomeOpen => 'Apri';

  @override
  String joinHomeAsk(String name) {
    return 'Aggiungere $name a questo telefono?';
  }

  @override
  String get joinHomeBody =>
      'ZigDash aggiunge la casa con la stessa connessione e lo stesso accesso, e prende le dashboard dall\'altro telefono. Tieni questo telefono sulla Wi-Fi di casa.';

  @override
  String get joinHomeAdd => 'Aggiungi casa';

  @override
  String get joinHomeNoDashboards =>
      'Casa aggiunta. Le dashboard non sono arrivate; i dispositivi sono nella scheda Dispositivi.';

  @override
  String get remoteTitle => 'Controllo remoto';

  @override
  String get remoteSettingsSubtitle =>
      'Controlla questa casa da ovunque, con Pro';

  @override
  String get remoteIntroTitle => 'Controlla la tua casa da ovunque';

  @override
  String get remoteIntroBody =>
      'Il tuo hub mantiene una connessione al relay di ZigDash. Fuori casa, questo telefono raggiunge i dispositivi tramite il relay. Tutto è cifrato sull\'hub e sul telefono, quindi il relay non può leggere i dispositivi né cosa fanno.';

  @override
  String get remoteNeedsEngine =>
      'Il controllo remoto gira in ZigDash Engine. Installalo prima in Automazioni.';

  @override
  String get remoteSetUp => 'Attiva il controllo remoto';

  @override
  String get remoteNeedsPro => 'Il controllo remoto fa parte di Pro.';

  @override
  String get remoteNotAtHome => 'Attivalo a casa, connesso al tuo broker.';

  @override
  String get remoteUnreachable =>
      'Il relay di ZigDash non ha risposto. Riprova più tardi.';

  @override
  String get remoteRefused =>
      'Il relay ha rifiutato. Riprova o segnala un problema.';

  @override
  String get remoteOnTitle => 'Il controllo remoto è attivo';

  @override
  String get remoteOnBody =>
      'Fuori casa, ZigDash si collega da solo tramite il relay.';

  @override
  String get remoteHubOnline => 'L\'hub è connesso al relay';

  @override
  String get remoteHubOffline => 'L\'hub non è connesso al relay';

  @override
  String get remoteTurnOff => 'Disattiva il controllo remoto';

  @override
  String get remoteViaRelayNow =>
      'Questo telefono è connesso tramite il relay in questo momento.';

  @override
  String get remotePhones => 'Telefoni con accesso remoto';

  @override
  String get remoteThisPhone => 'Questo telefono';

  @override
  String get remoteOtherPhone => 'Un altro telefono';

  @override
  String remotePhoneAdded(Object date) {
    return 'Aggiunto il $date';
  }

  @override
  String get remoteRemovePhone => 'Rimuovi';

  @override
  String get remoteRemovePhoneConfirm =>
      'Rimuovere questo telefono? Non potrà più raggiungere questa casa da fuori.';

  @override
  String get remoteAddPhone => 'Aggiungi un telefono';

  @override
  String get remoteAddPhoneHint =>
      'A casa, inquadralo con la fotocamera dell\'altro telefono. Apre ZigDash e attiva lì il controllo remoto. Mostralo solo ai tuoi telefoni.';

  @override
  String get remoteAddPhoneFailed =>
      'Il relay non ha dato un accesso per un altro telefono. Una casa può averne fino a cinque.';

  @override
  String get remoteBackupSave => 'Salva un backup della chiave';

  @override
  String get remoteBackupRestore => 'Ripristina da un backup della chiave';

  @override
  String get remoteBackupPassphrase => 'Passphrase del backup';

  @override
  String get remoteBackupPassphraseHint =>
      'Se perdi questo telefono, il backup e questa passphrase riportano il controllo remoto su uno nuovo. Almeno 8 caratteri, e tieni la passphrase in un posto diverso dal file.';

  @override
  String get remoteBackupPassphraseAsk =>
      'La passphrase scelta quando hai salvato il backup.';

  @override
  String get remoteBackupPassphraseAgain => 'Ripeti la passphrase';

  @override
  String get remoteBackupSaved => 'Backup della chiave salvato';

  @override
  String get remoteBackupWrong => 'Questa passphrase non apre il backup.';

  @override
  String get remoteBackupWrongFile =>
      'Questo non è un backup di chiave di ZigDash.';

  @override
  String get remotePlayOnly =>
      'Per ora il controllo remoto è nella versione Google Play di ZigDash.';

  @override
  String get remotePairTitle => 'Aggiungi il controllo remoto';

  @override
  String get remotePairBody =>
      'Quale casa è? ZigDash conserva l\'accesso remoto per questa.';

  @override
  String get remotePairNoHomes =>
      'Configura prima questa casa su questo telefono, a casa. Poi inquadra di nuovo il codice.';

  @override
  String get remotePairInvalid =>
      'Questo codice non è un codice di controllo remoto ZigDash, oppure è stato tagliato.';

  @override
  String remotePairDone(Object home) {
    return 'Controllo remoto attivo per $home';
  }

  @override
  String get remoteReconnectHub => 'Ricollega l\'hub';

  @override
  String get remoteTurnOffConfirm =>
      'Questo telefono lascia il controllo remoto e l\'hub si scollega dal relay. Un backup della chiave salvato da questo telefono smette di funzionare; gli altri telefoni mantengono l\'accesso finché non li rimuovi.';

  @override
  String remoteHomeId(Object id) {
    return 'ID della casa $id';
  }

  @override
  String get alertsHintTitle => 'Ricevi avvisi su questo telefono';

  @override
  String get alertsHintBody =>
      'Una perdita, fumo, monossido di carbonio, un limite di lettura, una porta aperta o una batteria scarica possono inviare una notifica a questo telefono, anche con ZigDash chiuso.';

  @override
  String get alertsHintButton => 'Configura gli avvisi';

  @override
  String get alertsHintNotNow => 'Non ora';

  @override
  String get guidedNoZ2mBody =>
      'Qui risponde un broker MQTT, ma Zigbee2MQTT non invia nulla su di esso. Controlla che Zigbee2MQTT sia avviato e usi questo broker, e che il topic di base corrisponda alle sue impostazioni. Se i tuoi dispositivi Zigbee sono in ZHA di Home Assistant, ZigDash non può vederli: funziona con Zigbee2MQTT.';

  @override
  String devicesOtherBaseBody(String found, String current) {
    return 'Zigbee2MQTT è su questo broker con il topic base «$found», ma questa casa cerca «$current».';
  }

  @override
  String devicesUseBase(String found) {
    return 'Usa «$found»';
  }

  @override
  String get devicesChangeConnection => 'Modifica connessione';

  @override
  String get updateAvailableTitle => 'È pronta una nuova versione di ZigDash';

  @override
  String get updateAvailableBody =>
      'Si scarica mentre continui a usare ZigDash.';

  @override
  String get updateAvailableButton => 'Aggiorna';

  @override
  String get updateDownloading => 'Download dell\'aggiornamento…';

  @override
  String get updateReadyTitle => 'Aggiornamento scaricato';

  @override
  String get updateReadyButton => 'Riavvia per completare';

  @override
  String get nfcWriteTag => 'Scrivi su tag NFC';

  @override
  String get nfcHoldTitle => 'Avvicina un tag al telefono';

  @override
  String nfcHoldBody(String name) {
    return 'Avvicina un adesivo NFC vuoto al retro del telefono. Toccarlo poi avvierà $name.';
  }

  @override
  String get nfcWrittenTitle => 'Tag pronto';

  @override
  String nfcWrittenBody(String name) {
    return 'Tocca questo tag con il telefono per avviare $name. Funziona anche con ZigDash chiuso.';
  }

  @override
  String get nfcFailedTitle => 'Impossibile scrivere il tag';

  @override
  String get nfcReadonlyBody =>
      'Questo tag è bloccato e non si può modificare. Provane un altro.';

  @override
  String get nfcTooSmallBody =>
      'Questo tag è troppo piccolo. Usa un adesivo NTAG213 o più grande.';

  @override
  String get nfcFailedBody =>
      'Tieni fermo il tag sul retro del telefono e riprova.';

  @override
  String get nfcOffTitle => 'L\'NFC è disattivato';

  @override
  String get nfcOffBody =>
      'Attiva l\'NFC nelle impostazioni di Android, poi riprova.';

  @override
  String get nfcNoneTitle => 'Nessun NFC su questo telefono';

  @override
  String get nfcNoneBody =>
      'Questo telefono non può leggere né scrivere tag NFC.';

  @override
  String get nfcWriteAnother => 'Scrivi un altro tag';

  @override
  String get nfcUnsupportedBody =>
      'Questo telefono non può scrivere questo tipo di tag (spesso MIFARE Classic). Usa un adesivo NTAG213, 215 o 216.';

  @override
  String get nfcTagsTitle => 'Tag NFC';

  @override
  String get nfcTagsSubtitle =>
      'Tag che avviano una scena o commutano un dispositivo';

  @override
  String get nfcTagsEmpty =>
      'Ancora nessun tag. Tieni premuto un riquadro di scena, luce, presa o tapparella e scegli Scrivi su tag NFC.';

  @override
  String get nfcTagRunsScene => 'Avvia la scena';

  @override
  String get nfcTagSwitches => 'Accende e spegne';

  @override
  String nfcTagWritten(String when) {
    return 'scritto $when';
  }

  @override
  String nfcTagLastTap(String when) {
    return 'ultimo tocco $when';
  }

  @override
  String get nfcTagNeverTapped => 'non ancora usato';

  @override
  String get nfcTagOffLabel => 'Disattivato';

  @override
  String get nfcTagRewrite => 'Riscrivi';

  @override
  String get nfcTagForget => 'Rimuovi dall\'elenco';

  @override
  String get nfcTagOffToast => 'Questo tag è disattivato in ZigDash';

  @override
  String get nfcTagsNote =>
      'Un tag disattivato non fa nulla su questo telefono. I tag scritti prima di questo elenco non compaiono: riscrivili una volta.';

  @override
  String get nfcPopupHeader => 'Tag ZigDash';

  @override
  String get nfcPopupRunning => 'In corso…';

  @override
  String get nfcPopupSwitching => 'Commutazione…';

  @override
  String get nfcPopupDone => 'Fatto';

  @override
  String get nfcPopupClosing => 'Si chiude tra 2 secondi';

  @override
  String get nfcPopupUnreachable =>
      'Questo telefono ora non raggiunge la casa. Controlla il Wi-Fi o attiva il controllo remoto.';

  @override
  String get nfcPopupOffBody =>
      'Non è stato commutato nulla. Riattivalo nelle impostazioni della casa, in Tag NFC.';

  @override
  String get nfcPopupOpenApp => 'Apri ZigDash';

  @override
  String get hubBackupTitle => 'Backup dell\'hub';

  @override
  String get hubBackupSettingsSubtitle =>
      'Una copia giornaliera della rete e dei nomi di Zigbee2MQTT';

  @override
  String get hubBackupIntro =>
      'ZigDash conserva una copia delle impostazioni di Zigbee2MQTT, della rete Zigbee e dei nomi dei dispositivi del tuo hub, così un hub ripristinato o cancellato può riavere la sua rete. Ogni giorno in cui apri ZigDash a casa viene fatta una nuova copia, e le ultime 7 restano su questo telefono.';

  @override
  String get hubBackupNone => 'Ancora nessun backup';

  @override
  String hubBackupLast(String when) {
    return 'Ultimo backup: $when';
  }

  @override
  String get hubBackupNow => 'Esegui backup ora';

  @override
  String get hubBackupMade => 'Backup eseguito.';

  @override
  String get hubBackupRefused =>
      'Zigbee2MQTT su questo hub non può fare backup.';

  @override
  String get hubBackupNoAnswer =>
      'Zigbee2MQTT non ha risposto. Controlla che sia in funzione e riprova.';

  @override
  String get hubBackupOffline =>
      'Questa casa non è connessa ora. Collegati e riprova.';

  @override
  String get hubBackupAway =>
      'I backup si fanno a casa: il relay non li trasporta.';

  @override
  String get hubBackupNoBroker =>
      'Questa casa si collega tramite la pagina web di Zigbee2MQTT. I backup richiedono il suo broker MQTT.';

  @override
  String get hubBackupKept => 'Conservati su questo telefono';

  @override
  String get hubBackupSaveCopy => 'Salva una copia';

  @override
  String get hubBackupSaved => 'Copia salvata.';

  @override
  String get hubBackupUnreadable =>
      'Questo backup non si può aprire su questo telefono.';

  @override
  String get hubBackupRestoreNote =>
      'Ripristina riporta un backup sull\'hub e riavvia Zigbee2MQTT. Salva una copia ti dà lo zip di backup di Zigbee2MQTT da conservare altrove.';

  @override
  String get hubBackupPrivate =>
      'Un backup contiene la chiave della tua rete Zigbee. Tieni private le copie salvate.';

  @override
  String get hubBackupRestore => 'Ripristina';

  @override
  String get hubBackupRestoreTitle => 'Ripristinare questo backup?';

  @override
  String hubBackupRestoreBody(String when) {
    return 'Le impostazioni di Zigbee2MQTT, la rete Zigbee e l\'elenco dei dispositivi tornano al $when. Zigbee2MQTT si riavvia, il che richiede circa un minuto. I dispositivi associati dopo questo backup andranno associati di nuovo.';
  }

  @override
  String get hubBackupRestoreExtensions =>
      'Per scrivere il backup, ZigDash aggiunge a Zigbee2MQTT una piccola estensione da usare una volta sola. Se le estensioni sono disattivate, prima le attiva, e Zigbee2MQTT si riavvia ancora una volta.';

  @override
  String get hubBackupRestoreStageAllow =>
      'Attivo le estensioni e riavvio Zigbee2MQTT…';

  @override
  String get hubBackupRestoreStageSend => 'Invio il backup all\'hub…';

  @override
  String get hubBackupRestoreStageRestart =>
      'Zigbee2MQTT si sta riavviando dal backup…';

  @override
  String get hubBackupRestored =>
      'Ripristinato. Zigbee2MQTT funziona dal backup.';

  @override
  String get hubBackupRestoreNotWritten =>
      'Il ripristino non è andato a buon fine e sull\'hub non è cambiato nulla. Riprova.';

  @override
  String get hubBackupRestoreRefused =>
      'Zigbee2MQTT non ha accettato l\'estensione di ripristino di ZigDash. Sull\'hub non è cambiato nulla.';

  @override
  String get hubBackupRestoreNotBack =>
      'Il backup è stato scritto, ma Zigbee2MQTT non si è riavviato. Riavvialo sull\'hub, poi controlla qui.';

  @override
  String get guideIntro => 'Troviamolo insieme, un passo alla volta.';

  @override
  String guideStep(int step, int total) {
    return 'Passo $step di $total';
  }

  @override
  String get guideNotHelped => 'Non è servito';

  @override
  String get guideBack => 'Indietro';

  @override
  String get guideSkipToHelp => 'Vai all\'aiuto';

  @override
  String get guideVpnTitle => 'Disattiva la VPN';

  @override
  String get guideIsolatedTitle => 'Connettiti al Wi-Fi principale';

  @override
  String get guideHubTitle => 'Il tuo hub è qui';

  @override
  String get guideWhichTitle =>
      'Cosa apri per aggiungere un dispositivo Zigbee?';

  @override
  String get guideWhichHa => 'Home Assistant';

  @override
  String get guideWhichZ2m => 'La pagina di Zigbee2MQTT';

  @override
  String get guideWhichSmlight => 'La pagina del mio hub SMLIGHT';

  @override
  String get guideWhichNothing => 'Ancora niente';

  @override
  String get guideHaTitle => 'Accedi a Home Assistant';

  @override
  String get guideHaBody =>
      'ZigDash può connettersi tramite Home Assistant con l\'accesso che usi già lì. Non serve la password del broker.';

  @override
  String get guideZhaTitle => 'Usi ZHA?';

  @override
  String get guideRunningTitle => 'Zigbee2MQTT è in funzione?';

  @override
  String get guideNotYetTitle => 'Prima configura Zigbee2MQTT';

  @override
  String get guideZ2mPageTitle => 'Apri la pagina di Zigbee2MQTT';

  @override
  String get guideZ2mPageBody =>
      'ZigDash chiede a Zigbee2MQTT dove si trova il suo broker. Scrivi l\'indirizzo della pagina come lo mostra il browser, per esempio 192.168.1.20:8080.';

  @override
  String get guideWiderTitle => 'Cerca in tutta la rete';

  @override
  String get guideWiderBody =>
      'ZigDash ha cercato tra gli indirizzi vicini al tuo telefono. Il Wi-Fi mesh e i router più grandi ne usano di più. Cercarli tutti richiede circa un minuto.';

  @override
  String get guideAddressTitle => 'Inserisci tu l\'indirizzo';

  @override
  String get guideHelpTitle => 'Ti aiutiamo noi';

  @override
  String get guideHelpBody =>
      'Ancora niente? Non fermarti qui. Chiedi al tuo assistente IA con il riepilogo che prepara ZigDash, o chiedi a noi: ogni messaggio riceve una risposta.';

  @override
  String get loginGuideTitle => 'Nessun accesso MQTT? Creane uno';

  @override
  String get loginGuidePick => 'Dove gira il tuo broker?';

  @override
  String get loginGuideHa1 =>
      'In Home Assistant apri il tuo profilo (il tuo nome in fondo alla barra laterale) e attiva la Modalità avanzata.';

  @override
  String get loginGuideHa2 =>
      'Vai in Impostazioni › Persone, apri la scheda Utenti e tocca Aggiungi utente.';

  @override
  String get loginGuideHa3 =>
      'Dagli un nome, per esempio zigdash, imposta una password e crealo. Non serve che sia amministratore.';

  @override
  String get loginGuideHa4 =>
      'Scrivi qui il suo nome utente (quello sotto Nome utente, in minuscolo, non il nome visualizzato) e la password. I nomi homeassistant e addons non funzionano.';

  @override
  String get loginGuidePi1 =>
      'Zigbee2MQTT accede già: il suo configuration.yaml ha utente e password sotto mqtt. Puoi usare quelli.';

  @override
  String get loginGuidePi2 =>
      'Oppure crea un nuovo utente sulla macchina dove gira Mosquitto. Chiede la password due volte:';

  @override
  String get loginGuidePi3 => 'Poi riavvia Mosquitto:';

  @override
  String get loginGuidePi4 =>
      'In Docker, esegui entrambi nel container, con il file che mosquitto.conf indica in password_file:';

  @override
  String get loginGuideSmlight1 =>
      'Apri la pagina web dell\'hub e vai in Settings › MQTT.';

  @override
  String get loginGuideSmlight2 =>
      'Copia il nome utente e la password mostrati, oppure attiva Allow Anonymous e salva.';

  @override
  String get loginGuideSmlight3 =>
      'Con Allow Anonymous attivo non serve alcun accesso:';

  @override
  String get loginTryAnonymous => 'Prova senza accesso';

  @override
  String get loginCopied => 'Copiato';

  @override
  String shortcutNudge(Object name) {
    return 'Controlla $name senza aprire ZigDash';
  }

  @override
  String get shortcutNudgeLater => 'Non ora';

  @override
  String get shortcutNudgeTile => 'Impostazioni rapide';

  @override
  String get shortcutNudgeWidget => 'Schermata Home';

  @override
  String get haWhereAsk => 'Dove apri Home Assistant?';

  @override
  String get haWhereHome => 'A casa';

  @override
  String get haWhereNabuCasa => 'Nabu Casa';

  @override
  String get haWhereDuckDns => 'DuckDNS';

  @override
  String get haWhereOwnDomain => 'Dominio proprio / Cloudflare';

  @override
  String get haWhereHomeHelp =>
      'A casa il suo indirizzo è tipo 192.168.1.20:8123. Lo trovi in Home Assistant in Impostazioni › Sistema › Rete, o nell\'app Home Assistant in Impostazioni › App complementare › il tuo server. Questo telefono deve essere sulla stessa Wi-Fi.';

  @override
  String get haWhereNabuCasaHelp =>
      'In Home Assistant, apri Impostazioni › Home Assistant Cloud e copia l\'indirizzo sotto Accesso remoto: https://….ui.nabu.casa. Funziona ovunque.';

  @override
  String get haWhereDuckDnsHelp =>
      'Il nome scelto su duckdns.org, con la porta di Home Assistant: myhome.duckdns.org:8123. Funziona ovunque.';

  @override
  String get haWhereOwnDomainHelp =>
      'L\'indirizzo con cui apri Home Assistant fuori casa, come ha.example.com. Con un tunnel Cloudflare, è il nome host impostato per Home Assistant in Cloudflare. Funziona ovunque.';

  @override
  String get remoteNowTitle => 'Come questo telefono raggiunge casa';

  @override
  String remoteNowHome(String address) {
    return 'A casa, direttamente al tuo broker su $address';
  }

  @override
  String remoteNowHomePage(String address) {
    return 'A casa, tramite la pagina Zigbee2MQTT su $address';
  }

  @override
  String remoteNowHomeHa(String address) {
    return 'A casa, tramite Home Assistant su $address';
  }

  @override
  String remoteNowOwn(String address) {
    return 'Fuori casa, tramite il tuo indirizzo $address';
  }

  @override
  String get remoteNowRelay => 'Fuori casa, tramite il relay di ZigDash';

  @override
  String get remoteNowOffline => 'Non connesso a casa tua in questo momento';

  @override
  String get remoteWaysTitle => 'Due modi per raggiungere casa da fuori';

  @override
  String get remoteWayOwnTitle => 'Il tuo indirizzo';

  @override
  String remoteWayOwnSet(String address) {
    return 'Gratis. Impostato su $address.';
  }

  @override
  String get remoteWayOwnUnset =>
      'Gratis. Tailscale, una VPN o una porta inoltrata: aggiungi l\'indirizzo alla connessione di questa casa.';

  @override
  String get remoteWayRelayBody =>
      'Tramite il relay cifrato di ZigDash. Niente VPN, niente da aprire sul router. Fa parte di Pro.';

  @override
  String get remoteStepsTitle => 'Cosa serve';

  @override
  String get remoteStepEngine => 'ZigDash Engine sul tuo hub (gratis)';

  @override
  String get remoteStepEngineInstall =>
      'Non ancora installato. Installalo in Automazioni.';

  @override
  String get remoteStepEngineTooOld =>
      'Lo Zigbee2MQTT di questo hub è troppo vecchio. Aggiorna prima Zigbee2MQTT.';

  @override
  String get remoteStepEngineLater => 'Si controlla quando sei a casa';

  @override
  String get remoteStepEngineSeen =>
      'Installato l\'ultima volta che questo telefono ha visto il tuo hub';

  @override
  String get remoteStepDone => 'Fatto';

  @override
  String get remoteStepProNeeded => 'Un solo pagamento, nessun canone mensile';

  @override
  String get remoteStepOnLater => 'Attivalo quando sei a casa';

  @override
  String remoteSeePro(String price) {
    return 'Vedi Pro · $price';
  }

  @override
  String get remoteUnfitHa =>
      'Questa casa si raggiunge tramite Home Assistant. Da fuori funziona quando funziona il tuo indirizzo di Home Assistant.';

  @override
  String get remoteUnfitZ2m =>
      'Questa casa si raggiunge tramite la pagina di Zigbee2MQTT. Il controllo remoto richiede una casa connessa al suo broker.';

  @override
  String proSale(int percent, String date) {
    return 'Offerta: $percent% di sconto fino al $date';
  }

  @override
  String proSaleNoEnd(int percent) {
    return 'Offerta: $percent% di sconto';
  }

  @override
  String get proSaleEnded => 'L\'offerta è terminata. Questo è il prezzo ora.';

  @override
  String get saleCardRemote =>
      'ZigDash Pro: controlla la tua casa da ovunque, e altro ancora.';

  @override
  String get saleCardHomeAssistant =>
      'ZigDash Pro: cronologia più lunga, più automazioni e altro ancora.';

  @override
  String get historyOnTitle => 'Guarda la tua casa nei giorni';

  @override
  String get historyOnBody =>
      'Attiva la cronologia per vedere temperature, consumi e porte nei giorni e nelle settimane, non solo ora. ZigDash Engine registra sul tuo hub, anche a telefono spento.';

  @override
  String get historyOnTurnOn => 'Attiva cronologia';

  @override
  String get historyOnLater => 'Non ora';

  @override
  String get historyOnWorking => 'Attivazione della cronologia…';

  @override
  String get historyOnConsentBody =>
      'ZigDash Engine registra la cronologia sul tuo hub, quindi continua anche a telefono spento. Il tuo Zigbee2MQTT blocca le estensioni, come le nuove installazioni: ZigDash attiverebbe «Consenti JavaScript esterno» e lo riavvierebbe.';

  @override
  String get historyOnAllow => 'Consenti e riavvia';

  @override
  String get historyOnBrokerBody =>
      'La cronologia passa dal tuo broker MQTT. ZigDash raggiunge questa casa tramite la pagina di Zigbee2MQTT, quindi aggiungi prima il broker.';

  @override
  String get historyOnAddBroker => 'Aggiungi il broker';

  @override
  String get historyOnPhoneBody =>
      'Il tuo hub non può eseguire ZigDash Engine. Questo telefono può registrare al suo posto finché ZigDash è aperto: ideale su un tablet a parete sempre acceso.';

  @override
  String get historyOnPhone => 'Registra su questo telefono';

  @override
  String get proTrialStartedTitle => 'Pro è attivo per 14 giorni';

  @override
  String get proTrialOfferTitle => 'Prova ZigDash Pro gratis per 14 giorni';

  @override
  String get proTrialWhat =>
      'La cronologia di 7 e 30 giorni, gli extra per il tablet a parete e più di tre automazioni.';

  @override
  String get proTrialNoPayment => 'Nessun pagamento, niente si rinnova.';

  @override
  String get proTrialStart => 'Inizia la prova';

  @override
  String get proTrialEndingTitle => 'La tua prova di Pro finisce tra 2 giorni';

  @override
  String proTrialKeep(String price) {
    return 'Tieni Pro · $price';
  }

  @override
  String get proTrialUsedHistory => 'la cronologia settimanale e mensile';

  @override
  String get proTrialUsedWall => 'gli extra per il tablet a parete';

  @override
  String get proTrialUsedAutomation => 'più di tre automazioni';

  @override
  String proTrialYouUsed(String features) {
    return 'Hai usato $features.';
  }

  @override
  String get proTrialAfterEnd =>
      'Dopo, tutto ciò che hai configurato resta; le viste settimana e mese e le nuove automazioni oltre la terza richiedono Pro.';

  @override
  String proTrialDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Prova: $days giorni rimasti',
      one: 'Prova: 1 giorno rimasto',
    );
    return '$_temp0';
  }

  @override
  String get proTrialEnded =>
      'La prova è finita. Tutto ciò che hai configurato è ancora lì.';

  @override
  String get engineSlimCard =>
      'Le automazioni girano sul tuo hub con ZigDash Engine. ZigDash lo installa lì quando salvi la prima.';

  @override
  String get engineAwayMakeAtHome =>
      'Crea le automazioni a casa: ZigDash installa allora il suo Engine sul tuo hub, tramite la rete di casa.';

  @override
  String get engineSheetSource => 'Vedi il codice sorgente su GitHub';

  @override
  String get engineSheetTitle => 'ZigDash Engine esegue le tue automazioni';

  @override
  String get engineSheetBody =>
      'ZigDash Engine è un singolo file open source che ZigDash aggiunge alla cartella di Zigbee2MQTT sul tuo hub. Esegue lì le tue automazioni, anche col telefono spento. Puoi rimuoverlo quando vuoi dalla scheda Automazioni.';

  @override
  String get engineSheetInstallSave => 'Installa e salva';

  @override
  String get engineSheetSaveOnly => 'Salva senza eseguire';

  @override
  String get engineSheetSave => 'Salva';

  @override
  String get engineSheetNoAnswer =>
      'Zigbee2MQTT sul tuo hub non ha risposto in tempo, quindi ZigDash non può installare il suo Engine ora. Salva ora e installalo dalla scheda Automazioni quando l\'hub risponde.';

  @override
  String get engineSheetSavedNotRunning =>
      'La tua automazione è salvata. Verrà eseguita quando ZigDash Engine sarà sul tuo hub.';

  @override
  String get engineWaitingTitle => 'Salvate prima, in attesa di ZigDash Engine';

  @override
  String get engineWaitingRun => 'Partirà dopo l\'installazione';

  @override
  String get engineWaitingPaused => 'Resta in pausa';

  @override
  String get autoNotRunTitle => 'Nessuna è ancora attiva';

  @override
  String get autoNotRunBody =>
      'Non attiva: ZigDash Engine non è sul tuo hub. Fino ad allora le conserva il tuo broker MQTT, e un broker senza persistenza le perde al riavvio.';

  @override
  String get autoNotRunning => 'Non attiva';

  @override
  String get historyUsePhoneInstead => 'Usa invece questo telefono';

  @override
  String get chatTitle => 'Chat (beta)';

  @override
  String get chatRowReady => 'Parla con la tua casa da Telegram';

  @override
  String get chatRowNoPro => 'Parte di ZigDash Pro (non inclusa nella prova)';

  @override
  String get chatRowNoRemote => 'Attiva prima il controllo remoto';

  @override
  String get chatRowNoEngine => 'Serve ZigDash Engine sul tuo hub';

  @override
  String get chatIntroTitle => 'Parla con la tua casa da Telegram';

  @override
  String get chatIntroBody =>
      'Invia al bot ZigDash Home su Telegram un messaggio come «la porta sul retro è aperta?» o «chiudi la tapparella dell\'ufficio», e la tua casa risponde. Legge ciò che riportano i tuoi dispositivi e la loro cronologia; con Lettura e controllo può anche comandare le luci, tapparelle, interruttori, prese e termostati che scegli.';

  @override
  String get chatIntroNever =>
      'Non apre, chiude o modifica mai serrature, valvole o sirene, e non cambia mai automazioni o impostazioni: per questo ti dice di aprire ZigDash.';

  @override
  String get chatIntroBeta =>
      'Gratis durante la beta: fino a 300 messaggi al mese per questa casa.';

  @override
  String get chatIntroWho =>
      'Chi legge i messaggi: Telegram, che li trasporta; il nostro server nell\'UE, che conserva la conversazione per 24 ore; e Anthropic (Claude) negli USA, che scrive le risposte. Ciò che Chat legge sulla tua casa fa la stessa strada.';

  @override
  String get chatPolicy => 'Come Chat tratta i tuoi dati';

  @override
  String get chatLinkedTitle => 'Account collegati';

  @override
  String get chatLinkedNone => 'Nessun account Telegram collegato per ora.';

  @override
  String get chatLinkedLoadFailed =>
      'Impossibile caricare gli account collegati. Controlla la connessione a internet.';

  @override
  String chatLinkedLine(String scope, String when) {
    return '$scope · ultimo uso $when';
  }

  @override
  String chatLinkedNeverUsed(String scope) {
    return '$scope · non ancora usato';
  }

  @override
  String get chatRemove => 'Rimuovi';

  @override
  String chatRemoveTitle(String name) {
    return 'Rimuovere $name?';
  }

  @override
  String get chatRemoveBody =>
      'Questo account Telegram non potrà più raggiungere la tua casa, e la sua conversazione viene eliminata.';

  @override
  String get chatRemovedLater =>
      'Rimosso. Il tuo hub lo dimenticherà la prossima volta che ZigDash sarà aperto a casa.';

  @override
  String get chatAuditTitle => 'Cosa ha fatto Chat';

  @override
  String get chatAuditShow => 'Mostra';

  @override
  String get chatAuditEmpty => 'Ancora niente.';

  @override
  String get chatAuditFailed =>
      'Il tuo hub non ha risposto. Riprova più tardi.';

  @override
  String chatAuditSent(String what) {
    return 'impostato: $what';
  }

  @override
  String get chatAuditNotSent => 'non inviato';

  @override
  String get chatLinkNew => 'Collega un account Telegram';

  @override
  String get chatLinkAnother => 'Collega un altro account Telegram';

  @override
  String get chatScopeRead => 'Lettura';

  @override
  String get chatScopeReadHelp => 'Risponde alle domande. Non cambia nulla.';

  @override
  String get chatScopeControl => 'Lettura e controllo';

  @override
  String get chatScopeControlHelp =>
      'Comanda anche i dispositivi che scegli qui sotto.';

  @override
  String get chatControlsTitle => 'Cosa può comandare Chat';

  @override
  String get chatControlsHelp =>
      'Attivi all\'inizio: luci e tapparelle sulle tue dashboard. Disattivati all\'inizio: interruttori e prese (possono alimentare una stufa, una caldaia o una pompa), termostati, cancelli e porte del garage. Serrature, valvole e sirene non sono mai elencate.';

  @override
  String get chatControlsEmpty => 'Ancora nessun dispositivo da scegliere.';

  @override
  String get chatKindLight => 'Luce';

  @override
  String get chatKindCover => 'Tapparella';

  @override
  String get chatKindSwitch => 'Interruttore o presa';

  @override
  String get chatKindThermostat => 'Termostato';

  @override
  String get chatGateNote => 'cancello o porta, disattivato all\'inizio';

  @override
  String get chatAgeAndAccount =>
      'Ogni persona collega il proprio account Telegram, con il proprio ambito. Le persone collegate devono avere almeno 16 anni. Chiunque usi un account Telegram collegato può fare ciò che il suo ambito consente. Anche Lettura mostra se c\'è qualcuno in casa e quali porte e finestre sono aperte.';

  @override
  String get chatEngineOld =>
      'ZigDash Engine sul tuo hub si sta aggiornando alla versione con Chat. Riprova tra un minuto.';

  @override
  String get chatLinkButton => 'Collega Telegram';

  @override
  String get chatLinkAway =>
      'Collega a casa: ZigDash lo configura sul tuo hub tramite la rete di casa.';

  @override
  String get chatCodeTitle => 'Completa in Telegram';

  @override
  String get chatCodeBody =>
      'In Telegram, tocca Avvia nel bot ZigDash Home. Ti invia un codice di 4 cifre: inseriscilo qui entro 10 minuti.';

  @override
  String get chatCodeHint => 'Codice di 4 cifre';

  @override
  String get chatCodeConfirm => 'Conferma';

  @override
  String get chatOpenTelegram => 'Riapri Telegram';

  @override
  String get chatLinkedDone =>
      'Collegato. Invia un messaggio al bot per provarlo.';

  @override
  String get chatFailUnreachable =>
      'Impossibile raggiungere i server di ZigDash. Controlla la connessione a internet e riprova.';

  @override
  String get chatFailLogin =>
      'Il relay non ha accettato l\'accesso remoto di questo telefono. Apri Controllo remoto, disattivalo e riattivalo.';

  @override
  String get chatFailPurchase =>
      'Google Play non conferma un acquisto di ZigDash Pro per questa casa.';

  @override
  String get chatFailTooMany => 'Troppi tentativi. Riprova tra un\'ora.';

  @override
  String get chatFailExpired => 'Il codice è scaduto. Ricomincia.';

  @override
  String get chatFailWrongCode =>
      'Non è il codice inviato dal bot. Controllalo e riprova.';

  @override
  String get chatFailRefused => 'Non ha funzionato. Riprova più tardi.';

  @override
  String get chatFailNotClaimed =>
      'Il bot non ha ancora ricevuto il codice. Apri Telegram, tocca Avvia nel bot ZigDash Home, poi inserisci il codice che ti invia.';

  @override
  String chatFailWrongCodeLeft(int count) {
    return 'Non è il codice inviato dal bot. Tentativi rimasti: $count.';
  }

  @override
  String get founderCodeAsk => 'Hai un codice fondatore?';

  @override
  String get founderCodeLabel => 'Codice fondatore';

  @override
  String get founderCodeUse => 'Usa il codice';

  @override
  String get founderCodeAtHome =>
      'Inseriscilo a casa, con ZigDash Engine sull\'hub: ZigDash configura il controllo remoto tramite la rete di casa.';

  @override
  String get founderCodeWrong =>
      'Questo non è un codice fondatore. Controllalo e riprova.';

  @override
  String get founderCodeUsed =>
      'Questo codice è già stato usato. Ogni codice vale una volta.';

  @override
  String get founderCodeDeadline =>
      'La data per inserire questo codice è passata. Chiedi più tempo da Ottieni aiuto.';

  @override
  String get founderCodeRevoked => 'Questo codice è stato ritirato.';

  @override
  String founderCodeDone(String date) {
    return 'Il tuo pass fondatore è attivo: controllo remoto e Chat per questa casa fino al $date.';
  }

  @override
  String founderEndsOn(String date) {
    return 'Il tuo pass fondatore termina il $date. Con ZigDash Pro tieni controllo remoto e Chat, senza riconfigurare nulla.';
  }

  @override
  String get founderGetPro => 'Ottieni Pro';

  @override
  String founderEnded(String date) {
    return 'Il tuo pass fondatore è terminato il $date. ZigDash Pro riporta controllo remoto e Chat, senza riconfigurare nulla.';
  }

  @override
  String get founderEndedNoDate =>
      'Il tuo pass fondatore è terminato. ZigDash Pro riporta controllo remoto e Chat, senza riconfigurare nulla.';

  @override
  String get founderDeleted =>
      'Il pass fondatore di questa casa è terminato e il suo controllo remoto è stato rimosso.';

  @override
  String get remoteRemoved =>
      'Il controllo remoto di questa casa è stato rimosso dal relay.';

  @override
  String get founderSetUpWithPro => 'Configura con Pro';

  @override
  String get founderUseProTitle => 'Usare il tuo acquisto Pro per questa casa?';

  @override
  String get founderUseProBody =>
      'Controllo remoto e Chat di questa casa passano al tuo acquisto Pro: stessi telefoni e collegamenti Chat, niente da riconfigurare. Un acquisto copre una casa.';

  @override
  String get founderUsePro => 'Usa Pro per questa casa';

  @override
  String get founderUpgraded => 'Questa casa ora usa il tuo acquisto Pro.';

  @override
  String get founderUpgradeTaken =>
      'Questo acquisto appartiene già a un\'altra casa.';

  @override
  String get founderUpgradeFailed =>
      'Impossibile passare questa casa al tuo acquisto Pro. Riprova più tardi.';

  @override
  String get remoteHubRefused => 'Il relay ha rifiutato l\'accesso dell\'hub';

  @override
  String get chatRowPassEnded =>
      'Pass fondatore terminato: puoi ancora rimuovere i collegamenti';

  @override
  String get chatFailPassEnded =>
      'Il pass fondatore di questa casa è terminato, quindi non si possono collegare nuovi account Telegram.';

  @override
  String get gateChipClosed => 'Chiuso';

  @override
  String get gateChipOpen => 'Aperto';

  @override
  String get gateChipOpening => 'In apertura';

  @override
  String get gateChipNoSensor => 'Nessun sensore';

  @override
  String get gateChipUnknown => 'Sconosciuto';

  @override
  String get gateChipNotPressed => 'Non premuto';

  @override
  String get gateChipCantReach => 'Cancello non raggiungibile';

  @override
  String get gateChipNotResponding => 'Non risponde';

  @override
  String get gateChipUpdateApp => 'Aggiorna ZigDash';

  @override
  String get gateChipChecking => 'Verifica…';

  @override
  String get gateActionOpen => 'Apri cancello';

  @override
  String get gateActionHold => 'Tieni premuto';

  @override
  String get gateActionPressed => 'Premuto';

  @override
  String get gateActionTryAgain => 'Riprova';

  @override
  String get gateActionPressing => 'Premendo…';

  @override
  String get gateWarnMayClose => 'Può fermare o chiudere il cancello';

  @override
  String gateHoldSemantics(String warning) {
    return 'Pressione lunga per azionare il cancello. $warning';
  }

  @override
  String get gateActionPress => 'Premi';

  @override
  String gatePressSemantics(String warning) {
    return 'Aziona il cancello. $warning';
  }

  @override
  String get gateOneTap => 'Premi con un tocco';

  @override
  String get gatePinWrong => 'PIN errato';

  @override
  String get gateSetupBack => 'Indietro';

  @override
  String get gateSetupNext => 'Avanti';

  @override
  String get gateSetupDone => 'Fatto';

  @override
  String get gateSetupEnterPin => 'Inserisci il PIN del cancello';

  @override
  String get gateSetupPinLabel => 'PIN';

  @override
  String get gateSetupTestTitle => 'Prova il relè';

  @override
  String get gateSetupTestBody =>
      'Prima scollega il filo del relè dalla centralina del cancello.';

  @override
  String get gateSetupTestButton => 'Filo scollegato: prova';

  @override
  String get gateSetupTestAgain => 'Prova di nuovo';

  @override
  String gateSetupTestWorks(String seconds) {
    return 'Funziona: spento da solo dopo $seconds s';
  }

  @override
  String get gateSetupTestDidNotEnd =>
      'Il relè non ha terminato l\'impulso da solo';

  @override
  String get gateSetupTestNoAnswer => 'Nessuna risposta dal relè';

  @override
  String get gateSetupTestSettings =>
      'Il relè non ha mantenuto le impostazioni di accensione';

  @override
  String get gateSetupInputTitle => 'Premi due volte';

  @override
  String get gateSetupInputBody =>
      'Collega il filo. Cancello chiuso, nessuno vicino.';

  @override
  String get gateSetupPress => 'Premi';

  @override
  String get gateSetupPressAgain => 'Premi di nuovo';

  @override
  String gateSetupPressAgainIn(int seconds) {
    return 'Premi di nuovo tra $seconds s';
  }

  @override
  String get gateSetupPress1Done =>
      'Pressione 1: fatta. Premi di nuovo mentre si muove.';

  @override
  String get gateSetupAfterSecond => 'Dopo la seconda pressione, il cancello…';

  @override
  String get gateSetupStopped => 'Si è fermato o è tornato indietro';

  @override
  String get gateSetupKeptOpening => 'Ha continuato ad aprirsi';

  @override
  String get gateSetupDidNotMove => 'Non si è mosso: controlla i collegamenti';

  @override
  String get gateSetupFullyOpenBody =>
      'Aspetta che sia tutto aperto, poi premi ancora una volta.';

  @override
  String get gateSetupAfterFullyOpen => 'Dopo quella pressione, il cancello…';

  @override
  String get gateSetupStayedOpen => 'È rimasto aperto';

  @override
  String get gateSetupInputOpen => 'Ingresso APRE: un tocco apre';

  @override
  String get gateSetupInputStep => 'Ingresso passo-passo';

  @override
  String get gateSetupSensorTitle => 'Sensore porta';

  @override
  String get gateSetupSensorBody =>
      'Aspetta che il cancello sia del tutto chiuso.';

  @override
  String get gateSetupNoSensor => 'Nessun sensore';

  @override
  String get gateSetupNoSensorStep => 'Ogni pressione richiede 1 s di tenuta';

  @override
  String get gateSetupSensorWaiting => 'In attesa';

  @override
  String get gateSetupSensorReady => 'Pronto';

  @override
  String get gateSetupSaveFailed => 'Impossibile salvare sull\'hub';

  @override
  String get gateSetupBlockersTitle => 'Prima di iniziare';

  @override
  String get gateSetupCheckAgain => 'Verifica di nuovo';

  @override
  String get gateSetupBlockEngineOff => 'Attiva ZigDash Engine';

  @override
  String get gateSetupBlockNotHome => 'Collegati al Wi-Fi di casa';

  @override
  String get gateSetupBlockRule =>
      'Rimuovi regole, programmi e chiusura automatica che usano questo relè';

  @override
  String get gateSetupBlockGroup => 'Togli questo relè dai suoi gruppi Zigbee';

  @override
  String get gateSetupErrExpired =>
      'Troppo tempo dalle pressioni: premi di nuovo due volte';

  @override
  String get gateSetupErrNoAnswer => 'L\'hub non ha risposto';

  @override
  String get gateSetupRewire =>
      'Controlla i collegamenti, poi premi di nuovo due volte.';

  @override
  String get gateSetupFullyOpenPress => 'Tutto aperto: premi';

  @override
  String get gateSetupSensorClosedButton => 'Tutto chiuso';

  @override
  String get gateSetupSensorCycle =>
      'Ora aprilo e richiudilo con il suo telecomando.';

  @override
  String get gateSetupSensorClosedAgain => 'Di nuovo chiuso';

  @override
  String get gateSetupSensorMismatch =>
      'Il sensore non corrispondeva. Chiudi del tutto il cancello e ricomincia.';

  @override
  String get gateSetupSensorNoReading => 'Ancora nessuna lettura dal sensore';

  @override
  String get gateSetupErrPinExists =>
      'Questa casa ha già un PIN del cancello: inseriscilo';

  @override
  String get gateSetupStartAgain => 'Ricomincia';

  @override
  String get gateSetupStillOpen => 'Ancora salvato come ingresso APRE: riprova';

  @override
  String get shortcutGateOpenApp => 'Apri ZigDash per premere';

  @override
  String get shortcutGateJustPressed => 'Appena premuto';

  @override
  String get shortcutAppOnly => 'Solo nell\'app';

  @override
  String get scenesGatesSkipped => 'I cancelli sono esclusi dalle scene';

  @override
  String get controlGateRefused =>
      'I cancelli si aprono dal loro riquadro cancello';

  @override
  String get controlNotSent => 'Modifica non inviata, riprova';

  @override
  String get panelFormGateTopic => 'Questo topic può azionare un cancello';

  @override
  String get gateSetupEntry => 'Questo relè apre un cancello';

  @override
  String get pairChipDevice => 'Dispositivo';

  @override
  String get pairChipGate => 'Cancello';

  @override
  String get gatePairSetUp => 'Configura';

  @override
  String get gatePairSettingUp => 'Configurazione…';

  @override
  String get gatePairAlreadyGate => 'È già un cancello';

  @override
  String get gatePairNotRelay => 'Non è un interruttore per cancello';

  @override
  String get pairFailed => 'Abbinamento non riuscito';

  @override
  String get pairNothingJoined => 'Nessun dispositivo abbinato';

  @override
  String get gateDefaultName => 'Cancello';

  @override
  String get gatePageSetup => 'Configurazione del cancello';

  @override
  String get gatePageSettings => 'Impostazioni del cancello';

  @override
  String get gateNotifications => 'Avvisi del cancello';

  @override
  String get gateNotificationsSetUp => 'Configura gli avvisi';

  @override
  String gateLastSeen(String age) {
    return 'Visto l\'ultima volta $age';
  }

  @override
  String get gateCauseHubOff => 'L\'hub è spento';

  @override
  String get gateCauseHubOutdated => 'L\'hub va aggiornato';

  @override
  String get gateCauseHubNotSetUp => 'L\'hub va configurato';

  @override
  String get gateCauseSettingsMissing =>
      'Impostazioni del cancello mancanti sull\'hub';

  @override
  String get gateSetupInputBodyAgain => 'Cancello chiuso, nessuno vicino.';

  @override
  String get gateEngineTurnOn => 'Attiva';

  @override
  String get gateEngineUpdate => 'Aggiorna';

  @override
  String get gateChipAtHomeOnly => 'Solo a casa';

  @override
  String get gateOpenAutomations => 'Apri Automazioni';

  @override
  String get gateHistoryOpened => 'Aperto';

  @override
  String get gateHistoryLeftOpen => 'Rimasto aperto';

  @override
  String gateHistoryMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get gateHistoryRemote => 'Telecomando o pulsante del cancello';

  @override
  String get gateHistoryMayBeOpen => 'Cancello forse aperto';

  @override
  String gateHistoryNameAway(String name) {
    return '$name · fuori casa';
  }

  @override
  String get gateHistoryAPhone => 'un telefono';

  @override
  String get settingsPhoneName => 'Nome di questo telefono';

  @override
  String alertGateOpened(String name, String by) {
    return '🚪 $name aperto da $by';
  }

  @override
  String alertGatePressed(String name, String by) {
    return '🚪 $name premuto da $by';
  }

  @override
  String alertGateLeftOpen(String name) {
    return '🚪 $name rimasto aperto';
  }

  @override
  String get topBarAdd => 'Aggiungi';

  @override
  String get topBarManage => 'Gestisci';

  @override
  String get addMenuScene => 'Aggiungi scena';

  @override
  String get addMenuAutomation => 'Aggiungi automazione';

  @override
  String get addMenuShareHome => 'Condividi questa casa';

  @override
  String get moreMenuExportImport => 'Esporta e importa';

  @override
  String get topBarCloseMenu => 'Chiudi menu';

  @override
  String get pairPressButton => 'Premi il pulsante del dispositivo';

  @override
  String get pairJoining => 'Abbinamento…';

  @override
  String get pairSearching => 'Ricerca…';

  @override
  String get pairAddToDashboard => 'Aggiungi alla dashboard';

  @override
  String get pairAdded => 'Aggiunto';

  @override
  String get pairOnDashboard => 'In una dashboard';

  @override
  String alertGateButtonBattery(String name) {
    return '🔋 Il pulsante di $name ha bisogno di una pila nuova';
  }

  @override
  String get gateHistoryJustPressed => 'Non premuto: premuto un attimo fa';

  @override
  String get gateHistoryTooLate => 'Non premuto: arrivato troppo tardi';

  @override
  String get gateHistoryTooMany =>
      'Non premuto: troppe pressioni in quest\'ora';

  @override
  String get gateButtonsTitle => 'Pulsanti';

  @override
  String get gateButtonsNone => 'Nessuno';

  @override
  String gateButtonsCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n pulsanti',
      one: '1 pulsante',
    );
    return '$_temp0';
  }

  @override
  String get gateButtonsAdd => 'Aggiungi un pulsante';

  @override
  String get gateButtonsRemove => 'Rimuovi';

  @override
  String get gateButtonsPick => 'Quale pulsante?';

  @override
  String get gateButtonsPairFirst =>
      'Prima associa un pulsante SONOFF SNZB-01P.';

  @override
  String get gateButtonsPressOnce => 'Premi il pulsante una volta';

  @override
  String get gateButtonsAnyone => 'Chi lo ha può aprire il cancello.';

  @override
  String get gateButtonsTest => 'Ora premilo 3 volte da dove lo userai';

  @override
  String gateButtonsTestCount(int n) {
    return '$n di 3';
  }

  @override
  String get gateButtonsWorks => 'Funziona da lì';

  @override
  String get gateButtonsHowTo =>
      'Una pressione funziona come il telecomando del cancello.';

  @override
  String get gateButtonsDone => 'Fatto';

  @override
  String get gateButtonsLater => 'Più tardi';

  @override
  String get gateButtonsAtHome =>
      'I pulsanti si configurano a casa, sul Wi-Fi di casa.';

  @override
  String get gateButtonsNotSaved => 'Non salvato. Riprova.';

  @override
  String gatePeopleStopped(String gate) {
    return '$gate non si apre più per People.';
  }

  @override
  String gatePeopleWillStop(String gate) {
    return '$gate smetterà di aprirsi per People.';
  }

  @override
  String get peopleTitle => 'People';

  @override
  String get peopleCheckingBroker => 'Verifica del tuo broker…';

  @override
  String get peopleBrokerNoAnswer =>
      'Il tuo broker non ha risposto. Riprova a casa.';

  @override
  String get peopleAgree => 'Accetto';

  @override
  String get peopleNumber => 'Il tuo numero di cellulare';

  @override
  String get peopleEmail => 'Il tuo indirizzo email';

  @override
  String get peopleEmailCode => 'Codice dall\'email';

  @override
  String get peopleBadEmail => 'Inserisci un indirizzo email';

  @override
  String get peopleSendCode => 'Invia codice';

  @override
  String get peopleCodeAgain => 'Invia un nuovo codice';

  @override
  String get peopleCode => 'Codice dall\'SMS';

  @override
  String get peopleSignIn => 'Accedi';

  @override
  String get peopleBadNumber => 'Inserisci un cellulare israeliano (05…).';

  @override
  String get peopleTooMany => 'Troppi codici. Riprova più tardi.';

  @override
  String get peopleSendDown =>
      'Impossibile inviare codici ora. Riprova più tardi.';

  @override
  String get peopleWrongCode => 'Codice errato.';

  @override
  String get peopleDeviceTaken =>
      'Questo telefono ha bisogno di un nuovo codice. Invialo di nuovo.';

  @override
  String get peopleUnreachable => 'ZigDash non è raggiungibile. Riprova.';

  @override
  String get peopleRefused => 'Non ha funzionato. Riprova.';

  @override
  String get peopleOwned => 'Questa casa ha già un proprietario.';

  @override
  String get peopleNotOffered =>
      'Per ora People viene configurato da un installatore.';

  @override
  String get peopleTurningOn => 'Attivazione di People…';

  @override
  String get peopleHubNoAnswer => 'L\'hub non ha risposto. Riprova.';

  @override
  String peopleAutoClose(String gate) {
    return '$gate si chiude da solo?';
  }

  @override
  String get peopleYes => 'Sì';

  @override
  String get peopleNo => 'No';

  @override
  String get peopleEveryone => 'Ci sono tutti?';

  @override
  String get peopleEveryoneNone =>
      'Nessun telefono riceve ancora gli avvisi del cancello.';

  @override
  String get peopleEveryoneYes => 'Ci sono tutti';

  @override
  String get peopleTurnOff => 'Disattivare People?';

  @override
  String get peopleTurnOffYes => 'Disattiva';

  @override
  String get peopleBrokerWarning =>
      'Il tuo broker fa entrare chiunque. Attiva una password.';

  @override
  String get peopleWaiting => 'Questo telefono attende l\'approvazione.';

  @override
  String get peopleRevoked => 'Questo telefono è stato rimosso.';

  @override
  String peopleSignedInAs(String contact) {
    return 'Accesso come $contact';
  }

  @override
  String get peopleContinue => 'Continua';

  @override
  String get peopleNotYou => 'Non sei tu? Accedi di nuovo';

  @override
  String get peopleDropLater => 'Server non raggiunto; finirà più tardi';

  @override
  String get peopleInviteTitle => 'Invito';

  @override
  String get peopleInviteGone => 'Questo invito non funziona più';

  @override
  String get setupGateSignIn => 'Invitato a un cancello? Accedi';

  @override
  String get peopleSignInNone =>
      'Qui non c\'è nessun cancello condiviso con te. Se hai un invito, apri il suo link.';

  @override
  String get peopleSignInEmailHint => 'L\'indirizzo a cui è arrivato l\'invito';

  @override
  String get peopleHomePending =>
      'In attesa che il proprietario approvi questo telefono';

  @override
  String get peoplePressBusy => 'Appena premuto';

  @override
  String get peoplePressMayBeOpen => 'Forse è già aperto';

  @override
  String get peoplePressLate => 'Troppo tardi. Riprova';

  @override
  String get peoplePressLimit => 'Troppe pressioni per ora';

  @override
  String get peoplePressNotPeople => 'Non aperto per te';

  @override
  String get peoplePressRefused => 'Non premuto';

  @override
  String get peoplePressNotConfirmed => 'Non confermato, controlla il cancello';

  @override
  String get peoplePressWait => 'Un momento';

  @override
  String get peopleGateAccess => 'Accesso ai cancelli';

  @override
  String get peopleSignOut => 'Esci';

  @override
  String get peopleDeleteAccount => 'Elimina il mio account';

  @override
  String get peopleDeleteConfirm => 'Eliminare il tuo account per i cancelli?';

  @override
  String get peopleDeletePending => 'Prima approva questo telefono';

  @override
  String get peopleDeleteOwner => 'Possiedi una casa; prima trasferiscila';

  @override
  String get peopleDeleteOwnerConfirm =>
      'People si spegne nelle tue case e tutte le persone che hai invitato perdono l\'accesso.';

  @override
  String get peopleDeleteSignedOut => 'Disconnesso. Prima accedi di nuovo';

  @override
  String peopleNoticePhoneWaiting(String name) {
    return 'Il nuovo telefono di $name attende l\'approvazione';
  }

  @override
  String get peopleNoticePhoneWaitingAnon =>
      'Un nuovo telefono attende l\'approvazione';

  @override
  String peopleNoticeInviteAccepted(String name) {
    return '$name ha accettato il tuo invito';
  }

  @override
  String get peopleNoticeInviteAcceptedAnon =>
      'Il tuo invito è stato accettato';

  @override
  String get peopleNoticeLink => 'Un link';

  @override
  String peopleNoticeLinkOpened(String label, String gate) {
    return '$label ha aperto $gate';
  }

  @override
  String peopleNoticeLinkUnconfirmed(String label, String gate) {
    return '$label ha premuto $gate, non confermato';
  }

  @override
  String peopleNoticeLinkRefused(String label, String gate) {
    return '$label non è riuscito ad aprire $gate';
  }

  @override
  String peopleNoticeMovePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Il proprietario della casa cambia il $dateString';
  }

  @override
  String get peopleNoticeMovePendingSoon =>
      'Il proprietario della casa cambia a breve';

  @override
  String peopleNoticePhonePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Un nuovo telefono diventa quello del proprietario il $dateString';
  }

  @override
  String get peopleNoticePhonePendingSoon =>
      'Un nuovo telefono diventa quello del proprietario';

  @override
  String get peopleNoticesChannel => 'Accesso ai cancelli';

  @override
  String get peopleNoticesChannelDescription =>
      'Telefoni in attesa, inviti, link e trasferimenti';

  @override
  String get peopleInviteIntro => 'Hai un invito per aprire un cancello';

  @override
  String get peopleInviteAccept => 'Accetta l\'invito';

  @override
  String get peopleHomeNameEmpty => 'Dai un nome a questa casa';

  @override
  String get peopleHomeName => 'Nome della casa';

  @override
  String get peopleWaitingList => 'In attesa';

  @override
  String get peopleMembersList => 'Persone';

  @override
  String get peopleSearch => 'Cerca';

  @override
  String get peopleSearchNone => 'Nessuno trovato';

  @override
  String get peopleLinksEnded => 'Link terminati';

  @override
  String get peopleInvitedList => 'Invitati';

  @override
  String get peopleApprove => 'Approva';

  @override
  String get peopleReject => 'Rifiuta';

  @override
  String peopleSaysModel(String model) {
    return 'Dichiara: $model';
  }

  @override
  String peopleApproveConfirm(String name, String model) {
    return 'Lasciare che il telefono di $name ($model) apra i tuoi cancelli?';
  }

  @override
  String peopleApproveConfirmNoModel(String name) {
    return 'Lasciare che il telefono di $name apra i tuoi cancelli?';
  }

  @override
  String get peopleOwnerRole => 'Proprietario';

  @override
  String get peopleMemberRole => 'Membro';

  @override
  String get peopleNoName => 'Senza nome';

  @override
  String get peopleMemberName => 'Nome';

  @override
  String get peopleRemove => 'Rimuovi';

  @override
  String peopleRemoveConfirm(String name) {
    return 'Rimuovere $name?';
  }

  @override
  String get peopleCancelInvite => 'Annulla invito';

  @override
  String peopleInviteUntil(String when) {
    return 'Fino a $when';
  }

  @override
  String get peopleInviteAdd => 'Invita';

  @override
  String get peopleInviteName => 'Il suo nome';

  @override
  String get peopleInviteNumber => 'Il suo cellulare';

  @override
  String get peopleInviteEmail => 'Il suo indirizzo email';

  @override
  String get peopleNext => 'Avanti';

  @override
  String get peopleInviteSend => 'Invia invito';

  @override
  String get peopleInviteBadName => 'Inserisci un nome';

  @override
  String get peopleInviteMember => 'Già in questa casa';

  @override
  String get peopleInviteTooMany => 'Troppi inviti oggi';

  @override
  String get peopleInviteSendDown => 'Impossibile inviare l\'invito ora';

  @override
  String get peopleSignedOut => 'Disconnesso. Accedi di nuovo';

  @override
  String get peopleWaitMoment => 'Un momento';

  @override
  String get peopleLinksList => 'Link';

  @override
  String get peopleLinkNew => 'Nuovo link';

  @override
  String get peopleLinkGate => 'Quale cancello?';

  @override
  String get peopleLinkGateNoName => 'Cancello';

  @override
  String get peopleLinkLabel => 'Etichetta';

  @override
  String get peopleLinkBadLabel => 'Lettere, cifre e spazi';

  @override
  String get peopleLinkDays => 'Giorni';

  @override
  String get peopleLinkPresses => 'Pressioni';

  @override
  String get peopleLinkMake => 'Crea link';

  @override
  String get peopleLinkAnyone =>
      'Chiunque abbia questo link può aprire il cancello';

  @override
  String get peopleLinkSendBy => 'Invialo via WhatsApp o SMS, non via email';

  @override
  String get peopleLinkShare => 'Condividi';

  @override
  String get peopleLinkEnded => 'Terminato';

  @override
  String get peopleLinkRevoke => 'Revoca';

  @override
  String get peopleLinkNotPeopleGate => 'Questo cancello non è aperto a People';

  @override
  String get peopleLinkOffline => 'L\'hub non è raggiungibile';

  @override
  String get peopleLinkTooManyLive => 'Troppi link attivi';

  @override
  String get peopleLinkTooMany => 'Troppi link in quest\'ora';

  @override
  String peopleLinkPressesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ancora $count pressioni',
      one: 'Ancora 1 pressione',
    );
    return '$_temp0';
  }

  @override
  String peopleLinkRevokeConfirm(String label) {
    return 'Revocare $label?';
  }

  @override
  String get peopleLinkCopied => 'Link copiato';

  @override
  String peopleLinkUntil(String when) {
    return 'Fino a $when';
  }

  @override
  String get peopleTryLater => 'Riprova più tardi';

  @override
  String alertGateOpenedViaPeople(String name) {
    return '🚪 $name aperto tramite People';
  }

  @override
  String alertPeopleCapReached(String name) {
    return '🚪 $name: limite di People raggiunto';
  }

  @override
  String alertPeopleDigestPresses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Oggi: $count pressioni tramite People',
      one: 'Oggi: 1 pressione tramite People',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestCapHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Oggi: limite di People raggiunto $count volte',
      one: 'Oggi: limite di People raggiunto una volta',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestStateAnswers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Oggi: stato del cancello chiesto $count volte',
      one: 'Oggi: stato del cancello chiesto una volta',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleOwnerMove(String masked, DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'La proprietà passa a $masked il $dateString';
  }

  @override
  String alertPeopleOwnerMoveSoon(String masked) {
    return 'La proprietà passa a $masked';
  }

  @override
  String alertPeopleOwnerPhone(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Nuovo telefono del proprietario il $dateString';
  }

  @override
  String get alertPeopleMoveCancelled => 'Trasferimento di proprietà annullato';

  @override
  String get peopleMoveTitle => 'Trasferimento di proprietà';

  @override
  String get peopleMoveCancel => 'Annullalo';

  @override
  String get peopleMoveCancelConfirm => 'Annullare questo trasferimento?';

  @override
  String get peopleMoveKeep => 'Mantienilo';

  @override
  String get peopleMoveCancelled => 'Annullato';

  @override
  String get peopleMoveNothing => 'Niente da annullare';

  @override
  String get peopleMoveNotPhone => 'Non è un telefono di questa casa';

  @override
  String get peopleLimits => 'Limiti';

  @override
  String peopleLimitsChip(int hour, int day) {
    return '$hour/h · $day/giorno';
  }

  @override
  String get peopleLimitsSaved => 'Salvato';

  @override
  String get peopleLimitsNotSaved => 'Non salvato';

  @override
  String get peopleLimitsSent => 'Inviato';

  @override
  String get gateHistoryPeople => 'People';

  @override
  String gateHistoryNamePeople(String name) {
    return '$name · People';
  }

  @override
  String gateHistoryToday(int count) {
    return '$count oggi';
  }

  @override
  String get peopleBrokerAddLogin =>
      'Il tuo hub fa entrare chiunque. Aggiungi un utente e una password sull\'hub, poi inseriscili qui.';

  @override
  String get peopleBrokerAddLoginSmlight =>
      'SMLIGHT: Settings › MQTT › MQTT User Settings, poi Save';

  @override
  String get peopleBrokerPassword => 'Password';

  @override
  String get peopleBrokerAnonOff =>
      'Ora disattiva Allow Anonymous sul tuo hub.';

  @override
  String get peopleBrokerAnonOffSmlight =>
      'SMLIGHT: Settings › MQTT › Mosquitto MQTT Broker';

  @override
  String get peopleBrokerCheckAgain => 'Controlla di nuovo';

  @override
  String get peopleBrokerOneMoment => 'Un momento…';

  @override
  String get peopleBrokerNotChecked =>
      'Il tuo hub non controlla ancora le password. Salva prima l\'utente sull\'hub.';

  @override
  String get peopleBrokerLoginRefused => 'Questo accesso non ha funzionato.';

  @override
  String get peopleZ2mUnreached => 'Impossibile raggiungere Zigbee2MQTT.';

  @override
  String get peopleZ2mRefused => 'Zigbee2MQTT non ha accettato l\'accesso.';

  @override
  String get peopleZ2mNotKept =>
      'Zigbee2MQTT non ha mantenuto l\'accesso. Impostalo in Zigbee2MQTT › Settings › MQTT.';

  @override
  String get peopleZ2mNotBack =>
      'Zigbee2MQTT non è tornato. In Zigbee2MQTT › Settings › MQTT, controlla l\'utente.';

  @override
  String get peopleBrokerStillOpen => 'Fa ancora entrare chiunque.';

  @override
  String get joinHomeUpdateLogin => 'Aggiorna l\'accesso';

  @override
  String get peopleHomeOffline => 'La casa è offline.';

  @override
  String get peopleHomeNoGateReady =>
      'Nessun cancello è ancora pronto. Chiedi al proprietario della casa.';

  @override
  String get peopleNoGateShareable =>
      'Nessun cancello può ancora essere condiviso.';

  @override
  String peopleNoGateSetUp(String gate) {
    return 'Nessun cancello può ancora essere condiviso. Configura $gate.';
  }

  @override
  String remoteAlready(String remote, String add) {
    return 'Questa casa ha già il controllo remoto. Su un telefono che ce l\'ha: $remote → $add.';
  }

  @override
  String get remoteStartOver => 'Ricomincia';

  @override
  String get remoteStartOverAsk =>
      'Gli altri telefoni perdono il controllo remoto. People si disattiva.';

  @override
  String get networkMapTitle => 'Mappa della rete';

  @override
  String get networkMapReading => 'Lettura della tua rete Zigbee';

  @override
  String get networkMapReadingHint => 'Può richiedere qualche minuto.';

  @override
  String get networkMapFailed => 'Impossibile leggere la rete. Riprova.';

  @override
  String get networkMapAway => 'Aprilo a casa per leggere la rete.';

  @override
  String networkMapDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivi',
      one: '1 dispositivo',
    );
    return '$_temp0';
  }

  @override
  String get networkMapHub => 'Hub';

  @override
  String get networkMapThrough => 'Si collega tramite';

  @override
  String get networkMapSignal => 'Segnale';

  @override
  String get networkMapLastSeen => 'Visto l\'ultima volta';

  @override
  String get networkMapWeak => 'Segnale debole';

  @override
  String get networkMapNoReply => 'Non ha risposto';

  @override
  String get networkMapNotSeen => 'Non visto in questa lettura';

  @override
  String get networkMapNoPath => 'Nessun percorso verso l\'hub';

  @override
  String get networkMapShare => 'Condividi immagine';

  @override
  String get networkMapShareTitle => 'La mia rete Zigbee';

  @override
  String networkMapShareDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'dispositivi',
      one: 'dispositivo',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareRouters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'router',
      one: 'router',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareWeak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'collegamenti deboli',
      one: 'collegamento debole',
    );
    return '$_temp0';
  }

  @override
  String get networkMapDemo => 'Demo';

  @override
  String networkMapShareText(String link) {
    return 'La mia rete Zigbee, fatta con ZigDash $link';
  }

  @override
  String get networkMapShareFailed => 'Impossibile condividere l\'immagine.';

  @override
  String get networkMapStarAsk =>
      'Ti piace ZigDash? Dagli una stella su GitHub.';

  @override
  String get networkMapStar => 'Stella';

  @override
  String get networkMapRouter => 'Router';

  @override
  String get networkMapDevice => 'Dispositivo';

  @override
  String get proRestoreNoneIos =>
      'Nessun acquisto di ZigDash Pro trovato per questo ID Apple.';

  @override
  String get proRestoreFailedIos =>
      'Impossibile contattare l\'App Store. Riprova tra un momento.';

  @override
  String get panelToggleNoState => '(nessuno stato)';

  @override
  String get panelToggleError => 'err';

  @override
  String get diagResolveLocalNameIos =>
      'Il telefono non ha trovato questo nome. Controlla che sia scritto bene, oppure inserisci l\'indirizzo IP (Home Assistant lo mostra in Impostazioni › Sistema › Rete).';

  @override
  String get reminderNoPermissionIos =>
      'Le notifiche di ZigDash sono disattivate, quindi niente promemoria. Puoi attivarle in Impostazioni › ZigDash › Notifiche.';

  @override
  String get setupLocalNetworkIos =>
      'ZigDash ha bisogno dell\'accesso alla rete locale per trovare il tuo hub. Se hai detto di no, consentilo in Impostazioni › Privacy e sicurezza › Rete locale.';

  @override
  String setupAddressNotResolvedHaIos(String host, String button) {
    return '$host non si trova da questo telefono. Tocca $button qui sopra e usa l\'indirizzo con cui apri Home Assistant nel browser, oppure scrivi qui il suo indirizzo IP. Home Assistant lo mostra in Impostazioni › Sistema › Rete.';
  }

  @override
  String setupAddressNotResolvedIos(String host) {
    return 'Impossibile risolvere $host. Controlla il nome o prova invece con l\'indirizzo IP. Home Assistant lo mostra in Impostazioni › Sistema › Rete.';
  }

  @override
  String get tipNumberAddressBodyIos =>
      'Se il nome non funziona, prova l\'indirizzo numerico dell\'hub, come 192.168.1.20.';

  @override
  String get wallFullscreenSubtitleIos =>
      'Nasconde anche la barra di stato; l\'indicatore Home si attenua.';

  @override
  String get kioskPinForgotBodyIos =>
      'Un PIN dimenticato si può reimpostare solo eliminando e reinstallando ZigDash, il che rimuove questa casa se non hai un backup. Esportane uno prima di impostare un PIN.';

  @override
  String get kioskGuidedAccessTitle => 'Blocca su ZigDash con Accesso Guidato';

  @override
  String get kioskGuidedAccess =>
      'iOS tiene ZigDash sullo schermo finché non termini l\'Accesso Guidato: attivalo in Impostazioni › Accessibilità › Accesso Guidato, poi premi tre volte il tasto laterale in ZigDash.';

  @override
  String get proFreeBodyIos =>
      'Configurazione, dashboard, il controllo di ogni dispositivo, tre automazioni per casa e lo schermo a parete restano gratuiti. Niente di ciò che usi oggi verrà bloccato.';

  @override
  String get proOnceIos =>
      'Un solo pagamento, nessun abbonamento. L\'hai acquistato su un altro iPhone o iPad con lo stesso Account Apple? Si sblocca da solo, oppure tocca Ripristina acquisto.';

  @override
  String get engineIntroTitle =>
      'Le automazioni girano sull\'hub, non sul telefono';

  @override
  String get engineIntroBody =>
      'ZigDash mette ZigDash Engine dentro Zigbee2MQTT sul tuo hub. Osserva i dispositivi ed esegue le tue regole, così una luce si accende quando la porta si apre anche col telefono spento e senza internet.';

  @override
  String get engineIntroNothingByHand =>
      'Niente da installare a mano. ZigDash lo fa tramite la rete di casa.';

  @override
  String engineIntroVersion(Object version) {
    return 'Il tuo Zigbee2MQTT è la versione $version.';
  }

  @override
  String get engineIntroRemove =>
      'Puoi rimuoverlo quando vuoi da questa schermata.';

  @override
  String get proPendingIos =>
      'L\'acquisto è in attesa di approvazione. Pro si sblocca quando va a buon fine.';

  @override
  String get proPlayCantSellIos =>
      'L\'App Store non può vendere Pro su questo dispositivo al momento.';

  @override
  String get proPlayUnreachableIos => 'Impossibile raggiungere l\'App Store.';

  @override
  String get plusTitle => 'ZigDash Plus';

  @override
  String get plusBadge => 'Plus';

  @override
  String get plusIntro =>
      'ZigDash è gratuito e open source, sviluppato da una sola persona. Plus mantiene in vita l\'app e i suoi server.';

  @override
  String get plusGetRemote =>
      'Controllo remoto da ovunque, tramite il relay di ZigDash';

  @override
  String get plusGetChat => 'Chat';

  @override
  String plusMonthPrice(String price) {
    return '$price al mese';
  }

  @override
  String plusYearPrice(String price) {
    return '$price all\'anno';
  }

  @override
  String plusTrialThenMonth(int days, String price) {
    return '$days giorni gratis, poi $price al mese';
  }

  @override
  String plusTrialThenYear(int days, String price) {
    return '$days giorni gratis, poi $price all\'anno';
  }

  @override
  String get plusRenews => 'Si rinnova finché non annulli.';

  @override
  String get plusManage => 'Gestisci in Google Play';

  @override
  String get plusAfterChange =>
      'Dopo una modifica in Google Play, apri ZigDash una volta.';

  @override
  String get plusOwner => 'Hai tutto, per sempre.';

  @override
  String get plusOn => 'ZigDash Plus è attivo.';

  @override
  String get plusAbout => 'Controllo remoto, cronologia più lunga e altro';

  @override
  String get plusPending =>
      'Il pagamento è in attesa in Google Play. Plus si attiva quando va a buon fine.';

  @override
  String get plusCantSell =>
      'Google Play non può vendere Plus su questo telefono in questo momento.';

  @override
  String get plusTrialKeep => 'Tienilo con Plus';

  @override
  String plusEnded(String date) {
    return 'Il tuo piano è terminato. Tutto viene conservato fino al $date.';
  }

  @override
  String get plusEndedNoDate =>
      'Il tuo piano è terminato. Per ora tutto viene conservato.';

  @override
  String get plusGet => 'Ottieni Plus';

  @override
  String get plusSee => 'Vedi Plus';

  @override
  String get plusPaymentFailed => 'Il pagamento non è andato a buon fine.';

  @override
  String get plusFixInPlay => 'Risolvi in Google Play';

  @override
  String get peoplePlanEnded =>
      'Il piano di questa casa è terminato. Avvisa il proprietario.';

  @override
  String get plusHomeBack => 'Questa casa è di nuovo attiva.';

  @override
  String get plusHomeTaken => 'Il tuo Plus è già in uso per un\'altra casa.';

  @override
  String get plusHomeFailed =>
      'Impossibile riattivare questa casa. Riprova più tardi.';

  @override
  String get plusHistoryLocked =>
      'La cronologia più lunga fa parte di ZigDash Plus.';

  @override
  String get plusWallNote =>
      'Le letture sull\'orologio, la riattivazione al movimento, l\'orario notturno e gli allarmi fanno parte di ZigDash Plus.';

  @override
  String get plusAutoCeilingBody =>
      'ZigDash è gratuito e open source, sviluppato da una sola persona. Plus offre automazioni illimitate, cronologia di 7 e 30 giorni e gli extra del tablet a parete. Le tue automazioni continuano a funzionare qualunque cosa tu scelga.';

  @override
  String get plusRemoteNeeds => 'Il controllo remoto fa parte di Plus.';

  @override
  String get plusChatRowNo => 'Parte di ZigDash Plus';

  @override
  String get plusStepNeeded => 'Al mese o all\'anno';

  @override
  String get plusWayRelayBody =>
      'Tramite il relay cifrato di ZigDash. Niente VPN, niente da aprire sul router. Fa parte di Plus.';

  @override
  String get plusRemoteSettingsSubtitle =>
      'Controlla questa casa da ovunque, con Plus';

  @override
  String get plusSetUp => 'Configura con Plus';

  @override
  String plusFounderEndsOn(String date) {
    return 'Il tuo pass fondatore termina il $date. Con ZigDash Plus tieni controllo remoto e Chat, senza riconfigurare nulla.';
  }

  @override
  String plusFounderEnded(String date) {
    return 'Il tuo pass fondatore è terminato il $date. ZigDash Plus riporta controllo remoto e Chat, senza riconfigurare nulla.';
  }

  @override
  String get plusFounderEndedNoDate =>
      'Il tuo pass fondatore è terminato. ZigDash Plus riporta controllo remoto e Chat, senza riconfigurare nulla.';

  @override
  String get plusUseTitle => 'Usare il tuo acquisto Plus per questa casa?';

  @override
  String get plusUseBody =>
      'Controllo remoto e Chat di questa casa passano al tuo acquisto Plus: stessi telefoni e collegamenti Chat, niente da riconfigurare. Un acquisto copre una casa.';

  @override
  String get plusUse => 'Usa Plus per questa casa';

  @override
  String get plusTrialStartedTitle => 'La tua prova è attiva per 14 giorni';

  @override
  String get plusTrialEndingTitle => 'La tua prova finisce tra 2 giorni';

  @override
  String get plusTrialAfterEnd =>
      'Dopo, tutto ciò che hai configurato resta; le viste settimana e mese e le nuove automazioni oltre la terza richiedono Plus.';

  @override
  String get plusChatFailPurchase =>
      'Google Play non conferma un acquisto di ZigDash Plus per questa casa.';

  @override
  String get plusTerms => 'Termini di utilizzo';

  @override
  String get alertKindCo => 'Monossido di carbonio';

  @override
  String get alertKindLimit => 'Limite di lettura';

  @override
  String alertCo(Object name) {
    return '⚠️ Monossido di carbonio — $name';
  }

  @override
  String alertCoValue(Object name, Object value) {
    return '⚠️ Monossido di carbonio — $name, $value ppm';
  }

  @override
  String alertCoCleared(Object name) {
    return '✅ Nessun monossido di carbonio su $name';
  }

  @override
  String alertLimitAbove(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📈 $name — $reading $value (sopra $limit)';
  }

  @override
  String alertLimitBelow(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📉 $name — $reading $value (sotto $limit)';
  }

  @override
  String alertLimitRuleAbove(Object reading, Object limit) {
    return '$reading sopra $limit';
  }

  @override
  String alertLimitRuleBelow(Object reading, Object limit) {
    return '$reading sotto $limit';
  }

  @override
  String get alertsReading => 'Lettura';

  @override
  String get alertsLimitAbove => 'Sopra';

  @override
  String get alertsLimitBelow => 'Sotto';

  @override
  String get alertsLimitValue => 'Limite';

  @override
  String get alertsNeedHome => 'Connettiti da casa per modificare gli avvisi.';

  @override
  String get alertsHubNeedsUpdate =>
      'Aggiorna ZigDash Engine sul tuo hub per usare avvisi CO e limiti di lettura.';

  @override
  String get alertsUpdateHub => 'Aggiorna hub';

  @override
  String get alertsNodeRedRunning =>
      'Gli avvisi sono ancora attivi in Node-RED. Ferma la scheda ZigDash alerts in Node-RED per far subentrare ZigDash Engine.';

  @override
  String get alertsHubNotReady =>
      'Configura ZigDash Engine sul tuo hub per usare avvisi CO e limiti di lettura.';

  @override
  String get deviceCoDetected => 'CO rilevato';

  @override
  String get readingTemperature => 'Temperatura';

  @override
  String get readingHumidity => 'Umidità';

  @override
  String get readingFormaldehyde => 'Formaldeide';

  @override
  String get readingPower => 'Potenza';

  @override
  String get readingEnergy => 'Energia';

  @override
  String get readingPressure => 'Pressione';

  @override
  String get readingLight => 'Luce';

  @override
  String get readingVoltage => 'Tensione';

  @override
  String get readingCurrent => 'Corrente';

  @override
  String get readingSoilMoisture => 'Umidità del suolo';

  @override
  String get readingAirQuality => 'Qualità dell\'aria';

  @override
  String get engineUpdateTitle => 'Aggiorna ZigDash Engine';

  @override
  String get engineUpdateButton => 'Aggiorna';

  @override
  String get remoteStepEngineUpdate => 'Aggiorna l\'Engine';

  @override
  String get remoteNeedsBroker =>
      'Qui il controllo remoto ha bisogno del tuo broker MQTT';

  @override
  String get alertsNeedBroker => 'Gli avvisi hanno bisogno del tuo broker MQTT';

  @override
  String get historyNeedsBroker =>
      'La cronologia ha bisogno del tuo broker MQTT';

  @override
  String get remoteHubNotReached =>
      'Impossibile raggiungere l\'hub. Tocca Ricollega l\'hub.';

  @override
  String get remoteOnAtHome => 'Attiva il controllo remoto a casa';

  @override
  String get remoteOffHubLater => 'L\'hub si fermerà da solo';

  @override
  String get historyLoadFailed => 'Impossibile caricare la cronologia';

  @override
  String get historyHubNotReached => 'Impossibile raggiungere l\'hub. Riprova.';

  @override
  String get historyAway => 'La cronologia si vede quando sei a casa';

  @override
  String get weatherTitle => 'Meteo';

  @override
  String get weatherSource => 'MET Norway';

  @override
  String weatherSourceTown(String town) {
    return '$town · MET Norway';
  }

  @override
  String get weatherTownWhy => 'Inviata a MET Norway per ottenere il meteo.';

  @override
  String get weatherClear => 'Sereno';

  @override
  String get weatherPartlyCloudy => 'Parzialmente nuvoloso';

  @override
  String get weatherCloudy => 'Nuvoloso';

  @override
  String get weatherFog => 'Nebbia';

  @override
  String get weatherRain => 'Pioggia';

  @override
  String get weatherSnow => 'Neve';

  @override
  String get weatherSleet => 'Nevischio';

  @override
  String get weatherThunder => 'Temporale';

  @override
  String weatherHumidity(String value) {
    return 'Umidità $value';
  }

  @override
  String weatherTomorrow(String value) {
    return 'Domani $value';
  }

  @override
  String weatherA11yTown(String town) {
    return 'Meteo a $town';
  }

  @override
  String weatherA11y(String town, String details) {
    return 'Meteo a $town: $details';
  }

  @override
  String weatherA11yDegrees(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n gradi',
      one: '1 grado',
    );
    return '$_temp0';
  }

  @override
  String weatherA11yHumidity(int n) {
    return 'umidità $n per cento';
  }

  @override
  String weatherA11yTomorrow(int n) {
    return 'domani $n';
  }
}
