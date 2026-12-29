// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get reliabilityLastKnown => 'Dernière valeur connue';

  @override
  String get reliabilityControlsUnavailable => 'Commandes indisponibles';

  @override
  String get appTitle => 'ZigDash';

  @override
  String get onboardingDemo => 'Essayer la démo';

  @override
  String get navBrokers => 'Brokers';

  @override
  String get navDashboards => 'Tableaux de bord';

  @override
  String get navSettings => 'Paramètres';

  @override
  String get settingsAppearance => 'Apparence';

  @override
  String get themeSystem => 'Système';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get settingsDynamicColor => 'Utiliser les couleurs Material You';

  @override
  String get settingsDynamicColorSubtitle =>
      'Android 12+ ; sinon la couleur de l\'application est utilisée';

  @override
  String get settingsLanguage => 'Langue';

  @override
  String get languageSystem => 'Système';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageHebrew => 'עברית';

  @override
  String get connectionsTitle => 'Maisons';

  @override
  String connLoadFailed(Object error) {
    return 'Échec du chargement : $error';
  }

  @override
  String get connAddBroker => 'Ajouter un broker';

  @override
  String get connEmpty =>
      'Aucune connexion pour l\'instant.\nAppuyez sur « Ajouter un broker » pour pointer ZigDash vers votre serveur MQTT.';

  @override
  String get connNew => 'Nouvelle connexion';

  @override
  String get connEdit => 'Modifier la connexion';

  @override
  String get save => 'Enregistrer';

  @override
  String get saving => 'Enregistrement…';

  @override
  String get fieldRequired => 'Obligatoire';

  @override
  String get connName => 'Nom';

  @override
  String get connNameHint => 'Broker maison';

  @override
  String get connHost => 'Hôte';

  @override
  String get connHostHint => '192.168.1.10';

  @override
  String get connLocalHost => 'Hôte local';

  @override
  String get connFindBrokers => 'Rechercher des brokers';

  @override
  String get connHowToFind => 'Comment le trouver ?';

  @override
  String get connRescan => 'Relancer la recherche';

  @override
  String get connBrokerNeedsLogin => 'Identifiants requis';

  @override
  String connFindBrokersScanning(Object subnet) {
    return 'Analyse de $subnet…';
  }

  @override
  String connFindBrokersFound(int count) {
    return '$count broker(s) trouvé(s) — appuyez pour utiliser';
  }

  @override
  String get connFindBrokersNone => 'Aucun broker trouvé sur votre Wi-Fi.';

  @override
  String get connFindBrokersNoIp =>
      'Impossible de lire votre adresse Wi-Fi. Vérifiez que le Wi-Fi est activé et réessayez.';

  @override
  String get connHelpTitle => 'Trouver l\'IP de votre broker';

  @override
  String get connHelpDockerTitle => 'Zigbee2MQTT dans Docker';

  @override
  String get connHelpDockerBody =>
      'L\'IP du broker est l\'adresse LAN de la machine qui exécute Docker (votre NAS, Raspberry Pi, etc.). Trouvez-la dans la liste des appareils de votre routeur, ou exécutez \'hostname -I\' / \'ip addr\' sur cette machine. Le port est généralement 1883 (Mosquitto). Utilisez l\'IP LAN de l\'hôte, pas 127.0.0.1, même si Mosquitto tourne dans son propre conteneur.';

  @override
  String get connHelpSmhubTitle => 'SMLIGHT SMHUB';

  @override
  String get connHelpSmhubBody =>
      'L\'IP du broker est l\'adresse IP du hub. Ouvrez la page web du hub (smhub.local) : sur le Dashboard, l\'encadré Network l\'affiche à côté d\'IPv4. L\'application de votre routeur affiche aussi le hub sous le nom SMHUB. Le port est 1883, sans identifiant ni mot de passe par défaut.';

  @override
  String get connHelpZhaTitle => 'Home Assistant ZHA';

  @override
  String get connHelpZhaBody =>
      'ZHA n\'a pas de broker MQTT — il communique directement avec Home Assistant, donc ZigDash ne peut pas s\'y connecter. Pour utiliser ZigDash, passez à Zigbee2MQTT (disponible comme application Home Assistant ou conteneur Docker), qui fonctionne avec un broker MQTT comme Mosquitto.';

  @override
  String get connHelpSameNetwork =>
      'Votre téléphone et le broker doivent être sur le même réseau Wi-Fi (pas un réseau invité ni un VLAN isolé).';

  @override
  String get connRemoteHost => 'Hôte distant (Tailscale)';

  @override
  String get connRemoteHostHint =>
      'Utilisé quand l\'hôte local est injoignable. Privilégiez l\'IP Tailscale du hub, ex. 100.x.y.z';

  @override
  String get connPort => 'Port';

  @override
  String get connPortRange => '1–65535';

  @override
  String get connUsername => 'Nom d\'utilisateur';

  @override
  String get connUsernameOptional => 'Nom d\'utilisateur (facultatif)';

  @override
  String get connPasswordOptional => 'Mot de passe (facultatif)';

  @override
  String get connPasswordKeepHint => 'Laissez vide pour conserver l\'actuel';

  @override
  String get connAutoConnect => 'Connexion automatique au démarrage';

  @override
  String get advanced => 'Avancé';

  @override
  String get connKeepAlive => 'Keep-alive (secondes)';

  @override
  String get connKeepAliveRange => '5–3600';

  @override
  String get connProtocol => 'Protocole';

  @override
  String get edit => 'Modifier';

  @override
  String get delete => 'Supprimer';

  @override
  String get cancel => 'Annuler';

  @override
  String get connDeleteTitle => 'Supprimer la connexion ?';

  @override
  String connDeleteContent(Object name) {
    return 'Supprime « $name », ses tableaux de bord/panneaux et son mot de passe enregistré.';
  }

  @override
  String get statusDisconnected => 'Déconnecté';

  @override
  String get statusConnecting => 'Connexion';

  @override
  String get statusConnected => 'Connecté';

  @override
  String get statusReconnecting => 'Reconnexion';

  @override
  String get statusError => 'Erreur';

  @override
  String get statusConnectedRemote => 'Connecté · Distant';

  @override
  String get dashPlaceholder =>
      'Ouvrez un broker depuis l\'onglet Brokers pour voir et gérer ses tableaux de bord.';

  @override
  String get dashAddDashboard => 'Ajouter un tableau de bord';

  @override
  String get dashEditDashboard => 'Modifier le tableau de bord';

  @override
  String get dashAddPanel => 'Ajouter un panneau';

  @override
  String get dashEmpty =>
      'Aucun tableau de bord pour l\'instant.\nAppuyez sur « Ajouter un tableau de bord » pour en créer un pour ce broker.';

  @override
  String dashLoadFailed(Object error) {
    return 'Échec : $error';
  }

  @override
  String get panelPickerTitle => 'Ajouter un panneau';

  @override
  String get panelPickerSectionControl => 'Commande';

  @override
  String get panelPickerSectionState => 'État';

  @override
  String get panelPickerToggleTitle => 'Interrupteur';

  @override
  String get panelPickerToggleSubtitle =>
      'Marche/arrêt pour l\'état d\'un appareil';

  @override
  String get panelPickerSliderBrightnessTitle => 'Curseur — Luminosité';

  @override
  String get panelPickerSliderBrightnessSubtitle =>
      'Variation de lumière (0–254, brightness:N)';

  @override
  String get panelPickerSliderPositionTitle => 'Curseur — Position';

  @override
  String get panelPickerSliderPositionSubtitle =>
      'Volet / store (0–100, position:N)';

  @override
  String get panelPickerCoverTitle => 'Volet';

  @override
  String get panelPickerCoverSubtitle =>
      'Volet/store : OUVRIR·STOP·FERMER + curseur de position';

  @override
  String get panelPickerScheduleTitle => 'Programmation';

  @override
  String get panelPickerScheduleSubtitle =>
      'Heures d\'ouverture/fermeture quotidiennes, exécutées sur le hub (Node-RED)';

  @override
  String get panelPickerAutoCloseTitle => 'Règle d\'arrêt auto';

  @override
  String get panelPickerAutoCloseSubtitle =>
      'Éteint un appareil automatiquement N secondes après son allumage, exécuté sur le hub (Node-RED)';

  @override
  String get panelPickerMultiStateTitle => 'Multi-état';

  @override
  String get panelPickerMultiStateSubtitle =>
      'Boutons segmentés pour une énumération (ex. OPEN/STOP/CLOSE)';

  @override
  String get panelPickerComboTitle => 'Liste';

  @override
  String get panelPickerComboSubtitle =>
      'Sélecteur déroulant pour une énumération';

  @override
  String get panelPickerRadioTitle => 'Radio';

  @override
  String get panelPickerRadioSubtitle =>
      'Liste de boutons radio pour une énumération';

  @override
  String get panelPickerButtonTitle => 'Bouton';

  @override
  String get panelPickerButtonSubtitle => 'Envoie une commande ponctuelle';

  @override
  String get panelPickerTextInputTitle => 'Saisie de texte';

  @override
  String get panelPickerTextInputSubtitle =>
      'Publie une valeur libre ou du JSON';

  @override
  String get panelPickerLedTitle => 'LED';

  @override
  String get panelPickerLedSubtitle =>
      'Voyant coloré pour un état booléen (contact, fuite)';

  @override
  String get panelPickerNodeStatusTitle => 'État du nœud';

  @override
  String get panelPickerNodeStatusSubtitle =>
      'Disponibilité de l\'appareil Z2M (en ligne/hors ligne)';

  @override
  String get panelPickerProgressTitle => 'Progression';

  @override
  String get panelPickerProgressSubtitle =>
      'Barre numérique pour batterie, qualité du lien, etc.';

  @override
  String get panelPickerTextLogTitle => 'Journal';

  @override
  String get panelPickerTextLogSubtitle =>
      'Historique défilant des messages d\'un topic';

  @override
  String get dashExportMenu => 'Exporter les tableaux de bord';

  @override
  String get dashImportMenu => 'Importer des tableaux de bord';

  @override
  String get dashExportTitle => 'Exporter les tableaux de bord';

  @override
  String get dashExportClose => 'Fermer';

  @override
  String get dashExportCopy => 'Copier';

  @override
  String get dashExportCopied => 'Copié dans le presse-papiers';

  @override
  String get dashImportTitle => 'Importer des tableaux de bord';

  @override
  String get dashImportHint => 'Collez ici le JSON exporté';

  @override
  String get dashImportButton => 'Importer';

  @override
  String dashImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tableaux de bord importés',
      one: '1 tableau de bord importé',
    );
    return '$_temp0';
  }

  @override
  String dashImportFailed(Object error) {
    return 'Échec de l\'import : $error';
  }

  @override
  String get dashFormNew => 'Nouveau tableau de bord';

  @override
  String get dashFormEdit => 'Modifier le tableau de bord';

  @override
  String get dashFormName => 'Nom';

  @override
  String get dashFormNameHint => 'Bureau';

  @override
  String get dashFormTopicPrefix => 'Préfixe de topic (facultatif)';

  @override
  String get dashFormTopicPrefixHint => 'zigbee2mqtt/salon';

  @override
  String get dashFormTopicPrefixHelper =>
      'Ajouté devant chaque topic de panneau de ce tableau de bord';

  @override
  String get dashFormColorSeed => 'Couleur de base';

  @override
  String get dashFormIcon => 'Icône';

  @override
  String get dashFormLock => 'Verrou d\'édition';

  @override
  String get dashFormLockSubtitle => 'Masque Modifier pour ce tableau de bord';

  @override
  String get dashFormDelete => 'Supprimer le tableau de bord';

  @override
  String get dashDeleteTitle => 'Supprimer ce tableau de bord ?';

  @override
  String get dashDeleteContent =>
      'Tous ses panneaux seront également supprimés.';

  @override
  String get dashDeleteConfirm => 'Supprimer';

  @override
  String panelFormNew(Object type) {
    return 'Nouveau $type';
  }

  @override
  String panelFormEdit(Object type) {
    return 'Modifier $type';
  }

  @override
  String get panelTypeButton => 'Bouton';

  @override
  String get panelTypeToggle => 'Interrupteur';

  @override
  String get panelTypeSlider => 'Curseur';

  @override
  String get panelTypeLed => 'LED';

  @override
  String get panelTypeNodeStatus => 'État du nœud';

  @override
  String get panelTypeProgress => 'Progression';

  @override
  String get panelTypeMultiState => 'Multi-état';

  @override
  String get panelTypeCombo => 'Liste';

  @override
  String get panelTypeRadio => 'Radio';

  @override
  String get panelTypeCover => 'Volet';

  @override
  String get panelTypeTextInput => 'Saisie de texte';

  @override
  String get panelTypeTextLog => 'Journal';

  @override
  String get panelTypeSchedule => 'Programmation';

  @override
  String get panelTypeAutoClose => 'Arrêt auto';

  @override
  String get panelTypeDevice => 'Appareil';

  @override
  String get panelTypeReading => 'Mesure';

  @override
  String get panelFormName => 'Nom';

  @override
  String panelFormDashboardPrefix(Object prefix) {
    return 'Préfixe du tableau de bord : $prefix/ (utilisé sauf remplacement ci-dessous)';
  }

  @override
  String get panelFormTopicPrefixOverride =>
      'Remplacement du préfixe de topic (facultatif)';

  @override
  String get panelFormTopicPrefixOverrideHint => 'zigbee2mqtt/volet';

  @override
  String get panelFormTopicPrefixOverrideHelper =>
      'Utilisez un autre appareil sur ce tableau de bord. Vide = préfixe du tableau de bord.';

  @override
  String get panelFormPublishTopic => 'Topic de publication (suffixe)';

  @override
  String get panelFormPublishTopicHint => 'set';

  @override
  String get panelFormPublishTopicHelper =>
      'Ajouté au préfixe effectif. Laissez vide pour publier sur le préfixe lui-même.';

  @override
  String get panelFormTopicSuffix => 'Topic (suffixe)';

  @override
  String get panelFormSubscribeTopic =>
      'Topic d\'abonnement (suffixe, facultatif)';

  @override
  String get panelFormSubscribeTopicHelperReadOnly =>
      'Ajouté au préfixe du tableau de bord. Vide = abonnement au préfixe lui-même (état Z2M).';

  @override
  String get panelFormSubscribeTopicHelper =>
      'Vide = abonnement au préfixe lui-même (état Z2M). Identique au topic de publication = utiliser celui-ci.';

  @override
  String get tileSize => 'Taille';

  @override
  String get tileSizeSmall => 'Petit';

  @override
  String get tileSizeWide => 'Large';

  @override
  String get tileSizeFull => 'Pleine largeur';

  @override
  String get panelFormQos => 'QoS';

  @override
  String get panelFormQos0 => '0 — au plus une fois';

  @override
  String get panelFormQos1 => '1 — au moins une fois';

  @override
  String get panelFormQos2 => '2 — exactement une fois';

  @override
  String get panelFormRetain => 'Retain';

  @override
  String get panelToggleOnPayload => 'Charge utile « marche »';

  @override
  String get panelToggleOffPayload => 'Charge utile « arrêt »';

  @override
  String get panelToggleJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelToggleJsonPathHint => 'state';

  @override
  String get panelToggleOnMatch => 'Valeur « marche »';

  @override
  String get panelToggleOnMatchHelper =>
      'Valeur au chemin JSON qui signifie « marche » (ex. « ON »)';

  @override
  String get panelSliderMin => 'Min';

  @override
  String get panelSliderMax => 'Max';

  @override
  String get panelSliderStep => 'Pas';

  @override
  String get panelSliderTemplate => 'Modèle de valeur';

  @override
  String get panelSliderTemplateHelper =>
      'Utilisez le mot value comme espace réservé : il est remplacé par la valeur du curseur';

  @override
  String get panelSliderJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelSliderJsonPathHint => 'brightness';

  @override
  String get panelButtonPayload => 'Charge utile';

  @override
  String get panelLedJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelLedJsonPathHint => 'contact';

  @override
  String get panelLedJsonPathHelper =>
      'ex. « contact », « occupancy », « water_leak »';

  @override
  String get panelLedOnMatch => 'Valeur « allumé »';

  @override
  String get panelLedOnMatchHelper =>
      'Valeur au chemin JSON qui allume la LED (ex. « true », « ON »)';

  @override
  String get panelLedOnLabel => 'Libellé allumé (facultatif)';

  @override
  String get panelLedOnLabelHint => 'ON';

  @override
  String get panelLedOffLabel => 'Libellé éteint (facultatif)';

  @override
  String get panelLedOffLabelHint => 'OFF';

  @override
  String get panelNodeOnlinePayload => 'Charge utile « en ligne »';

  @override
  String get panelNodeOnlinePayloadHelper =>
      'Valeur qui signifie « en ligne » (défaut Z2M : « online »)';

  @override
  String get panelNodeJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelNodeJsonPathHelper =>
      'Laissez vide pour le défaut Z2M (chaîne brute « online »/« offline »)';

  @override
  String get panelProgressMin => 'Min';

  @override
  String get panelProgressMax => 'Max';

  @override
  String get panelProgressUnit => 'Unité';

  @override
  String get panelProgressUnitHint => '%';

  @override
  String get panelProgressJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelProgressJsonPathHint => 'battery';

  @override
  String get panelProgressJsonPathHelper => 'ex. « battery », « linkquality »';

  @override
  String get panelOptionsJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelOptionsJsonPathHint => 'state';

  @override
  String get panelOptionsJsonPathHelper =>
      'Champ de la charge utile reçue qui contient la valeur actuelle';

  @override
  String get panelOptionsHeader => 'Options';

  @override
  String get panelOptionsLabel => 'Libellé';

  @override
  String get panelOptionsPayload => 'Charge utile';

  @override
  String get panelOptionsMatch => 'Correspondance (valeur actuelle)';

  @override
  String get panelOptionsAdd => 'Ajouter une option';

  @override
  String get panelCoverDescription =>
      'Boutons OUVRIR / STOP / FERMER plus une rangée de positions prédéfinies. Utilise les charges utiles Z2M standard pour les volets (state et position).';

  @override
  String get panelCoverPresets => 'Positions prédéfinies';

  @override
  String get panelCoverPresetsHint => '0, 25, 50, 100';

  @override
  String get panelCoverPresetsHelper =>
      'Pourcentages séparés par des virgules (0–100). Vide = pas de rangée de positions.';

  @override
  String get panelCoverShowSlider => 'Afficher le curseur de position';

  @override
  String get panelTextInputHint => 'Indication (facultatif)';

  @override
  String get panelTextInputHintHint => 'Saisissez une valeur…';

  @override
  String get panelTextInputTemplate => 'Modèle';

  @override
  String get panelTextInputTemplateHelper =>
      'Utilisez le mot value comme espace réservé : il est remplacé par le texte saisi. Par défaut, le texte brut est publié.';

  @override
  String get panelTextInputClearAfterSend => 'Effacer après envoi';

  @override
  String get panelTextLogMaxLines => 'Lignes max';

  @override
  String get panelTextLogMaxLinesHelper =>
      'Nombre de messages récents à conserver';

  @override
  String get panelTextLogJsonPath => 'Chemin JSON (facultatif)';

  @override
  String get panelTextLogJsonPathHelper =>
      'Journalise uniquement ce champ au lieu de toute la charge utile';

  @override
  String get panelScheduleDescription =>
      'S\'exécute sur le SMHUB via Node-RED : se déclenche même quand ce téléphone est éteint. Le topic de publication ci-dessus est la cible de commande du volet.';

  @override
  String get panelScheduleOpenTime => 'Heure d\'ouverture';

  @override
  String get panelScheduleCloseTime => 'Heure de fermeture';

  @override
  String get panelScheduleOpenPayload => 'Charge utile d\'ouverture';

  @override
  String get panelScheduleClosePayload => 'Charge utile de fermeture';

  @override
  String get panelScheduleEnabled => 'Activé';

  @override
  String get panelScheduleSavedOffline =>
      'Enregistré — non connecté ; la programmation se synchronisera une fois en ligne.';

  @override
  String get panelAutoCloseDescription =>
      'S\'exécute sur le SMHUB via Node-RED : se déclenche même quand ce téléphone est éteint. Le topic de publication ci-dessus est la cible de commande de l\'appareil (ex. porte).';

  @override
  String get panelAutoCloseTriggerPath => 'Chemin JSON du déclencheur';

  @override
  String get panelAutoCloseTriggerPathHelper =>
      'Champ du JSON d\'état de l\'appareil à surveiller (défaut : state)';

  @override
  String get panelAutoCloseTriggerValue => 'Valeur de déclenchement';

  @override
  String get panelAutoCloseTriggerValueHelper =>
      'Lance le minuteur quand le champ déclencheur vaut cette valeur (défaut : ON)';

  @override
  String get panelAutoCloseClosePayload => 'Charge utile de fermeture';

  @override
  String get panelAutoCloseDelaySeconds => 'Délai (secondes)';

  @override
  String get panelAutoCloseDelaySecondsHelper =>
      '1-3600. Temps d\'attente après l\'allumage de l\'appareil avant de publier la charge utile de fermeture.';

  @override
  String get panelAutoCloseEnabled => 'Activé';

  @override
  String get panelAutoCloseSavedOffline =>
      'Enregistré — non connecté ; la règle se synchronisera une fois en ligne.';

  @override
  String get panelTileEdit => 'Modifier le panneau';

  @override
  String get panelTileDuplicate => 'Dupliquer le panneau';

  @override
  String get panelTileMoveUp => 'Monter';

  @override
  String get panelTileMoveDown => 'Descendre';

  @override
  String get panelTileDelete => 'Supprimer le panneau';

  @override
  String get panelCoverOpen => 'Ouvrir';

  @override
  String get panelCoverStop => 'Stop';

  @override
  String get panelCoverClose => 'Fermer';

  @override
  String get panelStateOn => 'ON';

  @override
  String get panelStateOff => 'OFF';

  @override
  String get panelNodeStatusOnline => 'en ligne';

  @override
  String get panelNodeStatusOffline => 'hors ligne';

  @override
  String get panelNodeStatusUnknown => 'inconnu';

  @override
  String get panelNodeStatusError => 'erreur';

  @override
  String get panelMultiStateNoOptions => 'Aucune option configurée';

  @override
  String get panelTextInputDefaultHint => 'Saisissez une valeur…';

  @override
  String get panelTextLogWaiting => 'En attente de messages…';

  @override
  String panelScheduleOpensAt(Object time) {
    return 'Ouvre à $time';
  }

  @override
  String panelScheduleClosesAt(Object time) {
    return 'Ferme à $time';
  }

  @override
  String get panelScheduleOfflineWarning =>
      'Programmateur hors ligne — ne s\'exécutera pas';

  @override
  String get panelScheduleDisabled => 'Désactivé';

  @override
  String panelScheduleNext(Object action, Object at) {
    return 'Prochain : $action à $at';
  }

  @override
  String get panelScheduleActionOpen => 'ouverture';

  @override
  String get panelScheduleActionClose => 'fermeture';

  @override
  String get panelAutoCloseIdle => 'Inactif';

  @override
  String get panelAutoCloseDisabled => 'Désactivé';

  @override
  String get panelAutoCloseOffline =>
      'Automatisation hors ligne — la règle ne s\'exécutera pas';

  @override
  String panelAutoCloseClosingIn(int seconds) {
    return 'Fermeture dans $seconds s';
  }

  @override
  String get panelAutoCloseClosingNow => 'Fermeture en cours…';

  @override
  String get panelGridEmpty =>
      'Aucune tuile pour l’instant.\nAppuyez sur Ajouter une tuile pour placer vos appareils ici.';

  @override
  String get panelsOffline => 'Hors ligne — dernières valeurs affichées';

  @override
  String get connectionConnecting => 'Connexion…';

  @override
  String get connectionReconnecting => 'Reconnexion…';

  @override
  String get connectionShowingLastKnownValues =>
      'Dernières valeurs connues affichées';

  @override
  String get connectionFailed => 'Échec de la connexion';

  @override
  String get connectionAutomaticRetry =>
      'Les tentatives automatiques continuent';

  @override
  String get connectionReconnectNow => 'Reconnecter maintenant';

  @override
  String get settingsAbout => 'À propos';

  @override
  String get settingsHelp => 'Aide et guide';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsRateApp => 'Noter ZigDash';

  @override
  String get settingsRateAppSubtitle =>
      'Vous aimez l\'appli ? Un avis rapide aide les autres à la trouver.';

  @override
  String get settingsFeatureRequest => 'Proposer une fonction';

  @override
  String get settingsFeatureRequestSubtitle =>
      'Dites-moi ce qui améliorerait ZigDash.';

  @override
  String get featureRequestGithub => 'Sur GitHub';

  @override
  String get featureRequestGithubSubtitle =>
      'Public : d\'autres peuvent le voir et voter.';

  @override
  String get featureRequestEmail => 'Par e-mail';

  @override
  String get featureRequestEmailSubtitle =>
      'Privé, directement au développeur.';

  @override
  String get featureRequestEmailSubject => 'ZigDash : demande de fonction';

  @override
  String get featureRequestEmailPrompt =>
      'Que voudriez-vous que ZigDash fasse, et pourquoi ?';

  @override
  String get settingsReportProblem => 'Signaler un problème';

  @override
  String get settingsReportProblemSubtitle =>
      'Quelque chose ne marche pas ou n\'est pas clair ? Dites-le-moi.';

  @override
  String get reportProblemEmailSubject => 'ZigDash : signalement de problème';

  @override
  String get reportProblemEmailPrompt =>
      'Que s\'est-il passé, et qu\'attendiez-vous ?';

  @override
  String get settingsBuyCoffee => 'M\'offrir un café';

  @override
  String get settingsBuyCoffeeSubtitle =>
      'Gratuit et open source — les pourboires font tourner la machine.';

  @override
  String get a11yBackupMenu => 'Sauvegarde et restauration';

  @override
  String get a11ySelectColor => 'Choisir la couleur';

  @override
  String get a11ySelectIcon => 'Choisir l\'icône';

  @override
  String get a11yDeleteOption => 'Supprimer l\'option';

  @override
  String get a11yPanelOptions => 'Options du panneau';

  @override
  String get a11yMoreOptions => 'Plus d\'options';

  @override
  String get a11yRefresh => 'Actualiser';

  @override
  String get a11yDeleteConnection => 'Supprimer la connexion';

  @override
  String get controlNotConnected => 'Non connecté — modification non envoyée';

  @override
  String get discoverFromDevice => 'Ajouter depuis un appareil…';

  @override
  String get discoverFromDeviceSubtitle =>
      'Détecter automatiquement un appareil Zigbee2MQTT';

  @override
  String get discoverTitle => 'Ajouter depuis un appareil';

  @override
  String get discoverBaseTopic => 'Topic de base Zigbee2MQTT';

  @override
  String get discoverScanning => 'Recherche d\'appareils…';

  @override
  String get discoverNone => 'Aucun appareil trouvé.';

  @override
  String get discoverFailed =>
      'Aucune liste d\'appareils trouvée. Vérifiez le topic de base et que le broker est connecté.';

  @override
  String get retry => 'Réessayer';

  @override
  String get previewTitle => 'Aperçu en direct';

  @override
  String previewWaiting(Object topic) {
    return 'En attente d\'un message sur $topic…';
  }

  @override
  String previewExtracted(Object path, Object value) {
    return 'Extrait ($path) : $value';
  }

  @override
  String get previewNoValue => '(aucune valeur à ce chemin)';

  @override
  String get connErrorTitle => 'Erreur de connexion';

  @override
  String get connErrorUnknown => 'Aucun détail d\'erreur disponible.';

  @override
  String get connTestButton => 'Tester la connexion';

  @override
  String get connTestOk => 'Connexion réussie';

  @override
  String connTestFailed(Object error) {
    return 'Échec de la connexion : $error';
  }

  @override
  String get devicesTitle => 'Appareils';

  @override
  String get devicesAddButton => 'Ajouter un appareil';

  @override
  String get devicesPairingStop => 'Arrêter';

  @override
  String get devicesNone => 'Aucun appareil trouvé.';

  @override
  String get devicesListMissing =>
      'Zigbee2MQTT n\'a pas envoyé sa liste d\'appareils. Cela peut arriver après un redémarrage du broker MQTT.';

  @override
  String get devicesRestartZ2m => 'Redémarrer Zigbee2MQTT';

  @override
  String get devicesRestartingZ2m =>
      'Redémarrage de Zigbee2MQTT. Vos appareils devraient apparaître dans quelques secondes.';

  @override
  String get devicesBattery => 'Batterie';

  @override
  String get devicesLinkQuality => 'Lien';

  @override
  String get devicesOnline => 'En ligne';

  @override
  String get devicesOffline => 'Hors ligne';

  @override
  String devicesPaired(Object name) {
    return 'Prêt : $name';
  }

  @override
  String get scenesTitle => 'Scènes';

  @override
  String get scenesNone =>
      'Aucune scène pour l\'instant. Réglez vos appareils comme vous le souhaitez, puis capturez-les en scène.';

  @override
  String get scenesNewButton => 'Nouvelle scène';

  @override
  String scenesActivated(Object name) {
    return '$name activée';
  }

  @override
  String get scenesActivateOffline =>
      'Non connecté — impossible d\'activer la scène';

  @override
  String get sceneFormNewTitle => 'Nouvelle scène';

  @override
  String get sceneFormEditTitle => 'Modifier la scène';

  @override
  String get sceneFormNameLabel => 'Nom de la scène';

  @override
  String get sceneFormDevicesHeader => 'Appareils à capturer';

  @override
  String get sceneFormCaptureHint =>
      'L\'état réglable actuel de chaque appareil sélectionné (marche/arrêt, luminosité, couleur, position…) est enregistré. Les valeurs en lecture seule sont ignorées.';

  @override
  String get sceneFormNoDevices =>
      'Aucun appareil ni tuile contrôlable trouvé. Vérifiez qu\'ils sont appairés, puis appuyez sur actualiser.';

  @override
  String get sceneFormReadingState => 'Lecture de l\'état actuel…';

  @override
  String get sceneCtrlPower => 'Alimentation';

  @override
  String get sceneCtrlBrightness => 'Luminosité';

  @override
  String get sceneCtrlPosition => 'Position';

  @override
  String sceneFormSelectedCount(int count) {
    return '$count sélectionné(s)';
  }

  @override
  String get sceneFormNoDevicesSelected =>
      'Sélectionnez au moins un appareil ou une tuile.';

  @override
  String get sceneFormNothingCaptured =>
      'Rien de réglable n\'a été capturé sur les appareils sélectionnés.';

  @override
  String get sceneFormTilesHeader => 'Vos tuiles';

  @override
  String get sceneFormTilesHint =>
      'Les tuiles que vous avez créées vous-même. La scène envoie ce que la tuile envoie.';

  @override
  String get sceneTileHomeOnly =>
      'Ne fonctionne que depuis ce téléphone à la maison : pas depuis les Automatisations ni à distance.';

  @override
  String sceneFormKeptActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count autres actions sont conservées',
      one: '1 autre action est conservée',
    );
    return '$_temp0';
  }

  @override
  String get sceneFormRemoveKept => 'Retirer';

  @override
  String get sceneDeleteTitle => 'Supprimer la scène ?';

  @override
  String sceneDeleteMessage(Object name) {
    return '« $name » sera supprimée. Les appareils conservent leur état actuel.';
  }

  @override
  String get sceneEditAction => 'Modifier';

  @override
  String get sceneDeleteAction => 'Supprimer';

  @override
  String get sceneAddToDashboard => 'Ajouter au tableau de bord';

  @override
  String sceneAddedToDashboard(Object name) {
    return 'Ajouté à $name';
  }

  @override
  String sceneActionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actions',
      one: '1 action',
    );
    return '$_temp0';
  }

  @override
  String get scenesAllShutters => 'Tous les volets';

  @override
  String get sceneCloseAllShutters => 'Fermer tous les volets';

  @override
  String get sceneOpenAllShutters => 'Ouvrir tous les volets';

  @override
  String get sceneStopAllShutters => 'Arrêter tous les volets';

  @override
  String sceneShuttersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volets',
      one: '1 volet',
    );
    return '$_temp0';
  }

  @override
  String get sceneWhichShutters => 'Quels volets…';

  @override
  String get sceneWhichShuttersHint =>
      'Tous les volets de cette maison sont inclus. Décochez ceux qui doivent rester à l’écart, comme une porte de garage.';

  @override
  String get scenesYours => 'Vos scènes';

  @override
  String get panelTypeScene => 'Scène';

  @override
  String get panelPickerSceneTitle => 'Bouton de scène';

  @override
  String get panelPickerSceneSubtitle =>
      'Une pression active une scène enregistrée';

  @override
  String get panelSceneChoose => 'Scène';

  @override
  String get panelSceneMissing =>
      'Scène introuvable — sélectionnez-la à nouveau';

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
  String get guidedConnectTitle => 'Configurez votre broker';

  @override
  String get guidedConnectIntro =>
      'Nous testerons chaque étape de la connexion et afficherons vos appareils Zigbee.';

  @override
  String get guidedBaseTopic => 'Topic de base';

  @override
  String get guidedBaseTopicHint => 'zigbee2mqtt';

  @override
  String get guidedConnect => 'Tester et connecter';

  @override
  String get guidedTesting => 'Test de votre connexion…';

  @override
  String get stepResolve => 'Résolution de l\'hôte';

  @override
  String get stepTcp => 'Connexion TCP';

  @override
  String get stepConnack => 'Négociation MQTT';

  @override
  String get stepAuth => 'Authentification';

  @override
  String get stepDevices => 'Recherche d\'appareils';

  @override
  String get diagResolveFail =>
      'Le nom d\'hôte n\'a pas pu être résolu. Vérifiez l\'adresse saisie.';

  @override
  String get diagResolveTimeout =>
      'La résolution de l\'hôte a expiré. Vérifiez l\'adresse et votre réseau.';

  @override
  String get diagTcpFail =>
      'Le broker n\'a pas accepté la connexion. Vérifiez que votre broker MQTT (généralement Mosquitto) est lancé et accepte les connexions des autres appareils, et que l\'adresse et le port (généralement 1883) sont corrects.';

  @override
  String get diagTcpTimeout =>
      'La connexion au broker a expiré. Il est peut-être hors ligne ou injoignable.';

  @override
  String get diagConnackFail =>
      'Le broker n\'a pas terminé la négociation MQTT. Vérifiez qu\'il s\'agit bien d\'un broker MQTT (Mosquitto, Zigbee2MQTT).';

  @override
  String get diagLoginNoAnswer =>
      'Le broker n\'a pas répondu à la connexion à temps. Home Assistant peut mettre quelques secondes à la vérifier, réessayez.';

  @override
  String get diagTlsUntrusted =>
      'Votre téléphone ne fait pas confiance au certificat de chiffrement de ce broker : il est auto-signé, expiré ou établi pour un autre nom. ZigDash ne peut pas encore l\'utiliser. Sur le réseau de la maison, utilisez plutôt le port non chiffré 1883 du broker, ou donnez au broker un certificat d\'une autorité publique.';

  @override
  String get diagTlsFailed =>
      'La connexion chiffrée n\'a pas démarré. Le broker demande peut-être un certificat client, que ZigDash ne prend pas en charge. Sur le réseau de la maison, connectez-vous plutôt sans chiffrement : TCP au lieu de TLS, en général sur le port 1883.';

  @override
  String get diagAuthRejected =>
      'Le broker a refusé le nom d\'utilisateur ou le mot de passe. Vérifiez vos identifiants.';

  @override
  String get diagAuthRefused =>
      'Le broker a refusé la connexion. Vérifiez les paramètres de connexion.';

  @override
  String get diagResolveLocalName =>
      'Votre téléphone n\'a pas trouvé ce nom. Android ne résout souvent pas les noms en .local : saisissez plutôt l\'adresse IP (Home Assistant l\'affiche dans Paramètres › Système › Réseau).';

  @override
  String get diagTcpHaNoBroker =>
      'C\'est bien votre Home Assistant, mais aucun broker MQTT n\'y tourne. Installez et démarrez l\'application Mosquitto broker (Paramètres › Applications), puis réessayez.';

  @override
  String get diagTcpSmlightClosed =>
      'C\'est bien votre hub SMLIGHT, mais son broker MQTT n\'accepte pas les connexions des autres appareils. Sur la page web du hub, ouvrez Settings › MQTT, activez Allow External, enregistrez, puis réessayez.';

  @override
  String get diagTcpZ2mBrokerElsewhere =>
      'Zigbee2MQTT tourne à cette adresse, mais il joint son broker sous un autre nom (voir Zigbee2MQTT › Settings › MQTT › Server). Si c\'est une autre machine, saisissez son adresse, en général avec le port 1883. Si c\'est un conteneur sur cette machine, publiez son port (ports: \"1883:1883\") et laissez-le écouter sur le réseau, puis réessayez.';

  @override
  String get diagTcpZ2mNoBroker =>
      'Zigbee2MQTT tourne à cette adresse, mais son broker MQTT n\'accepte pas les connexions des autres appareils. Mosquitto n\'écoute que sur sa propre machine tant que vous n\'ajoutez pas les lignes « listener 1883 » et « allow_anonymous true » à mosquitto.conf (ou un mot de passe). Redémarrez Mosquitto, puis réessayez.';

  @override
  String get diagAuthRejectedHa =>
      'Le broker de Home Assistant a refusé cette connexion. Utilisez le nom et le mot de passe d\'un utilisateur Home Assistant (Paramètres › Personnes › Utilisateurs) ; idéalement un utilisateur réservé à MQTT.';

  @override
  String foundDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils trouvés',
      one: '1 appareil trouvé',
    );
    return '$_temp0';
  }

  @override
  String get foundDevicesHint =>
      'Vos appareils Zigbee sont visibles. Continuez pour créer votre tableau de bord.';

  @override
  String get noDevicesTitle =>
      'Connecté — aucun appareil trouvé pour l\'instant';

  @override
  String get noDevicesHint =>
      'ZigDash voit votre broker, mais n\'a pas encore trouvé d\'appareils Zigbee. Vous pouvez lancer l\'appairage pour en ajouter.';

  @override
  String get startPairing => 'Lancer l\'appairage';

  @override
  String get pairingEnabled =>
      'L\'appairage est activé. Appuyez sur le bouton d\'appairage de votre appareil pour le connecter.';

  @override
  String get continueToDashboard => 'Continuer vers le tableau de bord';

  @override
  String get guidedBackToForm => 'Modifier les paramètres';

  @override
  String get guidedStuckTitle => 'Bloqué ? Demandez à quelqu\'un';

  @override
  String get guidedStuckBody =>
      'Deux essais sans connexion. Dites-nous quel hub vous avez et ce que vous avez saisi, et nous vous aidons à le trouver.';

  @override
  String ladderTriedHint(Object count) {
    return '$count adresses essayées';
  }

  @override
  String get guidedSaveFailed =>
      'Impossible d\'enregistrer la connexion. Veuillez réessayer.';

  @override
  String get setupWelcomeTitle => 'Bienvenue dans ZigDash';

  @override
  String get setupWelcomeHeadline => 'Votre maison Zigbee, sur votre mobile';

  @override
  String get setupWelcomeBody =>
      'Un petit hub avec Zigbee2MQTT suffit : un hub SMLIGHT, un Raspberry Pi ou n\'importe quelle machine Linux. Pas besoin de Home Assistant, et si vous l\'avez, ZigDash fonctionne aussi avec. Tout reste en local, sans cloud.';

  @override
  String get setupFindMySetup => 'Trouver mon installation';

  @override
  String get setupErrPageTitle => 'La page Zigbee2MQTT n\'a pas répondu';

  @override
  String get setupErrPageBody =>
      'Aucune page Zigbee2MQTT n\'a répondu à cette adresse. Ouvrez-la dans le navigateur de ce téléphone pour vérifier, et copiez l\'adresse exactement (avec son port, souvent 8080). Si la page demande un jeton, saisissez plutôt les infos de votre broker.';

  @override
  String get setupErrPageAction => 'Réessayer';

  @override
  String get setupLookWider => 'Chercher sur tout le réseau';

  @override
  String get setupAsk => 'Qu\'est-ce qui fait tourner votre Zigbee ?';

  @override
  String get setupAskZ2m => 'Zigbee2MQTT';

  @override
  String get setupAskZ2mSub => 'Sur un Raspberry Pi, un serveur ou Docker';

  @override
  String get setupAskHa => 'Home Assistant';

  @override
  String get setupAskHaSub => 'Avec l\'application Zigbee2MQTT, ou ZHA';

  @override
  String get setupAskSmlight => 'SMLIGHT';

  @override
  String get setupAskSmlightSub => 'Un SMHUB ou un adaptateur SLZB';

  @override
  String get setupAskSmlightWhich => 'Quel appareil SMLIGHT avez-vous ?';

  @override
  String get setupAskSmhub => 'SMHUB';

  @override
  String get setupAskSmhubSub => 'Zigbee2MQTT tourne sur le hub lui-même';

  @override
  String get setupAskSlzb => 'Un adaptateur SLZB';

  @override
  String get setupAskSlzbSub =>
      'SLZB-06, SLZB-MR et autres : uniquement la radio Zigbee';

  @override
  String get setupSlzbWhere =>
      'Votre SLZB est la radio Zigbee. Zigbee2MQTT tourne sur une autre machine : laquelle ?';

  @override
  String get setupRunningAsk => 'Zigbee2MQTT tourne-t-il déjà ?';

  @override
  String get setupRunningYes => 'Oui, il tourne';

  @override
  String get setupRunningNotYet => 'Pas encore';

  @override
  String get setupRunningNotSure => 'Je ne sais pas';

  @override
  String get setupRunningYesNote =>
      'Alors ce téléphone ne le voit pas d\'ici. Le plus souvent, le téléphone est sur un réseau invité ou un autre Wi-Fi, ou le broker n\'accepte que les connexions de sa propre machine (Mosquitto 2 le fait tant que sa configuration n\'a pas \"listener 1883\"). Saisissez son adresse ci-dessous pour la vérifier.';

  @override
  String get setupRunningNotYetNote =>
      'ZigDash se connecte à un Zigbee2MQTT qui tourne déjà. Voyez ce qu\'il vous faut pour commencer, et essayez la démo en attendant.';

  @override
  String setupRunningNotSureNote(String button) {
    return 'Zigbee2MQTT a sa propre page web, où vous appairez vos appareils Zigbee. Si vous l\'avez déjà ouverte, il tourne : touchez « $button » ci-dessous. Si vous ne l\'avez jamais vue, il n\'est pas encore installé.';
  }

  @override
  String get setupRunningWhatToGet => 'Ce qu\'il vous faut';

  @override
  String get setupAskNothing => 'Rien pour l\'instant';

  @override
  String get setupAskNothingSub =>
      'Pas encore de hub ni de Zigbee2MQTT, ou encore en train de choisir';

  @override
  String get noHubTitle => 'Rien pour l\'instant';

  @override
  String get noHubHeadline =>
      'Procurez-vous un hub qui fait tourner Zigbee2MQTT';

  @override
  String get noHubIntro =>
      'ZigDash a besoin d\'une petite boîte à la maison qui fait tourner Zigbee2MQTT, le logiciel libre qui parle aux appareils Zigbee. Choisissez l\'une des trois voies ci-dessous, appairez vos appareils sur sa page, et ZigDash construit le tableau de bord. Pas de cloud, pas de compte.';

  @override
  String get noHubSmhub => 'SMLIGHT SMHUB : le départ facile';

  @override
  String get noHubSmhubBody =>
      'Une petite boîte avec Zigbee2MQTT et le broker intégrés. Branchez-la sur votre routeur et appairez sur sa page web. Rien à installer.';

  @override
  String get noHubPi => 'Un Raspberry Pi ou n\'importe quelle machine Linux';

  @override
  String get noHubPiBody =>
      'Installez vous-même Zigbee2MQTT et le broker Mosquitto. Environ une heure, avec le guide de Zigbee2MQTT.';

  @override
  String get noHubHa => 'Home Assistant';

  @override
  String get noHubHaBody =>
      'Ajoutez les applications Mosquitto broker et Zigbee2MQTT (Paramètres › Applications), puis connectez-vous depuis ZigDash avec votre identifiant Home Assistant.';

  @override
  String get noHubRadio =>
      'Un Pi ou Home Assistant a aussi besoin d\'un adaptateur Zigbee, comme un SLZB-06 ou une clé Sonoff. Le SMHUB en a un intégré.';

  @override
  String get noHubDemoNote =>
      'En attendant, voyez comment ZigDash fonctionne, avec une maison fictive.';

  @override
  String get noHubRemind => 'Me rappeler dans une semaine';

  @override
  String get noHubRemindSet =>
      'Nous vous le rappellerons dans une semaine, sur ce téléphone.';

  @override
  String get noHubHaveOne => 'J\'en ai un maintenant';

  @override
  String get reminderHubTitle => 'Votre hub est arrivé ?';

  @override
  String get reminderHubBody =>
      'ZigDash le configure en une minute environ. Ouvrez l\'app à la maison, sur votre Wi-Fi.';

  @override
  String get setupAskHaWhich =>
      'Comment votre Home Assistant gère-t-il Zigbee ?';

  @override
  String get setupAskHaZ2m => 'L\'application Zigbee2MQTT';

  @override
  String get setupAskHaZ2mSub => 'Se connecter avec Home Assistant';

  @override
  String get setupAskHaZha => 'ZHA, le Zigbee intégré de Home Assistant';

  @override
  String get setupAskHaZhaSub => 'Zigbee Home Automation, sans Zigbee2MQTT';

  @override
  String get setupZ2mPageEntry => 'Me connecter à ma page Zigbee2MQTT';

  @override
  String get setupManualEntryAdvanced => 'Saisir les infos du broker (avancé)';

  @override
  String get z2mPageTitle => 'Votre page Zigbee2MQTT';

  @override
  String get z2mPageBody =>
      'L\'adresse dans votre navigateur quand la page Zigbee2MQTT est ouverte, celle où vous appairez vos appareils. Aucun identifiant ni mot de passe MQTT nécessaire.';

  @override
  String get z2mPageLabel => 'Adresse de la page';

  @override
  String get z2mPageConnect => 'Se connecter';

  @override
  String z2mPageFoundName(String host, String ip) {
    return '$host trouvé à $ip';
  }

  @override
  String z2mPageNoName(String host) {
    return 'Rien n\'a répondu pour $host sur ce réseau';
  }

  @override
  String get engineNeedsBrokerTitle =>
      'Les automatisations ont besoin de votre broker MQTT';

  @override
  String get engineNeedsBrokerBody =>
      'Ce domicile se connecte par la page Zigbee2MQTT, ce qui suffit pour vos tableaux de bord. Les automatisations, alertes et historique tournent dans le ZigDash Engine sur votre hub, qui passe par votre broker MQTT. Saisissez ses infos une fois, et ZigDash se connectera ensuite par le broker.';

  @override
  String get engineNeedsBrokerButton => 'Saisir les infos du broker';

  @override
  String get connFromPageNote =>
      'Ce domicile se connecte par la page Zigbee2MQTT. Saisissez votre broker MQTT (souvent la même machine, port 1883) pour activer automatisations, alertes et historique. Quand le broker a vos appareils, ZigDash passe par lui.';

  @override
  String get connBrokerNoDevices =>
      'Connecté, mais ce broker n\'a aucun de vos appareils. Si vous venez d\'activer le broker, redémarrez Zigbee2MQTT pour qu\'il s\'y connecte.';

  @override
  String connZ2mUses(String server) {
    return 'Zigbee2MQTT utilise $server';
  }

  @override
  String get connReadingZ2m => 'Lecture des réglages de Zigbee2MQTT…';

  @override
  String get connKeepPageTitle => 'Continuer avec la page Zigbee2MQTT ?';

  @override
  String get connKeepPageBodyEmpty =>
      'Ce broker a répondu, mais il n\'a aucun de vos appareils : vos tableaux de bord seraient vides. Zigbee2MQTT utilise peut-être un autre broker, ou doit être redémarré après l\'activation du broker.';

  @override
  String get connKeepPageBodyNoAnswer =>
      'Le broker n\'a pas répondu : vos tableaux de bord seraient vides.';

  @override
  String get connKeepPageBodyRefused =>
      'Le broker a refusé l\'identifiant : vos tableaux de bord seraient vides.';

  @override
  String get connKeepPage => 'Garder la page Zigbee2MQTT';

  @override
  String get connSaveAnyway => 'Enregistrer quand même';

  @override
  String get connChecking => 'Vérification du broker…';

  @override
  String get setupManualEntry => 'Saisir les détails manuellement';

  @override
  String get setupScanningTitle => 'Recherche d\'une connexion…';

  @override
  String get setupScanningHint =>
      'Gardez cet appareil sur le même réseau local que votre hôte Zigbee2MQTT.';

  @override
  String get setupCandidateFound => 'Connexion possible trouvée';

  @override
  String get setupNoCandidatesTitle => 'Aucune connexion trouvée';

  @override
  String get setupNoCandidatesBody => 'Où s\'exécute Zigbee2MQTT ?';

  @override
  String get setupGuideHa =>
      'Home Assistant : vérifiez que les applications Mosquitto broker et Zigbee2MQTT sont installées et démarrées (Paramètres › Applications).';

  @override
  String get setupGuidePi =>
      'Raspberry Pi / Linux : vérifiez que votre broker (ex. Mosquitto) et le service Zigbee2MQTT sont lancés, et que le port 1883 est joignable.';

  @override
  String get setupGuideSmlight =>
      'SMLIGHT / SMHUB : ouvrez l\'interface web, allez dans Settings > MQTT, activez Allow External pour que le téléphone atteigne le broker, et vérifiez que Zigbee2MQTT tourne.';

  @override
  String get setupTryAgain => 'Réessayer';

  @override
  String get reminderButton => 'Me le rappeler demain';

  @override
  String get reminderSet =>
      'Nous vous le rappellerons demain, sur ce téléphone.';

  @override
  String get reminderNoPermission =>
      'Les notifications de ZigDash sont désactivées, il n\'y aura donc pas de rappel. Vous pouvez les activer dans les paramètres d\'Android.';

  @override
  String get reminderChannel => 'Rappel de configuration';

  @override
  String get reminderTitle => 'Terminez la configuration de ZigDash';

  @override
  String get reminderBody =>
      'À la maison sur votre Wi-Fi ? Touchez pour réessayer : cela prend environ une minute.';

  @override
  String get setupWelcomeNoZ2m => 'Pas encore de Zigbee2MQTT ?';

  @override
  String get setupWelcomeDemo => 'Essayer la maison de démo';

  @override
  String get setupWelcomeHubs => 'Quel hub choisir';

  @override
  String get haConnectTitle => 'Se connecter via Home Assistant';

  @override
  String get haConnectIntro =>
      'Connectez-vous une fois avec Home Assistant, et ZigDash parle à Zigbee2MQTT à travers lui : à la maison ou ailleurs, sans réglages de broker.';

  @override
  String get haNoneTitle =>
      'ZigDash n\'a pas trouvé Home Assistant depuis ce téléphone';

  @override
  String get haNoneOffWifi =>
      'Ce téléphone n\'est pas en Wi-Fi. Rejoignez le Wi-Fi de la maison et touchez Chercher à nouveau, ou utilisez l\'adresse avec laquelle vous ouvrez Home Assistant de l\'extérieur.';

  @override
  String get haNoneOnWifi =>
      'Il est peut-être sur un autre réseau, ou vous l\'ouvrez de l\'extérieur (Nabu Casa, DuckDNS, votre propre domaine).';

  @override
  String get haNoneGetAddress => 'Récupérez son adresse dans Home Assistant :';

  @override
  String get haNoneOpenApp => 'Ouvrir l\'app Home Assistant';

  @override
  String get haNoneAppStep1 =>
      'Dans l\'app, ouvrez Paramètres › Application compagnon.';

  @override
  String get haNoneAppStep2Share =>
      'Touchez votre serveur, puis l\'icône de partage en haut, et choisissez ZigDash.';

  @override
  String get haNoneAppStep2Copy =>
      'Touchez votre serveur, puis l\'icône de partage en haut, et Copier le lien. Revenez et touchez Coller.';

  @override
  String get haNoneBrowserShare =>
      'Ouvrez Home Assistant dans le navigateur que vous utilisez pour cela, puis Partager › ZigDash.';

  @override
  String get haNoneBrowserCopy =>
      'Ouvrez Home Assistant dans le navigateur que vous utilisez pour cela, copiez l\'adresse dans la barre d\'adresse, revenez et touchez Coller.';

  @override
  String get haNoneTypeLabel => 'Ou tapez l\'adresse';

  @override
  String get haNoneLookAgain => 'Chercher à nouveau';

  @override
  String get haNoneAssistant => 'Pas sûr ? Demandez à l\'assistant';

  @override
  String get haConnectAddressHelp =>
      'L\'adresse avec laquelle vous ouvrez Home Assistant : 192.168.1.20:8123, ou une adresse distante comme votre adresse Nabu Casa ou Cloudflare';

  @override
  String get haConnectSignInHelp =>
      'La page de connexion de Home Assistant s\'ouvre dans votre navigateur. ZigDash ne voit jamais votre mot de passe.';

  @override
  String get haConnectKeeps =>
      'ZigDash conserve cette connexion sur votre téléphone et agit en votre nom dans Home Assistant, pour MQTT uniquement. Mettez-y fin à tout moment dans Home Assistant, sous Profil › Sécurité.';

  @override
  String get haConnectTokenHelp =>
      'Dans Home Assistant, ouvrez votre profil, puis Sécurité › Jetons d\'accès longue durée › Créer un jeton. Copiez-le et collez-le ici. ZigDash le garde sur ce téléphone pour se connecter ; supprimez-le dans Home Assistant quand vous voulez y mettre fin.';

  @override
  String get haConnectWithToken => 'Se connecter avec un jeton';

  @override
  String get haConnectChecking => 'Vérification de Home Assistant…';

  @override
  String get setupStillChecking =>
      'Vérification en cours. Cela peut prendre jusqu\'à 30 secondes.';

  @override
  String get aiHelpTitle => 'Bloqué ? Demandez à votre assistant IA';

  @override
  String get aiHelpBody =>
      'ZigDash résume ce qu\'il a trouvé pour ChatGPT, Claude, Gemini ou toute app d\'IA, sans mots de passe ni adresses. Vous le voyez avant le partage.';

  @override
  String get aiHelpButton => 'Demander à une IA';

  @override
  String get aiHelpPreviewTitle => 'Ce qui sera partagé';

  @override
  String get aiHelpShare => 'Partager vers une app d\'IA';

  @override
  String get aiHelpCopied =>
      'Copié. Collez-le dans n\'importe quel chat d\'IA.';

  @override
  String get haConnectWhereAddress =>
      'Vous ne la connaissez pas ? Dans l\'app Home Assistant, ouvrez Paramètres › Application compagnon et touchez votre serveur : l\'adresse y figure. Sur un ordinateur, c\'est celle qu\'affiche le navigateur quand Home Assistant est ouvert.';

  @override
  String get haFindLooking => 'Recherche de Home Assistant sur ce réseau…';

  @override
  String get haFindSeveral =>
      'Plusieurs Home Assistant trouvés. Touchez celui à utiliser :';

  @override
  String get haFindNone =>
      'Ce téléphone ne voit pas Home Assistant sur ce Wi-Fi. Utilisez l\'adresse qu\'ouvre votre app Home Assistant : souvent une adresse distante, comme https://abcd1234.ui.nabu.casa ou https://maison.duckdns.org.';

  @override
  String get haPaste => 'Coller';

  @override
  String get haPasteNothing => 'Aucune adresse dans ce que vous avez copié.';

  @override
  String get haSharedNote =>
      'Voici l\'adresse que vous avez partagée. Connectez-vous pour établir la connexion.';

  @override
  String get haShareNothing =>
      'Cela ne contenait pas d\'adresse. Dans l\'app Home Assistant, ouvrez Paramètres › Application compagnon, touchez votre serveur, puis l\'icône de partage en haut.';

  @override
  String get haLinkNote =>
      'Voici l\'adresse de votre lien. Connectez-vous pour relier.';

  @override
  String get haLinkReferrerNote =>
      'Voici l\'adresse du lien que vous avez ouvert avant d\'installer ZigDash. Connectez-vous pour relier.';

  @override
  String get haLinkNothing =>
      'Ce lien ne contenait pas d\'adresse Home Assistant. Créez-en un nouveau sur zigdash.app/connect.';

  @override
  String get haNoneComputer => 'Utiliser un ordinateur';

  @override
  String get haComputerTitle => 'Utiliser un ordinateur';

  @override
  String get haComputerBody =>
      'Sur un ordinateur où Home Assistant est ouvert, allez sur cette page et collez-y l\'adresse de Home Assistant. Puis scannez le code avec l\'appareil photo de ce téléphone.';

  @override
  String get haComputerCopy => 'Copier le lien';

  @override
  String get setupLinkPending =>
      'Votre lien a apporté une adresse Home Assistant. Touchez Home Assistant pour l\'utiliser.';

  @override
  String get setupLinkPendingNothing =>
      'Votre lien ne contenait pas d\'adresse Home Assistant. Créez-en un nouveau sur zigdash.app/connect.';

  @override
  String get haHandoverShare =>
      'Le plus rapide : dans l\'app Home Assistant, ouvrez Paramètres › Application compagnon, touchez votre serveur, puis l\'icône de partage en haut, et choisissez ZigDash. Depuis un navigateur, partagez la page avec ZigDash.';

  @override
  String get haHandoverCopy =>
      'Le plus rapide : dans l\'app Home Assistant, ouvrez Paramètres › Application compagnon, touchez votre serveur, puis l\'icône de partage en haut, et Copier le lien. Revenez et touchez Coller.';

  @override
  String haConnectOtherNetwork(String network) {
    return 'Cette adresse est sur un autre réseau que ce téléphone, qui est sur $network. Utilisez l\'adresse qu\'ouvre votre app Home Assistant, souvent une adresse distante, ou connectez le téléphone au réseau de Home Assistant.';
  }

  @override
  String get haConnectLocalNameUnreachable =>
      'Ce téléphone n\'a pas trouvé ce nom : Android ouvre souvent mal les noms en .local. Saisissez l\'adresse IP de Home Assistant (par exemple 192.168.1.20:8123), ou son adresse distante.';

  @override
  String get haConnectRemoteUnreachable =>
      'Rien n\'a répondu à cette adresse distante. Ouvrez-la dans le navigateur de ce téléphone pour vérifier qu\'elle fonctionne, et copiez-la exactement comme votre app Home Assistant l\'affiche.';

  @override
  String get setupNoWifiHa => 'Vous utilisez Home Assistant ? Se connecter';

  @override
  String get haConnectNotAdmin =>
      'Votre utilisateur Home Assistant n\'est pas administrateur. ZigDash en a besoin pour le MQTT de Home Assistant. Connectez-vous en tant qu\'administrateur, ou collez un jeton créé par un administrateur.';

  @override
  String get haConnectNoMqtt =>
      'Ce Home Assistant n\'a pas d\'intégration MQTT. Zigbee2MQTT en a besoin aussi : dans Home Assistant, ajoutez l\'application Mosquitto broker (Paramètres › Applications) et l\'intégration MQTT, puis réessayez.';

  @override
  String haConnectZhaFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils',
      one: '1 appareil',
    );
    return 'Votre Zigbee fonctionne dans ZHA, le Zigbee intégré de Home Assistant ($_temp0). ZigDash fonctionne avec Zigbee2MQTT, il ne peut donc pas les afficher. Passer à Zigbee2MQTT signifie appairer à nouveau vos appareils ; le guide montre deux façons.';
  }

  @override
  String get haConnectZhaMove => 'Quitter ZHA';

  @override
  String get haConnectNoMqttNoApps =>
      'Ce Home Assistant n\'a pas d\'intégration MQTT ni d\'applications (il fonctionne en conteneur) : Mosquitto et Zigbee2MQTT tournent donc dans leurs propres conteneurs à côté. S\'ils tournent déjà, connectez ZigDash directement à Mosquitto. Ou ajoutez l\'intégration MQTT dans Home Assistant, puis réessayez.';

  @override
  String get haConnectNoAppsGuide => 'Comment se connecter';

  @override
  String get zhaMoveBody =>
      'ZigDash fonctionne avec Zigbee2MQTT. Passer à Zigbee2MQTT signifie appairer à nouveau vos appareils. Home Assistant peut continuer à les utiliser une fois son intégration MQTT ajoutée.';

  @override
  String get zhaMoveWaySecond =>
      'Second adaptateur : pièce par pièce, ZHA continue de tourner';

  @override
  String get zhaMoveWaySame => 'Même adaptateur : gratuit, tout d\'un coup';

  @override
  String get zhaMoveReadSteps => 'Lire les étapes';

  @override
  String get zhaMoveImMoving => 'Je passe à Zigbee2MQTT';

  @override
  String get zhaMoveNotNow => 'Pas maintenant';

  @override
  String get zhaMovingNoted =>
      'C\'est noté. Quand Zigbee2MQTT tourne, ouvrez la configuration : ZigDash le trouve, puis propose vos noms et pièces de Home Assistant.';

  @override
  String get setupMovingTitle => 'Connecter votre nouveau Zigbee2MQTT';

  @override
  String get setupMovingBody =>
      'Vous quittez ZHA ? Dès que Zigbee2MQTT tourne, ZigDash le cherche sur votre réseau.';

  @override
  String get haConnectSignInFailed =>
      'La connexion ne s\'est pas terminée. Réessayez, ou utilisez un jeton longue durée.';

  @override
  String get setupHaShortcut =>
      'Zigbee2MQTT tourne dans Home Assistant ? Oubliez le broker et son identifiant : connectez-vous avec votre compte administrateur Home Assistant. Ça marche depuis n\'importe quel réseau.';

  @override
  String get haConnectButton => 'Se connecter via Home Assistant';

  @override
  String get haConnectManualLink =>
      'Vous utilisez Home Assistant ? Connectez-vous plutôt via lui';

  @override
  String get haConnectEmptyNote =>
      'Ce téléphone n\'atteint pas le broker ? Home Assistant peut porter la connexion pour vous.';

  @override
  String get haHomeConnected => 'Connecté via Home Assistant';

  @override
  String get haHomeChange =>
      'Si la connexion ne fonctionne plus, sur un nouveau téléphone ou après avoir retiré le jeton dans Home Assistant, reconnectez-vous ici. Vous pouvez aussi y mettre fin dans Home Assistant, sous Profil › Sécurité.';

  @override
  String get haHomeSignInAgain => 'Se reconnecter';

  @override
  String get haHomeRemote => 'Adresse distante de Home Assistant (facultatif)';

  @override
  String get setupAuthTitle => 'Ce broker requiert des identifiants';

  @override
  String setupAuthBody(Object host) {
    return 'Saisissez le nom d\'utilisateur et le mot de passe MQTT pour $host.';
  }

  @override
  String get setupAuthRejectedBody =>
      'Le nom d\'utilisateur ou le mot de passe a été refusé. Vérifiez-les et réessayez.';

  @override
  String get setupAuthRejectedZ2m =>
      'Zigbee2MQTT se connecte déjà à ce broker : sa page web affiche l\'utilisateur dans Paramètres › MQTT. Utilisez cet utilisateur et son mot de passe.';

  @override
  String get setupAuthWhich =>
      'C\'est l\'identifiant MQTT, pas le mot de passe de la page web de votre hub.';

  @override
  String get setupAuthHintHa =>
      'Home Assistant : utilisez un utilisateur Home Assistant. La plupart en créent un rien que pour MQTT dans Paramètres › Personnes › Utilisateurs, et l\'application Mosquitto broker l\'accepte.';

  @override
  String get setupAuthHintPi =>
      'Raspberry Pi ou Docker : l\'utilisateur et le mot de passe du fichier de mots de passe de Mosquitto, les mêmes que dans configuration.yaml de Zigbee2MQTT sous mqtt.';

  @override
  String get setupAuthHintSmlight =>
      'SMLIGHT : l\'identifiant affiché sur la page web du hub dans Settings › MQTT. Ou activez-y Allow Anonymous et enregistrez : aucun identifiant n\'est alors nécessaire.';

  @override
  String get setupVerifyingTitle => 'Vérification de la connexion…';

  @override
  String get setupReviewTitle => 'Vos appareils';

  @override
  String setupReviewSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils trouvés.',
      one: '1 appareil trouvé.',
    );
    return '$_temp0 Choisissez ce qui ira sur votre premier tableau de bord.';
  }

  @override
  String get setupReviewLastStep =>
      'Dernière étape : cochez les appareils voulus, puis touchez Créer le tableau de bord en bas.';

  @override
  String get setupLeaveTitle => 'Créer votre tableau de bord ?';

  @override
  String get setupLeaveBody =>
      'Vos appareils sont trouvés. Créez le tableau de bord maintenant, ou recommencez la configuration et perdez cette liste.';

  @override
  String get setupStartOver => 'Recommencer';

  @override
  String setupCreateWithCount(Object count) {
    return 'Créer le tableau de bord avec $count';
  }

  @override
  String get setupReviewNoneSelected =>
      'Rien n\'est coché pour l\'instant. Cochez les appareils que vous voulez sur le tableau de bord, ou créez-le vide et ajoutez des tuiles plus tard.';

  @override
  String get setupCreateEmpty => 'Créer un tableau de bord vide';

  @override
  String get setupGroupOther => 'Autres appareils';

  @override
  String get setupGroupUnsupported => 'Appareils non pris en charge';

  @override
  String get setupCreatingTitle => 'Création de votre tableau de bord…';

  @override
  String get setupReadyTitle => 'Votre tableau de bord est prêt';

  @override
  String setupReadyBody(Object count) {
    return '$count commandes créées.';
  }

  @override
  String get setupOpenDashboard => 'Ouvrir le tableau de bord';

  @override
  String get setupErrUnreachableTitle => 'Impossible de joindre cette adresse';

  @override
  String get setupErrUnreachableBody =>
      'Cet appareil et l\'hôte Zigbee2MQTT ne peuvent pas communiquer. Vérifiez qu\'ils sont sur le même réseau local.';

  @override
  String get setupErrUnreachableAction => 'Réessayer';

  @override
  String get setupErrPortClosedTitle => 'Rien ne répond sur ce port';

  @override
  String get setupErrPortClosedBody =>
      'L\'hôte est joignable, mais aucun broker MQTT n\'a répondu. Vérifiez que le broker est lancé et que le port est correct.';

  @override
  String get setupErrPortClosedAction => 'Réessayer';

  @override
  String get setupErrAuthRequiredTitle => 'Identifiants requis';

  @override
  String get setupErrAuthRequiredBody =>
      'Ce broker requiert un nom d\'utilisateur et un mot de passe.';

  @override
  String get setupErrAuthRequiredAction => 'Saisir les identifiants';

  @override
  String get setupErrAuthRejectedTitle => 'Identifiants refusés';

  @override
  String get setupErrAuthRejectedBody => 'Le broker a refusé ces identifiants.';

  @override
  String get setupErrAuthRejectedAction => 'Réessayer';

  @override
  String get setupErrNotZ2mTitle => 'Pas de Zigbee2MQTT ici';

  @override
  String get setupErrNotZ2mBody =>
      'Un broker MQTT répond ici, mais aucun topic Zigbee2MQTT n\'a été trouvé. C\'est peut-être un autre broker.';

  @override
  String get setupErrNotZ2mAction => 'En choisir un autre';

  @override
  String get setupErrNoDevicesBody =>
      'Zigbee2MQTT fonctionne et n\'a pas encore d\'appareils. Appairez le premier ici.';

  @override
  String get setupErrNoDevicesAction => 'Vérifier à nouveau';

  @override
  String get setupErrZ2mStoppedTitle => 'Zigbee2MQTT est arrêté';

  @override
  String get setupErrZ2mStoppedBody =>
      'Votre broker MQTT répond, mais Zigbee2MQTT n\'est pas en marche. Démarrez Zigbee2MQTT, puis réessayez.';

  @override
  String get setupErrListMissingTitle =>
      'Zigbee2MQTT n\'a pas envoyé sa liste d\'appareils';

  @override
  String get setupErrListMissingBody =>
      'Zigbee2MQTT répond, mais sa liste d\'appareils n\'est pas arrivée. Cela arrive souvent après un redémarrage du broker MQTT : avant la version 2.14.2, Zigbee2MQTT ne renvoie la liste qu\'à son propre redémarrage. Redémarrez Zigbee2MQTT (ou mettez-le à jour), puis réessayez.';

  @override
  String get setupErrListMissingAction => 'Réessayer';

  @override
  String get setupErrHaNoZ2mTitle =>
      'Pas de Zigbee2MQTT dans ce Home Assistant';

  @override
  String get setupErrHaNoZ2mBody =>
      'Vous êtes connecté à Home Assistant, mais Zigbee2MQTT n\'envoie rien sur son MQTT. Si vos appareils Zigbee sont dans ZHA (le Zigbee intégré de Home Assistant), ZigDash ne peut pas les voir : il fonctionne avec Zigbee2MQTT. Si vous utilisez l\'application Zigbee2MQTT, ouvrez-la dans Paramètres › Applications, vérifiez qu\'elle est démarrée, puis réessayez.';

  @override
  String get setupErrHaNoZ2mAction => 'Réessayer';

  @override
  String get setupErrScanFailedTitle => 'Pas de réseau local';

  @override
  String get setupErrScanFailedBody =>
      'Impossible de déterminer le réseau local de cet appareil. Connectez-vous au Wi-Fi et réessayez.';

  @override
  String get setupErrScanFailedAction => 'Réessayer';

  @override
  String get setupNoWifiTitle => 'Votre téléphone n\'est pas en Wi-Fi';

  @override
  String get setupNoWifiMobileData =>
      'Il utilise les données mobiles, il ne voit donc pas les appareils de la maison. Activez le Wi-Fi et connectez-vous au réseau de la maison : la configuration reprend toute seule.';

  @override
  String get setupNoWifiOffline =>
      'Votre téléphone n\'a aucune connexion réseau. Activez le Wi-Fi et connectez-vous au réseau de la maison : la configuration reprend toute seule.';

  @override
  String get setupNoWifiUnknown =>
      'ZigDash ne trouve pas l\'adresse Wi-Fi de votre téléphone. Vérifiez que le Wi-Fi est activé et connecté au réseau de la maison : la configuration reprend toute seule. Sur un VPN ou hors de chez vous ? Saisissez les informations manuellement.';

  @override
  String get setupOpenWifiSettings => 'Ouvrir les réglages Wi-Fi';

  @override
  String get setupWaitingForWifi => 'En attente du Wi-Fi…';

  @override
  String get setupErrSaveFailedTitle => 'Enregistrement impossible';

  @override
  String get setupErrSaveFailedBody =>
      'L\'enregistrement de votre configuration a échoué. Rien n\'a été enregistré à moitié, vous pouvez réessayer sans risque.';

  @override
  String get setupErrSaveFailedAction => 'Réessayer';

  @override
  String get setupErrUnknownTitle => 'Un problème est survenu';

  @override
  String get setupErrUnknownBody => 'Une erreur inattendue s\'est produite.';

  @override
  String get setupErrUnknownAction => 'Réessayer';

  @override
  String get setupErrLoginNoAnswerTitle =>
      'Le broker n\'a pas répondu à la connexion';

  @override
  String get setupErrLoginNoAnswerBody =>
      'Votre broker a été trouvé, mais il n\'a pas répondu à temps au nom d\'utilisateur et au mot de passe. L\'application Mosquitto broker de Home Assistant vérifie les identifiants auprès de Home Assistant, ce qui peut prendre quelques secondes sur un Raspberry Pi. Réessayez, et vérifiez que cet utilisateur existe dans Home Assistant. Sur un hub SMLIGHT, activez plutôt Allow Anonymous dans Settings › MQTT : aucun identifiant n\'est alors nécessaire.';

  @override
  String get setupErrLoginNoAnswerAction => 'Réessayer';

  @override
  String get setupErrTlsUntrustedTitle =>
      'Votre téléphone ne fait pas confiance au certificat de ce broker';

  @override
  String get setupErrTlsFailedTitle => 'La connexion chiffrée a échoué';

  @override
  String get setupErrTlsAction => 'Modifier les paramètres';

  @override
  String get setupNoZ2mTitle =>
      'Votre broker fonctionne, mais Zigbee2MQTT ne publie pas ici';

  @override
  String setupNoZ2mBody(String base) {
    return 'Nous avons écouté $base/bridge sans rien recevoir.';
  }

  @override
  String get setupBaseTopicQuestion => 'Un autre topic de base ?';

  @override
  String get setupGuidesTitle => 'Configurer Zigbee2MQTT';

  @override
  String get setupTryDemoMeanwhile => 'Essayer la démo en attendant';

  @override
  String get setupPlatformQuestion =>
      'Pendant la recherche : où tourne Zigbee2MQTT ?';

  @override
  String get setupPlatformQuestionDone => 'Où tourne Zigbee2MQTT ?';

  @override
  String get setupScanDoneTitle => 'Choisissez une connexion';

  @override
  String get setupScanDoneHint =>
      'Plusieurs brokers ont répondu. Choisissez celui qu\'utilise Zigbee2MQTT.';

  @override
  String get setupPlatformHa => 'Home Assistant';

  @override
  String get setupPlatformSmlight => 'SMHUB';

  @override
  String get setupPlatformPi => 'Raspberry Pi ou Docker';

  @override
  String get setupPlatformZha => 'ZHA, pas de Zigbee2MQTT';

  @override
  String get setupZhaNote =>
      'ZigDash affiche les appareils de Zigbee2MQTT ; il ne voit donc pas les appareils de ZHA, le Zigbee intégré de Home Assistant. Essayez la maison de démo pour voir comment fonctionne ZigDash.';

  @override
  String get setupPlatformNotSure => 'Je ne sais pas';

  @override
  String setupScanProgress(int checked, int total) {
    return '$checked adresses sur $total vérifiées';
  }

  @override
  String get setupScanHintHa =>
      'Recherche de Home Assistant et de son broker MQTT…';

  @override
  String get setupScanHintSmlight => 'Recherche de votre SMHUB…';

  @override
  String get setupScanHintPi => 'Recherche d\'un broker MQTT sur votre réseau…';

  @override
  String setupHubSeenHa(String host) {
    return 'Home Assistant trouvé à l\'adresse $host';
  }

  @override
  String setupHubSeenZ2m(String host) {
    return 'Zigbee2MQTT trouvé à l\'adresse $host';
  }

  @override
  String setupHubSeenSmlight(String host) {
    return 'Votre hub SMLIGHT trouvé à l\'adresse $host';
  }

  @override
  String get setupHubSeenHint => 'Recherche de son broker MQTT en cours…';

  @override
  String get setupNoBrokerHaTitle =>
      'Home Assistant trouvé, mais aucun broker MQTT';

  @override
  String setupNoBrokerHaBody(String host) {
    return 'Home Assistant est à l\'adresse $host, mais rien ne répond sur le port MQTT 1883. Dans Home Assistant, ouvrez Paramètres › Applications, installez et démarrez l\'application Mosquitto broker, puis réessayez.';
  }

  @override
  String get setupNoBrokerHaZha =>
      'Vous utilisez le Zigbee intégré de Home Assistant (ZHA) plutôt que Zigbee2MQTT ? ZigDash ne fonctionne qu\'avec Zigbee2MQTT et ne voit donc pas les appareils ZHA. La démo montre ce que vous obtiendriez.';

  @override
  String get setupNoBrokerHaDocker =>
      'Pas d\'Applications dans les Paramètres de votre Home Assistant ? Il tourne alors dans Docker (Home Assistant Container), qui n\'a pas d\'applications : Mosquitto tourne dans son propre conteneur. Saisissez ci-dessous l\'adresse de la machine qui le fait tourner.';

  @override
  String get setupVpnHint =>
      'Un VPN est actif et peut masquer votre réseau domestique à la recherche. Si vous êtes chez vous, coupez le VPN et touchez Réessayer. Ou gardez-le et autorisez l\'accès au réseau local (LAN) dans les réglages de l\'app VPN.';

  @override
  String get setupNoBrokerZ2mTitle =>
      'Zigbee2MQTT trouvé, mais son broker est injoignable';

  @override
  String setupNoBrokerZ2mBody(String host) {
    return 'Zigbee2MQTT est à l\'adresse $host, mais son broker MQTT n\'accepte pas les connexions de votre téléphone. Mosquitto 2 n\'écoute que sur le hub lui-même tant que sa configuration ne contient pas \'listener 1883\' et \'allow_anonymous true\' (ou un identifiant). Redémarrez-le, puis réessayez.';
  }

  @override
  String get setupNoBrokerSmlightTitle =>
      'Hub SMLIGHT trouvé, mais MQTT est désactivé';

  @override
  String setupNoBrokerSmlightBody(String host) {
    return 'Votre hub est à l\'adresse $host, mais son broker MQTT est injoignable. Dans l\'interface web du hub, ouvrez Settings › MQTT, activez Allow External et vérifiez que Zigbee2MQTT fonctionne. Puis réessayez.';
  }

  @override
  String get setupZ2mAsking =>
      'On demande à Zigbee2MQTT où se trouve son broker…';

  @override
  String get setupZ2mLocalOnlyTitle =>
      'Votre broker n\'accepte que les connexions de sa propre machine';

  @override
  String setupZ2mLocalOnlyBody(String server) {
    return 'Zigbee2MQTT utilise $server, et rien n\'y répond depuis votre téléphone. Mosquitto 2 fait cela par défaut. Ajoutez ces deux lignes à mosquitto.conf, redémarrez Mosquitto, puis réessayez :';
  }

  @override
  String get setupZ2mLocalOnlyNote =>
      'Vous préférez un identifiant plutôt qu\'un accès ouvert ? Utilisez un password_file au lieu de allow_anonymous.';

  @override
  String get setupZ2mNameOnlyTitle =>
      'Zigbee2MQTT joint son broker par un nom que votre téléphone ne peut pas utiliser';

  @override
  String setupZ2mNameOnlyBody(String server, String name, int port) {
    return 'Zigbee2MQTT utilise $server. « $name » est un nom que seule la machine de Zigbee2MQTT connaît, un service Docker ou un nom d\'hôte. Saisissez plutôt l\'adresse IP de la machine du broker avec le port $port. Si le broker tourne dans un conteneur, son port doit aussi être publié sur la machine (ports: \"$port:$port\").';
  }

  @override
  String get setupZ2mTokenRequired =>
      'La page web de Zigbee2MQTT est protégée par un jeton, l\'application n\'a donc pas pu lire où se trouve son broker. Saisissez l\'adresse du broker indiquée dans Zigbee2MQTT › Settings › MQTT.';

  @override
  String setupZ2mUnreachable(String server) {
    return 'Zigbee2MQTT utilise le broker à $server, mais il n\'a pas répondu à votre téléphone. Vérifiez que le broker tourne et que votre téléphone est sur le même réseau.';
  }

  @override
  String setupConnectTo(String host) {
    return 'Se connecter à $host';
  }

  @override
  String get setupNotFoundHa =>
      'Aucun Home Assistant trouvé sur ce réseau. Vérifiez que votre téléphone est sur le même Wi-Fi que Home Assistant (pas un réseau invité), puis réessayez. Si vous connaissez son adresse, saisissez-la ci-dessous.';

  @override
  String get setupNotFoundSmlight =>
      'Aucun hub SMLIGHT trouvé sur ce réseau. Vérifiez que le hub est allumé et que votre téléphone est sur le même Wi-Fi, puis réessayez. Si vous connaissez son adresse, saisissez-la ci-dessous.';

  @override
  String get setupNotFoundPi =>
      'Aucun broker MQTT trouvé sur ce réseau. Vérifiez que Mosquitto fonctionne et écoute sur le réseau (port 1883) et que votre téléphone est sur le même Wi-Fi. Puis réessayez.';

  @override
  String get setupAddressQuestionHa => 'Où ouvrez-vous Home Assistant ?';

  @override
  String get setupAddressQuestionSmlight =>
      'Quelle est l\'adresse de votre hub SMLIGHT ?';

  @override
  String get setupAddressWhereSmlight =>
      'Ouvrez la page web de votre hub : smhub.local, ou smhub.local:3000 sur les premiers hubs. Sur le Dashboard, l\'encadré Network affiche l\'adresse à côté d\'IPv4. Saisissez-la ici. Si la page ne s\'ouvre pas, l\'application de votre routeur affiche le hub sous le nom SMHUB, avec son IP.';

  @override
  String get setupAddressSlzbSmlight =>
      'Un SLZB-06, MR ou UltimaX n\'est que la radio Zigbee et n\'a pas de broker. Saisissez plutôt l\'adresse de l\'ordinateur qui fait tourner Zigbee2MQTT et Mosquitto.';

  @override
  String get setupAddressQuestionPi =>
      'Quelle est l\'adresse de la machine qui fait tourner Mosquitto ?';

  @override
  String get setupAddressQuestionAny =>
      'Quelle est l\'adresse de votre hub, ou de la machine qui fait tourner Zigbee2MQTT ?';

  @override
  String get setupAddressHint =>
      'Une adresse comme 192.168.1.20, un nom, ou le lien de votre navigateur';

  @override
  String get setupAddressCheck => 'Vérifier cette adresse';

  @override
  String setupAddressNothing(String host) {
    return 'Rien n\'a répondu à $host. Vérifiez l\'adresse, et que votre téléphone est sur le même Wi-Fi.';
  }

  @override
  String setupAddressNotResolved(String host) {
    return 'Impossible de résoudre $host. Les noms en .local échouent souvent sur Android ; essayez l\'adresse IP. Home Assistant l\'affiche dans Paramètres › Système › Réseau.';
  }

  @override
  String setupAddressNotResolvedHa(String host, String button) {
    return '$host est introuvable depuis ce téléphone ; Android ne sait souvent pas résoudre les noms en .local. Touchez $button ci-dessus et utilisez l\'adresse avec laquelle vous ouvrez Home Assistant dans le navigateur, ou saisissez ici son adresse IP. Home Assistant l\'affiche dans Paramètres › Système › Réseau.';
  }

  @override
  String setupAddressNotLocal(String host) {
    return '$host n\'est pas sur votre réseau domestique. Utilisez l\'adresse qui fonctionne sur votre Wi-Fi, pas un lien distant comme Nabu Casa ou DuckDNS.';
  }

  @override
  String get setupAddressInvalid => 'Saisissez d\'abord une adresse.';

  @override
  String get setupChoicesTitle => 'Laquelle de ces situations est la vôtre ?';

  @override
  String get setupChoiceNoHub => 'Je n\'ai pas encore de hub';

  @override
  String get setupChoiceNoHubSub =>
      'Voir les petits hubs qui font tourner Zigbee2MQTT';

  @override
  String get setupChoiceHa => 'J\'utilise Home Assistant';

  @override
  String get setupChoiceHaSub => 'Le chercher à homeassistant.local';

  @override
  String get setupChoiceHaNote =>
      'ZigDash se connecte au broker MQTT de Home Assistant, l\'application Mosquitto broker dans Paramètres › Applications, et Zigbee2MQTT doit l\'utiliser aussi. Si homeassistant.local est introuvable, saisissez ci-dessous l\'adresse IP de Home Assistant. Elle se trouve dans Paramètres › Système › Réseau.';

  @override
  String get setupChoiceOther => 'Mon hub est sur un autre réseau';

  @override
  String get setupChoiceOtherSub => 'Un Wi-Fi invité ou un second routeur';

  @override
  String get setupChoiceOtherNote =>
      'Votre téléphone doit pouvoir joindre votre hub. Un Wi-Fi invité, ou un second routeur avec son propre Wi-Fi, les sépare. Connectez-vous au Wi-Fi de votre hub et touchez Réessayer. Ou saisissez ci-dessous l\'adresse IP du hub, ou essayez l\'un de ces noms courants :';

  @override
  String guidedHostYourPhone(String ip, String prefix) {
    return 'Votre téléphone est en $ip, le hub commence donc généralement par $prefix.';
  }

  @override
  String get guidedHostHa =>
      'Vous utilisez Home Assistant ? L\'hôte est l\'adresse avec laquelle vous ouvrez Home Assistant, port 1883.';

  @override
  String get demoBannerText => 'Vous êtes en mode démo';

  @override
  String get demoBannerAction => 'Connecter votre maison';

  @override
  String get deviceOn => 'Allumé';

  @override
  String get deviceOff => 'Éteint';

  @override
  String get deviceOpen => 'Ouvert';

  @override
  String get deviceClosed => 'Fermé';

  @override
  String get deviceMotion => 'Mouvement';

  @override
  String get deviceClear => 'Calme';

  @override
  String get deviceLeakDetected => 'Fuite détectée';

  @override
  String get deviceSmokeDetected => 'Fumée détectée';

  @override
  String get deviceGasDetected => 'Gaz détecté';

  @override
  String get deviceWaiting => 'En attente du premier relevé';

  @override
  String deviceEndpointsOnOff(int on, int off) {
    return '$on allumés · $off éteints';
  }

  @override
  String get deviceBrightness => 'Luminosité';

  @override
  String get deviceWhite => 'Blanc';

  @override
  String get deviceColor => 'Couleur';

  @override
  String get deviceHue => 'Teinte';

  @override
  String get devicePosition => 'Position';

  @override
  String get deviceControls => 'Commandes';

  @override
  String deviceBattery(int percent) {
    return 'Batterie $percent %';
  }

  @override
  String get deviceToggle => 'Allumer ou éteindre';

  @override
  String get deviceMore => 'Plus';

  @override
  String get sectionLights => 'Lumières';

  @override
  String get sectionSwitchesCovers => 'Interrupteurs et volets';

  @override
  String get sectionSensors => 'Capteurs';

  @override
  String get sectionOther => 'Autres';

  @override
  String get homeFirstName => 'Ma maison';

  @override
  String homeNumberedName(int number) {
    return 'Maison $number';
  }

  @override
  String get dashAddTile => 'Ajouter une tuile';

  @override
  String get addTileSearch => 'Rechercher des appareils';

  @override
  String get addTileNotOnDashboard => 'Sur aucun tableau de bord';

  @override
  String get addTileAllDevices => 'Tous les appareils';

  @override
  String get addTileReading => 'Mesure';

  @override
  String get addTileReadingSubtitle => 'Une valeur d’un appareil ou d’un topic';

  @override
  String get readingShowAs => 'Afficher comme';

  @override
  String get readingStyleValue => 'Valeur';

  @override
  String get readingStyleGauge => 'Jauge';

  @override
  String get gaugeBands => 'Plages de couleur';

  @override
  String get gaugeBandsHelper =>
      'Jusqu’à trois. La plage où se trouve la valeur colore l’arc.';

  @override
  String get gaugeBandFrom => 'De';

  @override
  String get gaugeBandTo => 'À';

  @override
  String get gaugeBandAdd => 'Ajouter une plage';

  @override
  String get gaugeBandRemove => 'Supprimer la plage';

  @override
  String get gaugeToneNormal => 'Normal';

  @override
  String get gaugeToneGood => 'Bon';

  @override
  String get gaugeToneAttention => 'Attention';

  @override
  String get addTileCustom => 'Tuile MQTT personnalisée';

  @override
  String get addTileCustomSubtitle => 'Tout type de tuile, configuré par topic';

  @override
  String get addTileNoDevices =>
      'Aucun appareil. Connectez-vous à votre broker ou appairez un appareil dans Zigbee2MQTT.';

  @override
  String get addTileAdd => 'Ajouter';

  @override
  String get addTileName => 'Nom';

  @override
  String addTileNameHint(String model) {
    return 'ex. $model';
  }

  @override
  String get addTileSection => 'Section';

  @override
  String get addTileNoSection => 'Aucune section';

  @override
  String get addTileSize => 'Taille';

  @override
  String get deviceClassColorLight => 'Lumière couleur';

  @override
  String get deviceClassLight => 'Lumière';

  @override
  String get deviceClassSwitch => 'Interrupteur ou prise';

  @override
  String get deviceClassCover => 'Volet';

  @override
  String get deviceClassLeak => 'Fuite ou fumée';

  @override
  String get deviceClassContact => 'Contact';

  @override
  String get deviceClassMotion => 'Mouvement';

  @override
  String get deviceClassClimate => 'Capteur climatique';

  @override
  String get deviceClassGeneric => 'Appareil';

  @override
  String get deviceNotResponding => 'Ne répond pas';

  @override
  String get homeAdd => 'Ajouter une maison';

  @override
  String get homeManage => 'Gérer les maisons';

  @override
  String get homeSwitch => 'Changer de maison';

  @override
  String get navDevices => 'Appareils';

  @override
  String get navScenes => 'Scènes';

  @override
  String get devicesNewDot => 'Nouveaux appareils';

  @override
  String get editEditing => 'Modification';

  @override
  String get editDashboard => 'Tableau de bord';

  @override
  String get editDone => 'Terminé';

  @override
  String get editAddSection => 'Ajouter une section';

  @override
  String get editSectionName => 'Nom de la section';

  @override
  String get editRenameSection => 'Renommer la section';

  @override
  String get editDeleteSection => 'Supprimer la section';

  @override
  String get editDeleteSectionBody => 'Que faire de ses tuiles ?';

  @override
  String get editKeepTiles => 'Garder les tuiles, retirer la section';

  @override
  String get editDeleteTiles => 'Supprimer aussi les tuiles';

  @override
  String get editMoveToSection => 'Déplacer vers une section';

  @override
  String get editEditTile => 'Modifier la tuile';

  @override
  String get editRemove => 'Retirer du tableau de bord';

  @override
  String get editRemoved => 'Tuile retirée';

  @override
  String get editUndo => 'Annuler';

  @override
  String get editReplaceWithDevice => 'Remplacer par une tuile d’appareil';

  @override
  String get editMoveEarlier => 'Avancer';

  @override
  String get editMoveLater => 'Reculer';

  @override
  String editUnassigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils ne sont sur aucun tableau de bord',
      one: '1 appareil n’est sur aucun tableau de bord',
    );
    return '$_temp0';
  }

  @override
  String get editTileActions => 'Options de la tuile';

  @override
  String get editSave => 'Enregistrer';

  @override
  String get editCancel => 'Annuler';

  @override
  String get ageJustNow => 'À l’instant';

  @override
  String ageMinutes(int n) {
    return 'il y a $n min';
  }

  @override
  String ageHours(int n) {
    return 'il y a $n h';
  }

  @override
  String get statusCantReach => 'Broker injoignable';

  @override
  String get statusWhy => 'Pourquoi ?';

  @override
  String get statusWhyTitle => 'Votre broker ne répond pas';

  @override
  String get statusWhyBody =>
      'ZigDash réessaie tout seul. En attendant, les tuiles affichent leurs dernières valeurs connues, estompées, avec leur âge. Vérifiez que le broker est allumé et que ce téléphone est sur le même réseau, ou testez la connexion dans ses réglages.';

  @override
  String get statusSettings => 'Réglages de connexion';

  @override
  String get deviceAddToDashboard => 'Ajouter à un tableau de bord';

  @override
  String get deviceDismiss => 'Ignorer';

  @override
  String get devicesFilterAll => 'Tous';

  @override
  String devicesFilterAttention(int count) {
    return 'À vérifier · $count';
  }

  @override
  String devicesFilterUnassigned(int count) {
    return 'Sur aucun tableau de bord · $count';
  }

  @override
  String get devicesNoMatch => 'Aucun appareil ne correspond';

  @override
  String get deviceBatteryLow => 'Batterie faible';

  @override
  String get deviceLinkWeak => 'Faible';

  @override
  String get deviceUnsupported => 'Non pris en charge par Zigbee2MQTT';

  @override
  String get deviceInterviewFailed => 'Appairage inachevé';

  @override
  String get deviceNoReport => 'Aucun rapport pour l\'instant';

  @override
  String get devicesAvailabilityOff =>
      'La disponibilité est désactivée dans Zigbee2MQTT, donc les appareils hors ligne s\'affichent comme « Ne répond pas ».';

  @override
  String get devicesAvailabilityHow => 'Comment l\'activer';

  @override
  String get devicesDotBattery => 'Batterie faible';

  @override
  String get deviceDetails => 'Détails de l\'appareil';

  @override
  String get deviceGone => 'Cet appareil n\'est plus dans Zigbee2MQTT.';

  @override
  String get deviceControlTitle => 'Contrôle';

  @override
  String get deviceReadingsTitle => 'Mesures';

  @override
  String get deviceHealthTitle => 'État';

  @override
  String get deviceOnDashboards => 'Sur les tableaux de bord';

  @override
  String get deviceUnsupportedBody =>
      'Zigbee2MQTT ne prend pas encore en charge cet appareil, il n\'y a donc rien à contrôler.';

  @override
  String get deviceAddReadingTile => 'Ajouter comme tuile de mesure';

  @override
  String get deviceAddReadingTo => 'Ajouter à quel tableau de bord ?';

  @override
  String deviceAddedTo(Object dashboard) {
    return 'Ajouté à $dashboard';
  }

  @override
  String get deviceLinkQuality => 'Qualité du lien';

  @override
  String get deviceLinkGood => 'Bonne';

  @override
  String get devicePowerSource => 'Alimentation';

  @override
  String get devicePowerBattery => 'Batterie';

  @override
  String get devicePowerMains => 'Secteur';

  @override
  String get deviceLastHeard => 'Dernier signal';

  @override
  String get deviceAvailability => 'Disponibilité';

  @override
  String get deviceAvailabilityOff => 'Désactivée dans Zigbee2MQTT';

  @override
  String get settingsPrivacy => 'Politique de confidentialité';

  @override
  String get settingsPrivacySubtitle =>
      'Aucune télémétrie. Tout reste sur ce téléphone.';

  @override
  String get homeCurrent => 'Maison actuelle';

  @override
  String get homeConnection => 'Connexion';

  @override
  String get homeSwitchTo => 'Passer à cette maison';

  @override
  String get homeDelete => 'Supprimer la maison';

  @override
  String get devicesSelect => 'Sélectionnez un appareil';

  @override
  String get scenesSelect => 'Sélectionnez une scène à modifier';

  @override
  String get panelFormTopic => 'Topic';

  @override
  String get panelFormPickDevice => 'Choisir un appareil';

  @override
  String get panelFormStateTopic => 'Topic d\'état';

  @override
  String get panelFormCommandTopic => 'Topic de commande';

  @override
  String get panelFormCommandTopicDerived =>
      'Rempli à partir du topic d\'état tant que vous ne le modifiez pas.';

  @override
  String panelFormLinkedTo(Object device) {
    return 'Lié à $device';
  }

  @override
  String get panelFormOpenDevice => 'Ouvrir l\'appareil';

  @override
  String get panelFormUnlink => 'Dissocier';

  @override
  String get panelFormValueChoices => 'Valeurs de cet appareil';

  @override
  String get panelFormAdvanced => 'Avancé';

  @override
  String get panelFormAdvancedSubtitle =>
      'Remplacement du préfixe, QoS, retain';

  @override
  String get panelFormStateTopicHelper =>
      'Vide = le préfixe lui-même (état d’un appareil Zigbee2MQTT).';

  @override
  String get dashWallDisplay => 'Affichage mural';

  @override
  String get analyticsSetupCheckbox =>
      'Partager des données d\'utilisation anonymes pour améliorer la configuration';

  @override
  String get analyticsWhatsShared => 'Ce qui est partagé';

  @override
  String get analyticsCardTitle => 'Aider à améliorer ZigDash ?';

  @override
  String get analyticsCardBody =>
      'Partager des données d\'utilisation anonymes : les étapes de configuration qui échouent et les fonctions utilisées. Jamais vos appareils, topics ou broker.';

  @override
  String get analyticsShare => 'Partager';

  @override
  String get analyticsNoThanks => 'Non merci';

  @override
  String get settingsAnalytics =>
      'Partager des données d\'utilisation anonymes';

  @override
  String get settingsAnalyticsSubtitle =>
      'Étapes de configuration et fonctions utilisées. Jamais vos appareils, topics ou broker.';

  @override
  String get settingsPrivacySubtitleOptIn =>
      'Données d\'utilisation anonymes. Désactivez-les avec l\'interrupteur ci-dessus.';

  @override
  String get dashDefaultName => 'Maison';

  @override
  String get dashExportSaveFile => 'Enregistrer le fichier';

  @override
  String get dashExportSaved => 'Sauvegarde enregistrée';

  @override
  String get dashImportChooseFile => 'Choisir un fichier';

  @override
  String get dashImportFileUnreadable => 'Impossible de lire ce fichier';

  @override
  String get getHelpTitle => 'Obtenir de l\'aide';

  @override
  String get getHelpTryFirst => 'Essayez d\'abord ceci';

  @override
  String get getHelpPromise =>
      'Toujours bloqué ? Je réponds en général sous 3 jours, en anglais ou en hébreu. Je ne vous demanderai jamais vos mots de passe.';

  @override
  String get getHelpIncluded => 'Ce qui est inclus';

  @override
  String get getHelpContact => 'Contacter le support';

  @override
  String get getHelpCopy => 'Copier les détails';

  @override
  String get getHelpCopied => 'Détails copiés';

  @override
  String get getHelpLink => 'Toujours bloqué ? Obtenir de l\'aide';

  @override
  String get getHelpEmailSubject => 'ZigDash : aide pour le faire fonctionner';

  @override
  String get getHelpEmailPrompt =>
      'Qu\'essayiez-vous de faire, et que s\'est-il passé ?';

  @override
  String get settingsHelpSupport => 'Aide et support';

  @override
  String get settingsGetHelp => 'Obtenir de l\'aide';

  @override
  String get settingsGetHelpSubtitle =>
      'Ça ne marche pas ? D\'abord des conseils, puis le contact';

  @override
  String get getHelpWarm => 'Rien trouvé ? Pas d\'inquiétude, je vous aide';

  @override
  String get getHelpAskRunning =>
      'Zigbee2MQTT tourne-t-il en ce moment quelque part chez vous ?';

  @override
  String get getHelpEmailHint => 'Votre e-mail, si vous voulez une réponse';

  @override
  String get getHelpSend => 'Envoyer';

  @override
  String get getHelpSending => 'Envoi…';

  @override
  String get getHelpSent =>
      'Envoyé. Je réponds généralement sous 3 jours si vous avez laissé un e-mail.';

  @override
  String get getHelpSendFailed => 'Envoi impossible. Partager à la place';

  @override
  String get getHelpSendFailedNote =>
      'Réessayez dans une heure, ou partagez les détails autrement.';

  @override
  String get getHelpTooLarge => 'Trop long pour l’envoi. Partagez plutôt.';

  @override
  String get getHelpRetry => 'Réessayer l\'envoi';

  @override
  String get getHelpShare => 'Partager les détails';

  @override
  String get haConnectLooking => 'Recherche de Home Assistant…';

  @override
  String get assistantTitle => 'Assistant ZigDash';

  @override
  String get assistantNotice =>
      'Cette réponse vient d\'un service d\'IA qui voit vos détails d\'assistance. Il n\'a jamais besoin de vos mots de passe ni de vos adresses.';

  @override
  String get assistantPrivacy => 'Confidentialité';

  @override
  String assistantOpeningScan(Object network, Object hosts, Object brokers) {
    return 'Votre recherche en $network a essayé $hosts adresses et trouvé $brokers brokers.';
  }

  @override
  String get assistantOpeningRunningYes =>
      'Vous avez dit que Zigbee2MQTT tourne. Trouvons-le.';

  @override
  String get assistantOpeningRunningNotSure =>
      'Vous n\'étiez pas sûr que Zigbee2MQTT tourne. Vérifions.';

  @override
  String get assistantOpeningGeneric =>
      'Dites-moi ce que vous essayiez de faire et je vous aide à vous connecter.';

  @override
  String get assistantHomeOpeningGeneric => 'En quoi puis-je vous aider ?';

  @override
  String get assistantThinking => 'Réflexion…';

  @override
  String get assistantResting =>
      'L\'assistant se repose pour l\'instant. Une personne reste joignable ci-dessous.';

  @override
  String get assistantRefused =>
      'L\'assistant ne peut pas répondre à cela. Une personne le peut, ci-dessous.';

  @override
  String get assistantFailed =>
      'Impossible de joindre l\'assistant. Vérifiez votre connexion ou demandez à une personne ci-dessous.';

  @override
  String get assistantRetry => 'Réessayer';

  @override
  String get assistantTruncated => 'Réponse coupée. Demandez-moi de continuer.';

  @override
  String get assistantReplyHint => 'Posez ou répondez ici…';

  @override
  String get assistantTurnsUsed =>
      'Cette conversation s\'arrête ici. Une personne peut prendre le relais.';

  @override
  String get assistantHelped => 'Cela a aidé ?';

  @override
  String get assistantHelpedYes => 'Oui';

  @override
  String get assistantHelpedNo => 'Non';

  @override
  String get assistantTalkToPerson => 'Parler à une personne';

  @override
  String assistantHomeOpening(String home, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils répondent',
      one: '1 appareil répond',
      zero: 'aucun appareil ne répond',
    );
    return '$home est connecté et $_temp0. De quoi avez-vous besoin ?';
  }

  @override
  String assistantHomeOpeningOffline(String home) {
    return 'ZigDash ne joint pas $home pour le moment. De quoi avez-vous besoin ?';
  }

  @override
  String get assistantChipDevice => 'Un appareil ne répond plus';

  @override
  String get assistantChipTile => 'Ajouter une tuile';

  @override
  String get assistantChipAutomations => 'Automatisations';

  @override
  String get assistantChipUnreachable => 'Maison injoignable';

  @override
  String get helpBubbleLabel => 'Besoin d\'aide ?';

  @override
  String get helpBubbleHide => 'Masquer';

  @override
  String get helpBubbleHideSheet => 'Masquer cette bulle';

  @override
  String get helpBubbleHidden =>
      'Masquée. Réactivez-la dans Réglages › Aide et support.';

  @override
  String get settingsHelpBubble => 'Bulle d\'aide sur l\'écran d\'accueil';

  @override
  String get settingsHelpBubbleSubtitle =>
      'Interroger l\'assistant depuis un tableau de bord';

  @override
  String get getHelpReportPrompt =>
      'Qu\'est-ce qui n\'allait pas dans la réponse de l\'assistant ?';

  @override
  String get demoBannerHelp => 'Obtenir de l\'aide';

  @override
  String get tipSameWifiTitle => 'Même Wi-Fi que votre hub';

  @override
  String get tipSameWifiBody =>
      'Votre téléphone doit être sur le même réseau que le hub, pas sur un réseau invité. Coupez les données mobiles pendant la configuration.';

  @override
  String get tipBrokerRunningTitle => 'Le broker est lancé';

  @override
  String get tipBrokerRunningBody =>
      'Home Assistant : l\'application Mosquitto broker est démarrée. Raspberry Pi : Mosquitto tourne. SMLIGHT : Settings › MQTT est activé.';

  @override
  String get tipBrokerAcceptsTitle => 'Le broker accepte votre téléphone';

  @override
  String get tipBrokerAcceptsBody =>
      'SMLIGHT : activez Allow External. Mosquitto 2 n\'accepte que les connexions du hub lui-même tant qu\'il n\'est pas réglé pour écouter sur le réseau (port 1883).';

  @override
  String get tipMeshTitle => 'Wi-Fi maillé ou deux routeurs ?';

  @override
  String get tipMeshBody =>
      'Si le hub est branché sur un second routeur, votre téléphone risque de ne pas le voir. Branchez le hub sur le routeur principal, ou connectez-vous par son adresse.';

  @override
  String get tipByAddressTitle => 'Se connecter par l\'adresse';

  @override
  String get tipByAddressBody =>
      'Trouvez l\'adresse du hub dans l\'app de votre routeur, puis appuyez sur « Saisir les détails manuellement ».';

  @override
  String get tipSameNetworkTitle => 'Même réseau';

  @override
  String get tipSameNetworkBody =>
      'Le téléphone et le hub doivent être sur le même Wi-Fi. Coupez les données mobiles.';

  @override
  String get tipAddressChangedTitle => 'L\'adresse a changé';

  @override
  String get tipAddressChangedBody =>
      'Un hub peut obtenir une nouvelle adresse après un redémarrage. Vérifiez-la dans l\'app de votre routeur, et réservez-la pour qu\'elle ne change plus.';

  @override
  String get tipRightPortTitle => 'Le bon port';

  @override
  String get tipRightPortBody =>
      'MQTT utilise en général le 1883 (8883 avec TLS). Le 8080 ou le 80, c\'est l\'interface web du hub, pas MQTT.';

  @override
  String get tipStartBrokerTitle => 'Le broker est lancé';

  @override
  String get tipStartBrokerBody =>
      'Démarrez Mosquitto ou l\'application Mosquitto broker, puis réessayez.';

  @override
  String get tipMosquitto2Title => 'Mosquitto 2';

  @override
  String get tipMosquitto2Body =>
      'Mosquitto 2 n\'accepte que les connexions du hub lui-même tant qu\'il n\'est pas réglé pour écouter sur le réseau (port 1883).';

  @override
  String get tipMqttLoginTitle => 'Les identifiants MQTT, pas ceux du web';

  @override
  String get tipMqttLoginBody =>
      'Le mot de passe de la page web de votre hub n\'est généralement pas celui de MQTT. Home Assistant : utilisez un utilisateur Home Assistant, ou l\'identifiant défini dans l\'application Mosquitto broker.';

  @override
  String get tipSpacesTitle => 'Attention aux espaces';

  @override
  String get tipSpacesBody =>
      'Copier un mot de passe peut ajouter un espace à la fin.';

  @override
  String get tipZ2mBrokerTitle => 'Zigbee2MQTT utilise ce broker';

  @override
  String get tipZ2mBrokerBody =>
      'Dans les réglages de Zigbee2MQTT, vérifiez que son serveur MQTT est bien ce broker.';

  @override
  String get tipBaseTopicTitle => 'Topic de base';

  @override
  String get tipBaseTopicBody =>
      'Si vous avez changé le topic de base « zigbee2mqtt », saisissez-le dans la configuration manuelle.';

  @override
  String get tipPairFirstTitle => 'Appairez d\'abord des appareils';

  @override
  String get tipPairFirstBody =>
      'Ouvrez l\'interface web de Zigbee2MQTT, appairez au moins un appareil, puis vérifiez à nouveau.';

  @override
  String get tipRestartZ2mTitle => 'Redémarrer Zigbee2MQTT';

  @override
  String get tipRestartZ2mBody =>
      'Si des appareils sont appairés mais qu\'aucun n\'arrive, redémarrez Zigbee2MQTT pour qu\'il publie sa liste d\'appareils.';

  @override
  String get tipNumberAddressTitle => 'Utilisez l\'adresse en chiffres';

  @override
  String get tipNumberAddressBody =>
      'Les noms en .local ne fonctionnent pas sur tous les téléphones Android. Essayez l\'adresse en chiffres du hub, par exemple 192.168.1.20.';

  @override
  String get tipPortProtocolTitle => 'Port et protocole';

  @override
  String get tipPortProtocolBody =>
      'TCP sur 1883, c\'est le cas habituel. Choisissez TLS ou WebSocket seulement si votre broker est configuré pour.';

  @override
  String get tipManualLoginTitle => 'Identifiants';

  @override
  String get tipManualLoginBody =>
      'Laissez le nom d\'utilisateur et le mot de passe vides si votre broker n\'en a pas. Sinon, utilisez les identifiants MQTT, pas ceux de l\'interface web du hub.';

  @override
  String get tipHubOnTitle => 'Le hub est-il allumé ?';

  @override
  String get tipHubOnBody =>
      'Une coupure de courant ou une mise à jour l\'a peut-être redémarré. Laissez-lui une minute une fois revenu.';

  @override
  String get tipAwayTitle => 'Êtes-vous chez vous ?';

  @override
  String get tipAwayBody =>
      'Hors de chez vous, l\'app a besoin d\'une adresse distante (par exemple Tailscale). Indiquez-la dans les réglages de connexion de la maison.';

  @override
  String get tipTailscaleIpTitle => 'Utilisez l\'IP Tailscale, pas le nom';

  @override
  String get tipTailscaleIpBody =>
      'Les noms en .ts.net ne sont souvent pas résolus dans les apps. Ouvrez l\'app Tailscale sur le téléphone, vérifiez qu\'elle est connectée, puis utilisez l\'adresse 100.x.y.z du hub comme hôte distant.';

  @override
  String get tipHomeAddressChangedTitle => 'L\'adresse a-t-elle changé ?';

  @override
  String get tipHomeAddressChangedBody =>
      'Après un redémarrage du routeur, le hub peut obtenir une nouvelle adresse. Réservez son adresse dans l\'app de votre routeur, puis mettez à jour la maison.';

  @override
  String get tipRestartZ2mButtonTitle => 'Redémarrer Zigbee2MQTT';

  @override
  String get tipRestartZ2mButtonBody =>
      'Si le broker a redémarré, la liste d\'appareils de Zigbee2MQTT est perdue jusqu\'au redémarrage de Zigbee2MQTT. Utilisez le bouton « Redémarrer Zigbee2MQTT » dans l\'onglet Appareils.';

  @override
  String get tipZ2mRunningTitle => 'Zigbee2MQTT est-il lancé ?';

  @override
  String get tipZ2mRunningBody =>
      'Ouvrez son interface web. Si elle ne se charge pas, redémarrez-le sur votre hub.';

  @override
  String get tipCantConnectTitle => 'Impossible de me connecter à mon hub';

  @override
  String get tipCantConnectBody =>
      'Même Wi-Fi, broker lancé, Allow External activé ou Mosquitto à l\'écoute sur le réseau, puis connexion par l\'adresse.';

  @override
  String get tipDeviceWrongTitle =>
      'Un appareil s\'affiche mal ou ne répond pas';

  @override
  String get tipDeviceWrongBody =>
      'Vérifiez-le d\'abord dans l\'interface web de Zigbee2MQTT. S\'il y fonctionne, utilisez « Signaler un problème ».';

  @override
  String get tipHowDoITitle => 'Comment faire…';

  @override
  String get tipHowDoIBody =>
      'Scènes, Affichage mural, programmations et sauvegardes : tout est dans « Aide et guide ».';

  @override
  String get tipRenameHomeTitle => 'Renommer une maison';

  @override
  String get tipRenameHomeBody =>
      'Une maison nommée d\'après son adresse ? Réglages › Maisons, touchez la maison, puis Nom.';

  @override
  String get tipWhatYouNeedTitle => 'Ce qu\'il vous faut';

  @override
  String get tipWhatYouNeedBody =>
      'Un petit hub avec Zigbee2MQTT et un broker MQTT (Mosquitto) : un hub SMLIGHT, un Raspberry Pi ou n\'importe quelle machine Linux. Home Assistant convient aussi, mais il n\'est pas nécessaire.';

  @override
  String get tipSetupAtHomeTitle => 'Sur le même Wi-Fi';

  @override
  String get tipSetupAtHomeBody =>
      'Faites la configuration chez vous, avec votre téléphone sur le même Wi-Fi que le hub.';

  @override
  String get tipFindSetupTitle => 'Ensuite';

  @override
  String get tipFindSetupBody =>
      'Quittez la démo et appuyez sur « Trouver mon installation ». ZigDash cherche votre hub tout seul.';

  @override
  String getHelpNoEmailApp(Object email) {
    return 'Aucune app de messagerie trouvée. Copiez les informations et écrivez à $email.';
  }

  @override
  String get shortcutWorking => 'en cours…';

  @override
  String get shortcutCantReach => 'Maison injoignable';

  @override
  String get shortcutNotConfirmed => 'Non confirmé';

  @override
  String get shortcutRemoved => 'Supprimé';

  @override
  String get shortcutSceneSent => 'Envoyée';

  @override
  String get shortcutSceneConfirmed => 'Confirmée';

  @override
  String get shortcutChooseDevice => 'Choisir un appareil';

  @override
  String get shortcutChooseScene => 'Choisir une scène';

  @override
  String get shortcutOpenAppFirstScene =>
      'Ouvrez ZigDash et créez d\'abord une scène.';

  @override
  String get shortcutChooseGroup => 'Choisir un groupe';

  @override
  String get shortcutPickDevices => 'Choisir des appareils…';

  @override
  String get shortcutGroupName => 'Nom du groupe';

  @override
  String get shortcutGroupLimit => 'Jusqu\'à 5 appareils et 3 scènes';

  @override
  String get shortcutAddTile => 'Ajouter aux Réglages rapides';

  @override
  String get shortcutAddShortcut => 'Ajouter un raccourci';

  @override
  String get shortcutAddToHome => 'Ajouter à l\'écran d\'accueil';

  @override
  String get shortcutWidgetHowToTitle => 'Ajouter le widget';

  @override
  String get shortcutWidgetHowTo =>
      'Appuyez longuement sur un espace libre de l\'écran d\'accueil, touchez Widgets, trouvez ZigDash et faites glisser le widget voulu.';

  @override
  String shortcutTileReady(Object name, Object slot) {
    return '$name est sur la tuile ZigDash $slot des Réglages rapides';
  }

  @override
  String shortcutTileAlready(Object name, Object slot) {
    return '$name est déjà sur la tuile ZigDash $slot';
  }

  @override
  String get shortcutTileHowToTitle => 'Ajouter la tuile';

  @override
  String shortcutTileHowTo(Object slot) {
    return 'Ouvrez les Réglages rapides (balayez deux fois vers le bas), appuyez sur le crayon pour modifier et faites glisser « ZigDash $slot » parmi vos tuiles.';
  }

  @override
  String shortcutPickTitle(Object slot) {
    return 'Choisir un appareil pour ZigDash $slot';
  }

  @override
  String get shortcutPickEmpty =>
      'Aucun appareil à commander pour l\'instant. Placez d\'abord une lampe, une prise ou un volet sur un tableau de bord.';

  @override
  String get shortcutSlotsFull =>
      'Les 4 tuiles ZigDash sont utilisées. Laquelle doit afficher cet appareil à la place ?';

  @override
  String shortcutSlotLabel(Object slot) {
    return 'ZigDash $slot';
  }

  @override
  String get shortcutSlotEmpty => 'Non utilisée';

  @override
  String get deviceRename => 'Renommer';

  @override
  String get deviceRenameTitle => 'Renommer l\'appareil';

  @override
  String get deviceRenameHint =>
      'Un nom pour la pièce ou l\'appareil, comme Chambre';

  @override
  String deviceRenamed(Object name) {
    return 'Renommé en $name';
  }

  @override
  String deviceRenameFailed(Object reason) {
    return 'Impossible de renommer : $reason';
  }

  @override
  String get deviceRenameNoAnswer => 'Zigbee2MQTT n\'a pas répondu';

  @override
  String get deviceNamesTitle => 'Noms';

  @override
  String get deviceNamesFailed =>
      'Impossible d\'enregistrer les noms. Réessayez.';

  @override
  String get shortcutOpenAppFirst =>
      'Ouvrez ZigDash et placez d\'abord un appareil sur un tableau de bord.';

  @override
  String get pollTitle => 'Que devrait faire ZigDash ensuite ?';

  @override
  String get pollBody =>
      'Choisissez tout ce que vous utiliseriez. Vos réponses sont envoyées avec vos données d\'utilisation anonymes.';

  @override
  String get pollNotNow => 'Pas maintenant';

  @override
  String get pollThanks => 'Merci ! Cela aide à choisir la suite.';

  @override
  String get pollPair => 'Appairer de nouveaux appareils depuis ZigDash';

  @override
  String get pollDeviceSettings =>
      'Réglages des appareils et mises à jour du firmware';

  @override
  String get pollZha => 'Fonctionner avec ZHA, sans Zigbee2MQTT';

  @override
  String get pollAiAssistant => 'Contrôler ma maison depuis mon assistant IA';

  @override
  String get pollOther => 'Autre chose';

  @override
  String get pollSend => 'Envoyer';

  @override
  String get settingsPollSubtitle => 'Votez pour la suite';

  @override
  String get whyTitle => 'Qu\'est-ce qui vous a fait essayer ZigDash ?';

  @override
  String get whyBody =>
      'Un appui aide à décider quoi développer. La réponse est envoyée avec vos données d\'utilisation anonymes.';

  @override
  String get whyFaster => 'Plus rapide que mon autre app';

  @override
  String get whyFamily => 'Simple pour la famille';

  @override
  String get whyWallTablet => 'Une tablette murale';

  @override
  String get whyWithoutHa => 'Fonctionne sans Home Assistant';

  @override
  String get whyOther => 'Autre chose';

  @override
  String get whyThanks => 'Merci de nous l\'avoir dit !';

  @override
  String get pollNoAnalytics =>
      'Les données d\'utilisation sont désactivées : rien n\'est envoyé d\'ici. Dites-le-nous plutôt via Proposer une fonction.';

  @override
  String alertLeak(Object name) {
    return '💧 Fuite — $name';
  }

  @override
  String alertLeakCleared(Object name) {
    return '✅ $name est de nouveau sec';
  }

  @override
  String alertSmoke(Object name) {
    return '🔥 Fumée — $name';
  }

  @override
  String alertSmokeCleared(Object name) {
    return '✅ Plus de fumée à $name';
  }

  @override
  String alertOpened(Object name) {
    return '🚪 $name ouvert';
  }

  @override
  String alertBattery(Object name, Object value) {
    return '🔋 Batterie faible — $name, $value %';
  }

  @override
  String get alertTest => 'Notification de test ZigDash';

  @override
  String get alertsChannel => 'Alertes';

  @override
  String get alertsChannelDescription => 'Fuites, fumée et monoxyde de carbone';

  @override
  String get noticesChannel => 'Avis';

  @override
  String get noticesChannelDescription =>
      'Portes, fenêtres, batteries et seuils de mesure';

  @override
  String get alertsTitle => 'Alertes';

  @override
  String get alertsStatusOn => 'Les alertes sont actives';

  @override
  String get alertsStatusPaused =>
      'Alertes en pause : ZigDash Engine sur votre hub ne se manifeste pas';

  @override
  String get alertsStatusNotSetUp => 'Non configuré';

  @override
  String get alertsStatusPhoneOff =>
      'Ce téléphone ne reçoit pas de notifications';

  @override
  String get alertsIntro =>
      'Recevez une notification sur ce téléphone en cas de fuite, fumée, monoxyde de carbone, dépassement de seuil, porte ouverte ou batterie faible, même ZigDash fermé. ZigDash Engine sur votre hub surveille les appareils ; ZigDash le configure.';

  @override
  String get alertsSetUpHub => 'Configurer les alertes sur le hub';

  @override
  String get alertsHubInstalled => 'Les alertes sont en place sur votre hub';

  @override
  String get alertsHubUpdated => 'Le flux d\'alertes du hub est à jour';

  @override
  String get alertsHubNeedsLogin =>
      'Node-RED demande une connexion : importez le flux à la main :';

  @override
  String get alertsHubManualSteps =>
      'Ouvrez Node-RED sur le hub, choisissez Importer, collez le flux copié, choisissez votre broker dans le nœud broker, puis Déployer.';

  @override
  String get alertsCopyFlow => 'Copier le flux';

  @override
  String get alertsFlowCopied => 'Flux copié';

  @override
  String alertsNoNodeRed(Object host) {
    return 'Les alertes ont besoin de Node-RED sur le hub, et rien ne répond sur le port 1880 de $host. Sur un SMLIGHT SMHUB, installez-le dans Apps.';
  }

  @override
  String get alertsHubFailed => 'Zigbee2MQTT n\'a pas accepté ZigDash Engine';

  @override
  String get alertsRecent => 'Alertes récentes';

  @override
  String get alertsRecentNone => 'Rien pour l\'instant';

  @override
  String get alertsYourAlerts => 'Vos alertes';

  @override
  String get alertsAdd => 'Ajouter une alerte';

  @override
  String get alertsNotificationsOnThisPhone => 'Notifications sur ce téléphone';

  @override
  String get alertsNoGoogle =>
      'Ce téléphone n\'a pas les services Google : ZigDash ne peut pas recevoir de push ici.';

  @override
  String get alertsSendTest => 'Envoyer une notification de test';

  @override
  String get alertsTestSent => 'Test envoyé. Il devrait arriver maintenant.';

  @override
  String alertsTestFailed(Object status) {
    return 'Le hub n\'a pas pu l\'envoyer ($status)';
  }

  @override
  String get alertsTestTimedOut =>
      'Pas de réponse du hub. Le flux d\'alertes tourne-t-il ?';

  @override
  String get alertsNotConnected => 'Pas connecté au hub';

  @override
  String get alertsTurnOff => 'Désactiver les alertes';

  @override
  String get alertsTurnOffBody =>
      'Les alertes s\'arrêtent pour tous les téléphones de cette maison.';

  @override
  String get alertKindLeak => 'Fuite';

  @override
  String get alertKindSmoke => 'Fumée';

  @override
  String get alertKindOpened => 'Porte ou fenêtre ouverte';

  @override
  String get alertKindBattery => 'Batterie faible';

  @override
  String get alertsEditTitle => 'Alerte';

  @override
  String get alertsKind => 'Quoi';

  @override
  String get alertsDevices => 'Appareils';

  @override
  String get alertsNoDevicesForKind =>
      'Aucun appareil de cette maison ne signale cela.';

  @override
  String get alertsHours => 'Seulement entre';

  @override
  String get alertsHoursAny => 'À toute heure';

  @override
  String get alertsHoursFrom => 'De';

  @override
  String get alertsHoursTo => 'À';

  @override
  String get alertsThreshold => 'Batterie sous';

  @override
  String get alertsDelete => 'Supprimer l\'alerte';

  @override
  String get alertsNotifyMe => 'Me prévenir…';

  @override
  String get alertsWhatLeaves =>
      'Les alertes vers ZigDash sont chiffrées de bout en bout : le service push de Google les transporte sans pouvoir les lire. Rien d\'autre ne quitte votre hub.';

  @override
  String get alertsRestricted =>
      'Android peut arrêter ZigDash en arrière-plan, et les notifications arriveraient en retard ou pas du tout. Autorisez l\'exécution en arrière-plan dans les réglages Android (sur Samsung : Batterie › Applis jamais en veille).';

  @override
  String get alertsOpenSettings => 'Ouvrir les réglages Android';

  @override
  String get alertsOff => 'Désactivée';

  @override
  String get alertsSuggested => 'Alertes suggérées';

  @override
  String alertsSuggestedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils',
      one: '1 appareil',
    );
    return '$_temp0';
  }

  @override
  String get alertsTurnOn => 'Activer';

  @override
  String get alertsShare => 'Partager les alertes';

  @override
  String get alertsShareBody =>
      'Quiconque a ce lien reçoit les alertes de cette maison dans l\'app ntfy, sans ZigDash. Le texte de l\'alerte passe par ntfy.sh sans chiffrement.';

  @override
  String get alertsShareLink => 'Lien';

  @override
  String get alertsShareNewLink => 'Nouveau lien';

  @override
  String get alertsShareCopied => 'Lien copié';

  @override
  String get alertsShareOff => 'Arrêter le partage';

  @override
  String get alertsGetWithNtfy => 'Recevoir les notifications avec ntfy';

  @override
  String get alertsPushover => 'Pushover';

  @override
  String get alertsPushoverBody =>
      'Les alertes fumée, fuite et monoxyde de carbone se répètent jusqu\'à acquittement. Nécessite un compte Pushover (4,99 \$ une fois après essai) ; ses clés restent sur votre broker.';

  @override
  String get alertsPushoverUser => 'Clé utilisateur';

  @override
  String get alertsPushoverToken => 'Jeton d\'app';

  @override
  String get alertsHideNames => 'Masquer les noms des appareils';

  @override
  String get alertsNtfyServer => 'Serveur ntfy';

  @override
  String get wallSheetTitle => 'Affichage mural';

  @override
  String get wallSheetSubtitle => 'Pour une tablette au mur.';

  @override
  String get wallKeepOn => 'Garder l\'écran allumé et masquer les barres';

  @override
  String get wallKeepOnSubtitle =>
      'Elles reviennent au toucher et disparaissent de nouveau après 10 secondes.';

  @override
  String get wallFullscreen => 'Plein écran';

  @override
  String get wallFullscreenSubtitle =>
      'Masque aussi les barres d\'état et de navigation d\'Android.';

  @override
  String get wallDimAfter => 'Atténuer après';

  @override
  String get wallDimOff => 'Non';

  @override
  String get wallIdleTitle => 'Quand personne n\'y touche';

  @override
  String get wallIdleAfter => 'Après';

  @override
  String get wallIdleNever => 'Jamais';

  @override
  String get wallIdleShow => 'Afficher';

  @override
  String get wallIdleShowDim => 'Assombri';

  @override
  String get wallIdleShowClock => 'Horloge';

  @override
  String get wallIdleShowBlack => 'Noir';

  @override
  String get wallIdleShowReadings => 'Mesures';

  @override
  String get proBadge => 'Pro';

  @override
  String get wallIdleReadingsNone =>
      'Ce tableau de bord n\'a pas encore de mesures. Ajoutez d\'abord une tuile de mesure ou de capteur.';

  @override
  String wallIdleReadingsPick(int count) {
    return 'Mesures sur l\'horloge (jusqu\'à $count)';
  }

  @override
  String get wallProNote =>
      'Les mesures sur l\'horloge, le réveil par mouvement, le mode nuit et les alarmes font partie de ZigDash Pro, un achat unique.';

  @override
  String get wallAlarmLeak => 'Fuite d\'eau';

  @override
  String get wallAlarmSmoke => 'Fumée';

  @override
  String get wallAlarmGas => 'Gaz';

  @override
  String get wallAlarmCo => 'Monoxyde de carbone';

  @override
  String get wallAlarmOk => 'OK';

  @override
  String get wallMotionTitle => 'Réveil par mouvement';

  @override
  String get wallMotionSubtitle =>
      'Un capteur qui détecte quelqu\'un réveille l\'écran.';

  @override
  String get wallMotionNone =>
      'Aucun capteur de mouvement, de présence ou de porte dans ce domicile.';

  @override
  String get wallAlarmsTitle => 'Les alarmes prennent tout l\'écran';

  @override
  String get wallAlarmsSubtitle =>
      'Une fuite, de la fumée, du gaz ou du monoxyde de carbone remplit l\'écran jusqu\'à ce que quelqu\'un touche OK. Uniquement quand ZigDash est ouvert sur cette tablette ; les alertes atteignent les téléphones partout.';

  @override
  String get wallAlarmSound => 'Jouer un son';

  @override
  String get wallNightTitle => 'Nuit';

  @override
  String get wallNightSubtitle =>
      'Noir entre ces heures. Un mouvement ne l\'allume que faiblement ; les alarmes toujours en plein.';

  @override
  String get wallNightFrom => 'De';

  @override
  String get wallNightTo => 'à';

  @override
  String wallDimMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String get kioskLock => 'Verrou kiosque';

  @override
  String get kioskLockSubtitle =>
      'Seuls les tableaux de bord de cette maison et leurs commandes restent accessibles. Appui long sur le titre pour quitter.';

  @override
  String get kioskPin => 'Code PIN';

  @override
  String get kioskPinSet => 'Définir';

  @override
  String get kioskPinNotSet => 'Non défini';

  @override
  String get kioskPinChange => 'Modifier';

  @override
  String get kioskPinRemove => 'Supprimer';

  @override
  String get kioskPinSetTitle => 'Définir un code PIN';

  @override
  String get kioskPinEnterTitle => 'Saisir le code PIN';

  @override
  String get kioskPinHint => '4 chiffres';

  @override
  String get kioskPinConfirmHint => 'Encore';

  @override
  String get kioskPinMismatch => 'Les deux codes diffèrent.';

  @override
  String get kioskPinWrong => 'Code PIN incorrect.';

  @override
  String get kioskPinForgot => 'Code PIN oublié ?';

  @override
  String get kioskPinForgotBody =>
      'Un code PIN oublié ne peut être réinitialisé qu\'en effaçant les données de ZigDash dans les réglages d\'Android, ce qui supprime cette maison sauf si vous avez une sauvegarde. Exportez-en une avant de définir un code.';

  @override
  String get kioskExportBackup => 'Exporter une sauvegarde';

  @override
  String get kioskOsPin => 'Épingler aussi ZigDash dans Android';

  @override
  String get kioskOsPinSubtitle =>
      'Android bloque Accueil et les applications récentes jusqu\'à ce que ZigDash soit désépinglé. Une tablette sans écran de verrouillage se désépingle d\'un geste : ce n\'est donc pas le verrou.';

  @override
  String get kioskOn => 'Kiosque activé. Appui long sur le titre pour quitter.';

  @override
  String get kioskLeaveTitle => 'Quitter le kiosque ?';

  @override
  String get kioskLeave => 'Quitter';

  @override
  String get kioskStay => 'Rester';

  @override
  String get a11yKioskLeave => 'Appui long pour quitter le kiosque';

  @override
  String get historyTitle => 'Historique';

  @override
  String get historyRangeDay => '24 heures';

  @override
  String get historyRangeWeek => '7 jours';

  @override
  String get historyRangeMonth => '30 jours';

  @override
  String get historySetupTitle => 'Enregistrer l\'historique sur votre hub';

  @override
  String get historySetupBody =>
      'ZigDash n\'a pas de serveur : ZigDash Engine sur votre hub enregistre les valeurs de vos tableaux de bord toutes les 15 minutes. Il garde 30 jours, sur votre propre broker.';

  @override
  String get historySetupAction => 'Installer sur le hub';

  @override
  String get historyInstalled =>
      'Enregistrement lancé. Les premières valeurs arrivent sous 15 minutes.';

  @override
  String historyNoNodeRed(String host) {
    return 'L\'historique a besoin de Node-RED sur le hub, et rien ne répond sur le port 1880 de $host. Sur un SMLIGHT SMHUB, installez-le dans Apps.';
  }

  @override
  String historyRecordingSince(String date) {
    return 'Enregistré depuis le $date';
  }

  @override
  String get historyEmpty =>
      'Pas encore de valeurs. L\'enregistreur sauvegarde toutes les 15 minutes.';

  @override
  String get historyRecorderOffline =>
      'L\'enregistreur du hub ne répond pas, des valeurs récentes peuvent manquer.';

  @override
  String get historyLocked =>
      'L\'historique plus long fait partie de ZigDash Pro, un achat unique.';

  @override
  String get historyUnlock => 'Débloquer';

  @override
  String get proTitle => 'ZigDash Pro';

  @override
  String get proAbout =>
      'Automatisations illimitées, historique plus long et extras pour la tablette murale. Soutient le projet open source.';

  @override
  String get proUnlocked => 'Débloqué. Merci de soutenir ZigDash.';

  @override
  String get proScreenIntro =>
      'ZigDash est gratuit et open source, créé par une seule personne sur son temps libre. Pro est un achat unique qui le fait vivre.';

  @override
  String get proWhatYouGet => 'Ce que vous obtenez';

  @override
  String get proGetHistory =>
      'L\'historique sur 7 et 30 jours, pas seulement aujourd\'hui';

  @override
  String get proGetWall =>
      'Tablette murale : mesures sur l\'horloge, réveil au mouvement, horaire de nuit et alarmes';

  @override
  String get proGetFuture =>
      'Toutes les fonctions Pro à venir, sans supplément';

  @override
  String get proFreeTitle => 'Gratuit pour toujours';

  @override
  String get proFreeBody =>
      'La configuration, les tableaux de bord, le contrôle de chaque appareil, les widgets, les tuiles des réglages rapides, les alertes, trois automatisations par domicile et la tablette murale elle-même restent gratuits. Rien de ce qui est gratuit aujourd\'hui ne deviendra payant.';

  @override
  String get proBuy => 'Obtenir Pro';

  @override
  String proBuyPrice(String price) {
    return 'Obtenir Pro · $price';
  }

  @override
  String get proOnce =>
      'Un seul paiement, sans abonnement. Acheté sur un autre téléphone avec le même compte Google ? Il se débloque automatiquement.';

  @override
  String get proRestore => 'Restaurer l\'achat';

  @override
  String get proRestored => 'Pro est débloqué sur ce téléphone.';

  @override
  String get proRestoreNone =>
      'Google Play n\'a aucun achat de Pro pour ce compte Google. Acheté avec un autre compte ? Changez de compte dans le Play Store, puis réessayez.';

  @override
  String get proRestoreFailed =>
      'Impossible de joindre Google Play. Réessayez dans un instant.';

  @override
  String get proPending =>
      'Votre paiement est en attente sur Google Play. Pro se débloque dès qu\'il est validé.';

  @override
  String get proPlayCantSell =>
      'Google Play ne peut pas vendre Pro sur ce téléphone pour le moment.';

  @override
  String get proPlayUnreachable => 'Impossible de joindre Google Play.';

  @override
  String get historyNotRecorded =>
      'Seules les valeurs affichées sur un tableau de bord sont enregistrées. Ajoutez celle-ci en tuile pour démarrer son historique.';

  @override
  String get historyRecordHere => 'Enregistrer sur cet appareil';

  @override
  String get historyRecordHereHint =>
      'Impossible d\'utiliser ZigDash Engine sur votre hub ? ZigDash peut enregistrer sur un téléphone ou une tablette qui reste ouvert, comme une tablette murale. Tous les téléphones de ce domicile voient l\'historique.';

  @override
  String get historyRecordingHere =>
      'Cet appareil enregistre l\'historique tant que ZigDash est ouvert. Les premières valeurs apparaissent sous 15 minutes.';

  @override
  String get wallRecordHistory => 'Enregistrer l\'historique sur cet appareil';

  @override
  String get wallRecordHistorySubtitle =>
      'Toutes les 15 minutes tant que ZigDash est ouvert, pour tous les téléphones de ce domicile. Inutile si ZigDash Engine enregistre sur votre hub.';

  @override
  String historyNeedsPassword(String host) {
    return 'Encore une étape : votre broker demande un identifiant. Ouvrez Node-RED sur $host:1880, double-cliquez sur « ZigDash history broker », saisissez le mot de passe MQTT dans l\'onglet Security, puis Deploy. ZigDash n\'envoie jamais votre mot de passe au hub.';
  }

  @override
  String get historyNotConnected =>
      'L\'enregistrement ne se manifeste pas. Ouvrez Automatisations pour vérifier ZigDash Engine sur votre hub.';

  @override
  String get historyPersistence =>
      'L\'historique est stocké sur votre broker. Si vous gérez Mosquitto vous-même, vérifiez que sa configuration contient \"persistence true\", sinon l\'historique est perdu au redémarrage du broker.';

  @override
  String get haImportTitle => 'Importer depuis Home Assistant';

  @override
  String get haImportSettingsSubtitle =>
      'Noms et pièces définis dans Home Assistant';

  @override
  String get haImportIntro =>
      'Récupérez les noms et les pièces définis dans Home Assistant. ZigDash les lit une fois et ne garde rien d\'autre de Home Assistant.';

  @override
  String get haImportAddress => 'Adresse de Home Assistant';

  @override
  String get haImportAddressHelp =>
      'L\'adresse avec laquelle vous ouvrez Home Assistant, par exemple 192.168.1.20:8123';

  @override
  String get haImportToken => 'Jeton d\'accès longue durée';

  @override
  String get haImportTokenHelp =>
      'Dans Home Assistant, ouvrez votre profil, puis Sécurité › Jetons d\'accès longue durée › Créer un jeton. Copiez-le et collez-le ici. ZigDash l\'utilise une fois et ne le garde pas ; vous pouvez ensuite le supprimer dans Home Assistant.';

  @override
  String get haImportRead => 'Lire depuis Home Assistant';

  @override
  String get haImportReading => 'Lecture de Home Assistant…';

  @override
  String get haImportApplying => 'Importation…';

  @override
  String get haImportNoAddress =>
      'Saisissez l\'adresse avec laquelle vous ouvrez Home Assistant.';

  @override
  String get haImportNoToken => 'Collez un jeton d\'accès longue durée.';

  @override
  String get haImportUnreachable =>
      'Rien n\'a répondu à cette adresse. Vérifiez-la, et que votre téléphone est sur le réseau de la maison. C\'est l\'adresse avec laquelle vous ouvrez Home Assistant dans le navigateur, qui n\'est pas forcément celle de votre broker.';

  @override
  String get haImportNotHa =>
      'Quelque chose a répondu à cette adresse, mais ce n\'est pas Home Assistant.';

  @override
  String get haImportBadToken =>
      'Home Assistant a refusé ce jeton. Créez-en un nouveau et collez-le à nouveau.';

  @override
  String get haImportCertificate =>
      'Votre téléphone ne fait pas confiance au certificat de ce Home Assistant. Essayez son adresse http:// sur le réseau de la maison.';

  @override
  String get haImportFailed =>
      'Home Assistant a répondu, mais la lecture a échoué. Réessayez.';

  @override
  String get haImportNoDevices =>
      'ZigDash ne voit pas les appareils de cette maison pour l\'instant. Connectez-vous à la maison, puis réessayez.';

  @override
  String get haImportAutomations =>
      'Vos automatisations restent dans Home Assistant et continuent de tourner.';

  @override
  String haImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils trouvés dans Home Assistant',
      one: '1 appareil trouvé dans Home Assistant',
    );
    return '$_temp0';
  }

  @override
  String get haImportRenameNote =>
      'Les tuiles qui portent encore le nom de leur appareil prennent le nom de Home Assistant. Vos tableaux de bord restent tels quels.';

  @override
  String get haImportMakeDashboards =>
      'Ajouter aussi des tableaux de bord par étage et par pièce';

  @override
  String get haImportOtherRooms => 'Autres pièces';

  @override
  String get haImportNoRoom => 'Sans pièce';

  @override
  String get haImportApply => 'Importer';

  @override
  String get haImportBack => 'Retour';

  @override
  String get haImportZhaOnly =>
      'Ces appareils utilisent ZHA, le Zigbee intégré de Home Assistant, et non Zigbee2MQTT : ZigDash ne peut pas les afficher.';

  @override
  String get haImportNothing =>
      'Aucun des appareils Zigbee2MQTT de cette maison n\'est dans Home Assistant.';

  @override
  String haImportDone(int renamed, int dashboards) {
    return 'Terminé. Tuiles renommées : $renamed. Tableaux de bord ajoutés : $dashboards.';
  }

  @override
  String get haImportOpen => 'Ouvrir les tableaux de bord';

  @override
  String get haImportOfferTitle =>
      'Récupérer vos noms et pièces depuis Home Assistant ?';

  @override
  String get haImportOfferBody =>
      'Home Assistant est sur votre réseau. ZigDash peut nommer vos tuiles et ajouter un tableau de bord par étage et par pièce, comme vous les avez définis là-bas.';

  @override
  String get haImportOfferBodyZha =>
      'ZigDash peut nommer vos tuiles et ajouter un tableau de bord par étage et par pièce, d\'après les noms et pièces de vos appareils dans Home Assistant, ceux de ZHA compris.';

  @override
  String get haImportNoZ2mDevices =>
      'Zigbee2MQTT n\'a pas encore d\'appareils. Appairez d\'abord vos appareils, puis ouvrez Importer depuis Home Assistant dans les réglages de cette maison.';

  @override
  String get haImportOfferLater => 'Pas maintenant';

  @override
  String get haImportOfferGo => 'Importer';

  @override
  String get haImportSignIn => 'Se connecter avec Home Assistant';

  @override
  String get haImportSignInHelp =>
      'La connexion de Home Assistant s\'ouvre dans votre navigateur. ZigDash ne voit jamais votre mot de passe et se déconnecte après la lecture.';

  @override
  String get haImportOrToken => 'Ou utiliser un jeton d\'accès longue durée';

  @override
  String get haImportReadToken => 'Lire avec le jeton';

  @override
  String get haImportSignInRefused =>
      'Home Assistant n\'a pas accepté la connexion. Cela arrive quand Home Assistant n\'a pas accès à internet. Utilisez plutôt un jeton d\'accès longue durée ci-dessous.';

  @override
  String get haImportSignInUnfinished =>
      'La connexion n\'a pas abouti. Si la page ne s\'est pas ouverte, vérifiez l\'adresse : c\'est celle avec laquelle vous ouvrez Home Assistant dans le navigateur, qui n\'est pas forcément celle de votre broker. Ou utilisez un jeton longue durée ci-dessous.';

  @override
  String get setupIsolatedHint =>
      'Votre téléphone ne voit presque rien d\'autre sur ce Wi-Fi. Il est peut-être sur un réseau invité, ou le routeur isole les appareils (souvent appelé isolation des clients ou de l\'AP). Rejoignez votre Wi-Fi principal ou désactivez cela, puis réessayez.';

  @override
  String get setupAuthTrust =>
      'Votre identifiant reste sur ce téléphone et ne va qu\'à votre propre broker. ZigDash n\'a ni serveur ni compte, et toute app MQTT se connecte ainsi. Le plus sûr : un utilisateur MQTT dédié à ZigDash, que vous pouvez supprimer à tout moment.';

  @override
  String get setupAuthWhatKept => 'Ce que ZigDash garde';

  @override
  String get setupAuthDemoFirst => 'Essayer d\'abord la démo';

  @override
  String get automationsTitle => 'Automatisations';

  @override
  String get engineRunningOnHub => 'Sur le hub';

  @override
  String get engineChecking => 'Vérification du hub…';

  @override
  String get engineAwayNoHubTitle => 'Votre hub est injoignable pour le moment';

  @override
  String get engineAwayNoHubBody =>
      'Vous êtes absent, et votre hub n\'est pas connecté à l\'accès à distance de ZigDash, ou son internet est coupé. Vos automatisations continuent sur le hub.';

  @override
  String get engineDemoHub =>
      'Les automatisations tournent sur votre propre hub.';

  @override
  String get engineAwayReinstallAtHome =>
      'Vous pourrez réinstaller l\'Engine une fois chez vous.';

  @override
  String get engineNoConnection =>
      'ZigDash ne joint pas le broker de ce domicile pour l\'instant. Les automatisations se configurent connecté, à la maison.';

  @override
  String get engineCheckNoBrokerTitle =>
      'Impossible de joindre le broker de votre hub';

  @override
  String get engineCheckNoBrokerBody =>
      'ZigDash n\'arrive pas à se connecter à votre broker. Êtes-vous sur le Wi-Fi de la maison ? Hors de chez vous, les automatisations demandent le contrôle à distance.';

  @override
  String get engineCheckNoZ2mTitle => 'Zigbee2MQTT ne répond pas';

  @override
  String engineCheckNoZ2mBody(String base) {
    return 'ZigDash est connecté à votre broker mais n\'entend rien de Zigbee2MQTT sur « $base ». Vérifiez que Zigbee2MQTT tourne et utilise ce broker, puis redémarrez-le.';
  }

  @override
  String get engineCheckNoExtensionsTitle =>
      'Zigbee2MQTT n\'a pas fini de répondre';

  @override
  String get engineCheckNoExtensionsBody =>
      'Redémarrez Zigbee2MQTT, puis réessayez. Si cela se reproduit, mettez à jour Zigbee2MQTT.';

  @override
  String get engineCheckNoAnswerTitle => 'Votre hub n\'a pas répondu';

  @override
  String get engineCheckNoAnswerBody =>
      'Redémarrez Zigbee2MQTT, puis réessayez.';

  @override
  String get engineCheckBrokerSettings => 'Réglages du broker';

  @override
  String get engineRestarting =>
      'Redémarrage de Zigbee2MQTT… Vos appareils reviennent dans environ 30 secondes.';

  @override
  String get engineInstalling => 'Installation sur le hub…';

  @override
  String get engineTooOldTitle => 'Zigbee2MQTT doit être mis à jour';

  @override
  String engineTooOldBody(Object version) {
    return 'Votre Zigbee2MQTT est en version $version. Les automatisations demandent la 2.4 ou plus récente. Mettez à jour Zigbee2MQTT sur le hub, puis revenez ici.';
  }

  @override
  String get engineInstall => 'Installer sur le hub';

  @override
  String get engineDeclinedTitle => 'Pas d\'automatisations sur ce hub';

  @override
  String get engineDeclinedBody =>
      'Zigbee2MQTT sur votre hub n\'autorise pas les extensions, donc rien ne peut exécuter vos règles quand le téléphone est absent. Scènes, alertes et tableau de bord fonctionnent comme avant.';

  @override
  String get engineAllowAfterAll => 'Autoriser les extensions finalement';

  @override
  String get engineConsentTitle => 'Zigbee2MQTT doit changer un réglage';

  @override
  String get engineConsentBody =>
      'Votre Zigbee2MQTT bloque les extensions comme ZigDash Engine, comme le font les nouvelles installations. Pour exécuter les automatisations sur le hub, ZigDash activerait « Autoriser le JavaScript externe » dans Zigbee2MQTT et le redémarrerait.';

  @override
  String get engineConsentOutage =>
      'Zigbee2MQTT redémarre une fois. Lumières et capteurs sont injoignables environ 30 secondes.';

  @override
  String get engineConsentOpen =>
      'ZigDash Engine est open source. Vous pouvez le lire sur la page Zigbee2MQTT, sous Extensions.';

  @override
  String get engineConsentUndo =>
      'Vous pourrez désactiver ce réglage plus tard. Les automatisations s\'arrêteront alors.';

  @override
  String get engineConsentYes => 'Changer le réglage et redémarrer';

  @override
  String get engineConsentNo => 'Pas maintenant';

  @override
  String get automationsPausedTitle => 'Automatisations en pause';

  @override
  String get automationsPausedBody =>
      'Votre hub ne s\'est pas manifesté depuis plus d\'une minute, donc aucune automatisation ne peut tourner d\'ici là. Vos règles sont conservées.';

  @override
  String get engineReinstall => 'Réinstaller sur le hub';

  @override
  String get engineStoppedTitle =>
      'Automatisations en pause : ZigDash Engine s\'est arrêté';

  @override
  String get engineStoppedBody =>
      'Il a rencontré des erreurs trois fois en une heure et s\'est coupé pour que Zigbee2MQTT continue de tourner. Vos règles sont conservées.';

  @override
  String get engineStartAgain => 'Redémarrer';

  @override
  String get engineReportProblem => 'Signaler un problème';

  @override
  String get engineRunningTitle =>
      'Votre hub est prêt pour les automatisations';

  @override
  String engineRunningBody(Object count) {
    return 'Règles chargées sur le hub : $count. La création d\'automatisations arrive à l\'étape suivante de cette version.';
  }

  @override
  String get engineClockOff =>
      'L\'horloge de votre hub décale de plus de cinq minutes. Les automatisations horaires se déclencheront à la mauvaise heure jusqu\'à correction.';

  @override
  String engineRulesUnknown(Object count) {
    return 'Règles que ZigDash Engine sur votre hub ne sait pas encore exécuter : $count. Réinstallez-le pour le mettre à jour.';
  }

  @override
  String engineInstallRefused(Object error) {
    return 'Zigbee2MQTT a refusé ZigDash Engine : $error';
  }

  @override
  String get engineInstallNoAnswer =>
      'Zigbee2MQTT n\'a pas répondu. Vérifiez que le domicile est connecté et réessayez.';

  @override
  String get engineConsentFailed =>
      'Zigbee2MQTT n\'a pas accepté le changement ou n\'est pas revenu. Vérifiez le hub et réessayez.';

  @override
  String get autoValMotion => 'mouvement';

  @override
  String get autoValNoMotion => 'pas de mouvement';

  @override
  String get autoValClosed => 'fermé';

  @override
  String get autoValOpened => 'ouvert';

  @override
  String get autoValLeak => 'fuite';

  @override
  String get autoValDry => 'sec';

  @override
  String get autoValSmoke => 'fumée';

  @override
  String get autoValNoSmoke => 'pas de fumée';

  @override
  String get autoValOn => 'allumé';

  @override
  String get autoValOff => 'éteint';

  @override
  String get autoValToggle => 'basculer';

  @override
  String get autoValOpen => 'ouvrir';

  @override
  String get autoValClose => 'fermer';

  @override
  String get autoValStop => 'arrêter';

  @override
  String autoWhenAbove(Object device, Object property, Object value) {
    return 'Quand $device : $property au-dessus de $value';
  }

  @override
  String autoWhenBelow(Object device, Object property, Object value) {
    return 'Quand $device : $property en dessous de $value';
  }

  @override
  String autoWhenDevice(Object device, Object what) {
    return 'Quand $device : $what';
  }

  @override
  String autoAtTime(Object time) {
    return 'À $time';
  }

  @override
  String get autoSunrise => 'lever du soleil';

  @override
  String get autoSunset => 'coucher du soleil';

  @override
  String autoAfterSun(Object minutes, Object sun) {
    return '$minutes min après le $sun';
  }

  @override
  String autoBeforeSun(Object minutes, Object sun) {
    return '$minutes min avant le $sun';
  }

  @override
  String autoAtSun(Object sun) {
    return 'Au $sun';
  }

  @override
  String get autoEveryDay => 'tous les jours';

  @override
  String get autoWeekdays => 'en semaine';

  @override
  String get autoWeekends => 'le week-end';

  @override
  String autoBetween(Object from, Object to) {
    return 'entre $from et $to';
  }

  @override
  String autoDeviceIs(Object device, Object value) {
    return '$device est $value';
  }

  @override
  String autoRunScene(Object scene) {
    return 'Lancer « $scene »';
  }

  @override
  String autoSetDevice(Object device, Object state) {
    return '$device : $state';
  }

  @override
  String autoOffAfter(Object action, Object minutes) {
    return '$action, éteint après $minutes min';
  }

  @override
  String get autoErrPickTrigger => 'Choisissez un appareil et ce qu\'il fait.';

  @override
  String get autoErrValue => 'Saisissez un nombre pour la mesure.';

  @override
  String get autoErrDays => 'Choisissez au moins un jour.';

  @override
  String get autoErrTown =>
      'Indiquez votre ville pour le lever et le coucher du soleil.';

  @override
  String get autoErrPickAction => 'Choisissez ce qui doit se passer.';

  @override
  String get autoErrEmptyScene => 'Cette scène n\'a rien à envoyer.';

  @override
  String autoSceneTilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count actions de cette scène ne fonctionnent que depuis ce téléphone à la maison, pas depuis les Automatisations.',
      one:
          '1 action de cette scène ne fonctionne que depuis ce téléphone à la maison, pas depuis les Automatisations.',
    );
    return '$_temp0';
  }

  @override
  String get autoErrNotConnected =>
      'ZigDash n\'est pas connecté à ce domicile. Réessayez à la maison.';

  @override
  String get autoNewTitle => 'Nouvelle automatisation';

  @override
  String get autoEditTitle => 'Modifier l\'automatisation';

  @override
  String get autoName => 'Nom';

  @override
  String get autoNameHint => 'Ce qu\'elle fait (facultatif)';

  @override
  String get autoWhen => 'Quand';

  @override
  String get autoOnlyIf => 'Seulement si';

  @override
  String get autoThen => 'Alors';

  @override
  String get autoEnabled => 'Activée';

  @override
  String get autoDelete => 'Supprimer l\'automatisation';

  @override
  String get autoSave => 'Enregistrer';

  @override
  String get autoDeviceChanges => 'Un appareil change';

  @override
  String get autoTimeComes => 'Une heure arrive';

  @override
  String get autoDevice => 'Appareil';

  @override
  String get autoAbove => 'au-dessus de';

  @override
  String get autoBelow => 'en dessous de';

  @override
  String get autoClockTime => 'Heure';

  @override
  String get autoAt => 'À';

  @override
  String get autoShift => 'Décalage en minutes (négatif = avant)';

  @override
  String get autoTownNone => 'Aucune ville';

  @override
  String autoTownIs(Object town) {
    return 'Heures du soleil pour $town';
  }

  @override
  String get autoTownSet => 'Choisir la ville';

  @override
  String get autoTownChange => 'Changer de ville';

  @override
  String get autoDays => 'Jours';

  @override
  String get autoNoConditions =>
      'Aucune condition. Elle s\'exécute à chaque fois.';

  @override
  String get autoAddHours => 'Entre deux heures';

  @override
  String get autoFrom => 'De';

  @override
  String get autoTo => 'À';

  @override
  String get autoAddDeviceCondition => 'Un appareil est…';

  @override
  String get autoRunASceneOption => 'Lancer une scène';

  @override
  String get autoSetADevice => 'Régler un appareil';

  @override
  String get autoScene => 'Scène';

  @override
  String get autoTurnOffAgain => 'Éteindre ensuite';

  @override
  String get autoStaysAsSet => 'Reste ainsi';

  @override
  String autoOffAfterMinutes(Object minutes) {
    return '$minutes minutes après';
  }

  @override
  String get autoTownSearch => 'Ville';

  @override
  String get autoTownWhy =>
      'Sert seulement au lever et au coucher du soleil. Gardée sur votre hub, jamais votre position.';

  @override
  String get autoNewButton => 'Nouvelle automatisation';

  @override
  String get autoEmptyBody =>
      'Rien ne tourne encore. Touchez Nouvelle automatisation pour créer la première.';

  @override
  String autoOnlyIfList(Object list) {
    return 'seulement si $list';
  }

  @override
  String get autoEdit => 'Modifier';

  @override
  String get autoNeverRan => 'jamais exécutée';

  @override
  String autoRanAt(Object time) {
    return 'exécutée à $time';
  }

  @override
  String autoFreeCount(Object count, Object max) {
    return '$count automatisations gratuites sur $max';
  }

  @override
  String get autoRecentRuns => 'Dernières exécutions';

  @override
  String get autoDeleted => '(supprimée)';

  @override
  String autoCeilingTitle(Object count) {
    return '$count automatisations sont gratuites. Envie de plus ?';
  }

  @override
  String get autoCeilingBody =>
      'ZigDash est gratuit et open source, fait par une seule personne. Pro est un achat unique : automatisations illimitées, historique sur 7 et 30 jours et les extras de tablette murale. Vos automatisations continuent quoi que vous choisissiez.';

  @override
  String get autoCeilingSeePro => 'Voir Pro';

  @override
  String get engineRemove => 'Retirer du hub';

  @override
  String get engineRemoveTitle => 'Retirer ZigDash Engine du hub ?';

  @override
  String get engineRemoveBody =>
      'Les automatisations s\'arrêtent. Vos règles restent sur le hub : réinstaller ZigDash Engine les fait revenir.';

  @override
  String get autoNoTargets =>
      'Ce domicile n\'a encore aucune lumière, prise, interrupteur ou volet à commander.';

  @override
  String get proGetAutomations =>
      'Automatisations illimitées ; trois par domicile sont gratuites';

  @override
  String get proGetRemote =>
      'Contrôle à distance de partout, via le relais ZigDash, sans abonnement mensuel';

  @override
  String get proRemoteFair =>
      'L\'accès à distance est inclus tant que le relais ZigDash fonctionne, pour une maison, jusqu\'à cinq téléphones et un usage domestique normal. Il peut changer ou prendre fin avec préavis.';

  @override
  String get autoDeleteConfirm =>
      'Supprimer cette automatisation ? Elle ne tournera plus sur votre hub.';

  @override
  String get statusConnectedRelay => 'Connecté · À distance via ZigDash';

  @override
  String get shareHomeTitle => 'Partager avec un autre téléphone';

  @override
  String get shareHomeSubtitle =>
      'Ajoutez ce domicile à un autre téléphone avec un seul QR code';

  @override
  String get shareHomeIntro =>
      'Sur l\'autre téléphone, à la maison sur le même Wi-Fi, scannez le code avec l\'appareil photo. ZigDash ajoute ce domicile avec ses identifiants et vos tableaux de bord.';

  @override
  String get shareHomeLoginWarning =>
      'Le code contient les identifiants du broker de ce domicile. Il s\'affiche 2 minutes ; ne le montrez qu\'à des personnes de confiance.';

  @override
  String get shareHomeShow => 'Afficher le code';

  @override
  String get shareHomeAtHome =>
      'Connectez-vous d\'abord à la maison : le partage ne marche que sur votre réseau local.';

  @override
  String get shareHomeScanHint =>
      'Scannez avec l\'appareil photo de l\'autre téléphone. Le code disparaît dans 2 minutes.';

  @override
  String get shareHomeHide => 'Masquer le code';

  @override
  String get shareHomeViaHa =>
      'Ce domicile se connecte via Home Assistant. Sur l\'autre téléphone, installez ZigDash et connectez-vous avec Home Assistant.';

  @override
  String get joinHomeTitle => 'Ajouter un domicile partagé';

  @override
  String get joinHomeInvalid =>
      'Ce code n\'est pas une invitation ZigDash, ou il est abîmé.';

  @override
  String joinHomeAlready(String name) {
    return '$name est déjà sur ce téléphone.';
  }

  @override
  String get joinHomeOpen => 'Ouvrir';

  @override
  String joinHomeAsk(String name) {
    return 'Ajouter $name à ce téléphone ?';
  }

  @override
  String get joinHomeBody =>
      'ZigDash ajoute le domicile avec la même connexion et les mêmes identifiants, et reprend les tableaux de bord de l\'autre téléphone. Restez sur le Wi-Fi de la maison.';

  @override
  String get joinHomeAdd => 'Ajouter le domicile';

  @override
  String get joinHomeNoDashboards =>
      'Domicile ajouté. Les tableaux de bord ne sont pas arrivés ; vos appareils sont dans l\'onglet Appareils.';

  @override
  String get remoteTitle => 'Contrôle à distance';

  @override
  String get remoteSettingsSubtitle =>
      'Commandez ce domicile de partout, avec Pro';

  @override
  String get remoteIntroTitle => 'Commandez votre domicile de partout';

  @override
  String get remoteIntroBody =>
      'Votre hub garde une connexion au relais de ZigDash. Hors de chez vous, ce téléphone atteint vos appareils par ce relais. Tout est chiffré sur votre hub et votre téléphone : le relais ne peut lire ni vos appareils ni ce qu\'ils font.';

  @override
  String get remoteNeedsEngine =>
      'Le contrôle à distance tourne dans ZigDash Engine. Installez-le d\'abord dans Automatisations.';

  @override
  String get remoteSetUp => 'Activer le contrôle à distance';

  @override
  String get remoteNeedsPro => 'Le contrôle à distance fait partie de Pro.';

  @override
  String get remoteNotAtHome =>
      'Activez-le chez vous, connecté à votre broker.';

  @override
  String get remoteUnreachable =>
      'Le relais de ZigDash n\'a pas répondu. Réessayez plus tard.';

  @override
  String get remoteRefused =>
      'Le relais a refusé. Réessayez ou signalez un problème.';

  @override
  String get remoteOnTitle => 'Le contrôle à distance est activé';

  @override
  String get remoteOnBody =>
      'Hors de chez vous, ZigDash passe par le relais tout seul.';

  @override
  String get remoteHubOnline => 'Votre hub est connecté au relais';

  @override
  String get remoteHubOffline => 'Votre hub n\'est pas connecté au relais';

  @override
  String get remoteTurnOff => 'Désactiver le contrôle à distance';

  @override
  String get remoteViaRelayNow =>
      'Ce téléphone passe par le relais en ce moment.';

  @override
  String get remotePhones => 'Téléphones avec accès à distance';

  @override
  String get remoteThisPhone => 'Ce téléphone';

  @override
  String get remoteOtherPhone => 'Un autre téléphone';

  @override
  String remotePhoneAdded(Object date) {
    return 'Ajouté le $date';
  }

  @override
  String get remoteRemovePhone => 'Retirer';

  @override
  String get remoteRemovePhoneConfirm =>
      'Retirer ce téléphone ? Il ne pourra plus joindre ce domicile à distance.';

  @override
  String get remoteAddPhone => 'Ajouter un téléphone';

  @override
  String get remoteAddPhoneHint =>
      'À la maison, scannez ceci avec l\'appareil photo de l\'autre téléphone. Il ouvre ZigDash et y active le contrôle à distance. Ne le montrez qu\'à vos propres téléphones.';

  @override
  String get remoteAddPhoneFailed =>
      'Le relais n\'a pas fourni d\'accès pour un autre téléphone. Un domicile peut en avoir cinq.';

  @override
  String get remoteBackupSave => 'Enregistrer une sauvegarde de la clé';

  @override
  String get remoteBackupRestore => 'Restaurer depuis une sauvegarde de la clé';

  @override
  String get remoteBackupPassphrase => 'Phrase secrète de la sauvegarde';

  @override
  String get remoteBackupPassphraseHint =>
      'Si vous perdez ce téléphone, la sauvegarde et cette phrase rétablissent le contrôle à distance sur un nouveau. Au moins 8 caractères, et gardez la phrase ailleurs que le fichier.';

  @override
  String get remoteBackupPassphraseAsk =>
      'La phrase choisie en enregistrant la sauvegarde.';

  @override
  String get remoteBackupPassphraseAgain => 'Phrase secrète à nouveau';

  @override
  String get remoteBackupSaved => 'Sauvegarde de la clé enregistrée';

  @override
  String get remoteBackupWrong => 'Cette phrase n\'ouvre pas cette sauvegarde.';

  @override
  String get remoteBackupWrongFile =>
      'Ce n\'est pas une sauvegarde de clé ZigDash.';

  @override
  String get remotePlayOnly =>
      'Le contrôle à distance est pour l\'instant dans la version Google Play de ZigDash.';

  @override
  String get remotePairTitle => 'Ajouter le contrôle à distance';

  @override
  String get remotePairBody =>
      'Quel domicile est-ce ? ZigDash garde l\'accès à distance pour lui.';

  @override
  String get remotePairNoHomes =>
      'Configurez d\'abord ce domicile sur ce téléphone, à la maison. Puis scannez à nouveau le code.';

  @override
  String get remotePairInvalid =>
      'Ce code n\'est pas un code de contrôle à distance ZigDash, ou il a été coupé.';

  @override
  String remotePairDone(Object home) {
    return 'Contrôle à distance activé pour $home';
  }

  @override
  String get remoteReconnectHub => 'Reconnecter le hub';

  @override
  String get remoteTurnOffConfirm =>
      'Ce téléphone quitte le contrôle à distance et votre hub se déconnecte du relais. Une sauvegarde de clé enregistrée depuis ce téléphone ne fonctionne plus ; les autres téléphones gardent leur accès jusqu\'à ce que vous les retiriez.';

  @override
  String remoteHomeId(Object id) {
    return 'ID de la maison $id';
  }

  @override
  String get alertsHintTitle => 'Soyez prévenu sur ce téléphone';

  @override
  String get alertsHintBody =>
      'Une fuite, de la fumée, du monoxyde de carbone, un seuil de mesure, une porte ouverte ou une batterie faible peuvent envoyer une notification sur ce téléphone, même ZigDash fermé.';

  @override
  String get alertsHintButton => 'Configurer les alertes';

  @override
  String get alertsHintNotNow => 'Pas maintenant';

  @override
  String get guidedNoZ2mBody =>
      'Un broker MQTT répond ici, mais Zigbee2MQTT n\'y envoie rien. Vérifiez que Zigbee2MQTT est démarré et utilise ce broker, et que le topic de base correspond à ses réglages. Si vos appareils Zigbee sont dans ZHA de Home Assistant, ZigDash ne peut pas les voir : il fonctionne avec Zigbee2MQTT.';

  @override
  String devicesOtherBaseBody(String found, String current) {
    return 'Zigbee2MQTT est sur ce broker avec le topic de base « $found », mais cette maison cherche « $current ».';
  }

  @override
  String devicesUseBase(String found) {
    return 'Utiliser « $found »';
  }

  @override
  String get devicesChangeConnection => 'Modifier la connexion';

  @override
  String get updateAvailableTitle =>
      'Une nouvelle version de ZigDash est prête';

  @override
  String get updateAvailableBody =>
      'Elle se télécharge pendant que vous utilisez ZigDash.';

  @override
  String get updateAvailableButton => 'Mettre à jour';

  @override
  String get updateDownloading => 'Téléchargement de la mise à jour…';

  @override
  String get updateReadyTitle => 'Mise à jour téléchargée';

  @override
  String get updateReadyButton => 'Redémarrer pour terminer';

  @override
  String get nfcWriteTag => 'Écrire sur un tag NFC';

  @override
  String get nfcHoldTitle => 'Approchez un tag du téléphone';

  @override
  String nfcHoldBody(String name) {
    return 'Approchez un sticker NFC vierge du dos du téléphone. Le toucher ensuite lancera $name.';
  }

  @override
  String get nfcWrittenTitle => 'Tag prêt';

  @override
  String nfcWrittenBody(String name) {
    return 'Touchez ce tag avec le téléphone pour lancer $name. Ça marche même app fermée.';
  }

  @override
  String get nfcFailedTitle => 'Impossible d\'écrire le tag';

  @override
  String get nfcReadonlyBody =>
      'Ce tag est verrouillé et ne peut pas être modifié. Essayez-en un autre.';

  @override
  String get nfcTooSmallBody =>
      'Ce tag est trop petit. Utilisez un sticker NTAG213 ou plus grand.';

  @override
  String get nfcFailedBody =>
      'Tenez le tag immobile contre le dos du téléphone et réessayez.';

  @override
  String get nfcOffTitle => 'Le NFC est désactivé';

  @override
  String get nfcOffBody =>
      'Activez le NFC dans les réglages Android, puis réessayez.';

  @override
  String get nfcNoneTitle => 'Pas de NFC sur ce téléphone';

  @override
  String get nfcNoneBody =>
      'Ce téléphone ne peut pas lire ni écrire de tags NFC.';

  @override
  String get nfcWriteAnother => 'Écrire un autre tag';

  @override
  String get nfcUnsupportedBody =>
      'Ce téléphone ne peut pas écrire ce type de tag (souvent MIFARE Classic). Utilisez un sticker NTAG213, 215 ou 216.';

  @override
  String get nfcTagsTitle => 'Tags NFC';

  @override
  String get nfcTagsSubtitle =>
      'Tags qui lancent une scène ou commutent un appareil';

  @override
  String get nfcTagsEmpty =>
      'Aucun tag pour l\'instant. Appuyez longuement sur une tuile de scène, lumière, prise ou volet et choisissez Écrire sur un tag NFC.';

  @override
  String get nfcTagRunsScene => 'Lance la scène';

  @override
  String get nfcTagSwitches => 'Allume et éteint';

  @override
  String nfcTagWritten(String when) {
    return 'écrit le $when';
  }

  @override
  String nfcTagLastTap(String when) {
    return 'dernier appui $when';
  }

  @override
  String get nfcTagNeverTapped => 'pas encore utilisé';

  @override
  String get nfcTagOffLabel => 'Désactivé';

  @override
  String get nfcTagRewrite => 'Réécrire';

  @override
  String get nfcTagForget => 'Retirer de la liste';

  @override
  String get nfcTagOffToast => 'Ce tag est désactivé dans ZigDash';

  @override
  String get nfcTagsNote =>
      'Un tag désactivé ne fait rien sur ce téléphone. Les tags écrits avant cette liste n\'y figurent pas : réécrivez-les une fois.';

  @override
  String get nfcPopupHeader => 'Tag ZigDash';

  @override
  String get nfcPopupRunning => 'En cours…';

  @override
  String get nfcPopupSwitching => 'Commutation…';

  @override
  String get nfcPopupDone => 'Terminé';

  @override
  String get nfcPopupClosing => 'Se ferme dans 2 secondes';

  @override
  String get nfcPopupUnreachable =>
      'Ce téléphone ne joint pas la maison pour l\'instant. Vérifiez le Wi-Fi ou activez le contrôle à distance.';

  @override
  String get nfcPopupOffBody =>
      'Rien n\'a été commuté. Réactivez-le dans les réglages de la maison, sous Tags NFC.';

  @override
  String get nfcPopupOpenApp => 'Ouvrir ZigDash';

  @override
  String get hubBackupTitle => 'Sauvegarde du hub';

  @override
  String get hubBackupSettingsSubtitle =>
      'Une copie quotidienne du réseau et des noms de Zigbee2MQTT';

  @override
  String get hubBackupIntro =>
      'ZigDash garde une copie des réglages de Zigbee2MQTT, du réseau Zigbee et des noms des appareils de votre hub, pour qu\'un hub réinitialisé ou effacé retrouve son réseau. Une nouvelle copie est faite chaque jour où vous ouvrez ZigDash à la maison, et les 7 dernières restent sur ce téléphone.';

  @override
  String get hubBackupNone => 'Pas encore de sauvegarde';

  @override
  String hubBackupLast(String when) {
    return 'Dernière sauvegarde : $when';
  }

  @override
  String get hubBackupNow => 'Sauvegarder maintenant';

  @override
  String get hubBackupMade => 'Sauvegardé.';

  @override
  String get hubBackupRefused =>
      'Zigbee2MQTT sur ce hub ne peut pas faire de sauvegarde.';

  @override
  String get hubBackupNoAnswer =>
      'Zigbee2MQTT n\'a pas répondu. Vérifiez qu\'il tourne, puis réessayez.';

  @override
  String get hubBackupOffline =>
      'Ce domicile n\'est pas connecté pour le moment. Connectez-vous, puis réessayez.';

  @override
  String get hubBackupAway =>
      'Les sauvegardes se font à la maison : le relais ne les transporte pas.';

  @override
  String get hubBackupNoBroker =>
      'Ce domicile se connecte par la page web de Zigbee2MQTT. Les sauvegardes ont besoin de son broker MQTT.';

  @override
  String get hubBackupKept => 'Gardées sur ce téléphone';

  @override
  String get hubBackupSaveCopy => 'Enregistrer une copie';

  @override
  String get hubBackupSaved => 'Copie enregistrée.';

  @override
  String get hubBackupUnreadable =>
      'Cette sauvegarde ne peut pas être ouverte sur ce téléphone.';

  @override
  String get hubBackupRestoreNote =>
      'Restaurer remet une sauvegarde sur le hub et redémarre Zigbee2MQTT. Enregistrer une copie vous donne le zip de sauvegarde de Zigbee2MQTT à garder ailleurs.';

  @override
  String get hubBackupPrivate =>
      'Une sauvegarde contient la clé de votre réseau Zigbee. Gardez les copies en privé.';

  @override
  String get hubBackupRestore => 'Restaurer';

  @override
  String get hubBackupRestoreTitle => 'Restaurer cette sauvegarde ?';

  @override
  String hubBackupRestoreBody(String when) {
    return 'Les réglages de Zigbee2MQTT, le réseau Zigbee et la liste des appareils reviennent au $when. Zigbee2MQTT redémarre, ce qui prend environ une minute. Les appareils appairés après cette sauvegarde devront être appairés à nouveau.';
  }

  @override
  String get hubBackupRestoreExtensions =>
      'Pour écrire la sauvegarde, ZigDash ajoute à Zigbee2MQTT une petite extension à usage unique. Si les extensions sont désactivées, il les active d\'abord, ce qui redémarre Zigbee2MQTT une fois de plus.';

  @override
  String get hubBackupRestoreStageAllow =>
      'Autorisation des extensions et redémarrage de Zigbee2MQTT…';

  @override
  String get hubBackupRestoreStageSend => 'Envoi de la sauvegarde au hub…';

  @override
  String get hubBackupRestoreStageRestart =>
      'Zigbee2MQTT redémarre sur la sauvegarde…';

  @override
  String get hubBackupRestored =>
      'Restauré. Zigbee2MQTT tourne sur la sauvegarde.';

  @override
  String get hubBackupRestoreNotWritten =>
      'La restauration n\'a pas abouti et rien n\'a été modifié sur le hub. Réessayez.';

  @override
  String get hubBackupRestoreRefused =>
      'Zigbee2MQTT n\'a pas accepté l\'extension de restauration de ZigDash. Rien n\'a été modifié sur le hub.';

  @override
  String get hubBackupRestoreNotBack =>
      'La sauvegarde a été écrite, mais Zigbee2MQTT n\'a pas redémarré. Redémarrez-le sur le hub, puis vérifiez ici.';

  @override
  String get guideIntro => 'Trouvons-le ensemble, étape par étape.';

  @override
  String guideStep(int step, int total) {
    return 'Étape $step sur $total';
  }

  @override
  String get guideNotHelped => 'Ça n\'a pas aidé';

  @override
  String get guideBack => 'Retour';

  @override
  String get guideSkipToHelp => 'Aller à l\'aide';

  @override
  String get guideVpnTitle => 'Désactivez le VPN';

  @override
  String get guideIsolatedTitle => 'Rejoignez votre Wi-Fi principal';

  @override
  String get guideHubTitle => 'Votre hub est là';

  @override
  String get guideWhichTitle =>
      'Qu\'ouvrez-vous pour ajouter un appareil Zigbee ?';

  @override
  String get guideWhichHa => 'Home Assistant';

  @override
  String get guideWhichZ2m => 'La page de Zigbee2MQTT';

  @override
  String get guideWhichSmlight => 'La page de mon hub SMLIGHT';

  @override
  String get guideWhichNothing => 'Rien pour l\'instant';

  @override
  String get guideHaTitle => 'Connectez-vous à Home Assistant';

  @override
  String get guideHaBody =>
      'ZigDash peut se connecter via Home Assistant avec l\'identifiant que vous y utilisez déjà. Pas besoin du mot de passe du broker.';

  @override
  String get guideZhaTitle => 'Vous utilisez ZHA ?';

  @override
  String get guideRunningTitle => 'Zigbee2MQTT fonctionne-t-il ?';

  @override
  String get guideNotYetTitle => 'Installez d\'abord Zigbee2MQTT';

  @override
  String get guideZ2mPageTitle => 'Ouvrez la page de Zigbee2MQTT';

  @override
  String get guideZ2mPageBody =>
      'ZigDash demande à Zigbee2MQTT où se trouve son broker. Tapez l\'adresse de la page telle que votre navigateur l\'affiche, par exemple 192.168.1.20:8080.';

  @override
  String get guideWiderTitle => 'Chercher sur tout le réseau';

  @override
  String get guideWiderBody =>
      'ZigDash a cherché parmi les adresses proches de votre téléphone. Le Wi-Fi maillé et les routeurs plus grands en utilisent davantage. Les parcourir toutes prend environ une minute.';

  @override
  String get guideAddressTitle => 'Saisissez l\'adresse vous-même';

  @override
  String get guideHelpTitle => 'On vous aide';

  @override
  String get guideHelpBody =>
      'Toujours rien ? N\'abandonnez pas ici. Demandez à votre assistant IA avec le résumé que ZigDash prépare, ou demandez-nous : chaque message reçoit une réponse.';

  @override
  String get loginGuideTitle => 'Pas d\'identifiant MQTT ? Créez-en un';

  @override
  String get loginGuidePick => 'Où fonctionne votre broker ?';

  @override
  String get loginGuideHa1 =>
      'Dans Home Assistant, ouvrez votre profil (votre nom en bas de la barre latérale) et activez le Mode avancé.';

  @override
  String get loginGuideHa2 =>
      'Allez dans Paramètres › Personnes, ouvrez l\'onglet Utilisateurs et touchez Ajouter un utilisateur.';

  @override
  String get loginGuideHa3 =>
      'Donnez-lui un nom, par exemple zigdash, un mot de passe, et créez-le. Il n\'a pas besoin d\'être administrateur.';

  @override
  String get loginGuideHa4 =>
      'Tapez ici son nom d\'utilisateur (celui sous Nom d\'utilisateur, en minuscules, pas le nom affiché) et son mot de passe. Les noms homeassistant et addons ne marchent pas.';

  @override
  String get loginGuidePi1 =>
      'Zigbee2MQTT se connecte déjà : son configuration.yaml contient l\'utilisateur et le mot de passe sous mqtt. Vous pouvez les utiliser.';

  @override
  String get loginGuidePi2 =>
      'Ou créez un nouvel utilisateur sur la machine où tourne Mosquitto. Le mot de passe est demandé deux fois :';

  @override
  String get loginGuidePi3 => 'Puis redémarrez Mosquitto :';

  @override
  String get loginGuidePi4 =>
      'Sous Docker, lancez les deux dans le conteneur, avec le fichier que mosquitto.conf indique sous password_file :';

  @override
  String get loginGuideSmlight1 =>
      'Ouvrez la page web du hub et allez dans Settings › MQTT.';

  @override
  String get loginGuideSmlight2 =>
      'Copiez l\'utilisateur et le mot de passe affichés, ou activez Allow Anonymous et enregistrez.';

  @override
  String get loginGuideSmlight3 =>
      'Avec Allow Anonymous activé, aucun identifiant n\'est nécessaire :';

  @override
  String get loginTryAnonymous => 'Essayer sans identifiant';

  @override
  String get loginCopied => 'Copié';

  @override
  String shortcutNudge(Object name) {
    return 'Commandez $name sans ouvrir ZigDash';
  }

  @override
  String get shortcutNudgeLater => 'Plus tard';

  @override
  String get shortcutNudgeTile => 'Réglages rapides';

  @override
  String get shortcutNudgeWidget => 'Écran d\'accueil';

  @override
  String get haWhereAsk => 'Où ouvrez-vous Home Assistant ?';

  @override
  String get haWhereHome => 'À la maison';

  @override
  String get haWhereNabuCasa => 'Nabu Casa';

  @override
  String get haWhereDuckDns => 'DuckDNS';

  @override
  String get haWhereOwnDomain => 'Propre domaine / Cloudflare';

  @override
  String get haWhereHomeHelp =>
      'À la maison, son adresse ressemble à 192.168.1.20:8123. Vous la trouvez dans Home Assistant sous Paramètres › Système › Réseau, ou dans l\'app Home Assistant sous Paramètres › Application compagnon › votre serveur. Ce téléphone doit être sur le même Wi-Fi.';

  @override
  String get haWhereNabuCasaHelp =>
      'Dans Home Assistant, ouvrez Paramètres › Home Assistant Cloud et copiez l\'adresse sous Accès à distance : https://….ui.nabu.casa. Elle fonctionne partout.';

  @override
  String get haWhereDuckDnsHelp =>
      'Le nom choisi sur duckdns.org, avec le port de Home Assistant : myhome.duckdns.org:8123. Il fonctionne partout.';

  @override
  String get haWhereOwnDomainHelp =>
      'L\'adresse avec laquelle vous ouvrez Home Assistant hors de chez vous, comme ha.example.com. Avec un tunnel Cloudflare, c\'est le nom d\'hôte défini pour Home Assistant dans Cloudflare. Elle fonctionne partout.';

  @override
  String get remoteNowTitle => 'Comment ce téléphone atteint la maison';

  @override
  String remoteNowHome(String address) {
    return 'À la maison, directement sur votre broker à $address';
  }

  @override
  String remoteNowHomePage(String address) {
    return 'À la maison, par la page Zigbee2MQTT à $address';
  }

  @override
  String remoteNowHomeHa(String address) {
    return 'À la maison, par Home Assistant à $address';
  }

  @override
  String remoteNowOwn(String address) {
    return 'À distance, par votre propre adresse $address';
  }

  @override
  String get remoteNowRelay => 'À distance, par le relais ZigDash';

  @override
  String get remoteNowOffline => 'Pas connecté à votre maison en ce moment';

  @override
  String get remoteWaysTitle => 'Deux façons d\'atteindre la maison à distance';

  @override
  String get remoteWayOwnTitle => 'Votre propre adresse';

  @override
  String remoteWayOwnSet(String address) {
    return 'Gratuit. Réglée sur $address.';
  }

  @override
  String get remoteWayOwnUnset =>
      'Gratuit. Tailscale, un VPN ou une redirection de port : ajoutez son adresse à la connexion de cette maison.';

  @override
  String get remoteWayRelayBody =>
      'Par le relais chiffré de ZigDash. Pas de VPN, rien à ouvrir sur votre routeur. Inclus dans Pro.';

  @override
  String get remoteStepsTitle => 'Ce qu\'il faut';

  @override
  String get remoteStepEngine => 'ZigDash Engine sur votre hub (gratuit)';

  @override
  String get remoteStepEngineInstall =>
      'Pas encore installé. Installez-le dans Automatisations.';

  @override
  String get remoteStepEngineTooOld =>
      'Le Zigbee2MQTT de ce hub est trop ancien pour cela. Mettez d\'abord Zigbee2MQTT à jour.';

  @override
  String get remoteStepEngineLater => 'Vérifié quand vous serez chez vous';

  @override
  String get remoteStepEngineSeen =>
      'Installé la dernière fois que ce téléphone a vu votre hub';

  @override
  String get remoteStepDone => 'Fait';

  @override
  String get remoteStepProNeeded => 'Un seul paiement, sans frais mensuels';

  @override
  String get remoteStepOnLater => 'À activer quand vous serez chez vous';

  @override
  String remoteSeePro(String price) {
    return 'Voir Pro · $price';
  }

  @override
  String get remoteUnfitHa =>
      'Cette maison passe par Home Assistant. À distance, elle fonctionne quand votre adresse Home Assistant fonctionne.';

  @override
  String get remoteUnfitZ2m =>
      'Cette maison passe par la page de Zigbee2MQTT. Le contrôle à distance demande une maison connectée à son broker.';

  @override
  String proSale(int percent, String date) {
    return 'Promotion : -$percent % jusqu\'au $date';
  }

  @override
  String proSaleNoEnd(int percent) {
    return 'Promotion : -$percent %';
  }

  @override
  String get proSaleEnded => 'La promotion est terminée. Voici le prix actuel.';

  @override
  String get saleCardRemote =>
      'ZigDash Pro : contrôlez votre maison de partout, et plus encore.';

  @override
  String get saleCardHomeAssistant =>
      'ZigDash Pro : historique plus long, plus d\'automatisations, et plus encore.';

  @override
  String get historyOnTitle => 'Voir votre maison sur plusieurs jours';

  @override
  String get historyOnBody =>
      'Activez l\'historique pour voir températures, consommation et portes sur des jours et des semaines, pas seulement maintenant. ZigDash Engine enregistre sur votre hub, même téléphone éteint.';

  @override
  String get historyOnTurnOn => 'Activer l\'historique';

  @override
  String get historyOnLater => 'Pas maintenant';

  @override
  String get historyOnWorking => 'Activation de l\'historique…';

  @override
  String get historyOnConsentBody =>
      'ZigDash Engine enregistre l\'historique sur votre hub, il continue donc même téléphone éteint. Votre Zigbee2MQTT bloque les extensions, comme les nouvelles installations : ZigDash activerait « Autoriser le JavaScript externe » et le redémarrerait.';

  @override
  String get historyOnAllow => 'Autoriser et redémarrer';

  @override
  String get historyOnBrokerBody =>
      'L\'historique passe par votre broker MQTT. ZigDash rejoint cette maison via la page de Zigbee2MQTT : ajoutez d\'abord le broker.';

  @override
  String get historyOnAddBroker => 'Ajouter le broker';

  @override
  String get historyOnPhoneBody =>
      'Votre hub ne peut pas faire tourner ZigDash Engine. Ce téléphone peut enregistrer à la place, tant que ZigDash est ouvert : idéal sur une tablette murale toujours allumée.';

  @override
  String get historyOnPhone => 'Enregistrer sur ce téléphone';

  @override
  String get proTrialStartedTitle => 'Pro est activé pour 14 jours';

  @override
  String get proTrialOfferTitle =>
      'Essayez ZigDash Pro gratuitement pendant 14 jours';

  @override
  String get proTrialWhat =>
      'L\'historique sur 7 et 30 jours, les extras de la tablette murale et plus de trois automatisations.';

  @override
  String get proTrialNoPayment => 'Aucun paiement, rien ne se renouvelle.';

  @override
  String get proTrialStart => 'Commencer l\'essai';

  @override
  String get proTrialEndingTitle => 'Votre essai Pro se termine dans 2 jours';

  @override
  String proTrialKeep(String price) {
    return 'Garder Pro · $price';
  }

  @override
  String get proTrialUsedHistory => 'l\'historique semaine et mois';

  @override
  String get proTrialUsedWall => 'les extras de la tablette murale';

  @override
  String get proTrialUsedAutomation => 'plus de trois automatisations';

  @override
  String proTrialYouUsed(String features) {
    return 'Vous avez utilisé $features.';
  }

  @override
  String get proTrialAfterEnd =>
      'Ensuite, tout ce que vous avez configuré reste ; les vues semaine et mois et les nouvelles automatisations au-delà de trois demandent Pro.';

  @override
  String proTrialDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Essai : $days jours restants',
      one: 'Essai : 1 jour restant',
    );
    return '$_temp0';
  }

  @override
  String get proTrialEnded =>
      'Votre essai est terminé. Tout ce que vous avez configuré est toujours là.';

  @override
  String get engineSlimCard =>
      'Les automatisations tournent sur votre hub avec ZigDash Engine. ZigDash l\'y installe quand vous enregistrez la première.';

  @override
  String get engineAwayMakeAtHome =>
      'Créez vos automatisations à la maison : ZigDash installe alors son Engine sur votre hub, par votre réseau domestique.';

  @override
  String get engineSheetSource => 'Voir son code source sur GitHub';

  @override
  String get engineSheetTitle => 'ZigDash Engine exécute vos automatisations';

  @override
  String get engineSheetBody =>
      'ZigDash Engine est un seul fichier open source que ZigDash ajoute au dossier de Zigbee2MQTT sur votre hub. Il y exécute vos automatisations, même téléphone éteint. Vous pouvez le retirer à tout moment depuis l\'onglet Automatisations.';

  @override
  String get engineSheetInstallSave => 'Installer et enregistrer';

  @override
  String get engineSheetSaveOnly => 'Enregistrer sans exécuter';

  @override
  String get engineSheetSave => 'Enregistrer';

  @override
  String get engineSheetNoAnswer =>
      'Zigbee2MQTT sur votre hub n\'a pas répondu à temps, ZigDash ne peut donc pas installer son Engine maintenant. Enregistrez maintenant et installez-le depuis l\'onglet Automatisations quand votre hub répondra.';

  @override
  String get engineSheetSavedNotRunning =>
      'Votre automatisation est enregistrée. Elle s\'exécutera dès que ZigDash Engine sera sur votre hub.';

  @override
  String get engineWaitingTitle =>
      'Enregistrées plus tôt, en attente de ZigDash Engine';

  @override
  String get engineWaitingRun => 'S\'exécutera une fois installé';

  @override
  String get engineWaitingPaused => 'Reste en pause';

  @override
  String get autoNotRunTitle => 'Aucune ne s\'exécute encore';

  @override
  String get autoNotRunBody =>
      'Ne s\'exécute pas : ZigDash Engine n\'est pas sur votre hub. D\'ici là, votre broker MQTT les conserve, et un broker sans persistance les perd à son redémarrage.';

  @override
  String get autoNotRunning => 'Ne s\'exécute pas';

  @override
  String get historyUsePhoneInstead => 'Utiliser ce téléphone à la place';

  @override
  String get chatTitle => 'Chat (bêta)';

  @override
  String get chatRowReady => 'Parlez à votre maison depuis Telegram';

  @override
  String get chatRowNoPro => 'Inclus dans ZigDash Pro (pas dans l\'essai)';

  @override
  String get chatRowNoRemote => 'Activez d\'abord le contrôle à distance';

  @override
  String get chatRowNoEngine => 'Nécessite ZigDash Engine sur votre hub';

  @override
  String get chatIntroTitle => 'Parlez à votre maison depuis Telegram';

  @override
  String get chatIntroBody =>
      'Envoyez au bot ZigDash Home sur Telegram un message comme « la porte arrière est-elle ouverte ? » ou « ferme le volet du bureau », et votre maison répond. Il lit ce que vos appareils indiquent et leur historique ; avec Lecture et contrôle, il peut aussi commander les lampes, volets, interrupteurs, prises et thermostats que vous choisissez.';

  @override
  String get chatIntroNever =>
      'Il n\'ouvre, ne ferme ni ne modifie jamais les serrures, vannes ou sirènes, et ne change jamais les automatisations ni les réglages : pour cela, il vous dit d\'ouvrir ZigDash.';

  @override
  String get chatIntroBeta =>
      'Gratuit pendant la bêta : jusqu\'à 300 messages par mois pour cette maison.';

  @override
  String get chatIntroWho =>
      'Qui lit les messages : Telegram, qui les transporte ; notre serveur dans l\'UE, qui garde la conversation 24 heures ; et Anthropic (Claude) aux États-Unis, qui rédige les réponses. Ce que Chat lit sur votre maison suit le même chemin.';

  @override
  String get chatPolicy => 'Comment Chat traite vos données';

  @override
  String get chatLinkedTitle => 'Comptes liés';

  @override
  String get chatLinkedNone => 'Aucun compte Telegram lié pour le moment.';

  @override
  String get chatLinkedLoadFailed =>
      'Impossible de charger les comptes liés. Vérifiez la connexion Internet.';

  @override
  String chatLinkedLine(String scope, String when) {
    return '$scope · utilisé $when';
  }

  @override
  String chatLinkedNeverUsed(String scope) {
    return '$scope · pas encore utilisé';
  }

  @override
  String get chatRemove => 'Retirer';

  @override
  String chatRemoveTitle(String name) {
    return 'Retirer $name ?';
  }

  @override
  String get chatRemoveBody =>
      'Ce compte Telegram ne peut plus atteindre votre maison, et sa conversation est supprimée.';

  @override
  String get chatRemovedLater =>
      'Retiré. Votre hub l’oubliera la prochaine fois que ZigDash sera ouvert à la maison.';

  @override
  String get chatAuditTitle => 'Ce que Chat a fait';

  @override
  String get chatAuditShow => 'Afficher';

  @override
  String get chatAuditEmpty => 'Rien pour le moment.';

  @override
  String get chatAuditFailed =>
      'Votre hub n\'a pas répondu. Réessayez plus tard.';

  @override
  String chatAuditSent(String what) {
    return 'réglé : $what';
  }

  @override
  String get chatAuditNotSent => 'pas envoyé';

  @override
  String get chatLinkNew => 'Lier un compte Telegram';

  @override
  String get chatLinkAnother => 'Lier un autre compte Telegram';

  @override
  String get chatScopeRead => 'Lecture';

  @override
  String get chatScopeReadHelp => 'Répond aux questions. Ne change rien.';

  @override
  String get chatScopeControl => 'Lecture et contrôle';

  @override
  String get chatScopeControlHelp =>
      'Commande aussi les appareils choisis ci-dessous.';

  @override
  String get chatControlsTitle => 'Ce que Chat peut commander';

  @override
  String get chatControlsHelp =>
      'Activés au départ : les lampes et volets de vos tableaux de bord. Désactivés au départ : interrupteurs et prises (ils peuvent alimenter un radiateur, un chauffe-eau ou une pompe), thermostats, portails et portes de garage. Les serrures, vannes et sirènes ne sont jamais proposées.';

  @override
  String get chatControlsEmpty => 'Aucun appareil à choisir pour le moment.';

  @override
  String get chatKindLight => 'Lampe';

  @override
  String get chatKindCover => 'Volet';

  @override
  String get chatKindSwitch => 'Interrupteur ou prise';

  @override
  String get chatKindThermostat => 'Thermostat';

  @override
  String get chatGateNote => 'portail ou porte, désactivé au départ';

  @override
  String get chatAgeAndAccount =>
      'Chaque personne lie son propre compte Telegram, avec sa propre portée. Les personnes liées doivent avoir 16 ans ou plus. Toute personne qui utilise un compte Telegram lié peut faire ce que sa portée permet. Même Lecture montre si quelqu\'un est à la maison et quelles portes et fenêtres sont ouvertes.';

  @override
  String get chatEngineOld =>
      'ZigDash Engine se met à jour sur votre hub vers la version avec Chat. Réessayez dans une minute.';

  @override
  String get chatLinkButton => 'Lier Telegram';

  @override
  String get chatLinkAway =>
      'Liez à la maison : ZigDash configure cela sur votre hub via votre réseau domestique.';

  @override
  String get chatCodeTitle => 'Terminez dans Telegram';

  @override
  String get chatCodeBody =>
      'Dans Telegram, touchez Démarrer dans le bot ZigDash Home. Il vous envoie un code à 4 chiffres : saisissez-le ici dans les 10 minutes.';

  @override
  String get chatCodeHint => 'Code à 4 chiffres';

  @override
  String get chatCodeConfirm => 'Confirmer';

  @override
  String get chatOpenTelegram => 'Rouvrir Telegram';

  @override
  String get chatLinkedDone => 'Lié. Envoyez un message au bot pour essayer.';

  @override
  String get chatFailUnreachable =>
      'Impossible de joindre les serveurs de ZigDash. Vérifiez la connexion Internet et réessayez.';

  @override
  String get chatFailLogin =>
      'Le relais n\'a pas accepté l\'identifiant à distance de ce téléphone. Ouvrez Contrôle à distance, désactivez-le puis réactivez-le.';

  @override
  String get chatFailPurchase =>
      'Google Play ne confirme aucun achat de ZigDash Pro pour cette maison.';

  @override
  String get chatFailTooMany => 'Trop de tentatives. Réessayez dans une heure.';

  @override
  String get chatFailExpired => 'Le code a expiré. Recommencez.';

  @override
  String get chatFailWrongCode =>
      'Ce n\'est pas le code envoyé par le bot. Vérifiez-le et réessayez.';

  @override
  String get chatFailRefused =>
      'Cela n\'a pas fonctionné. Réessayez plus tard.';

  @override
  String get chatFailNotClaimed =>
      'Le bot n\'a pas encore reçu le code. Ouvrez Telegram, touchez Démarrer dans le bot ZigDash Home, puis saisissez le code qu\'il envoie.';

  @override
  String chatFailWrongCodeLeft(int count) {
    return 'Ce n\'est pas le code envoyé par le bot. Essais restants : $count.';
  }

  @override
  String get founderCodeAsk => 'Vous avez un code fondateur ?';

  @override
  String get founderCodeLabel => 'Code fondateur';

  @override
  String get founderCodeUse => 'Utiliser le code';

  @override
  String get founderCodeAtHome =>
      'Saisissez-le à la maison, avec ZigDash Engine sur votre hub : ZigDash configure le contrôle à distance par votre réseau domestique.';

  @override
  String get founderCodeWrong =>
      'Ce n\'est pas un code fondateur. Vérifiez-le et réessayez.';

  @override
  String get founderCodeUsed =>
      'Ce code a déjà été utilisé. Chaque code ne sert qu\'une fois.';

  @override
  String get founderCodeDeadline =>
      'La date limite pour saisir ce code est passée. Demandez plus de temps depuis Obtenir de l\'aide.';

  @override
  String get founderCodeRevoked => 'Ce code a été retiré.';

  @override
  String founderCodeDone(String date) {
    return 'Votre pass fondateur est actif : contrôle à distance et Chat pour cette maison jusqu\'au $date.';
  }

  @override
  String founderEndsOn(String date) {
    return 'Votre pass fondateur se termine le $date. Avec ZigDash Pro, vous gardez le contrôle à distance et Chat, sans rien reconfigurer.';
  }

  @override
  String get founderGetPro => 'Obtenir Pro';

  @override
  String founderEnded(String date) {
    return 'Votre pass fondateur s\'est terminé le $date. ZigDash Pro rétablit le contrôle à distance et Chat, sans rien reconfigurer.';
  }

  @override
  String get founderEndedNoDate =>
      'Votre pass fondateur est terminé. ZigDash Pro rétablit le contrôle à distance et Chat, sans rien reconfigurer.';

  @override
  String get founderDeleted =>
      'Le pass fondateur de cette maison est terminé et son contrôle à distance a été supprimé.';

  @override
  String get remoteRemoved =>
      'Le contrôle à distance de cette maison a été supprimé du relais.';

  @override
  String get founderSetUpWithPro => 'Configurer avec Pro';

  @override
  String get founderUseProTitle =>
      'Utiliser votre achat Pro pour cette maison ?';

  @override
  String get founderUseProBody =>
      'Le contrôle à distance et Chat de cette maison passent sur votre achat Pro : les mêmes téléphones et liens Chat, rien à reconfigurer. Un achat couvre une maison.';

  @override
  String get founderUsePro => 'Utiliser Pro pour cette maison';

  @override
  String get founderUpgraded =>
      'Cette maison fonctionne maintenant avec votre achat Pro.';

  @override
  String get founderUpgradeTaken =>
      'Cet achat appartient déjà à une autre maison.';

  @override
  String get founderUpgradeFailed =>
      'Impossible de passer cette maison sur votre achat Pro. Réessayez plus tard.';

  @override
  String get remoteHubRefused => 'Le relais a refusé la connexion du hub';

  @override
  String get chatRowPassEnded =>
      'Pass fondateur terminé : les liens peuvent encore être supprimés';

  @override
  String get chatFailPassEnded =>
      'Le pass fondateur de cette maison est terminé : aucun nouveau compte Telegram ne peut être associé.';

  @override
  String get gateChipClosed => 'Fermé';

  @override
  String get gateChipOpen => 'Ouvert';

  @override
  String get gateChipOpening => 'Ouverture';

  @override
  String get gateChipNoSensor => 'Pas de capteur';

  @override
  String get gateChipUnknown => 'Inconnu';

  @override
  String get gateChipNotPressed => 'Non actionné';

  @override
  String get gateChipCantReach => 'Portail injoignable';

  @override
  String get gateChipNotResponding => 'Pas de réponse';

  @override
  String get gateChipUpdateApp => 'Mettre à jour ZigDash';

  @override
  String get gateChipChecking => 'Vérification…';

  @override
  String get gateActionOpen => 'Ouvrir le portail';

  @override
  String get gateActionHold => 'Maintenir pour appuyer';

  @override
  String get gateActionPressed => 'Actionné';

  @override
  String get gateActionTryAgain => 'Réessayer';

  @override
  String get gateActionPressing => 'Appui en cours…';

  @override
  String get gateWarnMayClose => 'Peut arrêter ou fermer le portail';

  @override
  String gateHoldSemantics(String warning) {
    return 'Appui long pour actionner le portail. $warning';
  }

  @override
  String get gateActionPress => 'Appuyer';

  @override
  String gatePressSemantics(String warning) {
    return 'Actionne le portail. $warning';
  }

  @override
  String get gateOneTap => 'Appuyer sans maintenir';

  @override
  String get gatePinWrong => 'Code PIN incorrect';

  @override
  String get gateSetupBack => 'Retour';

  @override
  String get gateSetupNext => 'Suivant';

  @override
  String get gateSetupDone => 'Terminé';

  @override
  String get gateSetupEnterPin => 'Saisir le code PIN du portail';

  @override
  String get gateSetupPinLabel => 'Code PIN';

  @override
  String get gateSetupTestTitle => 'Tester le relais';

  @override
  String get gateSetupTestBody =>
      'Débranchez d\'abord le fil du relais de la carte du portail.';

  @override
  String get gateSetupTestButton => 'Fil débranché : tester';

  @override
  String get gateSetupTestAgain => 'Tester à nouveau';

  @override
  String gateSetupTestWorks(String seconds) {
    return 'Fonctionne : coupé tout seul après $seconds s';
  }

  @override
  String get gateSetupTestDidNotEnd =>
      'Le relais n\'a pas mis fin à l\'appui tout seul';

  @override
  String get gateSetupTestNoAnswer => 'Pas de réponse du relais';

  @override
  String get gateSetupTestSettings =>
      'Le relais n\'a pas gardé ses réglages d\'alimentation';

  @override
  String get gateSetupInputTitle => 'Appuyer deux fois';

  @override
  String get gateSetupInputBody =>
      'Branchez le fil. Portail fermé, personne à côté.';

  @override
  String get gateSetupPress => 'Appuyer';

  @override
  String get gateSetupPressAgain => 'Appuyer encore';

  @override
  String gateSetupPressAgainIn(int seconds) {
    return 'Appuyer encore dans $seconds s';
  }

  @override
  String get gateSetupPress1Done =>
      'Appui 1 : fait. Appuyez encore pendant qu\'il bouge.';

  @override
  String get gateSetupAfterSecond => 'Après le deuxième appui, le portail…';

  @override
  String get gateSetupStopped => 'S\'est arrêté ou a fait demi-tour';

  @override
  String get gateSetupKeptOpening => 'A continué à s\'ouvrir';

  @override
  String get gateSetupDidNotMove => 'N\'a pas bougé : vérifiez le câblage';

  @override
  String get gateSetupFullyOpenBody =>
      'Attendez qu\'il soit grand ouvert, puis appuyez une fois de plus.';

  @override
  String get gateSetupAfterFullyOpen => 'Après cet appui, le portail…';

  @override
  String get gateSetupStayedOpen => 'Est resté ouvert';

  @override
  String get gateSetupInputOpen => 'Entrée OUVERTURE : un appui ouvre';

  @override
  String get gateSetupInputStep => 'Entrée pas à pas';

  @override
  String get gateSetupSensorTitle => 'Capteur de porte';

  @override
  String get gateSetupSensorBody => 'Attendez que le portail soit bien fermé.';

  @override
  String get gateSetupNoSensor => 'Pas de capteur';

  @override
  String get gateSetupNoSensorStep => 'Chaque appui demande 1 s de maintien';

  @override
  String get gateSetupSensorWaiting => 'En attente';

  @override
  String get gateSetupSensorReady => 'Prêt';

  @override
  String get gateSetupSaveFailed => 'Échec de l\'enregistrement sur le hub';

  @override
  String get gateSetupBlockersTitle => 'Avant de commencer';

  @override
  String get gateSetupCheckAgain => 'Vérifier à nouveau';

  @override
  String get gateSetupBlockEngineOff => 'Activez ZigDash Engine';

  @override
  String get gateSetupBlockNotHome => 'Connectez-vous au Wi-Fi de la maison';

  @override
  String get gateSetupBlockRule =>
      'Retirez les règles, programmations et arrêts auto qui utilisent ce relais';

  @override
  String get gateSetupBlockGroup => 'Retirez ce relais de ses groupes Zigbee';

  @override
  String get gateSetupErrExpired =>
      'Trop de temps écoulé : appuyez encore deux fois';

  @override
  String get gateSetupErrNoAnswer => 'Le hub n\'a pas répondu';

  @override
  String get gateSetupRewire =>
      'Vérifiez le câblage, puis appuyez encore deux fois.';

  @override
  String get gateSetupFullyOpenPress => 'Grand ouvert : appuyer';

  @override
  String get gateSetupSensorClosedButton => 'Bien fermé';

  @override
  String get gateSetupSensorCycle =>
      'Ouvrez-le puis refermez-le avec sa propre télécommande.';

  @override
  String get gateSetupSensorClosedAgain => 'Refermé';

  @override
  String get gateSetupSensorMismatch =>
      'Le capteur ne correspondait pas. Fermez bien le portail et recommencez.';

  @override
  String get gateSetupSensorNoReading => 'Pas encore de valeur du capteur';

  @override
  String get gateSetupErrPinExists =>
      'Cette maison a déjà un code PIN de portail : saisissez-le';

  @override
  String get gateSetupStartAgain => 'Recommencer';

  @override
  String get gateSetupStillOpen =>
      'Toujours enregistré en entrée OUVERTURE : réessayez';

  @override
  String get shortcutGateOpenApp => 'Ouvrez ZigDash pour appuyer';

  @override
  String get shortcutGateJustPressed => 'Actionné à l\'instant';

  @override
  String get shortcutAppOnly => 'App uniquement';

  @override
  String get scenesGatesSkipped => 'Les portails sont exclus des scènes';

  @override
  String get controlGateRefused =>
      'Les portails s\'ouvrent depuis leur tuile portail';

  @override
  String get controlNotSent => 'Modification non envoyée, réessayez';

  @override
  String get panelFormGateTopic => 'Ce topic peut actionner un portail';

  @override
  String get gateSetupEntry => 'Ce relais ouvre un portail';

  @override
  String get pairChipDevice => 'Appareil';

  @override
  String get pairChipGate => 'Portail';

  @override
  String get gatePairSetUp => 'Configurer';

  @override
  String get gatePairSettingUp => 'Configuration…';

  @override
  String get gatePairAlreadyGate => 'Déjà un portail';

  @override
  String get gatePairNotRelay => 'Pas un interrupteur de portail';

  @override
  String get pairFailed => 'Échec de l\'appairage';

  @override
  String get pairNothingJoined => 'Rien n\'a été appairé';

  @override
  String get gateDefaultName => 'Portail';

  @override
  String get gatePageSetup => 'Configuration du portail';

  @override
  String get gatePageSettings => 'Réglages du portail';

  @override
  String get gateNotifications => 'Alertes du portail';

  @override
  String get gateNotificationsSetUp => 'Configurer les alertes';

  @override
  String gateLastSeen(String age) {
    return 'Vu pour la dernière fois $age';
  }

  @override
  String get gateCauseHubOff => 'Le hub est éteint';

  @override
  String get gateCauseHubOutdated => 'Le hub doit être mis à jour';

  @override
  String get gateCauseHubNotSetUp => 'Le hub doit être configuré';

  @override
  String get gateCauseSettingsMissing => 'Réglages du portail absents du hub';

  @override
  String get gateSetupInputBodyAgain => 'Portail fermé, personne à côté.';

  @override
  String get gateEngineTurnOn => 'Activer';

  @override
  String get gateEngineUpdate => 'Mettre à jour';

  @override
  String get gateChipAtHomeOnly => 'À la maison uniquement';

  @override
  String get gateOpenAutomations => 'Ouvrir Automatisations';

  @override
  String get gateHistoryOpened => 'Ouvert';

  @override
  String get gateHistoryLeftOpen => 'Resté ouvert';

  @override
  String gateHistoryMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get gateHistoryRemote => 'Télécommande ou bouton du portail';

  @override
  String get gateHistoryMayBeOpen => 'Portail peut-être ouvert';

  @override
  String gateHistoryNameAway(String name) {
    return '$name · à distance';
  }

  @override
  String get gateHistoryAPhone => 'un téléphone';

  @override
  String get settingsPhoneName => 'Nom de ce téléphone';

  @override
  String alertGateOpened(String name, String by) {
    return '🚪 $name ouvert par $by';
  }

  @override
  String alertGatePressed(String name, String by) {
    return '🚪 $name actionné par $by';
  }

  @override
  String alertGateLeftOpen(String name) {
    return '🚪 $name resté ouvert';
  }

  @override
  String get topBarAdd => 'Ajouter';

  @override
  String get topBarManage => 'Gérer';

  @override
  String get addMenuScene => 'Ajouter une scène';

  @override
  String get addMenuAutomation => 'Ajouter une automatisation';

  @override
  String get addMenuShareHome => 'Partager cette maison';

  @override
  String get moreMenuExportImport => 'Exporter et importer';

  @override
  String get topBarCloseMenu => 'Fermer le menu';

  @override
  String get pairPressButton => 'Appuyez sur le bouton de l\'appareil';

  @override
  String get pairJoining => 'Appairage…';

  @override
  String get pairSearching => 'Recherche…';

  @override
  String get pairAddToDashboard => 'Ajouter au tableau de bord';

  @override
  String get pairAdded => 'Ajouté';

  @override
  String get pairOnDashboard => 'Sur un tableau de bord';

  @override
  String alertGateButtonBattery(String name) {
    return '🔋 Le bouton de $name a besoin d\'une pile neuve';
  }

  @override
  String get gateHistoryJustPressed => 'Non pressé : pressé il y a un instant';

  @override
  String get gateHistoryTooLate => 'Non pressé : arrivé trop tard';

  @override
  String get gateHistoryTooMany => 'Non pressé : trop d\'appuis cette heure';

  @override
  String get gateButtonsTitle => 'Boutons';

  @override
  String get gateButtonsNone => 'Aucun';

  @override
  String gateButtonsCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n boutons',
      one: '1 bouton',
    );
    return '$_temp0';
  }

  @override
  String get gateButtonsAdd => 'Ajouter un bouton';

  @override
  String get gateButtonsRemove => 'Retirer';

  @override
  String get gateButtonsPick => 'Quel bouton ?';

  @override
  String get gateButtonsPairFirst =>
      'Appairez d\'abord un bouton SONOFF SNZB-01P.';

  @override
  String get gateButtonsPressOnce => 'Appuyez une fois sur le bouton';

  @override
  String get gateButtonsAnyone =>
      'Toute personne qui l\'a peut ouvrir le portail.';

  @override
  String get gateButtonsTest =>
      'Appuyez 3 fois depuis l\'endroit où vous l\'utiliserez';

  @override
  String gateButtonsTestCount(int n) {
    return '$n sur 3';
  }

  @override
  String get gateButtonsWorks => 'Ça marche depuis là';

  @override
  String get gateButtonsHowTo =>
      'Un appui agit comme la télécommande du portail.';

  @override
  String get gateButtonsDone => 'Terminé';

  @override
  String get gateButtonsLater => 'Plus tard';

  @override
  String get gateButtonsAtHome =>
      'Les boutons se règlent à la maison, sur le Wi-Fi de la maison.';

  @override
  String get gateButtonsNotSaved => 'Non enregistré. Réessayez.';

  @override
  String gatePeopleStopped(String gate) {
    return '$gate ne s\'ouvre plus pour People.';
  }

  @override
  String gatePeopleWillStop(String gate) {
    return '$gate ne s\'ouvrira plus pour People.';
  }

  @override
  String get peopleTitle => 'People';

  @override
  String get peopleCheckingBroker => 'Vérification de votre broker…';

  @override
  String get peopleBrokerNoAnswer =>
      'Votre broker n\'a pas répondu. Réessayez chez vous.';

  @override
  String get peopleAgree => 'J\'accepte';

  @override
  String get peopleNumber => 'Votre numéro de mobile';

  @override
  String get peopleEmail => 'Votre adresse e-mail';

  @override
  String get peopleEmailCode => 'Code reçu par e-mail';

  @override
  String get peopleBadEmail => 'Saisissez une adresse e-mail';

  @override
  String get peopleSendCode => 'Envoyer le code';

  @override
  String get peopleCodeAgain => 'Envoyer un nouveau code';

  @override
  String get peopleCode => 'Code reçu par SMS';

  @override
  String get peopleSignIn => 'Se connecter';

  @override
  String get peopleBadNumber =>
      'Saisissez un numéro de mobile israélien (05…).';

  @override
  String get peopleTooMany => 'Trop de codes. Réessayez plus tard.';

  @override
  String get peopleSendDown =>
      'Impossible d\'envoyer des codes pour l\'instant. Réessayez plus tard.';

  @override
  String get peopleWrongCode => 'Code incorrect.';

  @override
  String get peopleDeviceTaken =>
      'Ce téléphone a besoin d\'un nouveau code. Renvoyez-le.';

  @override
  String get peopleUnreachable => 'ZigDash est injoignable. Réessayez.';

  @override
  String get peopleRefused => 'Ça n\'a pas marché. Réessayez.';

  @override
  String get peopleOwned => 'Cette maison a déjà un propriétaire.';

  @override
  String get peopleNotOffered =>
      'Pour l\'instant, People est configuré par un installateur.';

  @override
  String get peopleTurningOn => 'Activation de People…';

  @override
  String get peopleHubNoAnswer => 'Le hub n\'a pas répondu. Réessayez.';

  @override
  String peopleAutoClose(String gate) {
    return '$gate se ferme-t-il tout seul ?';
  }

  @override
  String get peopleYes => 'Oui';

  @override
  String get peopleNo => 'Non';

  @override
  String get peopleEveryone => 'Est-ce tout le monde ?';

  @override
  String get peopleEveryoneNone =>
      'Aucun téléphone ne reçoit encore les alertes du portail.';

  @override
  String get peopleEveryoneYes => 'C\'est tout le monde';

  @override
  String get peopleTurnOff => 'Désactiver People ?';

  @override
  String get peopleTurnOffYes => 'Désactiver';

  @override
  String get peopleBrokerWarning =>
      'Votre broker laisse entrer n\'importe qui. Activez un mot de passe.';

  @override
  String get peopleWaiting => 'Ce téléphone attend une approbation.';

  @override
  String get peopleRevoked => 'Ce téléphone a été retiré.';

  @override
  String peopleSignedInAs(String contact) {
    return 'Connecté en tant que $contact';
  }

  @override
  String get peopleContinue => 'Continuer';

  @override
  String get peopleNotYou => 'Pas vous ? Reconnectez-vous';

  @override
  String get peopleDropLater =>
      'Serveur injoignable ; ce sera terminé plus tard';

  @override
  String get peopleInviteTitle => 'Invitation';

  @override
  String get peopleInviteGone => 'Cette invitation ne fonctionne plus';

  @override
  String get setupGateSignIn => 'Invité à ouvrir un portail ? Se connecter';

  @override
  String get peopleSignInNone =>
      'Aucun portail n\'est partagé avec vous ici. Si vous avez une invitation, ouvrez son lien.';

  @override
  String get peopleSignInEmailHint =>
      'L\'adresse où vous avez reçu votre invitation';

  @override
  String get peopleHomePending =>
      'En attente de l\'approbation du propriétaire';

  @override
  String get peoplePressBusy => 'Appuyé à l\'instant';

  @override
  String get peoplePressMayBeOpen => 'Peut-être déjà ouvert';

  @override
  String get peoplePressLate => 'Trop tard. Réessayez';

  @override
  String get peoplePressLimit => 'Trop d\'appuis pour le moment';

  @override
  String get peoplePressNotPeople => 'Pas ouvert pour vous';

  @override
  String get peoplePressRefused => 'Non actionné';

  @override
  String get peoplePressNotConfirmed => 'Non confirmé, vérifiez le portail';

  @override
  String get peoplePressWait => 'Un instant';

  @override
  String get peopleGateAccess => 'Accès aux portails';

  @override
  String get peopleSignOut => 'Se déconnecter';

  @override
  String get peopleDeleteAccount => 'Supprimer mon compte';

  @override
  String get peopleDeleteConfirm =>
      'Supprimer votre compte d\'accès aux portails ?';

  @override
  String get peopleDeletePending => 'Approuvez d\'abord ce téléphone';

  @override
  String get peopleDeleteOwner =>
      'Vous possédez une maison ; transférez-la d\'abord';

  @override
  String get peopleDeleteOwnerConfirm =>
      'People s\'arrête dans vos maisons et toutes les personnes invitées perdent l\'accès.';

  @override
  String get peopleDeleteSignedOut => 'Déconnecté. Reconnectez-vous d\'abord';

  @override
  String peopleNoticePhoneWaiting(String name) {
    return 'Le nouveau téléphone de $name attend une approbation';
  }

  @override
  String get peopleNoticePhoneWaitingAnon =>
      'Un nouveau téléphone attend une approbation';

  @override
  String peopleNoticeInviteAccepted(String name) {
    return '$name a accepté votre invitation';
  }

  @override
  String get peopleNoticeInviteAcceptedAnon =>
      'Votre invitation a été acceptée';

  @override
  String get peopleNoticeLink => 'Un lien';

  @override
  String peopleNoticeLinkOpened(String label, String gate) {
    return '$label a ouvert $gate';
  }

  @override
  String peopleNoticeLinkUnconfirmed(String label, String gate) {
    return '$label a actionné $gate, non confirmé';
  }

  @override
  String peopleNoticeLinkRefused(String label, String gate) {
    return '$label n\'a pas pu ouvrir $gate';
  }

  @override
  String peopleNoticeMovePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Le propriétaire de la maison change le $dateString';
  }

  @override
  String get peopleNoticeMovePendingSoon =>
      'Le propriétaire de la maison change bientôt';

  @override
  String peopleNoticePhonePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Un nouveau téléphone devient celui du propriétaire le $dateString';
  }

  @override
  String get peopleNoticePhonePendingSoon =>
      'Un nouveau téléphone devient celui du propriétaire';

  @override
  String get peopleNoticesChannel => 'Accès aux portails';

  @override
  String get peopleNoticesChannelDescription =>
      'Téléphones en attente, invitations, liens et transferts';

  @override
  String get peopleInviteIntro =>
      'Vous avez une invitation pour ouvrir un portail';

  @override
  String get peopleInviteAccept => 'Accepter l\'invitation';

  @override
  String get peopleHomeNameEmpty => 'Nommez cette maison';

  @override
  String get peopleHomeName => 'Nom de la maison';

  @override
  String get peopleWaitingList => 'En attente';

  @override
  String get peopleMembersList => 'Personnes';

  @override
  String get peopleSearch => 'Rechercher';

  @override
  String get peopleSearchNone => 'Aucun résultat';

  @override
  String get peopleLinksEnded => 'Liens terminés';

  @override
  String get peopleInvitedList => 'Invités';

  @override
  String get peopleApprove => 'Approuver';

  @override
  String get peopleReject => 'Refuser';

  @override
  String peopleSaysModel(String model) {
    return 'Indique : $model';
  }

  @override
  String peopleApproveConfirm(String name, String model) {
    return 'Autoriser le téléphone de $name ($model) à ouvrir vos portails ?';
  }

  @override
  String peopleApproveConfirmNoModel(String name) {
    return 'Autoriser le téléphone de $name à ouvrir vos portails ?';
  }

  @override
  String get peopleOwnerRole => 'Propriétaire';

  @override
  String get peopleMemberRole => 'Membre';

  @override
  String get peopleNoName => 'Sans nom';

  @override
  String get peopleMemberName => 'Nom';

  @override
  String get peopleRemove => 'Retirer';

  @override
  String peopleRemoveConfirm(String name) {
    return 'Retirer $name ?';
  }

  @override
  String get peopleCancelInvite => 'Annuler l\'invitation';

  @override
  String peopleInviteUntil(String when) {
    return 'Jusqu\'à $when';
  }

  @override
  String get peopleInviteAdd => 'Inviter';

  @override
  String get peopleInviteName => 'Son nom';

  @override
  String get peopleInviteNumber => 'Son numéro de mobile';

  @override
  String get peopleInviteEmail => 'Son adresse e-mail';

  @override
  String get peopleNext => 'Suivant';

  @override
  String get peopleInviteSend => 'Envoyer l\'invitation';

  @override
  String get peopleInviteBadName => 'Saisissez un nom';

  @override
  String get peopleInviteMember => 'Déjà dans cette maison';

  @override
  String get peopleInviteTooMany => 'Trop d\'invitations aujourd\'hui';

  @override
  String get peopleInviteSendDown =>
      'Impossible d\'envoyer l\'invitation pour l\'instant';

  @override
  String get peopleSignedOut => 'Déconnecté. Reconnectez-vous';

  @override
  String get peopleWaitMoment => 'Un instant';

  @override
  String get peopleLinksList => 'Liens';

  @override
  String get peopleLinkNew => 'Nouveau lien';

  @override
  String get peopleLinkGate => 'Quel portail ?';

  @override
  String get peopleLinkGateNoName => 'Portail';

  @override
  String get peopleLinkLabel => 'Libellé';

  @override
  String get peopleLinkBadLabel => 'Lettres, chiffres et espaces';

  @override
  String get peopleLinkDays => 'Jours';

  @override
  String get peopleLinkPresses => 'Appuis';

  @override
  String get peopleLinkMake => 'Créer le lien';

  @override
  String get peopleLinkAnyone =>
      'Toute personne ayant ce lien peut ouvrir le portail';

  @override
  String get peopleLinkSendBy =>
      'Envoyez-le par WhatsApp ou SMS, pas par e-mail';

  @override
  String get peopleLinkShare => 'Partager';

  @override
  String get peopleLinkEnded => 'Terminé';

  @override
  String get peopleLinkRevoke => 'Révoquer';

  @override
  String get peopleLinkNotPeopleGate => 'Ce portail n\'est pas ouvert à People';

  @override
  String get peopleLinkOffline => 'Le hub est injoignable';

  @override
  String get peopleLinkTooManyLive => 'Trop de liens actifs';

  @override
  String get peopleLinkTooMany => 'Trop de liens cette heure-ci';

  @override
  String peopleLinkPressesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appuis restants',
      one: '1 appui restant',
    );
    return '$_temp0';
  }

  @override
  String peopleLinkRevokeConfirm(String label) {
    return 'Révoquer $label ?';
  }

  @override
  String get peopleLinkCopied => 'Lien copié';

  @override
  String peopleLinkUntil(String when) {
    return 'Jusqu\'à $when';
  }

  @override
  String get peopleTryLater => 'Réessayez plus tard';

  @override
  String alertGateOpenedViaPeople(String name) {
    return '🚪 $name ouvert via People';
  }

  @override
  String alertPeopleCapReached(String name) {
    return '🚪 $name : limite People atteinte';
  }

  @override
  String alertPeopleDigestPresses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aujourd\'hui : $count appuis via People',
      one: 'Aujourd\'hui : 1 appui via People',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestCapHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aujourd\'hui : limite People atteinte $count fois',
      one: 'Aujourd\'hui : limite People atteinte une fois',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestStateAnswers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aujourd\'hui : état du portail demandé $count fois',
      one: 'Aujourd\'hui : état du portail demandé une fois',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleOwnerMove(String masked, DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Transfert de propriété à $masked le $dateString';
  }

  @override
  String alertPeopleOwnerMoveSoon(String masked) {
    return 'Transfert de propriété à $masked';
  }

  @override
  String alertPeopleOwnerPhone(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Nouveau téléphone du propriétaire le $dateString';
  }

  @override
  String get alertPeopleMoveCancelled => 'Transfert de propriété annulé';

  @override
  String get peopleMoveTitle => 'Transfert de propriété';

  @override
  String get peopleMoveCancel => 'Annuler le transfert';

  @override
  String get peopleMoveCancelConfirm => 'Annuler ce transfert ?';

  @override
  String get peopleMoveKeep => 'Conserver';

  @override
  String get peopleMoveCancelled => 'Annulé';

  @override
  String get peopleMoveNothing => 'Rien à annuler';

  @override
  String get peopleMoveNotPhone => 'Pas un téléphone de cette maison';

  @override
  String get peopleLimits => 'Limites';

  @override
  String peopleLimitsChip(int hour, int day) {
    return '$hour/h · $day/jour';
  }

  @override
  String get peopleLimitsSaved => 'Enregistré';

  @override
  String get peopleLimitsNotSaved => 'Non enregistré';

  @override
  String get peopleLimitsSent => 'Envoyé';

  @override
  String get gateHistoryPeople => 'People';

  @override
  String gateHistoryNamePeople(String name) {
    return '$name · People';
  }

  @override
  String gateHistoryToday(int count) {
    return '$count aujourd\'hui';
  }

  @override
  String get peopleBrokerAddLogin =>
      'Votre hub laisse entrer n\'importe qui. Ajoutez un utilisateur et un mot de passe sur le hub, puis saisissez-les ici.';

  @override
  String get peopleBrokerAddLoginSmlight =>
      'SMLIGHT : Settings › MQTT › MQTT User Settings, puis Save';

  @override
  String get peopleBrokerPassword => 'Mot de passe';

  @override
  String get peopleBrokerAnonOff =>
      'Désactivez maintenant Allow Anonymous sur votre hub.';

  @override
  String get peopleBrokerAnonOffSmlight =>
      'SMLIGHT : Settings › MQTT › Mosquitto MQTT Broker';

  @override
  String get peopleBrokerCheckAgain => 'Vérifier à nouveau';

  @override
  String get peopleBrokerOneMoment => 'Un instant…';

  @override
  String get peopleBrokerNotChecked =>
      'Votre hub ne vérifie pas encore les mots de passe. Enregistrez d\'abord l\'utilisateur sur le hub.';

  @override
  String get peopleBrokerLoginRefused => 'Cet identifiant n\'a pas fonctionné.';

  @override
  String get peopleZ2mUnreached => 'Impossible de joindre Zigbee2MQTT.';

  @override
  String get peopleZ2mRefused => 'Zigbee2MQTT n\'a pas accepté l\'identifiant.';

  @override
  String get peopleZ2mNotKept =>
      'Zigbee2MQTT n\'a pas gardé l\'identifiant. Saisissez-le dans Zigbee2MQTT › Settings › MQTT.';

  @override
  String get peopleZ2mNotBack =>
      'Zigbee2MQTT n\'est pas revenu. Dans Zigbee2MQTT › Settings › MQTT, vérifiez l\'utilisateur.';

  @override
  String get peopleBrokerStillOpen => 'Laisse toujours entrer n\'importe qui.';

  @override
  String get joinHomeUpdateLogin => 'Mettre à jour l\'identifiant';

  @override
  String get peopleHomeOffline => 'La maison est hors ligne.';

  @override
  String get peopleHomeNoGateReady =>
      'Aucun portail n\'est encore prêt. Demandez au propriétaire de la maison.';

  @override
  String get peopleNoGateShareable =>
      'Aucun portail ne peut encore être partagé.';

  @override
  String peopleNoGateSetUp(String gate) {
    return 'Aucun portail ne peut encore être partagé. Configurez $gate.';
  }

  @override
  String remoteAlready(String remote, String add) {
    return 'Cette maison a déjà le contrôle à distance. Sur un téléphone qui l\'a : $remote → $add.';
  }

  @override
  String get remoteStartOver => 'Recommencer';

  @override
  String get remoteStartOverAsk =>
      'Les autres téléphones perdent le contrôle à distance. People se désactive.';

  @override
  String get networkMapTitle => 'Carte du réseau';

  @override
  String get networkMapReading => 'Lecture de votre réseau Zigbee';

  @override
  String get networkMapReadingHint => 'Cela peut prendre quelques minutes.';

  @override
  String get networkMapFailed => 'Impossible de lire le réseau. Réessayez.';

  @override
  String get networkMapAway => 'Ouvrez ceci chez vous pour lire le réseau.';

  @override
  String networkMapDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils',
      one: '1 appareil',
    );
    return '$_temp0';
  }

  @override
  String get networkMapHub => 'Hub';

  @override
  String get networkMapThrough => 'Connecté via';

  @override
  String get networkMapSignal => 'Signal';

  @override
  String get networkMapLastSeen => 'Vu pour la dernière fois';

  @override
  String get networkMapWeak => 'Signal faible';

  @override
  String get networkMapNoReply => 'N\'a pas répondu';

  @override
  String get networkMapNotSeen => 'Non vu lors de cette lecture';

  @override
  String get networkMapNoPath => 'Aucun chemin vers le hub';

  @override
  String get networkMapShare => 'Partager l\'image';

  @override
  String get networkMapShareTitle => 'Mon réseau Zigbee';

  @override
  String networkMapShareDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'appareils',
      one: 'appareil',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareRouters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'routeurs',
      one: 'routeur',
    );
    return '$_temp0';
  }

  @override
  String networkMapShareWeak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'liens faibles',
      one: 'lien faible',
    );
    return '$_temp0';
  }

  @override
  String get networkMapDemo => 'Démo';

  @override
  String networkMapShareText(String link) {
    return 'Mon réseau Zigbee, réalisé avec ZigDash $link';
  }

  @override
  String get networkMapShareFailed => 'Impossible de partager l\'image.';

  @override
  String get networkMapStarAsk =>
      'Vous aimez ZigDash ? Donnez-lui une étoile sur GitHub.';

  @override
  String get networkMapStar => 'Étoile';

  @override
  String get networkMapRouter => 'Routeur';

  @override
  String get networkMapDevice => 'Appareil';

  @override
  String get proRestoreNoneIos =>
      'Aucun achat de ZigDash Pro trouvé pour cet identifiant Apple.';

  @override
  String get proRestoreFailedIos =>
      'Impossible de joindre l\'App Store. Réessayez dans un instant.';

  @override
  String get panelToggleNoState => '(aucun état)';

  @override
  String get panelToggleError => 'err';

  @override
  String get diagResolveLocalNameIos =>
      'Votre téléphone n\'a pas trouvé ce nom. Vérifiez son orthographe ou saisissez plutôt l\'adresse IP (Home Assistant l\'affiche dans Paramètres › Système › Réseau).';

  @override
  String get reminderNoPermissionIos =>
      'Les notifications de ZigDash sont désactivées, il n\'y aura donc pas de rappel. Vous pouvez les activer dans Réglages › ZigDash › Notifications.';

  @override
  String get setupLocalNetworkIos =>
      'ZigDash a besoin de l\'accès au réseau local pour trouver votre hub. Si vous avez refusé, autorisez-le dans Réglages › Confidentialité et sécurité › Réseau local.';

  @override
  String setupAddressNotResolvedHaIos(String host, String button) {
    return '$host est introuvable depuis ce téléphone. Touchez $button ci-dessus et utilisez l\'adresse avec laquelle vous ouvrez Home Assistant dans le navigateur, ou saisissez ici son adresse IP. Home Assistant l\'affiche dans Paramètres › Système › Réseau.';
  }

  @override
  String setupAddressNotResolvedIos(String host) {
    return 'Impossible de résoudre $host. Vérifiez le nom ou essayez l\'adresse IP. Home Assistant l\'affiche dans Paramètres › Système › Réseau.';
  }

  @override
  String get tipNumberAddressBodyIos =>
      'Si le nom ne fonctionne pas, essayez l\'adresse en chiffres du hub, par exemple 192.168.1.20.';

  @override
  String get wallFullscreenSubtitleIos =>
      'Masque aussi la barre d\'état ; l\'indicateur d\'accueil s\'atténue.';

  @override
  String get kioskPinForgotBodyIos =>
      'Un code PIN oublié ne peut être réinitialisé qu\'en supprimant puis en réinstallant ZigDash, ce qui supprime cette maison sauf si vous avez une sauvegarde. Exportez-en une avant de définir un code.';

  @override
  String get kioskGuidedAccessTitle =>
      'Verrouiller sur ZigDash avec l\'Accès guidé';

  @override
  String get kioskGuidedAccess =>
      'iOS garde ZigDash à l\'écran jusqu\'à la fin de l\'Accès guidé : activez-le dans Réglages › Accessibilité › Accès guidé, puis appuyez trois fois sur le bouton latéral dans ZigDash.';

  @override
  String get proFreeBodyIos =>
      'La configuration, les tableaux de bord, le contrôle de chaque appareil, trois automatisations par domicile et la tablette murale elle-même restent gratuits. Rien de ce que vous utilisez aujourd\'hui ne sera verrouillé.';

  @override
  String get proOnceIos =>
      'Un seul paiement, sans abonnement. Acheté sur un autre iPhone ou iPad avec le même compte Apple ? Il se débloque automatiquement, ou touchez Restaurer l\'achat.';

  @override
  String get engineIntroTitle =>
      'Les automatisations tournent sur le hub, pas sur le téléphone';

  @override
  String get engineIntroBody =>
      'ZigDash place ZigDash Engine dans Zigbee2MQTT sur votre hub. Il surveille vos appareils et exécute vos règles : une lumière s\'allume quand la porte s\'ouvre, même téléphone éteint et sans internet.';

  @override
  String get engineIntroNothingByHand =>
      'Rien à installer à la main. ZigDash s\'en charge par le réseau de la maison.';

  @override
  String engineIntroVersion(Object version) {
    return 'Votre Zigbee2MQTT est en version $version.';
  }

  @override
  String get engineIntroRemove =>
      'Vous pouvez le retirer à tout moment depuis cet écran.';

  @override
  String get proPendingIos =>
      'Votre achat est en attente d\'approbation. Pro se débloque dès qu\'il est validé.';

  @override
  String get proPlayCantSellIos =>
      'L\'App Store ne peut pas vendre Pro sur cet appareil pour le moment.';

  @override
  String get proPlayUnreachableIos => 'Impossible de joindre l\'App Store.';

  @override
  String get plusTitle => 'ZigDash Plus';

  @override
  String get plusBadge => 'Plus';

  @override
  String get plusIntro =>
      'ZigDash est gratuit et open source, développé par une seule personne. Plus fait vivre l\'app et ses serveurs.';

  @override
  String get plusGetRemote =>
      'Contrôle à distance de partout, via le relais ZigDash';

  @override
  String get plusGetChat => 'Chat';

  @override
  String plusMonthPrice(String price) {
    return '$price par mois';
  }

  @override
  String plusYearPrice(String price) {
    return '$price par an';
  }

  @override
  String plusTrialThenMonth(int days, String price) {
    return '$days jours gratuits, puis $price par mois';
  }

  @override
  String plusTrialThenYear(int days, String price) {
    return '$days jours gratuits, puis $price par an';
  }

  @override
  String get plusRenews => 'Se renouvelle jusqu\'à ce que vous annuliez.';

  @override
  String get plusManage => 'Gérer dans Google Play';

  @override
  String get plusAfterChange =>
      'Après un changement dans Google Play, ouvrez ZigDash une fois.';

  @override
  String get plusOwner => 'Vous avez tout, pour de bon.';

  @override
  String get plusOn => 'ZigDash Plus est actif.';

  @override
  String get plusAbout => 'Contrôle à distance, historique plus long et plus';

  @override
  String get plusPending =>
      'Votre paiement est en attente dans Google Play. Plus s\'active dès qu\'il est validé.';

  @override
  String get plusCantSell =>
      'Google Play ne peut pas vendre Plus sur ce téléphone pour le moment.';

  @override
  String get plusTrialKeep => 'Garder avec Plus';

  @override
  String plusEnded(String date) {
    return 'Votre abonnement est terminé. Tout est conservé jusqu\'au $date.';
  }

  @override
  String get plusEndedNoDate =>
      'Votre abonnement est terminé. Tout est conservé pour l\'instant.';

  @override
  String get plusGet => 'Obtenir Plus';

  @override
  String get plusSee => 'Voir Plus';

  @override
  String get plusPaymentFailed => 'Votre paiement n\'a pas abouti.';

  @override
  String get plusFixInPlay => 'Corriger dans Google Play';

  @override
  String get peoplePlanEnded =>
      'L\'abonnement de cette maison est terminé. Prévenez le propriétaire.';

  @override
  String get plusHomeBack => 'Cette maison est de nouveau active.';

  @override
  String get plusHomeTaken => 'Votre Plus sert déjà une autre maison.';

  @override
  String get plusHomeFailed =>
      'Impossible de réactiver cette maison. Réessayez plus tard.';

  @override
  String get plusHistoryLocked =>
      'L\'historique plus long fait partie de ZigDash Plus.';

  @override
  String get plusWallNote =>
      'Les relevés sur l\'horloge, le réveil au mouvement, l\'horaire de nuit et les alarmes font partie de ZigDash Plus.';

  @override
  String get plusAutoCeilingBody =>
      'ZigDash est gratuit et open source, développé par une seule personne. Plus apporte des automatisations illimitées, l\'historique sur 7 et 30 jours et les extras de la tablette murale. Vos automatisations continuent de fonctionner quel que soit votre choix.';

  @override
  String get plusRemoteNeeds => 'Le contrôle à distance fait partie de Plus.';

  @override
  String get plusChatRowNo => 'Inclus dans ZigDash Plus';

  @override
  String get plusStepNeeded => 'Au mois ou à l\'année';

  @override
  String get plusWayRelayBody =>
      'Par le relais chiffré de ZigDash. Pas de VPN, rien à ouvrir sur votre routeur. Inclus dans Plus.';

  @override
  String get plusRemoteSettingsSubtitle =>
      'Commandez ce domicile de partout, avec Plus';

  @override
  String get plusSetUp => 'Configurer avec Plus';

  @override
  String plusFounderEndsOn(String date) {
    return 'Votre pass fondateur se termine le $date. Avec ZigDash Plus, vous gardez le contrôle à distance et Chat, sans rien reconfigurer.';
  }

  @override
  String plusFounderEnded(String date) {
    return 'Votre pass fondateur s\'est terminé le $date. ZigDash Plus rétablit le contrôle à distance et Chat, sans rien reconfigurer.';
  }

  @override
  String get plusFounderEndedNoDate =>
      'Votre pass fondateur est terminé. ZigDash Plus rétablit le contrôle à distance et Chat, sans rien reconfigurer.';

  @override
  String get plusUseTitle => 'Utiliser votre achat Plus pour cette maison ?';

  @override
  String get plusUseBody =>
      'Le contrôle à distance et Chat de cette maison passent sur votre achat Plus : les mêmes téléphones et liens Chat, rien à reconfigurer. Un achat couvre une maison.';

  @override
  String get plusUse => 'Utiliser Plus pour cette maison';

  @override
  String get plusTrialStartedTitle => 'Votre essai est activé pour 14 jours';

  @override
  String get plusTrialEndingTitle => 'Votre essai se termine dans 2 jours';

  @override
  String get plusTrialAfterEnd =>
      'Ensuite, tout ce que vous avez configuré reste ; les vues semaine et mois et les nouvelles automatisations au-delà de trois demandent Plus.';

  @override
  String get plusChatFailPurchase =>
      'Google Play ne confirme aucun achat de ZigDash Plus pour cette maison.';

  @override
  String get plusTerms => 'Conditions d\'utilisation';

  @override
  String get alertKindCo => 'Monoxyde de carbone';

  @override
  String get alertKindLimit => 'Seuil de mesure';

  @override
  String alertCo(Object name) {
    return '⚠️ Monoxyde de carbone — $name';
  }

  @override
  String alertCoValue(Object name, Object value) {
    return '⚠️ Monoxyde de carbone — $name, $value ppm';
  }

  @override
  String alertCoCleared(Object name) {
    return '✅ Plus de monoxyde de carbone sur $name';
  }

  @override
  String alertLimitAbove(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📈 $name — $reading $value (au-dessus de $limit)';
  }

  @override
  String alertLimitBelow(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📉 $name — $reading $value (en dessous de $limit)';
  }

  @override
  String alertLimitRuleAbove(Object reading, Object limit) {
    return '$reading au-dessus de $limit';
  }

  @override
  String alertLimitRuleBelow(Object reading, Object limit) {
    return '$reading en dessous de $limit';
  }

  @override
  String get alertsReading => 'Mesure';

  @override
  String get alertsLimitAbove => 'Au-dessus';

  @override
  String get alertsLimitBelow => 'En dessous';

  @override
  String get alertsLimitValue => 'Seuil';

  @override
  String get alertsNeedHome =>
      'Connectez-vous à la maison pour modifier les alertes.';

  @override
  String get alertsHubNeedsUpdate =>
      'Mettez à jour ZigDash Engine sur votre hub pour utiliser les alertes CO et de seuil.';

  @override
  String get alertsUpdateHub => 'Mettre à jour le hub';

  @override
  String get alertsNodeRedRunning =>
      'Les alertes tournent encore dans Node-RED. Arrêtez l\'onglet ZigDash alerts dans Node-RED pour laisser ZigDash Engine prendre le relais.';

  @override
  String get alertsHubNotReady =>
      'Configurez ZigDash Engine sur votre hub pour utiliser les alertes CO et de seuil.';

  @override
  String get deviceCoDetected => 'CO détecté';

  @override
  String get readingTemperature => 'Température';

  @override
  String get readingHumidity => 'Humidité';

  @override
  String get readingFormaldehyde => 'Formaldéhyde';

  @override
  String get readingPower => 'Puissance';

  @override
  String get readingEnergy => 'Énergie';

  @override
  String get readingPressure => 'Pression';

  @override
  String get readingLight => 'Luminosité';

  @override
  String get readingVoltage => 'Tension';

  @override
  String get readingCurrent => 'Courant';

  @override
  String get readingSoilMoisture => 'Humidité du sol';

  @override
  String get readingAirQuality => 'Qualité de l\'air';

  @override
  String get engineUpdateTitle => 'Mettre à jour ZigDash Engine';

  @override
  String get engineUpdateButton => 'Mettre à jour';

  @override
  String get remoteStepEngineUpdate => 'Mettre à jour l\'Engine';

  @override
  String get remoteNeedsBroker =>
      'Ici, le contrôle à distance a besoin de votre broker MQTT';

  @override
  String get alertsNeedBroker => 'Les alertes ont besoin de votre broker MQTT';

  @override
  String get historyNeedsBroker =>
      'L\'historique a besoin de votre broker MQTT';

  @override
  String get remoteHubNotReached =>
      'Hub injoignable. Touchez Reconnecter le hub.';

  @override
  String get remoteOnAtHome => 'Activez le contrôle à distance à la maison';

  @override
  String get remoteOffHubLater => 'Le hub s\'arrêtera de lui-même';

  @override
  String get historyLoadFailed => 'Impossible de charger l\'historique';

  @override
  String get historyHubNotReached => 'Hub injoignable. Réessayez.';

  @override
  String get historyAway =>
      'L\'historique s\'affiche quand vous êtes à la maison';

  @override
  String get weatherTitle => 'Météo';

  @override
  String get weatherSource => 'MET Norway';

  @override
  String weatherSourceTown(String town) {
    return '$town · MET Norway';
  }

  @override
  String get weatherTownWhy => 'Envoyée à MET Norway pour obtenir la météo.';

  @override
  String get weatherClear => 'Dégagé';

  @override
  String get weatherPartlyCloudy => 'Partiellement nuageux';

  @override
  String get weatherCloudy => 'Nuageux';

  @override
  String get weatherFog => 'Brouillard';

  @override
  String get weatherRain => 'Pluie';

  @override
  String get weatherSnow => 'Neige';

  @override
  String get weatherSleet => 'Neige fondue';

  @override
  String get weatherThunder => 'Orage';

  @override
  String weatherHumidity(String value) {
    return 'Humidité $value';
  }

  @override
  String weatherTomorrow(String value) {
    return 'Demain $value';
  }

  @override
  String weatherA11yTown(String town) {
    return 'Météo à $town';
  }

  @override
  String weatherA11y(String town, String details) {
    return 'Météo à $town : $details';
  }

  @override
  String weatherA11yDegrees(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n degrés',
      one: '1 degré',
      zero: '0 degré',
    );
    return '$_temp0';
  }

  @override
  String weatherA11yHumidity(int n) {
    return 'humidité $n pour cent';
  }

  @override
  String weatherA11yTomorrow(int n) {
    return 'demain $n';
  }
}
