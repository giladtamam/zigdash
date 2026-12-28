import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_cs.dart';
import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_he.dart';
import 'app_localizations_it.dart';
import 'app_localizations_nb.dart';
import 'app_localizations_nl.dart';
import 'app_localizations_pl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_sv.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('cs'),
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('he'),
    Locale('it'),
    Locale('nb'),
    Locale('nl'),
    Locale('pl'),
    Locale('pt'),
    Locale('ru'),
    Locale('sv'),
  ];

  /// No description provided for @reliabilityLastKnown.
  ///
  /// In en, this message translates to:
  /// **'Last known'**
  String get reliabilityLastKnown;

  /// No description provided for @reliabilityControlsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Controls unavailable'**
  String get reliabilityControlsUnavailable;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'ZigDash'**
  String get appTitle;

  /// No description provided for @onboardingDemo.
  ///
  /// In en, this message translates to:
  /// **'Try demo'**
  String get onboardingDemo;

  /// No description provided for @navBrokers.
  ///
  /// In en, this message translates to:
  /// **'Brokers'**
  String get navBrokers;

  /// No description provided for @navDashboards.
  ///
  /// In en, this message translates to:
  /// **'Dashboards'**
  String get navDashboards;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @settingsDynamicColor.
  ///
  /// In en, this message translates to:
  /// **'Use Material You colors'**
  String get settingsDynamicColor;

  /// No description provided for @settingsDynamicColorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Android 12+; otherwise uses the app color'**
  String get settingsDynamicColorSubtitle;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageHebrew.
  ///
  /// In en, this message translates to:
  /// **'עברית'**
  String get languageHebrew;

  /// No description provided for @connectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Homes'**
  String get connectionsTitle;

  /// No description provided for @connLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load: {error}'**
  String connLoadFailed(Object error);

  /// No description provided for @connAddBroker.
  ///
  /// In en, this message translates to:
  /// **'Add broker'**
  String get connAddBroker;

  /// No description provided for @connEmpty.
  ///
  /// In en, this message translates to:
  /// **'No connections yet.\nTap \"Add broker\" to point ZigDash at your MQTT server.'**
  String get connEmpty;

  /// No description provided for @connNew.
  ///
  /// In en, this message translates to:
  /// **'New connection'**
  String get connNew;

  /// No description provided for @connEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit connection'**
  String get connEdit;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get fieldRequired;

  /// No description provided for @connName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get connName;

  /// No description provided for @connNameHint.
  ///
  /// In en, this message translates to:
  /// **'Home broker'**
  String get connNameHint;

  /// No description provided for @connHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get connHost;

  /// No description provided for @connHostHint.
  ///
  /// In en, this message translates to:
  /// **'192.168.1.10'**
  String get connHostHint;

  /// No description provided for @connLocalHost.
  ///
  /// In en, this message translates to:
  /// **'Local host'**
  String get connLocalHost;

  /// No description provided for @connFindBrokers.
  ///
  /// In en, this message translates to:
  /// **'Find brokers'**
  String get connFindBrokers;

  /// No description provided for @connHowToFind.
  ///
  /// In en, this message translates to:
  /// **'How do I find this?'**
  String get connHowToFind;

  /// No description provided for @connRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get connRescan;

  /// No description provided for @connBrokerNeedsLogin.
  ///
  /// In en, this message translates to:
  /// **'Needs login'**
  String get connBrokerNeedsLogin;

  /// No description provided for @connFindBrokersScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning {subnet}…'**
  String connFindBrokersScanning(Object subnet);

  /// No description provided for @connFindBrokersFound.
  ///
  /// In en, this message translates to:
  /// **'{count} broker(s) found — tap to use'**
  String connFindBrokersFound(int count);

  /// No description provided for @connFindBrokersNone.
  ///
  /// In en, this message translates to:
  /// **'No brokers found on your Wi-Fi.'**
  String get connFindBrokersNone;

  /// No description provided for @connFindBrokersNoIp.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read your Wi-Fi address. Make sure Wi-Fi is on and try again.'**
  String get connFindBrokersNoIp;

  /// No description provided for @connHelpTitle.
  ///
  /// In en, this message translates to:
  /// **'Finding your broker IP'**
  String get connHelpTitle;

  /// No description provided for @connHelpDockerTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT in Docker'**
  String get connHelpDockerTitle;

  /// No description provided for @connHelpDockerBody.
  ///
  /// In en, this message translates to:
  /// **'The broker IP is the LAN address of the machine running Docker (your NAS, Raspberry Pi, etc.). Find it in your router\'s device list, or run \'hostname -I\' / \'ip addr\' on that machine. Port is usually 1883 (Mosquitto). Use the host\'s LAN IP — not 127.0.0.1 — even if Mosquitto runs in its own container.'**
  String get connHelpDockerBody;

  /// No description provided for @connHelpSmhubTitle.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT SMHUB'**
  String get connHelpSmhubTitle;

  /// No description provided for @connHelpSmhubBody.
  ///
  /// In en, this message translates to:
  /// **'The broker IP is the hub\'s IP address. Open the hub\'s web page (smhub.local): on the Dashboard, the Network box shows it next to IPv4. Your router\'s app also lists the hub as SMHUB. Port is 1883, with no username/password by default.'**
  String get connHelpSmhubBody;

  /// No description provided for @connHelpZhaTitle.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant ZHA'**
  String get connHelpZhaTitle;

  /// No description provided for @connHelpZhaBody.
  ///
  /// In en, this message translates to:
  /// **'ZHA has no MQTT broker — it talks to Home Assistant directly, so ZigDash can\'t connect to it. To use ZigDash, switch to Zigbee2MQTT (available as a Home Assistant app or a Docker container), which runs with an MQTT broker such as Mosquitto.'**
  String get connHelpZhaBody;

  /// No description provided for @connHelpSameNetwork.
  ///
  /// In en, this message translates to:
  /// **'Your phone and the broker must be on the same Wi-Fi network (not a guest or isolated VLAN).'**
  String get connHelpSameNetwork;

  /// No description provided for @connRemoteHost.
  ///
  /// In en, this message translates to:
  /// **'Remote host (Tailscale)'**
  String get connRemoteHost;

  /// No description provided for @connRemoteHostHint.
  ///
  /// In en, this message translates to:
  /// **'Used when the local host can\'t be reached. Prefer the hub\'s Tailscale IP, e.g. 100.x.y.z'**
  String get connRemoteHostHint;

  /// No description provided for @connPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get connPort;

  /// No description provided for @connPortRange.
  ///
  /// In en, this message translates to:
  /// **'1–65535'**
  String get connPortRange;

  /// No description provided for @connUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get connUsername;

  /// No description provided for @connUsernameOptional.
  ///
  /// In en, this message translates to:
  /// **'Username (optional)'**
  String get connUsernameOptional;

  /// No description provided for @connPasswordOptional.
  ///
  /// In en, this message translates to:
  /// **'Password (optional)'**
  String get connPasswordOptional;

  /// No description provided for @connPasswordKeepHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to keep existing'**
  String get connPasswordKeepHint;

  /// No description provided for @connAutoConnect.
  ///
  /// In en, this message translates to:
  /// **'Auto-connect on app start'**
  String get connAutoConnect;

  /// No description provided for @advanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get advanced;

  /// No description provided for @connKeepAlive.
  ///
  /// In en, this message translates to:
  /// **'Keep-alive (seconds)'**
  String get connKeepAlive;

  /// No description provided for @connKeepAliveRange.
  ///
  /// In en, this message translates to:
  /// **'5–3600'**
  String get connKeepAliveRange;

  /// No description provided for @connProtocol.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get connProtocol;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @connDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete connection?'**
  String get connDeleteTitle;

  /// No description provided for @connDeleteContent.
  ///
  /// In en, this message translates to:
  /// **'Removes \"{name}\", its dashboards/panels, and its saved password.'**
  String connDeleteContent(Object name);

  /// No description provided for @statusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get statusDisconnected;

  /// No description provided for @statusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get statusConnecting;

  /// No description provided for @statusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get statusConnected;

  /// No description provided for @statusReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting'**
  String get statusReconnecting;

  /// No description provided for @statusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get statusError;

  /// No description provided for @statusConnectedRemote.
  ///
  /// In en, this message translates to:
  /// **'Connected · Remote'**
  String get statusConnectedRemote;

  /// No description provided for @dashPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Open a broker from the Brokers tab to see and manage its dashboards.'**
  String get dashPlaceholder;

  /// No description provided for @dashAddDashboard.
  ///
  /// In en, this message translates to:
  /// **'Add dashboard'**
  String get dashAddDashboard;

  /// No description provided for @dashEditDashboard.
  ///
  /// In en, this message translates to:
  /// **'Edit dashboard'**
  String get dashEditDashboard;

  /// No description provided for @dashAddPanel.
  ///
  /// In en, this message translates to:
  /// **'Add panel'**
  String get dashAddPanel;

  /// No description provided for @dashEmpty.
  ///
  /// In en, this message translates to:
  /// **'No dashboards yet.\nTap \"Add dashboard\" to create one for this broker.'**
  String get dashEmpty;

  /// No description provided for @dashLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {error}'**
  String dashLoadFailed(Object error);

  /// No description provided for @panelPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a panel'**
  String get panelPickerTitle;

  /// No description provided for @panelPickerSectionControl.
  ///
  /// In en, this message translates to:
  /// **'Control'**
  String get panelPickerSectionControl;

  /// No description provided for @panelPickerSectionState.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get panelPickerSectionState;

  /// No description provided for @panelPickerToggleTitle.
  ///
  /// In en, this message translates to:
  /// **'Toggle'**
  String get panelPickerToggleTitle;

  /// No description provided for @panelPickerToggleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'On/off switch for a device state'**
  String get panelPickerToggleSubtitle;

  /// No description provided for @panelPickerSliderBrightnessTitle.
  ///
  /// In en, this message translates to:
  /// **'Slider — Brightness'**
  String get panelPickerSliderBrightnessTitle;

  /// No description provided for @panelPickerSliderBrightnessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Light dimming (0–254, brightness:N)'**
  String get panelPickerSliderBrightnessSubtitle;

  /// No description provided for @panelPickerSliderPositionTitle.
  ///
  /// In en, this message translates to:
  /// **'Slider — Position'**
  String get panelPickerSliderPositionTitle;

  /// No description provided for @panelPickerSliderPositionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Cover / shutter (0–100, position:N)'**
  String get panelPickerSliderPositionSubtitle;

  /// No description provided for @panelPickerCoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get panelPickerCoverTitle;

  /// No description provided for @panelPickerCoverSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shutter/blind: OPEN·STOP·CLOSE + position slider'**
  String get panelPickerCoverSubtitle;

  /// No description provided for @panelPickerScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get panelPickerScheduleTitle;

  /// No description provided for @panelPickerScheduleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Daily open/close times, run on the hub (Node-RED)'**
  String get panelPickerScheduleSubtitle;

  /// No description provided for @panelPickerAutoCloseTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-close rule'**
  String get panelPickerAutoCloseTitle;

  /// No description provided for @panelPickerAutoCloseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Close a device automatically N seconds after it turns on, run on the hub (Node-RED)'**
  String get panelPickerAutoCloseSubtitle;

  /// No description provided for @panelPickerMultiStateTitle.
  ///
  /// In en, this message translates to:
  /// **'Multi-State'**
  String get panelPickerMultiStateTitle;

  /// No description provided for @panelPickerMultiStateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Segmented buttons for an enum (e.g. OPEN/STOP/CLOSE)'**
  String get panelPickerMultiStateSubtitle;

  /// No description provided for @panelPickerComboTitle.
  ///
  /// In en, this message translates to:
  /// **'Combo'**
  String get panelPickerComboTitle;

  /// No description provided for @panelPickerComboSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Dropdown selector for an enum'**
  String get panelPickerComboSubtitle;

  /// No description provided for @panelPickerRadioTitle.
  ///
  /// In en, this message translates to:
  /// **'Radio'**
  String get panelPickerRadioTitle;

  /// No description provided for @panelPickerRadioSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Radio-button list for an enum'**
  String get panelPickerRadioSubtitle;

  /// No description provided for @panelPickerButtonTitle.
  ///
  /// In en, this message translates to:
  /// **'Button'**
  String get panelPickerButtonTitle;

  /// No description provided for @panelPickerButtonSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Fire a one-shot command'**
  String get panelPickerButtonSubtitle;

  /// No description provided for @panelPickerTextInputTitle.
  ///
  /// In en, this message translates to:
  /// **'Text Input'**
  String get panelPickerTextInputTitle;

  /// No description provided for @panelPickerTextInputSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Publish a free-form value or JSON'**
  String get panelPickerTextInputSubtitle;

  /// No description provided for @panelPickerLedTitle.
  ///
  /// In en, this message translates to:
  /// **'LED'**
  String get panelPickerLedTitle;

  /// No description provided for @panelPickerLedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Colored indicator for a boolean state (contact, leak)'**
  String get panelPickerLedSubtitle;

  /// No description provided for @panelPickerNodeStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Node Status'**
  String get panelPickerNodeStatusTitle;

  /// No description provided for @panelPickerNodeStatusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Z2M device availability (online/offline)'**
  String get panelPickerNodeStatusSubtitle;

  /// No description provided for @panelPickerProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get panelPickerProgressTitle;

  /// No description provided for @panelPickerProgressSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Numeric bar for battery, link quality, etc.'**
  String get panelPickerProgressSubtitle;

  /// No description provided for @panelPickerTextLogTitle.
  ///
  /// In en, this message translates to:
  /// **'Text Log'**
  String get panelPickerTextLogTitle;

  /// No description provided for @panelPickerTextLogSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scrolling history of messages on a topic'**
  String get panelPickerTextLogSubtitle;

  /// No description provided for @dashExportMenu.
  ///
  /// In en, this message translates to:
  /// **'Export dashboards'**
  String get dashExportMenu;

  /// No description provided for @dashImportMenu.
  ///
  /// In en, this message translates to:
  /// **'Import dashboards'**
  String get dashImportMenu;

  /// No description provided for @dashExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export dashboards'**
  String get dashExportTitle;

  /// No description provided for @dashExportClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get dashExportClose;

  /// No description provided for @dashExportCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get dashExportCopy;

  /// No description provided for @dashExportCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get dashExportCopied;

  /// No description provided for @dashImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import dashboards'**
  String get dashImportTitle;

  /// No description provided for @dashImportHint.
  ///
  /// In en, this message translates to:
  /// **'Paste exported JSON here'**
  String get dashImportHint;

  /// No description provided for @dashImportButton.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get dashImportButton;

  /// No description provided for @dashImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'{count,plural, =1{Imported 1 dashboard} other{Imported {count} dashboards}}'**
  String dashImportSuccess(int count);

  /// No description provided for @dashImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String dashImportFailed(Object error);

  /// No description provided for @dashFormNew.
  ///
  /// In en, this message translates to:
  /// **'New dashboard'**
  String get dashFormNew;

  /// No description provided for @dashFormEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit dashboard'**
  String get dashFormEdit;

  /// No description provided for @dashFormName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get dashFormName;

  /// No description provided for @dashFormNameHint.
  ///
  /// In en, this message translates to:
  /// **'Office'**
  String get dashFormNameHint;

  /// No description provided for @dashFormTopicPrefix.
  ///
  /// In en, this message translates to:
  /// **'Topic prefix (optional)'**
  String get dashFormTopicPrefix;

  /// No description provided for @dashFormTopicPrefixHint.
  ///
  /// In en, this message translates to:
  /// **'zigbee2mqtt/living-room'**
  String get dashFormTopicPrefixHint;

  /// No description provided for @dashFormTopicPrefixHelper.
  ///
  /// In en, this message translates to:
  /// **'Prepended to every panel topic in this dashboard'**
  String get dashFormTopicPrefixHelper;

  /// No description provided for @dashFormColorSeed.
  ///
  /// In en, this message translates to:
  /// **'Color seed'**
  String get dashFormColorSeed;

  /// No description provided for @dashFormIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get dashFormIcon;

  /// No description provided for @dashFormLock.
  ///
  /// In en, this message translates to:
  /// **'Edit lock'**
  String get dashFormLock;

  /// No description provided for @dashFormLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hides Edit for this dashboard'**
  String get dashFormLockSubtitle;

  /// No description provided for @dashFormDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete dashboard'**
  String get dashFormDelete;

  /// No description provided for @dashDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this dashboard?'**
  String get dashDeleteTitle;

  /// No description provided for @dashDeleteContent.
  ///
  /// In en, this message translates to:
  /// **'All panels under it will also be removed.'**
  String get dashDeleteContent;

  /// No description provided for @dashDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get dashDeleteConfirm;

  /// No description provided for @panelFormNew.
  ///
  /// In en, this message translates to:
  /// **'New {type}'**
  String panelFormNew(Object type);

  /// No description provided for @panelFormEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit {type}'**
  String panelFormEdit(Object type);

  /// No description provided for @panelTypeButton.
  ///
  /// In en, this message translates to:
  /// **'Button'**
  String get panelTypeButton;

  /// No description provided for @panelTypeToggle.
  ///
  /// In en, this message translates to:
  /// **'Toggle'**
  String get panelTypeToggle;

  /// No description provided for @panelTypeSlider.
  ///
  /// In en, this message translates to:
  /// **'Slider'**
  String get panelTypeSlider;

  /// No description provided for @panelTypeLed.
  ///
  /// In en, this message translates to:
  /// **'LED'**
  String get panelTypeLed;

  /// No description provided for @panelTypeNodeStatus.
  ///
  /// In en, this message translates to:
  /// **'Node Status'**
  String get panelTypeNodeStatus;

  /// No description provided for @panelTypeProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get panelTypeProgress;

  /// No description provided for @panelTypeMultiState.
  ///
  /// In en, this message translates to:
  /// **'Multi-State'**
  String get panelTypeMultiState;

  /// No description provided for @panelTypeCombo.
  ///
  /// In en, this message translates to:
  /// **'Combo'**
  String get panelTypeCombo;

  /// No description provided for @panelTypeRadio.
  ///
  /// In en, this message translates to:
  /// **'Radio'**
  String get panelTypeRadio;

  /// No description provided for @panelTypeCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get panelTypeCover;

  /// No description provided for @panelTypeTextInput.
  ///
  /// In en, this message translates to:
  /// **'Text Input'**
  String get panelTypeTextInput;

  /// No description provided for @panelTypeTextLog.
  ///
  /// In en, this message translates to:
  /// **'Text Log'**
  String get panelTypeTextLog;

  /// No description provided for @panelTypeSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get panelTypeSchedule;

  /// No description provided for @panelTypeAutoClose.
  ///
  /// In en, this message translates to:
  /// **'Auto-close'**
  String get panelTypeAutoClose;

  /// No description provided for @panelTypeDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get panelTypeDevice;

  /// No description provided for @panelTypeReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get panelTypeReading;

  /// No description provided for @panelFormName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get panelFormName;

  /// No description provided for @panelFormDashboardPrefix.
  ///
  /// In en, this message translates to:
  /// **'Dashboard prefix: {prefix}/ (used unless overridden below)'**
  String panelFormDashboardPrefix(Object prefix);

  /// No description provided for @panelFormTopicPrefixOverride.
  ///
  /// In en, this message translates to:
  /// **'Topic prefix override (optional)'**
  String get panelFormTopicPrefixOverride;

  /// No description provided for @panelFormTopicPrefixOverrideHint.
  ///
  /// In en, this message translates to:
  /// **'zigbee2mqtt/shutter'**
  String get panelFormTopicPrefixOverrideHint;

  /// No description provided for @panelFormTopicPrefixOverrideHelper.
  ///
  /// In en, this message translates to:
  /// **'Use a different device on this dashboard. Blank = use dashboard prefix.'**
  String get panelFormTopicPrefixOverrideHelper;

  /// No description provided for @panelFormPublishTopic.
  ///
  /// In en, this message translates to:
  /// **'Publish topic (suffix)'**
  String get panelFormPublishTopic;

  /// No description provided for @panelFormPublishTopicHint.
  ///
  /// In en, this message translates to:
  /// **'set'**
  String get panelFormPublishTopicHint;

  /// No description provided for @panelFormPublishTopicHelper.
  ///
  /// In en, this message translates to:
  /// **'Appended to the effective prefix. Leave blank to publish at the prefix itself.'**
  String get panelFormPublishTopicHelper;

  /// No description provided for @panelFormTopicSuffix.
  ///
  /// In en, this message translates to:
  /// **'Topic (suffix)'**
  String get panelFormTopicSuffix;

  /// No description provided for @panelFormSubscribeTopic.
  ///
  /// In en, this message translates to:
  /// **'Subscribe topic (suffix, optional)'**
  String get panelFormSubscribeTopic;

  /// No description provided for @panelFormSubscribeTopicHelperReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Appended to the dashboard prefix. Blank = subscribe to the prefix itself (Z2M state).'**
  String get panelFormSubscribeTopicHelperReadOnly;

  /// No description provided for @panelFormSubscribeTopicHelper.
  ///
  /// In en, this message translates to:
  /// **'Blank = subscribe to the prefix itself (Z2M state). Same as Publish topic = use that.'**
  String get panelFormSubscribeTopicHelper;

  /// No description provided for @tileSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get tileSize;

  /// No description provided for @tileSizeSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get tileSizeSmall;

  /// No description provided for @tileSizeWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get tileSizeWide;

  /// No description provided for @tileSizeFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get tileSizeFull;

  /// No description provided for @panelFormQos.
  ///
  /// In en, this message translates to:
  /// **'QoS'**
  String get panelFormQos;

  /// No description provided for @panelFormQos0.
  ///
  /// In en, this message translates to:
  /// **'0 — at most once'**
  String get panelFormQos0;

  /// No description provided for @panelFormQos1.
  ///
  /// In en, this message translates to:
  /// **'1 — at least once'**
  String get panelFormQos1;

  /// No description provided for @panelFormQos2.
  ///
  /// In en, this message translates to:
  /// **'2 — exactly once'**
  String get panelFormQos2;

  /// No description provided for @panelFormRetain.
  ///
  /// In en, this message translates to:
  /// **'Retain'**
  String get panelFormRetain;

  /// No description provided for @panelToggleOnPayload.
  ///
  /// In en, this message translates to:
  /// **'On payload'**
  String get panelToggleOnPayload;

  /// No description provided for @panelToggleOffPayload.
  ///
  /// In en, this message translates to:
  /// **'Off payload'**
  String get panelToggleOffPayload;

  /// No description provided for @panelToggleJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelToggleJsonPath;

  /// No description provided for @panelToggleJsonPathHint.
  ///
  /// In en, this message translates to:
  /// **'state'**
  String get panelToggleJsonPathHint;

  /// No description provided for @panelToggleOnMatch.
  ///
  /// In en, this message translates to:
  /// **'On match'**
  String get panelToggleOnMatch;

  /// No description provided for @panelToggleOnMatchHelper.
  ///
  /// In en, this message translates to:
  /// **'Value at JSON path that means \"on\" (e.g. \"ON\")'**
  String get panelToggleOnMatchHelper;

  /// No description provided for @panelSliderMin.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get panelSliderMin;

  /// No description provided for @panelSliderMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get panelSliderMax;

  /// No description provided for @panelSliderStep.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get panelSliderStep;

  /// No description provided for @panelSliderTemplate.
  ///
  /// In en, this message translates to:
  /// **'Value template'**
  String get panelSliderTemplate;

  /// No description provided for @panelSliderTemplateHelper.
  ///
  /// In en, this message translates to:
  /// **'Use the word value as a placeholder — it is replaced with the slider value'**
  String get panelSliderTemplateHelper;

  /// No description provided for @panelSliderJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelSliderJsonPath;

  /// No description provided for @panelSliderJsonPathHint.
  ///
  /// In en, this message translates to:
  /// **'brightness'**
  String get panelSliderJsonPathHint;

  /// No description provided for @panelButtonPayload.
  ///
  /// In en, this message translates to:
  /// **'Payload'**
  String get panelButtonPayload;

  /// No description provided for @panelLedJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelLedJsonPath;

  /// No description provided for @panelLedJsonPathHint.
  ///
  /// In en, this message translates to:
  /// **'contact'**
  String get panelLedJsonPathHint;

  /// No description provided for @panelLedJsonPathHelper.
  ///
  /// In en, this message translates to:
  /// **'e.g. \"contact\", \"occupancy\", \"water_leak\"'**
  String get panelLedJsonPathHelper;

  /// No description provided for @panelLedOnMatch.
  ///
  /// In en, this message translates to:
  /// **'On match'**
  String get panelLedOnMatch;

  /// No description provided for @panelLedOnMatchHelper.
  ///
  /// In en, this message translates to:
  /// **'Value at JSON path that lights the LED (e.g. \"true\", \"ON\")'**
  String get panelLedOnMatchHelper;

  /// No description provided for @panelLedOnLabel.
  ///
  /// In en, this message translates to:
  /// **'On label (optional)'**
  String get panelLedOnLabel;

  /// No description provided for @panelLedOnLabelHint.
  ///
  /// In en, this message translates to:
  /// **'ON'**
  String get panelLedOnLabelHint;

  /// No description provided for @panelLedOffLabel.
  ///
  /// In en, this message translates to:
  /// **'Off label (optional)'**
  String get panelLedOffLabel;

  /// No description provided for @panelLedOffLabelHint.
  ///
  /// In en, this message translates to:
  /// **'OFF'**
  String get panelLedOffLabelHint;

  /// No description provided for @panelNodeOnlinePayload.
  ///
  /// In en, this message translates to:
  /// **'Online payload'**
  String get panelNodeOnlinePayload;

  /// No description provided for @panelNodeOnlinePayloadHelper.
  ///
  /// In en, this message translates to:
  /// **'Value that means \"online\" (Z2M default: \"online\")'**
  String get panelNodeOnlinePayloadHelper;

  /// No description provided for @panelNodeJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelNodeJsonPath;

  /// No description provided for @panelNodeJsonPathHelper.
  ///
  /// In en, this message translates to:
  /// **'Leave blank for Z2M default (raw \"online\"/\"offline\" string)'**
  String get panelNodeJsonPathHelper;

  /// No description provided for @panelProgressMin.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get panelProgressMin;

  /// No description provided for @panelProgressMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get panelProgressMax;

  /// No description provided for @panelProgressUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get panelProgressUnit;

  /// No description provided for @panelProgressUnitHint.
  ///
  /// In en, this message translates to:
  /// **'%'**
  String get panelProgressUnitHint;

  /// No description provided for @panelProgressJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelProgressJsonPath;

  /// No description provided for @panelProgressJsonPathHint.
  ///
  /// In en, this message translates to:
  /// **'battery'**
  String get panelProgressJsonPathHint;

  /// No description provided for @panelProgressJsonPathHelper.
  ///
  /// In en, this message translates to:
  /// **'e.g. \"battery\", \"linkquality\"'**
  String get panelProgressJsonPathHelper;

  /// No description provided for @panelOptionsJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelOptionsJsonPath;

  /// No description provided for @panelOptionsJsonPathHint.
  ///
  /// In en, this message translates to:
  /// **'state'**
  String get panelOptionsJsonPathHint;

  /// No description provided for @panelOptionsJsonPathHelper.
  ///
  /// In en, this message translates to:
  /// **'Field in the received payload that holds the current value'**
  String get panelOptionsJsonPathHelper;

  /// No description provided for @panelOptionsHeader.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get panelOptionsHeader;

  /// No description provided for @panelOptionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get panelOptionsLabel;

  /// No description provided for @panelOptionsPayload.
  ///
  /// In en, this message translates to:
  /// **'Payload'**
  String get panelOptionsPayload;

  /// No description provided for @panelOptionsMatch.
  ///
  /// In en, this message translates to:
  /// **'Match (current value)'**
  String get panelOptionsMatch;

  /// No description provided for @panelOptionsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add option'**
  String get panelOptionsAdd;

  /// No description provided for @panelCoverDescription.
  ///
  /// In en, this message translates to:
  /// **'OPEN / STOP / CLOSE buttons plus a row of position presets. Uses the standard Z2M cover payloads (state and position).'**
  String get panelCoverDescription;

  /// No description provided for @panelCoverPresets.
  ///
  /// In en, this message translates to:
  /// **'Position presets'**
  String get panelCoverPresets;

  /// No description provided for @panelCoverPresetsHint.
  ///
  /// In en, this message translates to:
  /// **'0, 25, 50, 100'**
  String get panelCoverPresetsHint;

  /// No description provided for @panelCoverPresetsHelper.
  ///
  /// In en, this message translates to:
  /// **'Comma-separated percentages (0–100). Blank = no preset row.'**
  String get panelCoverPresetsHelper;

  /// No description provided for @panelCoverShowSlider.
  ///
  /// In en, this message translates to:
  /// **'Show position slider'**
  String get panelCoverShowSlider;

  /// No description provided for @panelTextInputHint.
  ///
  /// In en, this message translates to:
  /// **'Hint (optional)'**
  String get panelTextInputHint;

  /// No description provided for @panelTextInputHintHint.
  ///
  /// In en, this message translates to:
  /// **'Type a value…'**
  String get panelTextInputHintHint;

  /// No description provided for @panelTextInputTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get panelTextInputTemplate;

  /// No description provided for @panelTextInputTemplateHelper.
  ///
  /// In en, this message translates to:
  /// **'Use the word value as a placeholder — it is replaced with the typed text. Default publishes the raw text.'**
  String get panelTextInputTemplateHelper;

  /// No description provided for @panelTextInputClearAfterSend.
  ///
  /// In en, this message translates to:
  /// **'Clear after send'**
  String get panelTextInputClearAfterSend;

  /// No description provided for @panelTextLogMaxLines.
  ///
  /// In en, this message translates to:
  /// **'Max lines'**
  String get panelTextLogMaxLines;

  /// No description provided for @panelTextLogMaxLinesHelper.
  ///
  /// In en, this message translates to:
  /// **'How many recent messages to keep'**
  String get panelTextLogMaxLinesHelper;

  /// No description provided for @panelTextLogJsonPath.
  ///
  /// In en, this message translates to:
  /// **'JSON path (optional)'**
  String get panelTextLogJsonPath;

  /// No description provided for @panelTextLogJsonPathHelper.
  ///
  /// In en, this message translates to:
  /// **'Log just this field instead of the whole payload'**
  String get panelTextLogJsonPathHelper;

  /// No description provided for @panelScheduleDescription.
  ///
  /// In en, this message translates to:
  /// **'Runs on the SMHUB via Node-RED — fires even when this phone is off. The Publish topic above is the shutter command target.'**
  String get panelScheduleDescription;

  /// No description provided for @panelScheduleOpenTime.
  ///
  /// In en, this message translates to:
  /// **'Open time'**
  String get panelScheduleOpenTime;

  /// No description provided for @panelScheduleCloseTime.
  ///
  /// In en, this message translates to:
  /// **'Close time'**
  String get panelScheduleCloseTime;

  /// No description provided for @panelScheduleOpenPayload.
  ///
  /// In en, this message translates to:
  /// **'Open payload'**
  String get panelScheduleOpenPayload;

  /// No description provided for @panelScheduleClosePayload.
  ///
  /// In en, this message translates to:
  /// **'Close payload'**
  String get panelScheduleClosePayload;

  /// No description provided for @panelScheduleEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get panelScheduleEnabled;

  /// No description provided for @panelScheduleSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Saved — not connected; schedule will sync when online.'**
  String get panelScheduleSavedOffline;

  /// No description provided for @panelAutoCloseDescription.
  ///
  /// In en, this message translates to:
  /// **'Runs on the SMHUB via Node-RED — fires even when this phone is off. The Publish topic above is the device\'s command target (e.g. door).'**
  String get panelAutoCloseDescription;

  /// No description provided for @panelAutoCloseTriggerPath.
  ///
  /// In en, this message translates to:
  /// **'Trigger JSON path'**
  String get panelAutoCloseTriggerPath;

  /// No description provided for @panelAutoCloseTriggerPathHelper.
  ///
  /// In en, this message translates to:
  /// **'Field in the device\'s state JSON to watch (default: state)'**
  String get panelAutoCloseTriggerPathHelper;

  /// No description provided for @panelAutoCloseTriggerValue.
  ///
  /// In en, this message translates to:
  /// **'Trigger value'**
  String get panelAutoCloseTriggerValue;

  /// No description provided for @panelAutoCloseTriggerValueHelper.
  ///
  /// In en, this message translates to:
  /// **'Fire the timer when the trigger field equals this value (default: ON)'**
  String get panelAutoCloseTriggerValueHelper;

  /// No description provided for @panelAutoCloseClosePayload.
  ///
  /// In en, this message translates to:
  /// **'Close payload'**
  String get panelAutoCloseClosePayload;

  /// No description provided for @panelAutoCloseDelaySeconds.
  ///
  /// In en, this message translates to:
  /// **'Delay (seconds)'**
  String get panelAutoCloseDelaySeconds;

  /// No description provided for @panelAutoCloseDelaySecondsHelper.
  ///
  /// In en, this message translates to:
  /// **'1-3600. Time to wait after the device turns on before publishing the close payload.'**
  String get panelAutoCloseDelaySecondsHelper;

  /// No description provided for @panelAutoCloseEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get panelAutoCloseEnabled;

  /// No description provided for @panelAutoCloseSavedOffline.
  ///
  /// In en, this message translates to:
  /// **'Saved — not connected; rule will sync when online.'**
  String get panelAutoCloseSavedOffline;

  /// No description provided for @panelTileEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit panel'**
  String get panelTileEdit;

  /// No description provided for @panelTileDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate panel'**
  String get panelTileDuplicate;

  /// No description provided for @panelTileMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get panelTileMoveUp;

  /// No description provided for @panelTileMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get panelTileMoveDown;

  /// No description provided for @panelTileDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete panel'**
  String get panelTileDelete;

  /// No description provided for @panelCoverOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get panelCoverOpen;

  /// No description provided for @panelCoverStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get panelCoverStop;

  /// No description provided for @panelCoverClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get panelCoverClose;

  /// No description provided for @panelStateOn.
  ///
  /// In en, this message translates to:
  /// **'ON'**
  String get panelStateOn;

  /// No description provided for @panelStateOff.
  ///
  /// In en, this message translates to:
  /// **'OFF'**
  String get panelStateOff;

  /// No description provided for @panelNodeStatusOnline.
  ///
  /// In en, this message translates to:
  /// **'online'**
  String get panelNodeStatusOnline;

  /// No description provided for @panelNodeStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'offline'**
  String get panelNodeStatusOffline;

  /// No description provided for @panelNodeStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get panelNodeStatusUnknown;

  /// No description provided for @panelNodeStatusError.
  ///
  /// In en, this message translates to:
  /// **'error'**
  String get panelNodeStatusError;

  /// No description provided for @panelMultiStateNoOptions.
  ///
  /// In en, this message translates to:
  /// **'No options configured'**
  String get panelMultiStateNoOptions;

  /// No description provided for @panelTextInputDefaultHint.
  ///
  /// In en, this message translates to:
  /// **'Type a value…'**
  String get panelTextInputDefaultHint;

  /// No description provided for @panelTextLogWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for messages…'**
  String get panelTextLogWaiting;

  /// No description provided for @panelScheduleOpensAt.
  ///
  /// In en, this message translates to:
  /// **'Opens {time}'**
  String panelScheduleOpensAt(Object time);

  /// No description provided for @panelScheduleClosesAt.
  ///
  /// In en, this message translates to:
  /// **'Closes {time}'**
  String panelScheduleClosesAt(Object time);

  /// No description provided for @panelScheduleOfflineWarning.
  ///
  /// In en, this message translates to:
  /// **'Scheduler offline — won\'t run'**
  String get panelScheduleOfflineWarning;

  /// No description provided for @panelScheduleDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get panelScheduleDisabled;

  /// No description provided for @panelScheduleNext.
  ///
  /// In en, this message translates to:
  /// **'Next: {action} at {at}'**
  String panelScheduleNext(Object action, Object at);

  /// No description provided for @panelScheduleActionOpen.
  ///
  /// In en, this message translates to:
  /// **'open'**
  String get panelScheduleActionOpen;

  /// No description provided for @panelScheduleActionClose.
  ///
  /// In en, this message translates to:
  /// **'close'**
  String get panelScheduleActionClose;

  /// No description provided for @panelAutoCloseIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get panelAutoCloseIdle;

  /// No description provided for @panelAutoCloseDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get panelAutoCloseDisabled;

  /// No description provided for @panelAutoCloseOffline.
  ///
  /// In en, this message translates to:
  /// **'Automation offline — rule won\'t run'**
  String get panelAutoCloseOffline;

  /// No description provided for @panelAutoCloseClosingIn.
  ///
  /// In en, this message translates to:
  /// **'Closing in {seconds}s'**
  String panelAutoCloseClosingIn(int seconds);

  /// No description provided for @panelAutoCloseClosingNow.
  ///
  /// In en, this message translates to:
  /// **'Closing now…'**
  String get panelAutoCloseClosingNow;

  /// No description provided for @panelGridEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tiles yet.\nTap Add tile to put your devices here.'**
  String get panelGridEmpty;

  /// No description provided for @panelsOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing last values'**
  String get panelsOffline;

  /// No description provided for @connectionConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connectionConnecting;

  /// No description provided for @connectionReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get connectionReconnecting;

  /// No description provided for @connectionShowingLastKnownValues.
  ///
  /// In en, this message translates to:
  /// **'Showing last known values'**
  String get connectionShowingLastKnownValues;

  /// No description provided for @connectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get connectionFailed;

  /// No description provided for @connectionAutomaticRetry.
  ///
  /// In en, this message translates to:
  /// **'Automatic retry will continue'**
  String get connectionAutomaticRetry;

  /// No description provided for @connectionReconnectNow.
  ///
  /// In en, this message translates to:
  /// **'Reconnect now'**
  String get connectionReconnectNow;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsHelp.
  ///
  /// In en, this message translates to:
  /// **'Help & Guide'**
  String get settingsHelp;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// No description provided for @settingsRateApp.
  ///
  /// In en, this message translates to:
  /// **'Rate ZigDash'**
  String get settingsRateApp;

  /// No description provided for @settingsRateAppSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enjoying it? A quick review helps others find it.'**
  String get settingsRateAppSubtitle;

  /// No description provided for @settingsFeatureRequest.
  ///
  /// In en, this message translates to:
  /// **'Request a feature'**
  String get settingsFeatureRequest;

  /// No description provided for @settingsFeatureRequestSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tell me what would make ZigDash better.'**
  String get settingsFeatureRequestSubtitle;

  /// No description provided for @featureRequestGithub.
  ///
  /// In en, this message translates to:
  /// **'On GitHub'**
  String get featureRequestGithub;

  /// No description provided for @featureRequestGithubSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Public: others can see it and vote for it.'**
  String get featureRequestGithubSubtitle;

  /// No description provided for @featureRequestEmail.
  ///
  /// In en, this message translates to:
  /// **'By email'**
  String get featureRequestEmail;

  /// No description provided for @featureRequestEmailSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Private, straight to the developer.'**
  String get featureRequestEmailSubtitle;

  /// No description provided for @featureRequestEmailSubject.
  ///
  /// In en, this message translates to:
  /// **'ZigDash feature request'**
  String get featureRequestEmailSubject;

  /// No description provided for @featureRequestEmailPrompt.
  ///
  /// In en, this message translates to:
  /// **'What would you like ZigDash to do, and why?'**
  String get featureRequestEmailPrompt;

  /// No description provided for @settingsReportProblem.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get settingsReportProblem;

  /// No description provided for @settingsReportProblemSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Something broken or confusing? Tell me.'**
  String get settingsReportProblemSubtitle;

  /// No description provided for @reportProblemEmailSubject.
  ///
  /// In en, this message translates to:
  /// **'ZigDash problem report'**
  String get reportProblemEmailSubject;

  /// No description provided for @reportProblemEmailPrompt.
  ///
  /// In en, this message translates to:
  /// **'What happened, and what did you expect?'**
  String get reportProblemEmailPrompt;

  /// No description provided for @settingsBuyCoffee.
  ///
  /// In en, this message translates to:
  /// **'Buy me a coffee'**
  String get settingsBuyCoffee;

  /// No description provided for @settingsBuyCoffeeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Free & open source — tips keep it brewing.'**
  String get settingsBuyCoffeeSubtitle;

  /// No description provided for @a11yBackupMenu.
  ///
  /// In en, this message translates to:
  /// **'Backup & restore'**
  String get a11yBackupMenu;

  /// No description provided for @a11ySelectColor.
  ///
  /// In en, this message translates to:
  /// **'Select color'**
  String get a11ySelectColor;

  /// No description provided for @a11ySelectIcon.
  ///
  /// In en, this message translates to:
  /// **'Select icon'**
  String get a11ySelectIcon;

  /// No description provided for @a11yDeleteOption.
  ///
  /// In en, this message translates to:
  /// **'Delete option'**
  String get a11yDeleteOption;

  /// No description provided for @a11yPanelOptions.
  ///
  /// In en, this message translates to:
  /// **'Panel options'**
  String get a11yPanelOptions;

  /// No description provided for @a11yMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get a11yMoreOptions;

  /// Screen-reader label for icon-only refresh buttons.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get a11yRefresh;

  /// No description provided for @a11yDeleteConnection.
  ///
  /// In en, this message translates to:
  /// **'Delete connection'**
  String get a11yDeleteConnection;

  /// No description provided for @controlNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected — change not sent'**
  String get controlNotConnected;

  /// No description provided for @discoverFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Add from a device…'**
  String get discoverFromDevice;

  /// No description provided for @discoverFromDeviceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-detect a Zigbee2MQTT device'**
  String get discoverFromDeviceSubtitle;

  /// No description provided for @discoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Add from device'**
  String get discoverTitle;

  /// No description provided for @discoverBaseTopic.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT base topic'**
  String get discoverBaseTopic;

  /// No description provided for @discoverScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning for devices…'**
  String get discoverScanning;

  /// No description provided for @discoverNone.
  ///
  /// In en, this message translates to:
  /// **'No devices found.'**
  String get discoverNone;

  /// No description provided for @discoverFailed.
  ///
  /// In en, this message translates to:
  /// **'No device list found. Check the base topic and that the broker is connected.'**
  String get discoverFailed;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @previewTitle.
  ///
  /// In en, this message translates to:
  /// **'Live preview'**
  String get previewTitle;

  /// No description provided for @previewWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a message on {topic}…'**
  String previewWaiting(Object topic);

  /// No description provided for @previewExtracted.
  ///
  /// In en, this message translates to:
  /// **'Extracted ({path}): {value}'**
  String previewExtracted(Object path, Object value);

  /// No description provided for @previewNoValue.
  ///
  /// In en, this message translates to:
  /// **'(no value at this path)'**
  String get previewNoValue;

  /// No description provided for @connErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection error'**
  String get connErrorTitle;

  /// No description provided for @connErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'No error details available.'**
  String get connErrorUnknown;

  /// No description provided for @connTestButton.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get connTestButton;

  /// No description provided for @connTestOk.
  ///
  /// In en, this message translates to:
  /// **'Connection successful'**
  String get connTestOk;

  /// No description provided for @connTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed: {error}'**
  String connTestFailed(Object error);

  /// No description provided for @devicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get devicesTitle;

  /// No description provided for @devicesAddButton.
  ///
  /// In en, this message translates to:
  /// **'Add device'**
  String get devicesAddButton;

  /// No description provided for @devicesPairingStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get devicesPairingStop;

  /// No description provided for @devicesNone.
  ///
  /// In en, this message translates to:
  /// **'No devices found.'**
  String get devicesNone;

  /// No description provided for @devicesListMissing.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT hasn\'t sent its device list. This can happen after the MQTT broker restarts.'**
  String get devicesListMissing;

  /// No description provided for @devicesRestartZ2m.
  ///
  /// In en, this message translates to:
  /// **'Restart Zigbee2MQTT'**
  String get devicesRestartZ2m;

  /// No description provided for @devicesRestartingZ2m.
  ///
  /// In en, this message translates to:
  /// **'Restarting Zigbee2MQTT. Your devices should appear in a few seconds.'**
  String get devicesRestartingZ2m;

  /// No description provided for @devicesBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get devicesBattery;

  /// No description provided for @devicesLinkQuality.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get devicesLinkQuality;

  /// No description provided for @devicesOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get devicesOnline;

  /// No description provided for @devicesOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get devicesOffline;

  /// No description provided for @devicesPaired.
  ///
  /// In en, this message translates to:
  /// **'Ready: {name}'**
  String devicesPaired(Object name);

  /// No description provided for @scenesTitle.
  ///
  /// In en, this message translates to:
  /// **'Scenes'**
  String get scenesTitle;

  /// No description provided for @scenesNone.
  ///
  /// In en, this message translates to:
  /// **'No scenes yet. Set your devices the way you like, then capture them as a scene.'**
  String get scenesNone;

  /// No description provided for @scenesNewButton.
  ///
  /// In en, this message translates to:
  /// **'New scene'**
  String get scenesNewButton;

  /// No description provided for @scenesActivated.
  ///
  /// In en, this message translates to:
  /// **'Activated {name}'**
  String scenesActivated(Object name);

  /// No description provided for @scenesActivateOffline.
  ///
  /// In en, this message translates to:
  /// **'Not connected — can\'t activate the scene'**
  String get scenesActivateOffline;

  /// No description provided for @sceneFormNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New scene'**
  String get sceneFormNewTitle;

  /// No description provided for @sceneFormEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit scene'**
  String get sceneFormEditTitle;

  /// No description provided for @sceneFormNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Scene name'**
  String get sceneFormNameLabel;

  /// No description provided for @sceneFormDevicesHeader.
  ///
  /// In en, this message translates to:
  /// **'Devices to capture'**
  String get sceneFormDevicesHeader;

  /// No description provided for @sceneFormCaptureHint.
  ///
  /// In en, this message translates to:
  /// **'Each selected device\'s current settable state (on/off, brightness, colour, position…) is saved. Read-only values are ignored.'**
  String get sceneFormCaptureHint;

  /// No description provided for @sceneFormNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No controllable devices or tiles found. Make sure they\'re paired, then tap refresh.'**
  String get sceneFormNoDevices;

  /// No description provided for @sceneFormReadingState.
  ///
  /// In en, this message translates to:
  /// **'Reading current state…'**
  String get sceneFormReadingState;

  /// No description provided for @sceneCtrlPower.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get sceneCtrlPower;

  /// No description provided for @sceneCtrlBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get sceneCtrlBrightness;

  /// No description provided for @sceneCtrlPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get sceneCtrlPosition;

  /// No description provided for @sceneFormSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String sceneFormSelectedCount(int count);

  /// No description provided for @sceneFormNoDevicesSelected.
  ///
  /// In en, this message translates to:
  /// **'Select at least one device or tile.'**
  String get sceneFormNoDevicesSelected;

  /// No description provided for @sceneFormNothingCaptured.
  ///
  /// In en, this message translates to:
  /// **'Nothing settable was captured from the selected devices.'**
  String get sceneFormNothingCaptured;

  /// No description provided for @sceneFormTilesHeader.
  ///
  /// In en, this message translates to:
  /// **'Your tiles'**
  String get sceneFormTilesHeader;

  /// No description provided for @sceneFormTilesHint.
  ///
  /// In en, this message translates to:
  /// **'Tiles you made yourself. The scene sends what the tile sends.'**
  String get sceneFormTilesHint;

  /// No description provided for @sceneTileHomeOnly.
  ///
  /// In en, this message translates to:
  /// **'Runs only from this phone at home: not from Automations or when you\'re away.'**
  String get sceneTileHomeOnly;

  /// No description provided for @sceneFormKeptActions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 other action is kept} other{{count} other actions are kept}}'**
  String sceneFormKeptActions(int count);

  /// No description provided for @sceneFormRemoveKept.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get sceneFormRemoveKept;

  /// No description provided for @sceneDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete scene?'**
  String get sceneDeleteTitle;

  /// No description provided for @sceneDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be removed. Devices keep their current state.'**
  String sceneDeleteMessage(Object name);

  /// No description provided for @sceneEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get sceneEditAction;

  /// No description provided for @sceneDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get sceneDeleteAction;

  /// No description provided for @sceneAddToDashboard.
  ///
  /// In en, this message translates to:
  /// **'Add to dashboard'**
  String get sceneAddToDashboard;

  /// No description provided for @sceneAddedToDashboard.
  ///
  /// In en, this message translates to:
  /// **'Added to {name}'**
  String sceneAddedToDashboard(Object name);

  /// No description provided for @sceneActionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 action} other{{count} actions}}'**
  String sceneActionsCount(int count);

  /// No description provided for @scenesAllShutters.
  ///
  /// In en, this message translates to:
  /// **'All shutters'**
  String get scenesAllShutters;

  /// No description provided for @sceneCloseAllShutters.
  ///
  /// In en, this message translates to:
  /// **'Close all shutters'**
  String get sceneCloseAllShutters;

  /// No description provided for @sceneOpenAllShutters.
  ///
  /// In en, this message translates to:
  /// **'Open all shutters'**
  String get sceneOpenAllShutters;

  /// No description provided for @sceneStopAllShutters.
  ///
  /// In en, this message translates to:
  /// **'Stop all shutters'**
  String get sceneStopAllShutters;

  /// No description provided for @sceneShuttersCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shutter} other{{count} shutters}}'**
  String sceneShuttersCount(int count);

  /// No description provided for @sceneWhichShutters.
  ///
  /// In en, this message translates to:
  /// **'Which shutters…'**
  String get sceneWhichShutters;

  /// No description provided for @sceneWhichShuttersHint.
  ///
  /// In en, this message translates to:
  /// **'Every shutter in this Home is included. Untick any that should stay out, like a garage door.'**
  String get sceneWhichShuttersHint;

  /// No description provided for @scenesYours.
  ///
  /// In en, this message translates to:
  /// **'Your scenes'**
  String get scenesYours;

  /// No description provided for @panelTypeScene.
  ///
  /// In en, this message translates to:
  /// **'Scene'**
  String get panelTypeScene;

  /// No description provided for @panelPickerSceneTitle.
  ///
  /// In en, this message translates to:
  /// **'Scene button'**
  String get panelPickerSceneTitle;

  /// No description provided for @panelPickerSceneSubtitle.
  ///
  /// In en, this message translates to:
  /// **'One tap activates a saved scene'**
  String get panelPickerSceneSubtitle;

  /// No description provided for @panelSceneChoose.
  ///
  /// In en, this message translates to:
  /// **'Scene'**
  String get panelSceneChoose;

  /// No description provided for @panelSceneMissing.
  ///
  /// In en, this message translates to:
  /// **'Scene not found — re-pick it'**
  String get panelSceneMissing;

  /// No description provided for @languageGerman.
  ///
  /// In en, this message translates to:
  /// **'Deutsch'**
  String get languageGerman;

  /// No description provided for @languageDutch.
  ///
  /// In en, this message translates to:
  /// **'Nederlands'**
  String get languageDutch;

  /// No description provided for @languageSwedish.
  ///
  /// In en, this message translates to:
  /// **'Svenska'**
  String get languageSwedish;

  /// No description provided for @languageNorwegian.
  ///
  /// In en, this message translates to:
  /// **'Norsk'**
  String get languageNorwegian;

  /// No description provided for @languageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageSpanish;

  /// No description provided for @languageFrench.
  ///
  /// In en, this message translates to:
  /// **'Français'**
  String get languageFrench;

  /// No description provided for @guidedConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your broker'**
  String get guidedConnectTitle;

  /// No description provided for @guidedConnectIntro.
  ///
  /// In en, this message translates to:
  /// **'We\'ll test each step of the connection and show your Zigbee devices.'**
  String get guidedConnectIntro;

  /// No description provided for @guidedBaseTopic.
  ///
  /// In en, this message translates to:
  /// **'Base topic'**
  String get guidedBaseTopic;

  /// No description provided for @guidedBaseTopicHint.
  ///
  /// In en, this message translates to:
  /// **'zigbee2mqtt'**
  String get guidedBaseTopicHint;

  /// No description provided for @guidedConnect.
  ///
  /// In en, this message translates to:
  /// **'Test & connect'**
  String get guidedConnect;

  /// No description provided for @guidedTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing your connection…'**
  String get guidedTesting;

  /// No description provided for @stepResolve.
  ///
  /// In en, this message translates to:
  /// **'Resolving host'**
  String get stepResolve;

  /// No description provided for @stepTcp.
  ///
  /// In en, this message translates to:
  /// **'TCP connection'**
  String get stepTcp;

  /// No description provided for @stepConnack.
  ///
  /// In en, this message translates to:
  /// **'MQTT handshake'**
  String get stepConnack;

  /// No description provided for @stepAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get stepAuth;

  /// No description provided for @stepDevices.
  ///
  /// In en, this message translates to:
  /// **'Looking for devices'**
  String get stepDevices;

  /// No description provided for @diagResolveFail.
  ///
  /// In en, this message translates to:
  /// **'The host name couldn\'t be resolved. Check the address you entered.'**
  String get diagResolveFail;

  /// No description provided for @diagResolveTimeout.
  ///
  /// In en, this message translates to:
  /// **'Resolving the host timed out. Check the address and your network.'**
  String get diagResolveTimeout;

  /// No description provided for @diagTcpFail.
  ///
  /// In en, this message translates to:
  /// **'The broker didn\'t accept the connection. Check that your MQTT broker (usually Mosquitto) is running and accepts connections from other devices, and that the address and port (usually 1883) are right.'**
  String get diagTcpFail;

  /// No description provided for @diagTcpTimeout.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the broker timed out. It may be offline or unreachable.'**
  String get diagTcpTimeout;

  /// No description provided for @diagConnackFail.
  ///
  /// In en, this message translates to:
  /// **'The broker didn\'t complete the MQTT handshake. Make sure this is an MQTT broker (Mosquitto, Zigbee2MQTT).'**
  String get diagConnackFail;

  /// No description provided for @diagLoginNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'The broker didn\'t answer the login in time. Home Assistant can take a few seconds to check it, so try again.'**
  String get diagLoginNoAnswer;

  /// Broker test and setup (3.8.5): the TLS handshake failed because the phone does not trust the broker's certificate (self-signed, expired, wrong name). 1883 is the usual unencrypted MQTT port.
  ///
  /// In en, this message translates to:
  /// **'This broker\'s encryption certificate isn\'t trusted by your phone: it is self-signed, expired, or made for another name. ZigDash can\'t use it yet. On your home network, use the broker\'s unencrypted port 1883 instead, or give the broker a certificate from a public authority.'**
  String get diagTlsUntrusted;

  /// Broker test and setup (3.8.5): the TLS handshake failed for another reason, for example the broker wants a client certificate, or TLS was chosen for a broker that has none. TCP and TLS are the protocol names on the broker form; 1883 is the usual unencrypted MQTT port.
  ///
  /// In en, this message translates to:
  /// **'The encrypted connection didn\'t start. The broker may want a client certificate, which ZigDash doesn\'t support. On your home network, connect without encryption instead: TCP rather than TLS, usually on port 1883.'**
  String get diagTlsFailed;

  /// No description provided for @diagAuthRejected.
  ///
  /// In en, this message translates to:
  /// **'The broker rejected the username or password. Check your credentials.'**
  String get diagAuthRejected;

  /// No description provided for @diagAuthRefused.
  ///
  /// In en, this message translates to:
  /// **'The broker refused the connection. Check the connection settings.'**
  String get diagAuthRefused;

  /// Broker test: the name ends in .local and could not be looked up (2.9.3). Settings › System › Network is Home Assistant's own menu path.
  ///
  /// In en, this message translates to:
  /// **'Your phone couldn\'t find this name. Android often can\'t look up names ending in .local, so enter the IP address instead (Home Assistant shows it under Settings › System › Network).'**
  String get diagResolveLocalName;

  /// No description provided for @diagTcpHaNoBroker.
  ///
  /// In en, this message translates to:
  /// **'This is your Home Assistant, but no MQTT broker is running on it. Install and start the Mosquitto broker app (Settings › Apps), then try again.'**
  String get diagTcpHaNoBroker;

  /// Broker test: port 1883 refused on an SMLIGHT hub (2.9.5). Settings › MQTT and Allow External are the hub's own English labels; keep them in English.
  ///
  /// In en, this message translates to:
  /// **'This is your SMLIGHT hub, but its MQTT broker doesn\'t accept connections from other devices. In the hub\'s web page, open Settings › MQTT, turn on Allow External, save, then try again.'**
  String get diagTcpSmlightClosed;

  /// No description provided for @diagTcpZ2mBrokerElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT runs at this address, but it reaches its broker under another name (see Zigbee2MQTT\'s Settings › MQTT › Server). If that is another machine, type its address, usually with port 1883. If it is a container on this machine, publish its port (ports: \"1883:1883\") and let it listen to the network, then try again.'**
  String get diagTcpZ2mBrokerElsewhere;

  /// Broker test: port 1883 refused on a machine serving the Zigbee2MQTT web page (2.9.5). The quoted lines are mosquitto.conf syntax; keep them as is.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT runs at this address, but its MQTT broker doesn\'t accept connections from other devices. Mosquitto listens only on its own machine until you add the lines \"listener 1883\" and \"allow_anonymous true\" to mosquitto.conf (or set up a password). Restart Mosquitto, then try again.'**
  String get diagTcpZ2mNoBroker;

  /// No description provided for @diagAuthRejectedHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant\'s broker refused this login. Use the name and password of a Home Assistant user (Settings › People › Users); a separate user just for MQTT works best.'**
  String get diagAuthRejectedHa;

  /// No description provided for @foundDevices.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Found 1 device} other{Found {count} devices}}'**
  String foundDevices(int count);

  /// No description provided for @foundDevicesHint.
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee devices are visible. Continue to build your dashboard.'**
  String get foundDevicesHint;

  /// No description provided for @noDevicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected — no devices found yet'**
  String get noDevicesTitle;

  /// No description provided for @noDevicesHint.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can see your broker, but hasn\'t found any Zigbee devices yet. You can start pairing to add them.'**
  String get noDevicesHint;

  /// No description provided for @startPairing.
  ///
  /// In en, this message translates to:
  /// **'Start pairing'**
  String get startPairing;

  /// No description provided for @pairingEnabled.
  ///
  /// In en, this message translates to:
  /// **'Pairing is enabled. Press the pairing button on your device to join it.'**
  String get pairingEnabled;

  /// No description provided for @continueToDashboard.
  ///
  /// In en, this message translates to:
  /// **'Continue to dashboard'**
  String get continueToDashboard;

  /// No description provided for @guidedBackToForm.
  ///
  /// In en, this message translates to:
  /// **'Edit settings'**
  String get guidedBackToForm;

  /// No description provided for @guidedStuckTitle.
  ///
  /// In en, this message translates to:
  /// **'Stuck? Ask a person'**
  String get guidedStuckTitle;

  /// No description provided for @guidedStuckBody.
  ///
  /// In en, this message translates to:
  /// **'Two tries without a connection. Tell us which hub you have and what you typed, and we\'ll help you find it.'**
  String get guidedStuckBody;

  /// No description provided for @ladderTriedHint.
  ///
  /// In en, this message translates to:
  /// **'Tried {count} addresses'**
  String ladderTriedHint(Object count);

  /// No description provided for @guidedSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the connection. Please try again.'**
  String get guidedSaveFailed;

  /// No description provided for @setupWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to ZigDash'**
  String get setupWelcomeTitle;

  /// No description provided for @setupWelcomeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee home, on your phone'**
  String get setupWelcomeHeadline;

  /// No description provided for @setupWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'A small hub running Zigbee2MQTT is all you need: an SMLIGHT hub, a Raspberry Pi or any Linux box. No Home Assistant needed, and if you have it, ZigDash works with it too. Everything stays local, with no cloud.'**
  String get setupWelcomeBody;

  /// No description provided for @setupFindMySetup.
  ///
  /// In en, this message translates to:
  /// **'Find my setup'**
  String get setupFindMySetup;

  /// No description provided for @setupErrPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT\'s page didn\'t answer'**
  String get setupErrPageTitle;

  /// No description provided for @setupErrPageBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing answered as a Zigbee2MQTT page at that address. Open it in this phone\'s browser to check it, and copy the address exactly (with its port, often 8080). If the page asks for a token, enter your broker details instead.'**
  String get setupErrPageBody;

  /// No description provided for @setupErrPageAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrPageAction;

  /// No description provided for @setupLookWider.
  ///
  /// In en, this message translates to:
  /// **'Look on the whole network'**
  String get setupLookWider;

  /// No description provided for @setupAsk.
  ///
  /// In en, this message translates to:
  /// **'What runs your Zigbee?'**
  String get setupAsk;

  /// No description provided for @setupAskZ2m.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT'**
  String get setupAskZ2m;

  /// No description provided for @setupAskZ2mSub.
  ///
  /// In en, this message translates to:
  /// **'On a Raspberry Pi, a server or Docker'**
  String get setupAskZ2mSub;

  /// No description provided for @setupAskHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant'**
  String get setupAskHa;

  /// No description provided for @setupAskHaSub.
  ///
  /// In en, this message translates to:
  /// **'With the Zigbee2MQTT app, or ZHA'**
  String get setupAskHaSub;

  /// No description provided for @setupAskSmlight.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT'**
  String get setupAskSmlight;

  /// No description provided for @setupAskSmlightSub.
  ///
  /// In en, this message translates to:
  /// **'An SMHUB, or an SLZB adapter'**
  String get setupAskSmlightSub;

  /// Sheet title after tapping SMLIGHT on the welcome question (3.2.7).
  ///
  /// In en, this message translates to:
  /// **'Which SMLIGHT device do you have?'**
  String get setupAskSmlightWhich;

  /// SMLIGHT's SMHUB product name; keep as is.
  ///
  /// In en, this message translates to:
  /// **'SMHUB'**
  String get setupAskSmhub;

  /// Under SMHUB: it runs Zigbee2MQTT itself.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT runs on the hub itself'**
  String get setupAskSmhubSub;

  /// SMLIGHT's SLZB coordinators (SLZB-06, SLZB-MR); keep SLZB.
  ///
  /// In en, this message translates to:
  /// **'An SLZB adapter'**
  String get setupAskSlzb;

  /// Under the SLZB choice: a network Zigbee adapter, not a Zigbee2MQTT host.
  ///
  /// In en, this message translates to:
  /// **'SLZB-06, SLZB-MR and others: the Zigbee radio only'**
  String get setupAskSlzbSub;

  /// Sheet title after picking SLZB: choose Home Assistant or Zigbee2MQTT on a Pi/server.
  ///
  /// In en, this message translates to:
  /// **'Your SLZB is the Zigbee radio. Zigbee2MQTT runs on another machine: which one?'**
  String get setupSlzbWhere;

  /// Empty scan with no hub (3.2.8): asks whether Zigbee2MQTT is set up yet; three chips follow.
  ///
  /// In en, this message translates to:
  /// **'Is Zigbee2MQTT already running?'**
  String get setupRunningAsk;

  /// No description provided for @setupRunningYes.
  ///
  /// In en, this message translates to:
  /// **'Yes, it runs'**
  String get setupRunningYes;

  /// No description provided for @setupRunningNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get setupRunningNotYet;

  /// No description provided for @setupRunningNotSure.
  ///
  /// In en, this message translates to:
  /// **'Not sure'**
  String get setupRunningNotSure;

  /// No description provided for @setupRunningYesNote.
  ///
  /// In en, this message translates to:
  /// **'Then this phone can\'t reach it from here. Most often the phone is on a guest network or another Wi-Fi, or the broker only accepts connections from its own machine (Mosquitto 2 does until its config has \"listener 1883\"). Enter its address below to check it.'**
  String get setupRunningYesNote;

  /// No description provided for @setupRunningNotYetNote.
  ///
  /// In en, this message translates to:
  /// **'ZigDash connects to a Zigbee2MQTT that is already running. See what you need to start, and try the demo meanwhile.'**
  String get setupRunningNotYetNote;

  /// {button} is the setupZ2mPageEntry button label, shown just below.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT has its own web page, where you pair your Zigbee devices. If you have opened it, it runs: tap \"{button}\" below. If you have never seen it, it isn\'t set up yet.'**
  String setupRunningNotSureNote(String button);

  /// No description provided for @setupRunningWhatToGet.
  ///
  /// In en, this message translates to:
  /// **'What you need'**
  String get setupRunningWhatToGet;

  /// The fourth answer on the first screen (3.4): no hub, no Zigbee2MQTT yet.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet'**
  String get setupAskNothing;

  /// No description provided for @setupAskNothingSub.
  ///
  /// In en, this message translates to:
  /// **'No hub or Zigbee2MQTT yet, or still choosing'**
  String get setupAskNothingSub;

  /// App bar of the screen for people without a hub (3.4).
  ///
  /// In en, this message translates to:
  /// **'Nothing yet'**
  String get noHubTitle;

  /// No description provided for @noHubHeadline.
  ///
  /// In en, this message translates to:
  /// **'Get a hub that runs Zigbee2MQTT'**
  String get noHubHeadline;

  /// No description provided for @noHubIntro.
  ///
  /// In en, this message translates to:
  /// **'ZigDash needs one small box at home running Zigbee2MQTT, the free software that talks to Zigbee devices. Pick one of the three ways below, pair your devices on its page, and ZigDash builds the dashboard. No cloud, no account.'**
  String get noHubIntro;

  /// First way to a hub: SMLIGHT's SMHUB, ready-made. Keep the product names.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT SMHUB: the easy start'**
  String get noHubSmhub;

  /// No description provided for @noHubSmhubBody.
  ///
  /// In en, this message translates to:
  /// **'A small box with Zigbee2MQTT and the broker built in. Plug it into your router and pair on its web page. Nothing to install.'**
  String get noHubSmhubBody;

  /// No description provided for @noHubPi.
  ///
  /// In en, this message translates to:
  /// **'A Raspberry Pi or any Linux box'**
  String get noHubPi;

  /// No description provided for @noHubPiBody.
  ///
  /// In en, this message translates to:
  /// **'Install Zigbee2MQTT and the Mosquitto broker yourself. About an hour, with Zigbee2MQTT\'s own guide.'**
  String get noHubPiBody;

  /// No description provided for @noHubHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant'**
  String get noHubHa;

  /// No description provided for @noHubHaBody.
  ///
  /// In en, this message translates to:
  /// **'Add the Mosquitto broker and Zigbee2MQTT apps (Settings › Apps), then sign in from ZigDash with your Home Assistant login.'**
  String get noHubHaBody;

  /// Note under the three ways: a USB or network Zigbee adapter is needed unless the hub has one. Keep the product names.
  ///
  /// In en, this message translates to:
  /// **'A Pi or Home Assistant also needs a Zigbee adapter, such as an SLZB-06 or a Sonoff dongle. The SMHUB has one built in.'**
  String get noHubRadio;

  /// No description provided for @noHubDemoNote.
  ///
  /// In en, this message translates to:
  /// **'See how ZigDash works meanwhile, with a pretend home.'**
  String get noHubDemoNote;

  /// Button on the no-hub screen: one notification a week later.
  ///
  /// In en, this message translates to:
  /// **'Remind me in a week'**
  String get noHubRemind;

  /// No description provided for @noHubRemindSet.
  ///
  /// In en, this message translates to:
  /// **'We\'ll remind you in a week, on this phone.'**
  String get noHubRemindSet;

  /// Back to the first screen to set the hub up.
  ///
  /// In en, this message translates to:
  /// **'I have one now'**
  String get noHubHaveOne;

  /// Notification title a week after Remind me in a week (3.4).
  ///
  /// In en, this message translates to:
  /// **'Got your hub?'**
  String get reminderHubTitle;

  /// No description provided for @reminderHubBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash sets it up in about a minute. Open it at home, on your Wi-Fi.'**
  String get reminderHubBody;

  /// No description provided for @setupAskHaWhich.
  ///
  /// In en, this message translates to:
  /// **'How does your Home Assistant run Zigbee?'**
  String get setupAskHaWhich;

  /// No description provided for @setupAskHaZ2m.
  ///
  /// In en, this message translates to:
  /// **'The Zigbee2MQTT app'**
  String get setupAskHaZ2m;

  /// No description provided for @setupAskHaZ2mSub.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Home Assistant'**
  String get setupAskHaZ2mSub;

  /// No description provided for @setupAskHaZha.
  ///
  /// In en, this message translates to:
  /// **'ZHA, Home Assistant\'s own Zigbee'**
  String get setupAskHaZha;

  /// No description provided for @setupAskHaZhaSub.
  ///
  /// In en, this message translates to:
  /// **'Zigbee Home Automation, no Zigbee2MQTT'**
  String get setupAskHaZhaSub;

  /// No description provided for @setupZ2mPageEntry.
  ///
  /// In en, this message translates to:
  /// **'Connect to my Zigbee2MQTT page'**
  String get setupZ2mPageEntry;

  /// No description provided for @setupManualEntryAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Enter broker details (advanced)'**
  String get setupManualEntryAdvanced;

  /// No description provided for @z2mPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee2MQTT page'**
  String get z2mPageTitle;

  /// No description provided for @z2mPageBody.
  ///
  /// In en, this message translates to:
  /// **'The address in your browser when the Zigbee2MQTT page is open, the one you pair devices on. No MQTT username or password needed.'**
  String get z2mPageBody;

  /// No description provided for @z2mPageLabel.
  ///
  /// In en, this message translates to:
  /// **'Page address'**
  String get z2mPageLabel;

  /// No description provided for @z2mPageConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get z2mPageConnect;

  /// No description provided for @z2mPageFoundName.
  ///
  /// In en, this message translates to:
  /// **'Found {host} at {ip}'**
  String z2mPageFoundName(String host, String ip);

  /// No description provided for @z2mPageNoName.
  ///
  /// In en, this message translates to:
  /// **'Nothing answered for {host} on this network'**
  String z2mPageNoName(String host);

  /// No description provided for @engineNeedsBrokerTitle.
  ///
  /// In en, this message translates to:
  /// **'Automations need your MQTT broker'**
  String get engineNeedsBrokerTitle;

  /// No description provided for @engineNeedsBrokerBody.
  ///
  /// In en, this message translates to:
  /// **'This home connects through the Zigbee2MQTT page, which is all your dashboards need. Automations, Alerts and history run in the ZigDash Engine on your hub, which talks through your MQTT broker. Add its details once, and ZigDash connects through the broker from then on.'**
  String get engineNeedsBrokerBody;

  /// No description provided for @engineNeedsBrokerButton.
  ///
  /// In en, this message translates to:
  /// **'Add broker details'**
  String get engineNeedsBrokerButton;

  /// No description provided for @connFromPageNote.
  ///
  /// In en, this message translates to:
  /// **'This home connects through the Zigbee2MQTT page. Enter your MQTT broker (usually the same machine, port 1883) to turn on Automations, Alerts and history. When the broker has your devices, ZigDash switches to it.'**
  String get connFromPageNote;

  /// No description provided for @connBrokerNoDevices.
  ///
  /// In en, this message translates to:
  /// **'Connected, but this broker has none of your devices. If you just turned the broker on, restart Zigbee2MQTT so it connects to it.'**
  String get connBrokerNoDevices;

  /// No description provided for @connZ2mUses.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT uses {server}'**
  String connZ2mUses(String server);

  /// No description provided for @connReadingZ2m.
  ///
  /// In en, this message translates to:
  /// **'Reading Zigbee2MQTT\'s settings…'**
  String get connReadingZ2m;

  /// No description provided for @connKeepPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep using the Zigbee2MQTT page?'**
  String get connKeepPageTitle;

  /// No description provided for @connKeepPageBodyEmpty.
  ///
  /// In en, this message translates to:
  /// **'This broker answered, but it has none of your devices, so your dashboards would be empty. Zigbee2MQTT may use another broker, or need a restart after the broker was turned on.'**
  String get connKeepPageBodyEmpty;

  /// No description provided for @connKeepPageBodyNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'The broker didn\'t answer, so your dashboards would be empty.'**
  String get connKeepPageBodyNoAnswer;

  /// No description provided for @connKeepPageBodyRefused.
  ///
  /// In en, this message translates to:
  /// **'The broker refused the login, so your dashboards would be empty.'**
  String get connKeepPageBodyRefused;

  /// No description provided for @connKeepPage.
  ///
  /// In en, this message translates to:
  /// **'Keep the Zigbee2MQTT page'**
  String get connKeepPage;

  /// No description provided for @connSaveAnyway.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get connSaveAnyway;

  /// No description provided for @connChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the broker…'**
  String get connChecking;

  /// No description provided for @setupManualEntry.
  ///
  /// In en, this message translates to:
  /// **'Enter details manually'**
  String get setupManualEntry;

  /// No description provided for @setupScanningTitle.
  ///
  /// In en, this message translates to:
  /// **'Looking for a connection…'**
  String get setupScanningTitle;

  /// No description provided for @setupScanningHint.
  ///
  /// In en, this message translates to:
  /// **'Keep this device on the same local network as your Zigbee2MQTT host.'**
  String get setupScanningHint;

  /// No description provided for @setupCandidateFound.
  ///
  /// In en, this message translates to:
  /// **'Possible connection found'**
  String get setupCandidateFound;

  /// No description provided for @setupNoCandidatesTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection found'**
  String get setupNoCandidatesTitle;

  /// No description provided for @setupNoCandidatesBody.
  ///
  /// In en, this message translates to:
  /// **'Where does Zigbee2MQTT run?'**
  String get setupNoCandidatesBody;

  /// No description provided for @setupGuideHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant: make sure the Mosquitto broker app and the Zigbee2MQTT app are installed and running (Settings › Apps).'**
  String get setupGuideHa;

  /// No description provided for @setupGuidePi.
  ///
  /// In en, this message translates to:
  /// **'Raspberry Pi / Linux: check that your broker (e.g. Mosquitto) and the Zigbee2MQTT service are running, and that port 1883 is reachable.'**
  String get setupGuidePi;

  /// No description provided for @setupGuideSmlight.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT / SMHUB: open the device\'s web UI, go to Settings > MQTT, turn on Allow External so your phone can reach the broker, and check that Zigbee2MQTT shows as running.'**
  String get setupGuideSmlight;

  /// No description provided for @setupTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupTryAgain;

  /// No description provided for @reminderButton.
  ///
  /// In en, this message translates to:
  /// **'Remind me tomorrow'**
  String get reminderButton;

  /// No description provided for @reminderSet.
  ///
  /// In en, this message translates to:
  /// **'We\'ll remind you tomorrow, on this phone.'**
  String get reminderSet;

  /// No description provided for @reminderNoPermission.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off for ZigDash, so there\'s no reminder. You can turn them on in Android\'s settings.'**
  String get reminderNoPermission;

  /// No description provided for @reminderChannel.
  ///
  /// In en, this message translates to:
  /// **'Setup reminder'**
  String get reminderChannel;

  /// No description provided for @reminderTitle.
  ///
  /// In en, this message translates to:
  /// **'Finish setting up ZigDash'**
  String get reminderTitle;

  /// No description provided for @reminderBody.
  ///
  /// In en, this message translates to:
  /// **'At home on your Wi-Fi? Tap to try again: it takes about a minute.'**
  String get reminderBody;

  /// No description provided for @setupWelcomeNoZ2m.
  ///
  /// In en, this message translates to:
  /// **'No Zigbee2MQTT yet?'**
  String get setupWelcomeNoZ2m;

  /// No description provided for @setupWelcomeDemo.
  ///
  /// In en, this message translates to:
  /// **'Try the demo home'**
  String get setupWelcomeDemo;

  /// No description provided for @setupWelcomeHubs.
  ///
  /// In en, this message translates to:
  /// **'Which hub to get'**
  String get setupWelcomeHubs;

  /// No description provided for @haConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect through Home Assistant'**
  String get haConnectTitle;

  /// No description provided for @haConnectIntro.
  ///
  /// In en, this message translates to:
  /// **'Sign in once with Home Assistant, and ZigDash talks to Zigbee2MQTT through it: at home or away, with no broker settings.'**
  String get haConnectIntro;

  /// No description provided for @haNoneTitle.
  ///
  /// In en, this message translates to:
  /// **'ZigDash couldn\'t find Home Assistant from this phone'**
  String get haNoneTitle;

  /// No description provided for @haNoneOffWifi.
  ///
  /// In en, this message translates to:
  /// **'This phone isn\'t on Wi-Fi. Join your home Wi-Fi and tap Look again, or use the address you open Home Assistant with from outside.'**
  String get haNoneOffWifi;

  /// No description provided for @haNoneOnWifi.
  ///
  /// In en, this message translates to:
  /// **'It may be on another network, or you open it from outside (Nabu Casa, DuckDNS, your own domain).'**
  String get haNoneOnWifi;

  /// No description provided for @haNoneGetAddress.
  ///
  /// In en, this message translates to:
  /// **'Get its address from Home Assistant:'**
  String get haNoneGetAddress;

  /// No description provided for @haNoneOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open the Home Assistant app'**
  String get haNoneOpenApp;

  /// No description provided for @haNoneAppStep1.
  ///
  /// In en, this message translates to:
  /// **'In the app, open Settings › Companion app.'**
  String get haNoneAppStep1;

  /// No description provided for @haNoneAppStep2Share.
  ///
  /// In en, this message translates to:
  /// **'Tap your server, then the share icon at the top, and pick ZigDash.'**
  String get haNoneAppStep2Share;

  /// No description provided for @haNoneAppStep2Copy.
  ///
  /// In en, this message translates to:
  /// **'Tap your server, then the share icon at the top, and Copy link. Come back and tap Paste.'**
  String get haNoneAppStep2Copy;

  /// No description provided for @haNoneBrowserShare.
  ///
  /// In en, this message translates to:
  /// **'Open Home Assistant in the browser you use for it, then Share › ZigDash.'**
  String get haNoneBrowserShare;

  /// No description provided for @haNoneBrowserCopy.
  ///
  /// In en, this message translates to:
  /// **'Open Home Assistant in the browser you use for it, copy the address from the address bar, then come back and tap Paste.'**
  String get haNoneBrowserCopy;

  /// No description provided for @haNoneTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Or type the address'**
  String get haNoneTypeLabel;

  /// No description provided for @haNoneLookAgain.
  ///
  /// In en, this message translates to:
  /// **'Look again'**
  String get haNoneLookAgain;

  /// No description provided for @haNoneAssistant.
  ///
  /// In en, this message translates to:
  /// **'Not sure? Ask the assistant'**
  String get haNoneAssistant;

  /// No description provided for @haConnectAddressHelp.
  ///
  /// In en, this message translates to:
  /// **'The address you open Home Assistant with: 192.168.1.20:8123, or a remote address like your Nabu Casa or Cloudflare address'**
  String get haConnectAddressHelp;

  /// No description provided for @haConnectSignInHelp.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant\'s own login opens in your browser. ZigDash never sees your password.'**
  String get haConnectSignInHelp;

  /// No description provided for @haConnectKeeps.
  ///
  /// In en, this message translates to:
  /// **'ZigDash keeps this sign-in on your phone and acts as you in Home Assistant, for MQTT only. End it any time in Home Assistant under Profile › Security.'**
  String get haConnectKeeps;

  /// No description provided for @haConnectTokenHelp.
  ///
  /// In en, this message translates to:
  /// **'In Home Assistant, open your profile, then Security › Long-lived access tokens › Create token. Copy it and paste it here. ZigDash keeps it on this phone to connect; delete it in Home Assistant whenever you want to end that.'**
  String get haConnectTokenHelp;

  /// No description provided for @haConnectWithToken.
  ///
  /// In en, this message translates to:
  /// **'Connect with token'**
  String get haConnectWithToken;

  /// No description provided for @haConnectChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking Home Assistant…'**
  String get haConnectChecking;

  /// No description provided for @setupStillChecking.
  ///
  /// In en, this message translates to:
  /// **'Still checking. This can take up to 30 seconds.'**
  String get setupStillChecking;

  /// No description provided for @aiHelpTitle.
  ///
  /// In en, this message translates to:
  /// **'Stuck? Ask your AI assistant'**
  String get aiHelpTitle;

  /// No description provided for @aiHelpBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash writes up what it found for ChatGPT, Claude, Gemini or any AI app, without passwords or addresses. You see it before it\'s shared.'**
  String get aiHelpBody;

  /// No description provided for @aiHelpButton.
  ///
  /// In en, this message translates to:
  /// **'Ask an AI'**
  String get aiHelpButton;

  /// No description provided for @aiHelpPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'What will be shared'**
  String get aiHelpPreviewTitle;

  /// No description provided for @aiHelpShare.
  ///
  /// In en, this message translates to:
  /// **'Share to an AI app'**
  String get aiHelpShare;

  /// No description provided for @aiHelpCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied. Paste it into any AI chat.'**
  String get aiHelpCopied;

  /// No description provided for @haConnectWhereAddress.
  ///
  /// In en, this message translates to:
  /// **'Not sure what it is? In the Home Assistant app, open Settings › Companion app and tap your server: its address is there. On a computer, it\'s what the browser shows when Home Assistant is open.'**
  String get haConnectWhereAddress;

  /// No description provided for @haFindLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for Home Assistant on this network…'**
  String get haFindLooking;

  /// No description provided for @haFindSeveral.
  ///
  /// In en, this message translates to:
  /// **'Found more than one Home Assistant. Tap the one to use:'**
  String get haFindSeveral;

  /// No description provided for @haFindNone.
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t see Home Assistant on this Wi-Fi. Use the address your Home Assistant app opens: often a remote one, like https://abcd1234.ui.nabu.casa or https://myhome.duckdns.org.'**
  String get haFindNone;

  /// Button beside the Home Assistant address field: pastes the address that was copied.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get haPaste;

  /// No description provided for @haPasteNothing.
  ///
  /// In en, this message translates to:
  /// **'No address in what you copied.'**
  String get haPasteNothing;

  /// No description provided for @haSharedNote.
  ///
  /// In en, this message translates to:
  /// **'This is the address you shared. Sign in to connect.'**
  String get haSharedNote;

  /// No description provided for @haShareNothing.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t hold an address. In the Home Assistant app, open Settings › Companion app, tap your server, then the share icon at the top.'**
  String get haShareNothing;

  /// No description provided for @haLinkNote.
  ///
  /// In en, this message translates to:
  /// **'This is the address from your link. Sign in to connect.'**
  String get haLinkNote;

  /// No description provided for @haLinkReferrerNote.
  ///
  /// In en, this message translates to:
  /// **'This is the address from the link you opened before installing ZigDash. Sign in to connect.'**
  String get haLinkReferrerNote;

  /// No description provided for @haLinkNothing.
  ///
  /// In en, this message translates to:
  /// **'That link didn\'t hold a Home Assistant address. Make a new one at zigdash.app/connect.'**
  String get haLinkNothing;

  /// No description provided for @haNoneComputer.
  ///
  /// In en, this message translates to:
  /// **'Use a computer'**
  String get haNoneComputer;

  /// No description provided for @haComputerTitle.
  ///
  /// In en, this message translates to:
  /// **'Use a computer'**
  String get haComputerTitle;

  /// No description provided for @haComputerBody.
  ///
  /// In en, this message translates to:
  /// **'On a computer where Home Assistant is open, go to this page and paste Home Assistant\'s address there. Then scan the code with this phone\'s camera.'**
  String get haComputerBody;

  /// No description provided for @haComputerCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get haComputerCopy;

  /// No description provided for @setupLinkPending.
  ///
  /// In en, this message translates to:
  /// **'Your link brought a Home Assistant address. Tap Home Assistant to use it.'**
  String get setupLinkPending;

  /// No description provided for @setupLinkPendingNothing.
  ///
  /// In en, this message translates to:
  /// **'Your link didn\'t hold a Home Assistant address. Make a new one at zigdash.app/connect.'**
  String get setupLinkPendingNothing;

  /// The share icon is the button at the top right of the server's page in the Home Assistant app. Keep 'Companion app' as the existing strings do.
  ///
  /// In en, this message translates to:
  /// **'Fastest: in the Home Assistant app, open Settings › Companion app, tap your server, then the share icon at the top, and pick ZigDash. From a browser, share the page to ZigDash.'**
  String get haHandoverShare;

  /// As haHandoverShare; 'Copy link' is Android's own button on the share sheet, in the phone's language.
  ///
  /// In en, this message translates to:
  /// **'Fastest: in the Home Assistant app, open Settings › Companion app, tap your server, then the share icon at the top, and Copy link. Come back and tap Paste.'**
  String get haHandoverCopy;

  /// No description provided for @haConnectOtherNetwork.
  ///
  /// In en, this message translates to:
  /// **'That address is on a different network from this phone, which is on {network}. Use the address your Home Assistant app opens, often a remote one, or connect the phone to the network Home Assistant is on.'**
  String haConnectOtherNetwork(String network);

  /// No description provided for @haConnectLocalNameUnreachable.
  ///
  /// In en, this message translates to:
  /// **'This phone couldn\'t find that name: Android often can\'t open .local names. Type Home Assistant\'s IP address (like 192.168.1.20:8123), or its remote address.'**
  String get haConnectLocalNameUnreachable;

  /// No description provided for @haConnectRemoteUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Nothing answered at that remote address. Open it in this phone\'s browser to check that it works, and copy it exactly as your Home Assistant app shows it.'**
  String get haConnectRemoteUnreachable;

  /// No description provided for @setupNoWifiHa.
  ///
  /// In en, this message translates to:
  /// **'Use Home Assistant? Sign in'**
  String get setupNoWifiHa;

  /// No description provided for @haConnectNotAdmin.
  ///
  /// In en, this message translates to:
  /// **'Your Home Assistant user isn\'t an administrator. ZigDash needs one for Home Assistant\'s MQTT. Sign in as an administrator, or paste a token an administrator created.'**
  String get haConnectNotAdmin;

  /// No description provided for @haConnectNoMqtt.
  ///
  /// In en, this message translates to:
  /// **'This Home Assistant has no MQTT integration. Zigbee2MQTT needs one too: in Home Assistant, add the Mosquitto broker app (Settings › Apps) and the MQTT integration, then try again.'**
  String get haConnectNoMqtt;

  /// Setup's Home Assistant check found devices in ZHA (3.7.1, zha-migration.md).
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee runs in ZHA, Home Assistant\'s own Zigbee ({count, plural, =1{1 device} other{{count} devices}}). ZigDash works with Zigbee2MQTT, so it can\'t show them. Moving to Zigbee2MQTT means pairing your devices again; the guide shows two ways.'**
  String haConnectZhaFound(int count);

  /// No description provided for @haConnectZhaMove.
  ///
  /// In en, this message translates to:
  /// **'Moving from ZHA'**
  String get haConnectZhaMove;

  /// No description provided for @haConnectNoMqttNoApps.
  ///
  /// In en, this message translates to:
  /// **'This Home Assistant has no MQTT integration, and no apps (it runs as a container), so Mosquitto and Zigbee2MQTT run as their own containers next to it. If they already run, connect ZigDash to Mosquitto directly. Or add the MQTT integration in Home Assistant, then try again.'**
  String get haConnectNoMqttNoApps;

  /// No description provided for @haConnectNoAppsGuide.
  ///
  /// In en, this message translates to:
  /// **'How to connect'**
  String get haConnectNoAppsGuide;

  /// No description provided for @zhaMoveBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash works with Zigbee2MQTT. Moving means pairing your devices again. Home Assistant can keep using them once you add its MQTT integration.'**
  String get zhaMoveBody;

  /// No description provided for @zhaMoveWaySecond.
  ///
  /// In en, this message translates to:
  /// **'Second adapter: room by room, ZHA keeps running'**
  String get zhaMoveWaySecond;

  /// No description provided for @zhaMoveWaySame.
  ///
  /// In en, this message translates to:
  /// **'Same adapter: free, all at once'**
  String get zhaMoveWaySame;

  /// No description provided for @zhaMoveReadSteps.
  ///
  /// In en, this message translates to:
  /// **'Read the steps'**
  String get zhaMoveReadSteps;

  /// No description provided for @zhaMoveImMoving.
  ///
  /// In en, this message translates to:
  /// **'I\'m moving'**
  String get zhaMoveImMoving;

  /// No description provided for @zhaMoveNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get zhaMoveNotNow;

  /// No description provided for @zhaMovingNoted.
  ///
  /// In en, this message translates to:
  /// **'Noted. When Zigbee2MQTT runs, open setup: ZigDash finds it, then offers your names and rooms from Home Assistant.'**
  String get zhaMovingNoted;

  /// No description provided for @setupMovingTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to your new Zigbee2MQTT'**
  String get setupMovingTitle;

  /// No description provided for @setupMovingBody.
  ///
  /// In en, this message translates to:
  /// **'Moving from ZHA? Once Zigbee2MQTT runs, ZigDash looks for it on your network.'**
  String get setupMovingBody;

  /// No description provided for @haConnectSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'The sign-in didn\'t complete. Try again, or use a long-lived token.'**
  String get haConnectSignInFailed;

  /// Setup, when Zigbee2MQTT runs in Home Assistant: the Home Assistant sign-in instead of the broker (3.1.2).
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT runs in Home Assistant? Skip the broker and its login: sign in with your Home Assistant admin account. It works from any network.'**
  String get setupHaShortcut;

  /// No description provided for @haConnectButton.
  ///
  /// In en, this message translates to:
  /// **'Connect through Home Assistant'**
  String get haConnectButton;

  /// No description provided for @haConnectManualLink.
  ///
  /// In en, this message translates to:
  /// **'Using Home Assistant? Connect through it instead'**
  String get haConnectManualLink;

  /// No description provided for @haConnectEmptyNote.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the broker from this phone? Home Assistant can carry the connection for you.'**
  String get haConnectEmptyNote;

  /// No description provided for @haHomeConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected through Home Assistant'**
  String get haHomeConnected;

  /// No description provided for @haHomeChange.
  ///
  /// In en, this message translates to:
  /// **'If the sign-in stops working, on a new phone or after you removed the token in Home Assistant, sign in again here. You can also end it in Home Assistant under Profile › Security.'**
  String get haHomeChange;

  /// No description provided for @haHomeSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get haHomeSignInAgain;

  /// No description provided for @haHomeRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote Home Assistant address (optional)'**
  String get haHomeRemote;

  /// No description provided for @setupAuthTitle.
  ///
  /// In en, this message translates to:
  /// **'This broker needs a login'**
  String get setupAuthTitle;

  /// No description provided for @setupAuthBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the MQTT username and password for {host}.'**
  String setupAuthBody(Object host);

  /// No description provided for @setupAuthRejectedBody.
  ///
  /// In en, this message translates to:
  /// **'The username or password was rejected. Check them and try again.'**
  String get setupAuthRejectedBody;

  /// No description provided for @setupAuthRejectedZ2m.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT already logs in to this broker: its web page shows the username under Settings › MQTT. Use that user and its password.'**
  String get setupAuthRejectedZ2m;

  /// Setup, login step: where the MQTT login comes from (setup-help-2.5.md).
  ///
  /// In en, this message translates to:
  /// **'This is the MQTT login, not the password of your hub\'s web page.'**
  String get setupAuthWhich;

  /// No description provided for @setupAuthHintHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant: use a Home Assistant user. Most people create one just for MQTT under Settings › People › Users, and the Mosquitto broker app accepts it.'**
  String get setupAuthHintHa;

  /// No description provided for @setupAuthHintPi.
  ///
  /// In en, this message translates to:
  /// **'Raspberry Pi or Docker: the user and password from Mosquitto\'s password file, the same ones in Zigbee2MQTT\'s configuration.yaml under mqtt.'**
  String get setupAuthHintPi;

  /// No description provided for @setupAuthHintSmlight.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT: the login shown on the hub\'s web page under Settings › MQTT. Or turn on Allow Anonymous there and save: then no login is needed.'**
  String get setupAuthHintSmlight;

  /// No description provided for @setupVerifyingTitle.
  ///
  /// In en, this message translates to:
  /// **'Checking the connection…'**
  String get setupVerifyingTitle;

  /// No description provided for @setupReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Your devices'**
  String get setupReviewTitle;

  /// No description provided for @setupReviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device found.} other{{count} devices found.}} Choose what goes on your first dashboard.'**
  String setupReviewSubtitle(int count);

  /// No description provided for @setupReviewLastStep.
  ///
  /// In en, this message translates to:
  /// **'Last step: tick the devices you want, then tap Create dashboard below.'**
  String get setupReviewLastStep;

  /// No description provided for @setupLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Create your dashboard?'**
  String get setupLeaveTitle;

  /// No description provided for @setupLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'Your devices are found. Create the dashboard now, or start setup over and lose this list.'**
  String get setupLeaveBody;

  /// No description provided for @setupStartOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get setupStartOver;

  /// No description provided for @setupCreateWithCount.
  ///
  /// In en, this message translates to:
  /// **'Create dashboard with {count}'**
  String setupCreateWithCount(Object count);

  /// No description provided for @setupReviewNoneSelected.
  ///
  /// In en, this message translates to:
  /// **'Nothing is ticked yet. Tick the devices you want on the dashboard, or create it empty and add tiles later.'**
  String get setupReviewNoneSelected;

  /// No description provided for @setupCreateEmpty.
  ///
  /// In en, this message translates to:
  /// **'Create an empty dashboard'**
  String get setupCreateEmpty;

  /// No description provided for @setupGroupOther.
  ///
  /// In en, this message translates to:
  /// **'Other devices'**
  String get setupGroupOther;

  /// No description provided for @setupGroupUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported devices'**
  String get setupGroupUnsupported;

  /// No description provided for @setupCreatingTitle.
  ///
  /// In en, this message translates to:
  /// **'Creating your dashboard…'**
  String get setupCreatingTitle;

  /// No description provided for @setupReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your dashboard is ready'**
  String get setupReadyTitle;

  /// No description provided for @setupReadyBody.
  ///
  /// In en, this message translates to:
  /// **'{count} controls created.'**
  String setupReadyBody(Object count);

  /// No description provided for @setupOpenDashboard.
  ///
  /// In en, this message translates to:
  /// **'Open dashboard'**
  String get setupOpenDashboard;

  /// No description provided for @setupErrUnreachableTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach this address'**
  String get setupErrUnreachableTitle;

  /// No description provided for @setupErrUnreachableBody.
  ///
  /// In en, this message translates to:
  /// **'This device and the Zigbee2MQTT host can\'t reach each other. Check that both are on the same local network.'**
  String get setupErrUnreachableBody;

  /// No description provided for @setupErrUnreachableAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrUnreachableAction;

  /// No description provided for @setupErrPortClosedTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing answers on this port'**
  String get setupErrPortClosedTitle;

  /// No description provided for @setupErrPortClosedBody.
  ///
  /// In en, this message translates to:
  /// **'The host is reachable, but no MQTT broker answered. Check that the broker is running and that the port is correct.'**
  String get setupErrPortClosedBody;

  /// No description provided for @setupErrPortClosedAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrPortClosedAction;

  /// No description provided for @setupErrAuthRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Login required'**
  String get setupErrAuthRequiredTitle;

  /// No description provided for @setupErrAuthRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'This broker needs a username and password.'**
  String get setupErrAuthRequiredBody;

  /// No description provided for @setupErrAuthRequiredAction.
  ///
  /// In en, this message translates to:
  /// **'Enter login'**
  String get setupErrAuthRequiredAction;

  /// No description provided for @setupErrAuthRejectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Login rejected'**
  String get setupErrAuthRejectedTitle;

  /// No description provided for @setupErrAuthRejectedBody.
  ///
  /// In en, this message translates to:
  /// **'The broker rejected these credentials.'**
  String get setupErrAuthRejectedBody;

  /// No description provided for @setupErrAuthRejectedAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrAuthRejectedAction;

  /// No description provided for @setupErrNotZ2mTitle.
  ///
  /// In en, this message translates to:
  /// **'No Zigbee2MQTT here'**
  String get setupErrNotZ2mTitle;

  /// No description provided for @setupErrNotZ2mBody.
  ///
  /// In en, this message translates to:
  /// **'An MQTT broker answers here, but Zigbee2MQTT topics weren\'t found. It may be a different broker.'**
  String get setupErrNotZ2mBody;

  /// No description provided for @setupErrNotZ2mAction.
  ///
  /// In en, this message translates to:
  /// **'Pick another'**
  String get setupErrNotZ2mAction;

  /// No description provided for @setupErrNoDevicesBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT is running and has no devices yet. Pair the first one here.'**
  String get setupErrNoDevicesBody;

  /// No description provided for @setupErrNoDevicesAction.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get setupErrNoDevicesAction;

  /// No description provided for @setupErrZ2mStoppedTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT is stopped'**
  String get setupErrZ2mStoppedTitle;

  /// No description provided for @setupErrZ2mStoppedBody.
  ///
  /// In en, this message translates to:
  /// **'Your MQTT broker answers, but Zigbee2MQTT isn\'t running. Start Zigbee2MQTT, then try again.'**
  String get setupErrZ2mStoppedBody;

  /// No description provided for @setupErrListMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t send its device list'**
  String get setupErrListMissingTitle;

  /// No description provided for @setupErrListMissingBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT answers, but its device list didn\'t come. This usually happens after the MQTT broker restarts: Zigbee2MQTT before 2.14.2 only sends the list again when it restarts. Restart Zigbee2MQTT (or update it), then try again.'**
  String get setupErrListMissingBody;

  /// No description provided for @setupErrListMissingAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrListMissingAction;

  /// No description provided for @setupErrHaNoZ2mTitle.
  ///
  /// In en, this message translates to:
  /// **'No Zigbee2MQTT in this Home Assistant'**
  String get setupErrHaNoZ2mTitle;

  /// No description provided for @setupErrHaNoZ2mBody.
  ///
  /// In en, this message translates to:
  /// **'You\'re signed in to Home Assistant, but Zigbee2MQTT isn\'t sending anything on its MQTT. If your Zigbee devices are in ZHA (Home Assistant\'s built-in Zigbee), ZigDash can\'t see them: it works with Zigbee2MQTT. If you use the Zigbee2MQTT app, open it under Settings › Apps, check that it\'s started, then try again.'**
  String get setupErrHaNoZ2mBody;

  /// No description provided for @setupErrHaNoZ2mAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrHaNoZ2mAction;

  /// No description provided for @setupErrScanFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'No local network'**
  String get setupErrScanFailedTitle;

  /// No description provided for @setupErrScanFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t determine this device\'s local network. Connect to Wi-Fi and try again.'**
  String get setupErrScanFailedBody;

  /// No description provided for @setupErrScanFailedAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrScanFailedAction;

  /// No description provided for @setupNoWifiTitle.
  ///
  /// In en, this message translates to:
  /// **'Your phone isn\'t on Wi-Fi'**
  String get setupNoWifiTitle;

  /// No description provided for @setupNoWifiMobileData.
  ///
  /// In en, this message translates to:
  /// **'It\'s using mobile data, so it can\'t see the devices at home. Turn on Wi-Fi and join your home network: setup starts again by itself.'**
  String get setupNoWifiMobileData;

  /// No description provided for @setupNoWifiOffline.
  ///
  /// In en, this message translates to:
  /// **'Your phone has no network connection. Turn on Wi-Fi and join your home network: setup starts again by itself.'**
  String get setupNoWifiOffline;

  /// No description provided for @setupNoWifiUnknown.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can\'t find your phone\'s Wi-Fi address. Check that Wi-Fi is on and joined to your home network: setup starts again by itself. On a VPN or away from home? Enter the details manually.'**
  String get setupNoWifiUnknown;

  /// No description provided for @setupOpenWifiSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Wi-Fi settings'**
  String get setupOpenWifiSettings;

  /// No description provided for @setupWaitingForWifi.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi…'**
  String get setupWaitingForWifi;

  /// No description provided for @setupErrSaveFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save'**
  String get setupErrSaveFailedTitle;

  /// No description provided for @setupErrSaveFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Saving your setup failed. Nothing was half-saved — you can safely retry.'**
  String get setupErrSaveFailedBody;

  /// No description provided for @setupErrSaveFailedAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrSaveFailedAction;

  /// No description provided for @setupErrUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get setupErrUnknownTitle;

  /// No description provided for @setupErrUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred.'**
  String get setupErrUnknownBody;

  /// No description provided for @setupErrUnknownAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrUnknownAction;

  /// No description provided for @setupErrLoginNoAnswerTitle.
  ///
  /// In en, this message translates to:
  /// **'The broker didn\'t answer the login'**
  String get setupErrLoginNoAnswerTitle;

  /// No description provided for @setupErrLoginNoAnswerBody.
  ///
  /// In en, this message translates to:
  /// **'Your broker was found, but it didn\'t answer the username and password in time. Home Assistant\'s Mosquitto broker app checks logins with Home Assistant, which can take a few seconds on a Raspberry Pi. Try again, and check that this user exists in Home Assistant. On an SMLIGHT hub, turn on Allow Anonymous under Settings › MQTT instead, and no login is needed.'**
  String get setupErrLoginNoAnswerBody;

  /// No description provided for @setupErrLoginNoAnswerAction.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupErrLoginNoAnswerAction;

  /// No description provided for @setupErrTlsUntrustedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your phone doesn\'t trust this broker\'s certificate'**
  String get setupErrTlsUntrustedTitle;

  /// No description provided for @setupErrTlsFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted connection failed'**
  String get setupErrTlsFailedTitle;

  /// Setup failure button (3.8.5): opens the broker form with the address filled in and port 1883.
  ///
  /// In en, this message translates to:
  /// **'Edit settings'**
  String get setupErrTlsAction;

  /// No description provided for @setupNoZ2mTitle.
  ///
  /// In en, this message translates to:
  /// **'Your broker works, but Zigbee2MQTT isn\'t publishing here'**
  String get setupNoZ2mTitle;

  /// No description provided for @setupNoZ2mBody.
  ///
  /// In en, this message translates to:
  /// **'We listened on {base}/bridge and heard nothing.'**
  String setupNoZ2mBody(String base);

  /// No description provided for @setupBaseTopicQuestion.
  ///
  /// In en, this message translates to:
  /// **'Using a different base topic?'**
  String get setupBaseTopicQuestion;

  /// No description provided for @setupGuidesTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up Zigbee2MQTT'**
  String get setupGuidesTitle;

  /// No description provided for @setupTryDemoMeanwhile.
  ///
  /// In en, this message translates to:
  /// **'Try the demo meanwhile'**
  String get setupTryDemoMeanwhile;

  /// No description provided for @setupPlatformQuestion.
  ///
  /// In en, this message translates to:
  /// **'While we look: where does Zigbee2MQTT run?'**
  String get setupPlatformQuestion;

  /// No description provided for @setupPlatformQuestionDone.
  ///
  /// In en, this message translates to:
  /// **'Where does Zigbee2MQTT run?'**
  String get setupPlatformQuestionDone;

  /// No description provided for @setupScanDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a connection'**
  String get setupScanDoneTitle;

  /// No description provided for @setupScanDoneHint.
  ///
  /// In en, this message translates to:
  /// **'More than one broker answered. Pick the one Zigbee2MQTT uses.'**
  String get setupScanDoneHint;

  /// No description provided for @setupPlatformHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant'**
  String get setupPlatformHa;

  /// No description provided for @setupPlatformSmlight.
  ///
  /// In en, this message translates to:
  /// **'SMHUB'**
  String get setupPlatformSmlight;

  /// No description provided for @setupPlatformPi.
  ///
  /// In en, this message translates to:
  /// **'Raspberry Pi or Docker'**
  String get setupPlatformPi;

  /// No description provided for @setupPlatformZha.
  ///
  /// In en, this message translates to:
  /// **'ZHA, no Zigbee2MQTT'**
  String get setupPlatformZha;

  /// Under the setup answer for Home Assistant's own Zigbee (ZHA), 3.1.3: ZigDash cannot see ZHA devices; a Try demo button follows.
  ///
  /// In en, this message translates to:
  /// **'ZigDash shows devices from Zigbee2MQTT, so it can\'t see devices in ZHA, Home Assistant\'s own Zigbee. You can try the demo home to see how ZigDash works.'**
  String get setupZhaNote;

  /// No description provided for @setupPlatformNotSure.
  ///
  /// In en, this message translates to:
  /// **'Not sure'**
  String get setupPlatformNotSure;

  /// No description provided for @setupScanProgress.
  ///
  /// In en, this message translates to:
  /// **'Checked {checked} of {total} addresses'**
  String setupScanProgress(int checked, int total);

  /// No description provided for @setupScanHintHa.
  ///
  /// In en, this message translates to:
  /// **'Looking for Home Assistant and its MQTT broker…'**
  String get setupScanHintHa;

  /// No description provided for @setupScanHintSmlight.
  ///
  /// In en, this message translates to:
  /// **'Looking for your SMHUB…'**
  String get setupScanHintSmlight;

  /// No description provided for @setupScanHintPi.
  ///
  /// In en, this message translates to:
  /// **'Looking for an MQTT broker on your network…'**
  String get setupScanHintPi;

  /// No description provided for @setupHubSeenHa.
  ///
  /// In en, this message translates to:
  /// **'Found Home Assistant at {host}'**
  String setupHubSeenHa(String host);

  /// No description provided for @setupHubSeenZ2m.
  ///
  /// In en, this message translates to:
  /// **'Found Zigbee2MQTT at {host}'**
  String setupHubSeenZ2m(String host);

  /// No description provided for @setupHubSeenSmlight.
  ///
  /// In en, this message translates to:
  /// **'Found your SMLIGHT hub at {host}'**
  String setupHubSeenSmlight(String host);

  /// No description provided for @setupHubSeenHint.
  ///
  /// In en, this message translates to:
  /// **'Still looking for its MQTT broker…'**
  String get setupHubSeenHint;

  /// No description provided for @setupNoBrokerHaTitle.
  ///
  /// In en, this message translates to:
  /// **'Found Home Assistant, but no MQTT broker'**
  String get setupNoBrokerHaTitle;

  /// No description provided for @setupNoBrokerHaBody.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant is at {host}, but nothing answers on MQTT port 1883. In Home Assistant, open Settings › Apps, install and start the Mosquitto broker app, then try again.'**
  String setupNoBrokerHaBody(String host);

  /// No description provided for @setupNoBrokerHaZha.
  ///
  /// In en, this message translates to:
  /// **'Using Home Assistant\'s own Zigbee (ZHA) instead of Zigbee2MQTT? ZigDash works only with Zigbee2MQTT, so it can\'t see ZHA devices. The demo shows what you\'d get.'**
  String get setupNoBrokerHaZha;

  /// Setup, Home Assistant found without a broker (3.2.6): Home Assistant Container has no Apps, so Mosquitto runs in its own container. Use Home Assistant's own name for Settings › Apps in this language.
  ///
  /// In en, this message translates to:
  /// **'No Apps in your Home Assistant\'s Settings? Then it runs in Docker (Home Assistant Container), which has no apps: Mosquitto runs in its own container. Enter the address of the machine that runs it below.'**
  String get setupNoBrokerHaDocker;

  /// No description provided for @setupVpnHint.
  ///
  /// In en, this message translates to:
  /// **'A VPN is on, and it can hide your home network from the scan. If you\'re at home, turn the VPN off and tap Try again. Or keep it on and allow local network (LAN) access in the VPN app\'s settings.'**
  String get setupVpnHint;

  /// No description provided for @setupNoBrokerZ2mTitle.
  ///
  /// In en, this message translates to:
  /// **'Found Zigbee2MQTT, but its broker can\'t be reached'**
  String get setupNoBrokerZ2mTitle;

  /// No description provided for @setupNoBrokerZ2mBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT is at {host}, but its MQTT broker doesn\'t accept connections from your phone. Mosquitto 2 only listens on the hub itself until its config has \'listener 1883\' and \'allow_anonymous true\' (or a login). Restart it, then try again.'**
  String setupNoBrokerZ2mBody(String host);

  /// No description provided for @setupNoBrokerSmlightTitle.
  ///
  /// In en, this message translates to:
  /// **'Found your SMLIGHT hub, but MQTT is off'**
  String get setupNoBrokerSmlightTitle;

  /// No description provided for @setupNoBrokerSmlightBody.
  ///
  /// In en, this message translates to:
  /// **'Your hub is at {host}, but its MQTT broker can\'t be reached. In the hub\'s web UI, open Settings › MQTT, turn on Allow External and check that Zigbee2MQTT is running, then try again.'**
  String setupNoBrokerSmlightBody(String host);

  /// No description provided for @setupZ2mAsking.
  ///
  /// In en, this message translates to:
  /// **'Asking Zigbee2MQTT where its broker is…'**
  String get setupZ2mAsking;

  /// No description provided for @setupZ2mLocalOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your broker only accepts connections from its own machine'**
  String get setupZ2mLocalOnlyTitle;

  /// No description provided for @setupZ2mLocalOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT uses {server}, and nothing answers there from your phone. Mosquitto 2 does this by default. Add these two lines to mosquitto.conf, restart Mosquitto, then try again:'**
  String setupZ2mLocalOnlyBody(String server);

  /// No description provided for @setupZ2mLocalOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'Prefer a login over open access? Use a password_file instead of allow_anonymous.'**
  String get setupZ2mLocalOnlyNote;

  /// No description provided for @setupZ2mNameOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT reaches its broker by a name your phone can\'t use'**
  String get setupZ2mNameOnlyTitle;

  /// No description provided for @setupZ2mNameOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT uses {server}. \"{name}\" is a name only Zigbee2MQTT\'s machine knows, a Docker service or a hostname. Type the broker machine\'s IP address with port {port} instead. If the broker runs in a container, its port must also be published on the machine (ports: \"{port}:{port}\").'**
  String setupZ2mNameOnlyBody(String server, String name, int port);

  /// No description provided for @setupZ2mTokenRequired.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT\'s web page is protected by a token, so the app couldn\'t read where its broker is. Type the broker address from Zigbee2MQTT\'s Settings › MQTT.'**
  String get setupZ2mTokenRequired;

  /// No description provided for @setupZ2mUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT uses the broker at {server}, but it didn\'t answer from your phone. Check that the broker is running and that your phone is on the same network.'**
  String setupZ2mUnreachable(String server);

  /// No description provided for @setupConnectTo.
  ///
  /// In en, this message translates to:
  /// **'Connect to {host}'**
  String setupConnectTo(String host);

  /// No description provided for @setupNotFoundHa.
  ///
  /// In en, this message translates to:
  /// **'No Home Assistant found on this network. Check that your phone is on the same Wi-Fi as Home Assistant (not a guest network), then try again. If you know its address, enter it below.'**
  String get setupNotFoundHa;

  /// No description provided for @setupNotFoundSmlight.
  ///
  /// In en, this message translates to:
  /// **'No SMLIGHT hub found on this network. Check that the hub is on and your phone is on the same Wi-Fi, then try again. If you know its address, enter it below.'**
  String get setupNotFoundSmlight;

  /// No description provided for @setupNotFoundPi.
  ///
  /// In en, this message translates to:
  /// **'No MQTT broker found on this network. Check that Mosquitto is running and listening on the network (port 1883), and that your phone is on the same Wi-Fi, then try again.'**
  String get setupNotFoundPi;

  /// Setup, empty result: the address check field (setup-help-2.5.md, 2.6.2).
  ///
  /// In en, this message translates to:
  /// **'Where do you open Home Assistant?'**
  String get setupAddressQuestionHa;

  /// No description provided for @setupAddressQuestionSmlight.
  ///
  /// In en, this message translates to:
  /// **'What is your SMLIGHT hub\'s address?'**
  String get setupAddressQuestionSmlight;

  /// Setup, SMLIGHT address step (3.2.6): where an SMHUB shows its IP. Dashboard, Network and IPv4 are the hub's own English labels; keep them in English.
  ///
  /// In en, this message translates to:
  /// **'Open your hub\'s web page: smhub.local, or smhub.local:3000 on early hubs. On the Dashboard, the Network box shows the address next to IPv4. Type it here. If the page doesn\'t open, your router\'s app lists the hub as SMHUB, with its IP.'**
  String get setupAddressWhereSmlight;

  /// Setup, SMLIGHT address step (3.2.6): SLZB models run no broker (SLZB-OS manual).
  ///
  /// In en, this message translates to:
  /// **'An SLZB-06, MR or UltimaX is only the Zigbee radio and has no broker. Type the address of the computer that runs Zigbee2MQTT and Mosquitto instead.'**
  String get setupAddressSlzbSmlight;

  /// No description provided for @setupAddressQuestionPi.
  ///
  /// In en, this message translates to:
  /// **'What is the address of the machine running Mosquitto?'**
  String get setupAddressQuestionPi;

  /// No description provided for @setupAddressQuestionAny.
  ///
  /// In en, this message translates to:
  /// **'What is the address of your hub, or of the machine running Zigbee2MQTT?'**
  String get setupAddressQuestionAny;

  /// No description provided for @setupAddressHint.
  ///
  /// In en, this message translates to:
  /// **'An address like 192.168.1.20, a name, or the link from your browser'**
  String get setupAddressHint;

  /// No description provided for @setupAddressCheck.
  ///
  /// In en, this message translates to:
  /// **'Check this address'**
  String get setupAddressCheck;

  /// No description provided for @setupAddressNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing answered at {host}. Check the address, and that your phone is on the same Wi-Fi as it.'**
  String setupAddressNothing(String host);

  /// No description provided for @setupAddressNotResolved.
  ///
  /// In en, this message translates to:
  /// **'{host} could not be looked up. Names ending in .local often fail on Android; try the IP address instead. Home Assistant shows it under Settings › System › Network.'**
  String setupAddressNotResolved(String host);

  /// A .local name that did not resolve, for someone who said they use Home Assistant (3.1.3). {button} is the Connect through Home Assistant button above.
  ///
  /// In en, this message translates to:
  /// **'{host} can\'t be found from this phone; Android often can\'t look up .local names. Tap {button} above and use the address you open Home Assistant with in your browser, or type its IP address here. Home Assistant shows it under Settings › System › Network.'**
  String setupAddressNotResolvedHa(String host, String button);

  /// No description provided for @setupAddressNotLocal.
  ///
  /// In en, this message translates to:
  /// **'{host} is not on your home network. Use the address that works on your Wi-Fi, not a remote link such as Nabu Casa or DuckDNS.'**
  String setupAddressNotLocal(String host);

  /// No description provided for @setupAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an address first.'**
  String get setupAddressInvalid;

  /// No description provided for @setupChoicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Which of these fits you?'**
  String get setupChoicesTitle;

  /// No description provided for @setupChoiceNoHub.
  ///
  /// In en, this message translates to:
  /// **'I don\'t have a hub yet'**
  String get setupChoiceNoHub;

  /// No description provided for @setupChoiceNoHubSub.
  ///
  /// In en, this message translates to:
  /// **'See the small hubs that run Zigbee2MQTT'**
  String get setupChoiceNoHubSub;

  /// No description provided for @setupChoiceHa.
  ///
  /// In en, this message translates to:
  /// **'I use Home Assistant'**
  String get setupChoiceHa;

  /// No description provided for @setupChoiceHaSub.
  ///
  /// In en, this message translates to:
  /// **'Look for it at homeassistant.local'**
  String get setupChoiceHaSub;

  /// No description provided for @setupChoiceHaNote.
  ///
  /// In en, this message translates to:
  /// **'ZigDash connects to Home Assistant\'s MQTT broker, the Mosquitto broker app under Settings › Apps, and Zigbee2MQTT has to use it too. If homeassistant.local isn\'t found, enter Home Assistant\'s IP address below. It\'s under Settings › System › Network.'**
  String get setupChoiceHaNote;

  /// No description provided for @setupChoiceOther.
  ///
  /// In en, this message translates to:
  /// **'My hub is on another network'**
  String get setupChoiceOther;

  /// No description provided for @setupChoiceOtherSub.
  ///
  /// In en, this message translates to:
  /// **'A guest Wi-Fi or a second router'**
  String get setupChoiceOtherSub;

  /// No description provided for @setupChoiceOtherNote.
  ///
  /// In en, this message translates to:
  /// **'Your phone has to reach your hub. A guest Wi-Fi, or a second router with its own Wi-Fi, keeps them apart. Join the Wi-Fi your hub is on and tap Try again. Or enter the hub\'s IP address below, or try one of these usual names:'**
  String get setupChoiceOtherNote;

  /// No description provided for @guidedHostYourPhone.
  ///
  /// In en, this message translates to:
  /// **'Your phone is {ip}, so the hub usually starts with {prefix}.'**
  String guidedHostYourPhone(String ip, String prefix);

  /// No description provided for @guidedHostHa.
  ///
  /// In en, this message translates to:
  /// **'Using Home Assistant? The host is the address you open Home Assistant with, port 1883.'**
  String get guidedHostHa;

  /// No description provided for @demoBannerText.
  ///
  /// In en, this message translates to:
  /// **'You\'re in demo mode'**
  String get demoBannerText;

  /// No description provided for @demoBannerAction.
  ///
  /// In en, this message translates to:
  /// **'Connect your home'**
  String get demoBannerAction;

  /// No description provided for @deviceOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get deviceOn;

  /// No description provided for @deviceOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get deviceOff;

  /// No description provided for @deviceOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get deviceOpen;

  /// No description provided for @deviceClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get deviceClosed;

  /// No description provided for @deviceMotion.
  ///
  /// In en, this message translates to:
  /// **'Motion'**
  String get deviceMotion;

  /// No description provided for @deviceClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get deviceClear;

  /// No description provided for @deviceLeakDetected.
  ///
  /// In en, this message translates to:
  /// **'Leak detected'**
  String get deviceLeakDetected;

  /// No description provided for @deviceSmokeDetected.
  ///
  /// In en, this message translates to:
  /// **'Smoke detected'**
  String get deviceSmokeDetected;

  /// No description provided for @deviceGasDetected.
  ///
  /// In en, this message translates to:
  /// **'Gas detected'**
  String get deviceGasDetected;

  /// No description provided for @deviceWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for first report'**
  String get deviceWaiting;

  /// No description provided for @deviceEndpointsOnOff.
  ///
  /// In en, this message translates to:
  /// **'{on} on · {off} off'**
  String deviceEndpointsOnOff(int on, int off);

  /// No description provided for @deviceBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get deviceBrightness;

  /// No description provided for @deviceWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get deviceWhite;

  /// No description provided for @deviceColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get deviceColor;

  /// No description provided for @deviceHue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get deviceHue;

  /// No description provided for @devicePosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get devicePosition;

  /// No description provided for @deviceControls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get deviceControls;

  /// No description provided for @deviceBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery {percent}%'**
  String deviceBattery(int percent);

  /// No description provided for @deviceToggle.
  ///
  /// In en, this message translates to:
  /// **'Turn on or off'**
  String get deviceToggle;

  /// No description provided for @deviceMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get deviceMore;

  /// No description provided for @sectionLights.
  ///
  /// In en, this message translates to:
  /// **'Lights'**
  String get sectionLights;

  /// No description provided for @sectionSwitchesCovers.
  ///
  /// In en, this message translates to:
  /// **'Switches and covers'**
  String get sectionSwitchesCovers;

  /// No description provided for @sectionSensors.
  ///
  /// In en, this message translates to:
  /// **'Sensors'**
  String get sectionSensors;

  /// No description provided for @sectionOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get sectionOther;

  /// No description provided for @homeFirstName.
  ///
  /// In en, this message translates to:
  /// **'My Home'**
  String get homeFirstName;

  /// No description provided for @homeNumberedName.
  ///
  /// In en, this message translates to:
  /// **'Home {number}'**
  String homeNumberedName(int number);

  /// No description provided for @dashAddTile.
  ///
  /// In en, this message translates to:
  /// **'Add tile'**
  String get dashAddTile;

  /// No description provided for @addTileSearch.
  ///
  /// In en, this message translates to:
  /// **'Search devices'**
  String get addTileSearch;

  /// No description provided for @addTileNotOnDashboard.
  ///
  /// In en, this message translates to:
  /// **'Not on a dashboard'**
  String get addTileNotOnDashboard;

  /// No description provided for @addTileAllDevices.
  ///
  /// In en, this message translates to:
  /// **'All devices'**
  String get addTileAllDevices;

  /// No description provided for @addTileReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get addTileReading;

  /// No description provided for @addTileReadingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'One value from a device or topic'**
  String get addTileReadingSubtitle;

  /// No description provided for @readingShowAs.
  ///
  /// In en, this message translates to:
  /// **'Show as'**
  String get readingShowAs;

  /// No description provided for @readingStyleValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get readingStyleValue;

  /// No description provided for @readingStyleGauge.
  ///
  /// In en, this message translates to:
  /// **'Gauge'**
  String get readingStyleGauge;

  /// No description provided for @gaugeBands.
  ///
  /// In en, this message translates to:
  /// **'Color bands'**
  String get gaugeBands;

  /// No description provided for @gaugeBandsHelper.
  ///
  /// In en, this message translates to:
  /// **'Up to three. The band the value is in colors the arc.'**
  String get gaugeBandsHelper;

  /// No description provided for @gaugeBandFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get gaugeBandFrom;

  /// No description provided for @gaugeBandTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get gaugeBandTo;

  /// No description provided for @gaugeBandAdd.
  ///
  /// In en, this message translates to:
  /// **'Add band'**
  String get gaugeBandAdd;

  /// No description provided for @gaugeBandRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove band'**
  String get gaugeBandRemove;

  /// No description provided for @gaugeToneNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get gaugeToneNormal;

  /// No description provided for @gaugeToneGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get gaugeToneGood;

  /// No description provided for @gaugeToneAttention.
  ///
  /// In en, this message translates to:
  /// **'Attention'**
  String get gaugeToneAttention;

  /// No description provided for @addTileCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom MQTT tile'**
  String get addTileCustom;

  /// No description provided for @addTileCustomSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Any tile type, set up by topic'**
  String get addTileCustomSubtitle;

  /// No description provided for @addTileNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No devices to show. Connect to your broker, or pair a device in Zigbee2MQTT.'**
  String get addTileNoDevices;

  /// No description provided for @addTileAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addTileAdd;

  /// No description provided for @addTileName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get addTileName;

  /// No description provided for @addTileNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. {model}'**
  String addTileNameHint(String model);

  /// No description provided for @addTileSection.
  ///
  /// In en, this message translates to:
  /// **'Section'**
  String get addTileSection;

  /// No description provided for @addTileNoSection.
  ///
  /// In en, this message translates to:
  /// **'No section'**
  String get addTileNoSection;

  /// No description provided for @addTileSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get addTileSize;

  /// No description provided for @deviceClassColorLight.
  ///
  /// In en, this message translates to:
  /// **'Color light'**
  String get deviceClassColorLight;

  /// No description provided for @deviceClassLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get deviceClassLight;

  /// No description provided for @deviceClassSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch or plug'**
  String get deviceClassSwitch;

  /// No description provided for @deviceClassCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get deviceClassCover;

  /// No description provided for @deviceClassLeak.
  ///
  /// In en, this message translates to:
  /// **'Leak or smoke'**
  String get deviceClassLeak;

  /// No description provided for @deviceClassContact.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get deviceClassContact;

  /// No description provided for @deviceClassMotion.
  ///
  /// In en, this message translates to:
  /// **'Motion'**
  String get deviceClassMotion;

  /// No description provided for @deviceClassClimate.
  ///
  /// In en, this message translates to:
  /// **'Climate sensor'**
  String get deviceClassClimate;

  /// No description provided for @deviceClassGeneric.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get deviceClassGeneric;

  /// No description provided for @deviceNotResponding.
  ///
  /// In en, this message translates to:
  /// **'Not responding'**
  String get deviceNotResponding;

  /// No description provided for @homeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a home'**
  String get homeAdd;

  /// No description provided for @homeManage.
  ///
  /// In en, this message translates to:
  /// **'Manage homes'**
  String get homeManage;

  /// No description provided for @homeSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch home'**
  String get homeSwitch;

  /// No description provided for @navDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get navDevices;

  /// No description provided for @navScenes.
  ///
  /// In en, this message translates to:
  /// **'Scenes'**
  String get navScenes;

  /// No description provided for @devicesNewDot.
  ///
  /// In en, this message translates to:
  /// **'New devices'**
  String get devicesNewDot;

  /// No description provided for @editEditing.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get editEditing;

  /// No description provided for @editDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get editDashboard;

  /// No description provided for @editDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get editDone;

  /// No description provided for @editAddSection.
  ///
  /// In en, this message translates to:
  /// **'Add section'**
  String get editAddSection;

  /// No description provided for @editSectionName.
  ///
  /// In en, this message translates to:
  /// **'Section name'**
  String get editSectionName;

  /// No description provided for @editRenameSection.
  ///
  /// In en, this message translates to:
  /// **'Rename section'**
  String get editRenameSection;

  /// No description provided for @editDeleteSection.
  ///
  /// In en, this message translates to:
  /// **'Delete section'**
  String get editDeleteSection;

  /// No description provided for @editDeleteSectionBody.
  ///
  /// In en, this message translates to:
  /// **'What should happen to its tiles?'**
  String get editDeleteSectionBody;

  /// No description provided for @editKeepTiles.
  ///
  /// In en, this message translates to:
  /// **'Keep tiles, remove section'**
  String get editKeepTiles;

  /// No description provided for @editDeleteTiles.
  ///
  /// In en, this message translates to:
  /// **'Delete tiles too'**
  String get editDeleteTiles;

  /// No description provided for @editMoveToSection.
  ///
  /// In en, this message translates to:
  /// **'Move to section'**
  String get editMoveToSection;

  /// No description provided for @editEditTile.
  ///
  /// In en, this message translates to:
  /// **'Edit tile'**
  String get editEditTile;

  /// No description provided for @editRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from dashboard'**
  String get editRemove;

  /// No description provided for @editRemoved.
  ///
  /// In en, this message translates to:
  /// **'Tile removed'**
  String get editRemoved;

  /// No description provided for @editUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get editUndo;

  /// No description provided for @editReplaceWithDevice.
  ///
  /// In en, this message translates to:
  /// **'Replace with device tile'**
  String get editReplaceWithDevice;

  /// No description provided for @editMoveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get editMoveEarlier;

  /// No description provided for @editMoveLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get editMoveLater;

  /// No description provided for @editUnassigned.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device isn\'t on any dashboard} other{{count} devices aren\'t on any dashboard}}'**
  String editUnassigned(int count);

  /// No description provided for @editTileActions.
  ///
  /// In en, this message translates to:
  /// **'Tile options'**
  String get editTileActions;

  /// No description provided for @editSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get editSave;

  /// No description provided for @editCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get editCancel;

  /// No description provided for @ageJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get ageJustNow;

  /// No description provided for @ageMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n} min ago'**
  String ageMinutes(int n);

  /// No description provided for @ageHours.
  ///
  /// In en, this message translates to:
  /// **'{n} h ago'**
  String ageHours(int n);

  /// No description provided for @statusCantReach.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach your broker'**
  String get statusCantReach;

  /// No description provided for @statusWhy.
  ///
  /// In en, this message translates to:
  /// **'Why?'**
  String get statusWhy;

  /// No description provided for @statusWhyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your broker isn\'t answering'**
  String get statusWhyTitle;

  /// No description provided for @statusWhyBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash keeps trying on its own. Until it\'s back, tiles show their last known values, dimmed, with their age. Check that the broker is on and this phone is on the same network, or test the connection in its settings.'**
  String get statusWhyBody;

  /// No description provided for @statusSettings.
  ///
  /// In en, this message translates to:
  /// **'Connection settings'**
  String get statusSettings;

  /// No description provided for @deviceAddToDashboard.
  ///
  /// In en, this message translates to:
  /// **'Add to a dashboard'**
  String get deviceAddToDashboard;

  /// No description provided for @deviceDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get deviceDismiss;

  /// No description provided for @devicesFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get devicesFilterAll;

  /// No description provided for @devicesFilterAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention · {count}'**
  String devicesFilterAttention(int count);

  /// No description provided for @devicesFilterUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Not on a dashboard · {count}'**
  String devicesFilterUnassigned(int count);

  /// No description provided for @devicesNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No devices match'**
  String get devicesNoMatch;

  /// No description provided for @deviceBatteryLow.
  ///
  /// In en, this message translates to:
  /// **'Battery low'**
  String get deviceBatteryLow;

  /// No description provided for @deviceLinkWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get deviceLinkWeak;

  /// No description provided for @deviceUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not supported by Zigbee2MQTT'**
  String get deviceUnsupported;

  /// No description provided for @deviceInterviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Pairing didn\'t finish'**
  String get deviceInterviewFailed;

  /// No description provided for @deviceNoReport.
  ///
  /// In en, this message translates to:
  /// **'No report yet'**
  String get deviceNoReport;

  /// No description provided for @devicesAvailabilityOff.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT availability is off, so offline devices show as Not responding.'**
  String get devicesAvailabilityOff;

  /// No description provided for @devicesAvailabilityHow.
  ///
  /// In en, this message translates to:
  /// **'How to turn it on'**
  String get devicesAvailabilityHow;

  /// No description provided for @devicesDotBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery low'**
  String get devicesDotBattery;

  /// No description provided for @deviceDetails.
  ///
  /// In en, this message translates to:
  /// **'Device details'**
  String get deviceDetails;

  /// No description provided for @deviceGone.
  ///
  /// In en, this message translates to:
  /// **'This device is no longer in Zigbee2MQTT.'**
  String get deviceGone;

  /// No description provided for @deviceControlTitle.
  ///
  /// In en, this message translates to:
  /// **'Control'**
  String get deviceControlTitle;

  /// No description provided for @deviceReadingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get deviceReadingsTitle;

  /// No description provided for @deviceHealthTitle.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get deviceHealthTitle;

  /// No description provided for @deviceOnDashboards.
  ///
  /// In en, this message translates to:
  /// **'On dashboards'**
  String get deviceOnDashboards;

  /// No description provided for @deviceUnsupportedBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT doesn\'t support this device yet, so there is nothing to control.'**
  String get deviceUnsupportedBody;

  /// No description provided for @deviceAddReadingTile.
  ///
  /// In en, this message translates to:
  /// **'Add as reading tile'**
  String get deviceAddReadingTile;

  /// No description provided for @deviceAddReadingTo.
  ///
  /// In en, this message translates to:
  /// **'Add to which dashboard?'**
  String get deviceAddReadingTo;

  /// No description provided for @deviceAddedTo.
  ///
  /// In en, this message translates to:
  /// **'Added to {dashboard}'**
  String deviceAddedTo(Object dashboard);

  /// No description provided for @deviceLinkQuality.
  ///
  /// In en, this message translates to:
  /// **'Link quality'**
  String get deviceLinkQuality;

  /// No description provided for @deviceLinkGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get deviceLinkGood;

  /// No description provided for @devicePowerSource.
  ///
  /// In en, this message translates to:
  /// **'Power source'**
  String get devicePowerSource;

  /// No description provided for @devicePowerBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get devicePowerBattery;

  /// No description provided for @devicePowerMains.
  ///
  /// In en, this message translates to:
  /// **'Mains'**
  String get devicePowerMains;

  /// No description provided for @deviceLastHeard.
  ///
  /// In en, this message translates to:
  /// **'Last heard'**
  String get deviceLastHeard;

  /// No description provided for @deviceAvailability.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get deviceAvailability;

  /// No description provided for @deviceAvailabilityOff.
  ///
  /// In en, this message translates to:
  /// **'Off in Zigbee2MQTT'**
  String get deviceAvailabilityOff;

  /// No description provided for @settingsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get settingsPrivacy;

  /// No description provided for @settingsPrivacySubtitle.
  ///
  /// In en, this message translates to:
  /// **'No telemetry. Everything stays on this phone.'**
  String get settingsPrivacySubtitle;

  /// No description provided for @homeCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current home'**
  String get homeCurrent;

  /// No description provided for @homeConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get homeConnection;

  /// No description provided for @homeSwitchTo.
  ///
  /// In en, this message translates to:
  /// **'Switch to this home'**
  String get homeSwitchTo;

  /// No description provided for @homeDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete home'**
  String get homeDelete;

  /// No description provided for @devicesSelect.
  ///
  /// In en, this message translates to:
  /// **'Select a device'**
  String get devicesSelect;

  /// No description provided for @scenesSelect.
  ///
  /// In en, this message translates to:
  /// **'Select a scene to edit'**
  String get scenesSelect;

  /// No description provided for @panelFormTopic.
  ///
  /// In en, this message translates to:
  /// **'Topic'**
  String get panelFormTopic;

  /// No description provided for @panelFormPickDevice.
  ///
  /// In en, this message translates to:
  /// **'Pick a device'**
  String get panelFormPickDevice;

  /// No description provided for @panelFormStateTopic.
  ///
  /// In en, this message translates to:
  /// **'State topic'**
  String get panelFormStateTopic;

  /// No description provided for @panelFormCommandTopic.
  ///
  /// In en, this message translates to:
  /// **'Command topic'**
  String get panelFormCommandTopic;

  /// No description provided for @panelFormCommandTopicDerived.
  ///
  /// In en, this message translates to:
  /// **'Filled from the state topic until you change it.'**
  String get panelFormCommandTopicDerived;

  /// No description provided for @panelFormLinkedTo.
  ///
  /// In en, this message translates to:
  /// **'Linked to {device}'**
  String panelFormLinkedTo(Object device);

  /// No description provided for @panelFormOpenDevice.
  ///
  /// In en, this message translates to:
  /// **'Open device'**
  String get panelFormOpenDevice;

  /// No description provided for @panelFormUnlink.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get panelFormUnlink;

  /// No description provided for @panelFormValueChoices.
  ///
  /// In en, this message translates to:
  /// **'Values from this device'**
  String get panelFormValueChoices;

  /// No description provided for @panelFormAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get panelFormAdvanced;

  /// No description provided for @panelFormAdvancedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Prefix override, QoS, retain'**
  String get panelFormAdvancedSubtitle;

  /// No description provided for @panelFormStateTopicHelper.
  ///
  /// In en, this message translates to:
  /// **'Blank = the prefix itself (a Zigbee2MQTT device\'s state).'**
  String get panelFormStateTopicHelper;

  /// No description provided for @dashWallDisplay.
  ///
  /// In en, this message translates to:
  /// **'Wall display'**
  String get dashWallDisplay;

  /// No description provided for @analyticsSetupCheckbox.
  ///
  /// In en, this message translates to:
  /// **'Share anonymous usage data to help improve setup'**
  String get analyticsSetupCheckbox;

  /// No description provided for @analyticsWhatsShared.
  ///
  /// In en, this message translates to:
  /// **'What\'s shared'**
  String get analyticsWhatsShared;

  /// No description provided for @analyticsCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Help improve ZigDash?'**
  String get analyticsCardTitle;

  /// No description provided for @analyticsCardBody.
  ///
  /// In en, this message translates to:
  /// **'Share anonymous usage data: which setup steps fail and which features get used. Never your devices, topics or broker.'**
  String get analyticsCardBody;

  /// No description provided for @analyticsShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get analyticsShare;

  /// No description provided for @analyticsNoThanks.
  ///
  /// In en, this message translates to:
  /// **'No thanks'**
  String get analyticsNoThanks;

  /// No description provided for @settingsAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Share anonymous usage data'**
  String get settingsAnalytics;

  /// No description provided for @settingsAnalyticsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Setup steps and features used. Never your devices, topics or broker.'**
  String get settingsAnalyticsSubtitle;

  /// No description provided for @settingsPrivacySubtitleOptIn.
  ///
  /// In en, this message translates to:
  /// **'Anonymous usage data. Turn it off with the switch above.'**
  String get settingsPrivacySubtitleOptIn;

  /// No description provided for @dashDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get dashDefaultName;

  /// No description provided for @dashExportSaveFile.
  ///
  /// In en, this message translates to:
  /// **'Save file'**
  String get dashExportSaveFile;

  /// No description provided for @dashExportSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved'**
  String get dashExportSaved;

  /// No description provided for @dashImportChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get dashImportChooseFile;

  /// No description provided for @dashImportFileUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read that file'**
  String get dashImportFileUnreadable;

  /// No description provided for @getHelpTitle.
  ///
  /// In en, this message translates to:
  /// **'Get help'**
  String get getHelpTitle;

  /// No description provided for @getHelpTryFirst.
  ///
  /// In en, this message translates to:
  /// **'Try these first'**
  String get getHelpTryFirst;

  /// No description provided for @getHelpPromise.
  ///
  /// In en, this message translates to:
  /// **'Still stuck? I usually reply within 3 days, in English or Hebrew. I\'ll never ask for your passwords.'**
  String get getHelpPromise;

  /// No description provided for @getHelpIncluded.
  ///
  /// In en, this message translates to:
  /// **'What\'s included'**
  String get getHelpIncluded;

  /// No description provided for @getHelpContact.
  ///
  /// In en, this message translates to:
  /// **'Contact support'**
  String get getHelpContact;

  /// No description provided for @getHelpCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy details'**
  String get getHelpCopy;

  /// No description provided for @getHelpCopied.
  ///
  /// In en, this message translates to:
  /// **'Details copied'**
  String get getHelpCopied;

  /// No description provided for @getHelpLink.
  ///
  /// In en, this message translates to:
  /// **'Still stuck? Get help'**
  String get getHelpLink;

  /// No description provided for @getHelpEmailSubject.
  ///
  /// In en, this message translates to:
  /// **'ZigDash: help getting it working'**
  String get getHelpEmailSubject;

  /// No description provided for @getHelpEmailPrompt.
  ///
  /// In en, this message translates to:
  /// **'What were you trying to do, and what happened?'**
  String get getHelpEmailPrompt;

  /// No description provided for @settingsHelpSupport.
  ///
  /// In en, this message translates to:
  /// **'Help & support'**
  String get settingsHelpSupport;

  /// No description provided for @settingsGetHelp.
  ///
  /// In en, this message translates to:
  /// **'Get help'**
  String get settingsGetHelp;

  /// No description provided for @settingsGetHelpSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t get it working? Tips first, then contact'**
  String get settingsGetHelpSubtitle;

  /// No description provided for @getHelpWarm.
  ///
  /// In en, this message translates to:
  /// **'Nothing found? Don\'t worry, I\'ll help you'**
  String get getHelpWarm;

  /// No description provided for @getHelpAskRunning.
  ///
  /// In en, this message translates to:
  /// **'Is Zigbee2MQTT running somewhere in your home right now?'**
  String get getHelpAskRunning;

  /// No description provided for @getHelpEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Your email, if you want an answer'**
  String get getHelpEmailHint;

  /// No description provided for @getHelpSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get getHelpSend;

  /// No description provided for @getHelpSending.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get getHelpSending;

  /// No description provided for @getHelpSent.
  ///
  /// In en, this message translates to:
  /// **'Sent. I usually answer within 3 days if you left an email.'**
  String get getHelpSent;

  /// No description provided for @getHelpSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t send. Share instead'**
  String get getHelpSendFailed;

  /// No description provided for @getHelpSendFailedNote.
  ///
  /// In en, this message translates to:
  /// **'Try again in an hour, or share the details another way.'**
  String get getHelpSendFailedNote;

  /// No description provided for @getHelpTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Too long to send. Share instead.'**
  String get getHelpTooLarge;

  /// No description provided for @getHelpRetry.
  ///
  /// In en, this message translates to:
  /// **'Try sending again'**
  String get getHelpRetry;

  /// No description provided for @getHelpShare.
  ///
  /// In en, this message translates to:
  /// **'Share details'**
  String get getHelpShare;

  /// No description provided for @haConnectLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for Home Assistant…'**
  String get haConnectLooking;

  /// No description provided for @assistantTitle.
  ///
  /// In en, this message translates to:
  /// **'ZigDash assistant'**
  String get assistantTitle;

  /// No description provided for @assistantNotice.
  ///
  /// In en, this message translates to:
  /// **'This answer comes from an AI service that sees your Support details. It never needs your passwords or addresses.'**
  String get assistantNotice;

  /// No description provided for @assistantPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get assistantPrivacy;

  /// No description provided for @assistantOpeningScan.
  ///
  /// In en, this message translates to:
  /// **'Your scan on {network} tried {hosts} addresses and found {brokers} brokers.'**
  String assistantOpeningScan(Object network, Object hosts, Object brokers);

  /// No description provided for @assistantOpeningRunningYes.
  ///
  /// In en, this message translates to:
  /// **'You said Zigbee2MQTT is running. Let\'s find it.'**
  String get assistantOpeningRunningYes;

  /// No description provided for @assistantOpeningRunningNotSure.
  ///
  /// In en, this message translates to:
  /// **'You weren\'t sure whether Zigbee2MQTT runs. Let\'s find out.'**
  String get assistantOpeningRunningNotSure;

  /// No description provided for @assistantOpeningGeneric.
  ///
  /// In en, this message translates to:
  /// **'Tell me what you were trying to do, and I\'ll help you get connected.'**
  String get assistantOpeningGeneric;

  /// No description provided for @assistantHomeOpeningGeneric.
  ///
  /// In en, this message translates to:
  /// **'What would you like help with?'**
  String get assistantHomeOpeningGeneric;

  /// No description provided for @assistantThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking…'**
  String get assistantThinking;

  /// No description provided for @assistantResting.
  ///
  /// In en, this message translates to:
  /// **'The assistant is resting right now. A person is still reachable below.'**
  String get assistantResting;

  /// No description provided for @assistantRefused.
  ///
  /// In en, this message translates to:
  /// **'The assistant can\'t answer that one. A person can, below.'**
  String get assistantRefused;

  /// No description provided for @assistantFailed.
  ///
  /// In en, this message translates to:
  /// **'The assistant couldn\'t be reached. Check your connection, or ask a person below.'**
  String get assistantFailed;

  /// No description provided for @assistantRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get assistantRetry;

  /// No description provided for @assistantTruncated.
  ///
  /// In en, this message translates to:
  /// **'Answer cut short. Ask me to go on.'**
  String get assistantTruncated;

  /// No description provided for @assistantReplyHint.
  ///
  /// In en, this message translates to:
  /// **'Ask or answer here…'**
  String get assistantReplyHint;

  /// No description provided for @assistantTurnsUsed.
  ///
  /// In en, this message translates to:
  /// **'That\'s the end of this conversation. A person can take it from here.'**
  String get assistantTurnsUsed;

  /// No description provided for @assistantHelped.
  ///
  /// In en, this message translates to:
  /// **'Did this help?'**
  String get assistantHelped;

  /// No description provided for @assistantHelpedYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get assistantHelpedYes;

  /// No description provided for @assistantHelpedNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get assistantHelpedNo;

  /// No description provided for @assistantTalkToPerson.
  ///
  /// In en, this message translates to:
  /// **'Talk to a person'**
  String get assistantTalkToPerson;

  /// No description provided for @assistantHomeOpening.
  ///
  /// In en, this message translates to:
  /// **'{home} is connected and {count, plural, =0{no devices report} =1{1 device reports} other{{count} devices report}}. What do you need?'**
  String assistantHomeOpening(String home, int count);

  /// No description provided for @assistantHomeOpeningOffline.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can\'t reach {home} right now. What do you need?'**
  String assistantHomeOpeningOffline(String home);

  /// No description provided for @assistantChipDevice.
  ///
  /// In en, this message translates to:
  /// **'A device stopped responding'**
  String get assistantChipDevice;

  /// No description provided for @assistantChipTile.
  ///
  /// In en, this message translates to:
  /// **'Add a tile'**
  String get assistantChipTile;

  /// No description provided for @assistantChipAutomations.
  ///
  /// In en, this message translates to:
  /// **'Automations'**
  String get assistantChipAutomations;

  /// No description provided for @assistantChipUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Home can\'t be reached'**
  String get assistantChipUnreachable;

  /// No description provided for @helpBubbleLabel.
  ///
  /// In en, this message translates to:
  /// **'Need help?'**
  String get helpBubbleLabel;

  /// No description provided for @helpBubbleHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get helpBubbleHide;

  /// No description provided for @helpBubbleHideSheet.
  ///
  /// In en, this message translates to:
  /// **'Hide this bubble'**
  String get helpBubbleHideSheet;

  /// No description provided for @helpBubbleHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden. Bring it back in Settings › Help & support.'**
  String get helpBubbleHidden;

  /// No description provided for @settingsHelpBubble.
  ///
  /// In en, this message translates to:
  /// **'Help bubble on the home screen'**
  String get settingsHelpBubble;

  /// No description provided for @settingsHelpBubbleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask the assistant from a dashboard'**
  String get settingsHelpBubbleSubtitle;

  /// No description provided for @getHelpReportPrompt.
  ///
  /// In en, this message translates to:
  /// **'What was wrong with the assistant\'s answer?'**
  String get getHelpReportPrompt;

  /// No description provided for @demoBannerHelp.
  ///
  /// In en, this message translates to:
  /// **'Get help'**
  String get demoBannerHelp;

  /// No description provided for @tipSameWifiTitle.
  ///
  /// In en, this message translates to:
  /// **'Same Wi-Fi as your hub'**
  String get tipSameWifiTitle;

  /// No description provided for @tipSameWifiBody.
  ///
  /// In en, this message translates to:
  /// **'Your phone must be on the same network as the hub, not a guest network. Turn mobile data off while you set up.'**
  String get tipSameWifiBody;

  /// No description provided for @tipBrokerRunningTitle.
  ///
  /// In en, this message translates to:
  /// **'The broker is running'**
  String get tipBrokerRunningTitle;

  /// No description provided for @tipBrokerRunningBody.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant: the Mosquitto broker app is started. Raspberry Pi: Mosquitto is running. SMLIGHT: Settings › MQTT is on.'**
  String get tipBrokerRunningBody;

  /// No description provided for @tipBrokerAcceptsTitle.
  ///
  /// In en, this message translates to:
  /// **'The broker accepts your phone'**
  String get tipBrokerAcceptsTitle;

  /// No description provided for @tipBrokerAcceptsBody.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT: turn on Allow External. Mosquitto 2 only accepts connections from the hub itself until it\'s set to listen on the network (port 1883).'**
  String get tipBrokerAcceptsBody;

  /// No description provided for @tipMeshTitle.
  ///
  /// In en, this message translates to:
  /// **'Mesh Wi-Fi or two routers?'**
  String get tipMeshTitle;

  /// No description provided for @tipMeshBody.
  ///
  /// In en, this message translates to:
  /// **'If the hub hangs off a second router, your phone may not see it. Plug the hub into the main router, or connect by its address.'**
  String get tipMeshBody;

  /// No description provided for @tipByAddressTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect by address'**
  String get tipByAddressTitle;

  /// No description provided for @tipByAddressBody.
  ///
  /// In en, this message translates to:
  /// **'Find the hub\'s address in your router\'s app, then tap Enter details manually.'**
  String get tipByAddressBody;

  /// No description provided for @tipSameNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'Same network'**
  String get tipSameNetworkTitle;

  /// No description provided for @tipSameNetworkBody.
  ///
  /// In en, this message translates to:
  /// **'Phone and hub must be on the same Wi-Fi. Turn mobile data off.'**
  String get tipSameNetworkBody;

  /// No description provided for @tipAddressChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'The address changed'**
  String get tipAddressChangedTitle;

  /// No description provided for @tipAddressChangedBody.
  ///
  /// In en, this message translates to:
  /// **'Hubs can get a new address after a restart. Check it in your router\'s app, and reserve it there so it stays the same.'**
  String get tipAddressChangedBody;

  /// No description provided for @tipRightPortTitle.
  ///
  /// In en, this message translates to:
  /// **'The right port'**
  String get tipRightPortTitle;

  /// No description provided for @tipRightPortBody.
  ///
  /// In en, this message translates to:
  /// **'MQTT is usually 1883 (8883 with TLS). 8080 or 80 is the hub\'s web page, not MQTT.'**
  String get tipRightPortBody;

  /// No description provided for @tipStartBrokerTitle.
  ///
  /// In en, this message translates to:
  /// **'The broker is running'**
  String get tipStartBrokerTitle;

  /// No description provided for @tipStartBrokerBody.
  ///
  /// In en, this message translates to:
  /// **'Start Mosquitto or the Mosquitto broker app, then try again.'**
  String get tipStartBrokerBody;

  /// No description provided for @tipMosquitto2Title.
  ///
  /// In en, this message translates to:
  /// **'Mosquitto 2'**
  String get tipMosquitto2Title;

  /// No description provided for @tipMosquitto2Body.
  ///
  /// In en, this message translates to:
  /// **'Mosquitto 2 only accepts connections from the hub itself until it\'s set to listen on the network (port 1883).'**
  String get tipMosquitto2Body;

  /// No description provided for @tipMqttLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'The MQTT login, not the web login'**
  String get tipMqttLoginTitle;

  /// No description provided for @tipMqttLoginBody.
  ///
  /// In en, this message translates to:
  /// **'Your hub\'s web page password is usually not the MQTT one. Home Assistant: use a Home Assistant user, or the login set in the Mosquitto broker app.'**
  String get tipMqttLoginBody;

  /// No description provided for @tipSpacesTitle.
  ///
  /// In en, this message translates to:
  /// **'Check for spaces'**
  String get tipSpacesTitle;

  /// No description provided for @tipSpacesBody.
  ///
  /// In en, this message translates to:
  /// **'Copying a password can add a space at the end.'**
  String get tipSpacesBody;

  /// No description provided for @tipZ2mBrokerTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT uses this broker'**
  String get tipZ2mBrokerTitle;

  /// No description provided for @tipZ2mBrokerBody.
  ///
  /// In en, this message translates to:
  /// **'In Zigbee2MQTT\'s settings, check that its MQTT server is this same broker.'**
  String get tipZ2mBrokerBody;

  /// No description provided for @tipBaseTopicTitle.
  ///
  /// In en, this message translates to:
  /// **'Base topic'**
  String get tipBaseTopicTitle;

  /// No description provided for @tipBaseTopicBody.
  ///
  /// In en, this message translates to:
  /// **'If you changed the base topic from \"zigbee2mqtt\", enter it in manual setup.'**
  String get tipBaseTopicBody;

  /// No description provided for @tipPairFirstTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair devices first'**
  String get tipPairFirstTitle;

  /// No description provided for @tipPairFirstBody.
  ///
  /// In en, this message translates to:
  /// **'Open Zigbee2MQTT\'s web page and pair at least one device, then check again.'**
  String get tipPairFirstBody;

  /// No description provided for @tipRestartZ2mTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart Zigbee2MQTT'**
  String get tipRestartZ2mTitle;

  /// No description provided for @tipRestartZ2mBody.
  ///
  /// In en, this message translates to:
  /// **'If devices are paired but none arrive, restart Zigbee2MQTT so it publishes its device list.'**
  String get tipRestartZ2mBody;

  /// No description provided for @tipNumberAddressTitle.
  ///
  /// In en, this message translates to:
  /// **'Use the number address'**
  String get tipNumberAddressTitle;

  /// No description provided for @tipNumberAddressBody.
  ///
  /// In en, this message translates to:
  /// **'Names ending in .local don\'t work on every Android phone. Try the hub\'s number address, like 192.168.1.20.'**
  String get tipNumberAddressBody;

  /// No description provided for @tipPortProtocolTitle.
  ///
  /// In en, this message translates to:
  /// **'Port and protocol'**
  String get tipPortProtocolTitle;

  /// No description provided for @tipPortProtocolBody.
  ///
  /// In en, this message translates to:
  /// **'TCP on 1883 is the usual. Pick TLS or WebSocket only if your broker is set up for it.'**
  String get tipPortProtocolBody;

  /// No description provided for @tipManualLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get tipManualLoginTitle;

  /// No description provided for @tipManualLoginBody.
  ///
  /// In en, this message translates to:
  /// **'Leave username and password empty if your broker has none. Otherwise use the MQTT login, not the hub\'s web login.'**
  String get tipManualLoginBody;

  /// No description provided for @tipHubOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Is the hub on?'**
  String get tipHubOnTitle;

  /// No description provided for @tipHubOnBody.
  ///
  /// In en, this message translates to:
  /// **'A power cut or update may have restarted it. Give it a minute after it comes back.'**
  String get tipHubOnBody;

  /// No description provided for @tipAwayTitle.
  ///
  /// In en, this message translates to:
  /// **'Are you at home?'**
  String get tipAwayTitle;

  /// No description provided for @tipAwayBody.
  ///
  /// In en, this message translates to:
  /// **'Away from home, the app needs a remote address (for example Tailscale). Set it in the home\'s connection settings.'**
  String get tipAwayBody;

  /// No description provided for @tipTailscaleIpTitle.
  ///
  /// In en, this message translates to:
  /// **'Use the Tailscale IP, not the name'**
  String get tipTailscaleIpTitle;

  /// No description provided for @tipTailscaleIpBody.
  ///
  /// In en, this message translates to:
  /// **'Names ending in .ts.net often don\'t resolve inside apps. Open the Tailscale app on the phone and make sure it\'s connected, then use the hub\'s 100.x.y.z address as the Remote host.'**
  String get tipTailscaleIpBody;

  /// No description provided for @tipHomeAddressChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Did the address change?'**
  String get tipHomeAddressChangedTitle;

  /// No description provided for @tipHomeAddressChangedBody.
  ///
  /// In en, this message translates to:
  /// **'After a router restart the hub may get a new address. Reserve its address in your router\'s app, then update the home.'**
  String get tipHomeAddressChangedBody;

  /// No description provided for @tipRestartZ2mButtonTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart Zigbee2MQTT'**
  String get tipRestartZ2mButtonTitle;

  /// No description provided for @tipRestartZ2mButtonBody.
  ///
  /// In en, this message translates to:
  /// **'If the broker restarted, Zigbee2MQTT\'s device list is gone until Zigbee2MQTT restarts. Use the Restart Zigbee2MQTT button on the Devices tab.'**
  String get tipRestartZ2mButtonBody;

  /// No description provided for @tipZ2mRunningTitle.
  ///
  /// In en, this message translates to:
  /// **'Is Zigbee2MQTT running?'**
  String get tipZ2mRunningTitle;

  /// No description provided for @tipZ2mRunningBody.
  ///
  /// In en, this message translates to:
  /// **'Open its web page. If it doesn\'t load, restart it on your hub.'**
  String get tipZ2mRunningBody;

  /// No description provided for @tipCantConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t connect to my hub'**
  String get tipCantConnectTitle;

  /// No description provided for @tipCantConnectBody.
  ///
  /// In en, this message translates to:
  /// **'Same Wi-Fi, broker running, Allow External or Mosquitto listening on the network, then connect by address.'**
  String get tipCantConnectBody;

  /// No description provided for @tipDeviceWrongTitle.
  ///
  /// In en, this message translates to:
  /// **'A device shows wrong or doesn\'t respond'**
  String get tipDeviceWrongTitle;

  /// No description provided for @tipDeviceWrongBody.
  ///
  /// In en, this message translates to:
  /// **'Check it in Zigbee2MQTT\'s web page first. If it works there, use Report a problem.'**
  String get tipDeviceWrongBody;

  /// No description provided for @tipHowDoITitle.
  ///
  /// In en, this message translates to:
  /// **'How do I…'**
  String get tipHowDoITitle;

  /// No description provided for @tipHowDoIBody.
  ///
  /// In en, this message translates to:
  /// **'Scenes, Wall display, schedules and backups are in Help & Guide.'**
  String get tipHowDoIBody;

  /// No description provided for @tipRenameHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename a home'**
  String get tipRenameHomeTitle;

  /// No description provided for @tipRenameHomeBody.
  ///
  /// In en, this message translates to:
  /// **'A home named after its address? Settings › Homes, tap the home, then tap Name.'**
  String get tipRenameHomeBody;

  /// No description provided for @tipWhatYouNeedTitle.
  ///
  /// In en, this message translates to:
  /// **'What you need'**
  String get tipWhatYouNeedTitle;

  /// No description provided for @tipWhatYouNeedBody.
  ///
  /// In en, this message translates to:
  /// **'A small hub running Zigbee2MQTT and an MQTT broker (Mosquitto): an SMLIGHT hub, a Raspberry Pi or any Linux box. Home Assistant works too, but you don\'t need it.'**
  String get tipWhatYouNeedBody;

  /// No description provided for @tipSetupAtHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'On the same Wi-Fi'**
  String get tipSetupAtHomeTitle;

  /// No description provided for @tipSetupAtHomeBody.
  ///
  /// In en, this message translates to:
  /// **'Set up at home, with your phone on the same Wi-Fi as the hub.'**
  String get tipSetupAtHomeBody;

  /// No description provided for @tipFindSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Then'**
  String get tipFindSetupTitle;

  /// No description provided for @tipFindSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Leave the demo and tap Find my setup. ZigDash looks for your hub on its own.'**
  String get tipFindSetupBody;

  /// No description provided for @getHelpNoEmailApp.
  ///
  /// In en, this message translates to:
  /// **'No email app found. Copy the details and write to {email}.'**
  String getHelpNoEmailApp(Object email);

  /// No description provided for @shortcutWorking.
  ///
  /// In en, this message translates to:
  /// **'working…'**
  String get shortcutWorking;

  /// No description provided for @shortcutCantReach.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach home'**
  String get shortcutCantReach;

  /// No description provided for @shortcutNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed'**
  String get shortcutNotConfirmed;

  /// No description provided for @shortcutRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get shortcutRemoved;

  /// A scene shortcut's line once its commands went out (not every device answered yet).
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get shortcutSceneSent;

  /// A scene shortcut's line once every device reported its new state.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get shortcutSceneConfirmed;

  /// No description provided for @shortcutChooseDevice.
  ///
  /// In en, this message translates to:
  /// **'Choose a device'**
  String get shortcutChooseDevice;

  /// Title of the scene widget's picker.
  ///
  /// In en, this message translates to:
  /// **'Choose a scene'**
  String get shortcutChooseScene;

  /// Scene widget picker, when there are no scenes yet.
  ///
  /// In en, this message translates to:
  /// **'Open ZigDash and create a scene first.'**
  String get shortcutOpenAppFirstScene;

  /// Title of the group widget's picker.
  ///
  /// In en, this message translates to:
  /// **'Choose a group'**
  String get shortcutChooseGroup;

  /// Group widget picker: build a group by hand instead of from a dashboard section.
  ///
  /// In en, this message translates to:
  /// **'Pick devices…'**
  String get shortcutPickDevices;

  /// Group widget picker: label of the name field for a hand-picked group.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get shortcutGroupName;

  /// Group widget picker: how many devices and scenes a group can hold.
  ///
  /// In en, this message translates to:
  /// **'Up to 5 devices and 3 scenes'**
  String get shortcutGroupLimit;

  /// No description provided for @shortcutAddTile.
  ///
  /// In en, this message translates to:
  /// **'Add to Quick Settings'**
  String get shortcutAddTile;

  /// Device page: button offering a home-screen widget or a Quick Settings tile for the device.
  ///
  /// In en, this message translates to:
  /// **'Add shortcut'**
  String get shortcutAddShortcut;

  /// Adds a widget for this device or scene to the phone's home screen.
  ///
  /// In en, this message translates to:
  /// **'Add to home screen'**
  String get shortcutAddToHome;

  /// Dialog title when the launcher can't add a widget for the app.
  ///
  /// In en, this message translates to:
  /// **'Add the widget'**
  String get shortcutWidgetHowToTitle;

  /// How to add a ZigDash widget by hand.
  ///
  /// In en, this message translates to:
  /// **'Long-press an empty spot on your home screen, tap Widgets, find ZigDash and drag the widget you want.'**
  String get shortcutWidgetHowTo;

  /// No description provided for @shortcutTileReady.
  ///
  /// In en, this message translates to:
  /// **'{name} is on Quick Settings tile ZigDash {slot}'**
  String shortcutTileReady(Object name, Object slot);

  /// No description provided for @shortcutTileAlready.
  ///
  /// In en, this message translates to:
  /// **'{name} is already on tile ZigDash {slot}'**
  String shortcutTileAlready(Object name, Object slot);

  /// No description provided for @shortcutTileHowToTitle.
  ///
  /// In en, this message translates to:
  /// **'Add the tile'**
  String get shortcutTileHowToTitle;

  /// No description provided for @shortcutTileHowTo.
  ///
  /// In en, this message translates to:
  /// **'Open Quick Settings (swipe down twice), tap the pencil to edit, and drag “ZigDash {slot}” into your tiles.'**
  String shortcutTileHowTo(Object slot);

  /// No description provided for @shortcutPickTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a device for ZigDash {slot}'**
  String shortcutPickTitle(Object slot);

  /// No description provided for @shortcutPickEmpty.
  ///
  /// In en, this message translates to:
  /// **'No devices to switch yet. Put a light, plug or shutter on a dashboard first.'**
  String get shortcutPickEmpty;

  /// No description provided for @shortcutSlotsFull.
  ///
  /// In en, this message translates to:
  /// **'All 4 ZigDash tiles are in use. Which one should show this device instead?'**
  String get shortcutSlotsFull;

  /// No description provided for @shortcutSlotLabel.
  ///
  /// In en, this message translates to:
  /// **'ZigDash {slot}'**
  String shortcutSlotLabel(Object slot);

  /// No description provided for @shortcutSlotEmpty.
  ///
  /// In en, this message translates to:
  /// **'Not used'**
  String get shortcutSlotEmpty;

  /// No description provided for @deviceRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get deviceRename;

  /// No description provided for @deviceRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename device'**
  String get deviceRenameTitle;

  /// No description provided for @deviceRenameHint.
  ///
  /// In en, this message translates to:
  /// **'A name for the room or the device, like Bedroom'**
  String get deviceRenameHint;

  /// No description provided for @deviceRenamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed to {name}'**
  String deviceRenamed(Object name);

  /// No description provided for @deviceRenameFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t rename: {reason}'**
  String deviceRenameFailed(Object reason);

  /// No description provided for @deviceRenameNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t answer'**
  String get deviceRenameNoAnswer;

  /// No description provided for @deviceNamesTitle.
  ///
  /// In en, this message translates to:
  /// **'Names'**
  String get deviceNamesTitle;

  /// No description provided for @deviceNamesFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the names. Try again.'**
  String get deviceNamesFailed;

  /// Home-screen widget picker, when no device is on a dashboard yet.
  ///
  /// In en, this message translates to:
  /// **'Open ZigDash and put a device on a dashboard first.'**
  String get shortcutOpenAppFirst;

  /// One-time dashboard card asking what to build next.
  ///
  /// In en, this message translates to:
  /// **'What should ZigDash do next?'**
  String get pollTitle;

  /// Under the poll title, for people who share usage data. Several choices can be picked.
  ///
  /// In en, this message translates to:
  /// **'Pick any you\'d use. Your answers are sent with your anonymous usage data.'**
  String get pollBody;

  /// Hides the poll for good.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get pollNotNow;

  /// Snackbar after answering the poll.
  ///
  /// In en, this message translates to:
  /// **'Thanks! That helps decide what comes next.'**
  String get pollThanks;

  /// Poll choice: put new Zigbee devices in pairing mode and add them from the app.
  ///
  /// In en, this message translates to:
  /// **'Pair new devices from ZigDash'**
  String get pollPair;

  /// Poll choice: change a device's settings (calibration, reporting) and update its firmware.
  ///
  /// In en, this message translates to:
  /// **'Device settings and firmware updates'**
  String get pollDeviceSettings;

  /// Poll choice: work with Home Assistant's own Zigbee (ZHA) instead of Zigbee2MQTT.
  ///
  /// In en, this message translates to:
  /// **'Work with ZHA, without Zigbee2MQTT'**
  String get pollZha;

  /// Poll choice: control the home by asking an AI assistant such as Claude or ChatGPT.
  ///
  /// In en, this message translates to:
  /// **'Control my home from my AI assistant'**
  String get pollAiAssistant;

  /// Poll choice; also opens Request a feature to say what.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get pollOther;

  /// Button that sends the picked poll choices.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get pollSend;

  /// Settings row under 'What should ZigDash do next?', which opens the poll.
  ///
  /// In en, this message translates to:
  /// **'Vote for what comes next'**
  String get settingsPollSubtitle;

  /// One-time dashboard card after the first setup, asking why the user tried the app.
  ///
  /// In en, this message translates to:
  /// **'What made you try ZigDash?'**
  String get whyTitle;

  /// Body of the why card.
  ///
  /// In en, this message translates to:
  /// **'One tap helps decide what to build. Your answer is sent with your anonymous usage data.'**
  String get whyBody;

  /// Why-card choice.
  ///
  /// In en, this message translates to:
  /// **'Quicker than my other app'**
  String get whyFaster;

  /// Why-card choice.
  ///
  /// In en, this message translates to:
  /// **'Easy for the family'**
  String get whyFamily;

  /// Why-card choice.
  ///
  /// In en, this message translates to:
  /// **'A wall tablet'**
  String get whyWallTablet;

  /// Why-card choice: direct MQTT keeps working with no Home Assistant or while it is down.
  ///
  /// In en, this message translates to:
  /// **'Works without Home Assistant'**
  String get whyWithoutHa;

  /// Why-card choice.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get whyOther;

  /// Snackbar after answering the why card.
  ///
  /// In en, this message translates to:
  /// **'Thanks for telling us!'**
  String get whyThanks;

  /// Poll card text for people who don't share usage data.
  ///
  /// In en, this message translates to:
  /// **'Usage data is off, so nothing is sent from here. Tell us with Request a feature instead.'**
  String get pollNoAnalytics;

  /// Notification: a leak sensor got wet. {name} is the device's name.
  ///
  /// In en, this message translates to:
  /// **'💧 Leak — {name}'**
  String alertLeak(Object name);

  /// Notification: the leak sensor is dry again.
  ///
  /// In en, this message translates to:
  /// **'✅ {name} is dry again'**
  String alertLeakCleared(Object name);

  /// Notification: smoke detected.
  ///
  /// In en, this message translates to:
  /// **'🔥 Smoke — {name}'**
  String alertSmoke(Object name);

  /// Notification: no more smoke.
  ///
  /// In en, this message translates to:
  /// **'✅ No more smoke at {name}'**
  String alertSmokeCleared(Object name);

  /// Notification: a door or window opened.
  ///
  /// In en, this message translates to:
  /// **'🚪 {name} opened'**
  String alertOpened(Object name);

  /// Notification: a battery is low; {value} is the percentage.
  ///
  /// In en, this message translates to:
  /// **'🔋 Battery low — {name}, {value}%'**
  String alertBattery(Object name, Object value);

  /// The test notification's text.
  ///
  /// In en, this message translates to:
  /// **'ZigDash test alert'**
  String get alertTest;

  /// Android notification channel for leak and smoke (urgent).
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alertsChannel;

  /// What the urgent channel carries.
  ///
  /// In en, this message translates to:
  /// **'Leaks, smoke and carbon monoxide'**
  String get alertsChannelDescription;

  /// Android notification channel for doors and batteries.
  ///
  /// In en, this message translates to:
  /// **'Notices'**
  String get noticesChannel;

  /// What the notices channel carries.
  ///
  /// In en, this message translates to:
  /// **'Doors, windows, batteries and reading limits'**
  String get noticesChannelDescription;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alertsTitle;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts are on'**
  String get alertsStatusOn;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts are paused: ZigDash Engine on your hub isn\'t reporting'**
  String get alertsStatusPaused;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get alertsStatusNotSetUp;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'This phone isn\'t getting notifications'**
  String get alertsStatusPhoneOff;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Get a notification on this phone when a leak, smoke, carbon monoxide, a reading limit, an opened door or a low battery is reported, even with ZigDash closed. ZigDash Engine on your hub watches the devices; ZigDash sets it up.'**
  String get alertsIntro;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Set up alerts on the hub'**
  String get alertsSetUpHub;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts are set up on your hub'**
  String get alertsHubInstalled;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'The alerts flow on the hub is up to date'**
  String get alertsHubUpdated;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Node-RED asks for a login, so import the flow by hand:'**
  String get alertsHubNeedsLogin;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Open Node-RED on the hub, choose Import, paste the copied flow, pick your broker in the broker node, and Deploy.'**
  String get alertsHubManualSteps;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Copy the flow'**
  String get alertsCopyFlow;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Flow copied'**
  String get alertsFlowCopied;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts need Node-RED on the hub, and nothing answers on port 1880 at {host}. On an SMLIGHT SMHUB, install it under Apps.'**
  String alertsNoNodeRed(Object host);

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t accept ZigDash Engine'**
  String get alertsHubFailed;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Recent alerts'**
  String get alertsRecent;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet'**
  String get alertsRecentNone;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Your alerts'**
  String get alertsYourAlerts;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Add alert'**
  String get alertsAdd;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Notifications on this phone'**
  String get alertsNotificationsOnThisPhone;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'This phone has no Google services, so ZigDash can\'t receive pushes here.'**
  String get alertsNoGoogle;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Send test notification'**
  String get alertsSendTest;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Test sent. It should arrive now.'**
  String get alertsTestSent;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'The hub couldn\'t send it ({status})'**
  String alertsTestFailed(Object status);

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'No answer from the hub. Is the alerts flow running?'**
  String get alertsTestTimedOut;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Not connected to the hub'**
  String get alertsNotConnected;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Turn alerts off'**
  String get alertsTurnOff;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts stop for every phone of this Home.'**
  String get alertsTurnOffBody;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Leak'**
  String get alertKindLeak;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Smoke'**
  String get alertKindSmoke;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Door or window opened'**
  String get alertKindOpened;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Battery low'**
  String get alertKindBattery;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alert'**
  String get alertsEditTitle;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'What'**
  String get alertsKind;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get alertsDevices;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'No device of this Home reports that.'**
  String get alertsNoDevicesForKind;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Only between'**
  String get alertsHours;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Any time'**
  String get alertsHoursAny;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get alertsHoursFrom;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get alertsHoursTo;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Battery below'**
  String get alertsThreshold;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Delete alert'**
  String get alertsDelete;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Notify me…'**
  String get alertsNotifyMe;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Alerts to ZigDash are encrypted end to end: Google\'s push service carries them but can\'t read them. Nothing else leaves your hub.'**
  String get alertsWhatLeaves;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Android may stop ZigDash in the background, so notifications could be late or missed. Allow it to run in the background in Android\'s settings (on Samsung: Battery › Never sleeping apps).'**
  String get alertsRestricted;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Open Android settings'**
  String get alertsOpenSettings;

  /// Alerts screen.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get alertsOff;

  /// Alerts screen, suggested alerts on first visit.
  ///
  /// In en, this message translates to:
  /// **'Suggested alerts'**
  String get alertsSuggested;

  /// Alerts screen, suggested alerts on first visit.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device} other{{count} devices}}'**
  String alertsSuggestedCount(int count);

  /// Alerts screen, suggested alerts on first visit.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get alertsTurnOn;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Share alerts'**
  String get alertsShare;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Anyone with this link gets this Home\'s alerts in the ntfy app, with no ZigDash needed. The alert text goes through ntfy.sh unencrypted.'**
  String get alertsShareBody;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get alertsShareLink;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'New link'**
  String get alertsShareNewLink;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get alertsShareCopied;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get alertsShareOff;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Get notifications with ntfy'**
  String get alertsGetWithNtfy;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Pushover'**
  String get alertsPushover;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Smoke, leak and carbon monoxide alerts repeat until acknowledged. Needs a Pushover account (\$4.99 once after a trial); its keys are kept on your broker.'**
  String get alertsPushoverBody;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'User key'**
  String get alertsPushoverUser;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'App token'**
  String get alertsPushoverToken;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'Hide device names'**
  String get alertsHideNames;

  /// Alerts screen: sharing with the household (ntfy) and Pushover.
  ///
  /// In en, this message translates to:
  /// **'ntfy server'**
  String get alertsNtfyServer;

  /// No description provided for @wallSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Wall display'**
  String get wallSheetTitle;

  /// No description provided for @wallSheetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'For a tablet on the wall.'**
  String get wallSheetSubtitle;

  /// No description provided for @wallKeepOn.
  ///
  /// In en, this message translates to:
  /// **'Keep the screen on and hide the bars'**
  String get wallKeepOn;

  /// No description provided for @wallKeepOnSubtitle.
  ///
  /// In en, this message translates to:
  /// **'They come back with a touch and hide again after 10 seconds.'**
  String get wallKeepOnSubtitle;

  /// No description provided for @wallFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get wallFullscreen;

  /// No description provided for @wallFullscreenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hides Android\'s status and navigation bars too.'**
  String get wallFullscreenSubtitle;

  /// No description provided for @wallDimAfter.
  ///
  /// In en, this message translates to:
  /// **'Dim after'**
  String get wallDimAfter;

  /// No description provided for @wallDimOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get wallDimOff;

  /// No description provided for @wallIdleTitle.
  ///
  /// In en, this message translates to:
  /// **'When no one touches it'**
  String get wallIdleTitle;

  /// No description provided for @wallIdleAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get wallIdleAfter;

  /// No description provided for @wallIdleNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get wallIdleNever;

  /// No description provided for @wallIdleShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get wallIdleShow;

  /// No description provided for @wallIdleShowDim.
  ///
  /// In en, this message translates to:
  /// **'Dimmed'**
  String get wallIdleShowDim;

  /// No description provided for @wallIdleShowClock.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get wallIdleShowClock;

  /// No description provided for @wallIdleShowBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get wallIdleShowBlack;

  /// No description provided for @wallIdleShowReadings.
  ///
  /// In en, this message translates to:
  /// **'Readings'**
  String get wallIdleShowReadings;

  /// No description provided for @proBadge.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get proBadge;

  /// No description provided for @wallIdleReadingsNone.
  ///
  /// In en, this message translates to:
  /// **'This dashboard has no readings yet. Add a reading or a sensor tile first.'**
  String get wallIdleReadingsNone;

  /// No description provided for @wallIdleReadingsPick.
  ///
  /// In en, this message translates to:
  /// **'Readings on the clock (up to {count})'**
  String wallIdleReadingsPick(int count);

  /// No description provided for @wallProNote.
  ///
  /// In en, this message translates to:
  /// **'Readings on the clock, wake on motion, the night schedule and alarms are part of ZigDash Pro, a one-time purchase.'**
  String get wallProNote;

  /// No description provided for @wallAlarmLeak.
  ///
  /// In en, this message translates to:
  /// **'Water leak'**
  String get wallAlarmLeak;

  /// No description provided for @wallAlarmSmoke.
  ///
  /// In en, this message translates to:
  /// **'Smoke'**
  String get wallAlarmSmoke;

  /// No description provided for @wallAlarmGas.
  ///
  /// In en, this message translates to:
  /// **'Gas'**
  String get wallAlarmGas;

  /// No description provided for @wallAlarmCo.
  ///
  /// In en, this message translates to:
  /// **'Carbon monoxide'**
  String get wallAlarmCo;

  /// No description provided for @wallAlarmOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get wallAlarmOk;

  /// No description provided for @wallMotionTitle.
  ///
  /// In en, this message translates to:
  /// **'Wake on motion'**
  String get wallMotionTitle;

  /// No description provided for @wallMotionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A sensor that sees someone wakes the screen.'**
  String get wallMotionSubtitle;

  /// No description provided for @wallMotionNone.
  ///
  /// In en, this message translates to:
  /// **'No motion, presence or door sensors in this Home.'**
  String get wallMotionNone;

  /// No description provided for @wallAlarmsTitle.
  ///
  /// In en, this message translates to:
  /// **'Alarms take over the screen'**
  String get wallAlarmsTitle;

  /// No description provided for @wallAlarmsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Leak, smoke, gas or carbon monoxide fills the screen until someone taps OK. Only while ZigDash is open on this tablet; Alerts reach phones anywhere.'**
  String get wallAlarmsSubtitle;

  /// No description provided for @wallAlarmSound.
  ///
  /// In en, this message translates to:
  /// **'Play a sound'**
  String get wallAlarmSound;

  /// No description provided for @wallNightTitle.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get wallNightTitle;

  /// No description provided for @wallNightSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Black between these hours. Motion wakes it only dimly; alarms always fully.'**
  String get wallNightSubtitle;

  /// No description provided for @wallNightFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get wallNightFrom;

  /// No description provided for @wallNightTo.
  ///
  /// In en, this message translates to:
  /// **'to'**
  String get wallNightTo;

  /// No description provided for @wallDimMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String wallDimMinutes(Object minutes);

  /// No description provided for @kioskLock.
  ///
  /// In en, this message translates to:
  /// **'Kiosk lock'**
  String get kioskLock;

  /// No description provided for @kioskLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only this Home\'s dashboards and their controls stay reachable. Long-press the title to leave.'**
  String get kioskLockSubtitle;

  /// No description provided for @kioskPin.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get kioskPin;

  /// No description provided for @kioskPinSet.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get kioskPinSet;

  /// No description provided for @kioskPinNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get kioskPinNotSet;

  /// No description provided for @kioskPinChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get kioskPinChange;

  /// No description provided for @kioskPinRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get kioskPinRemove;

  /// No description provided for @kioskPinSetTitle.
  ///
  /// In en, this message translates to:
  /// **'Set a PIN'**
  String get kioskPinSetTitle;

  /// No description provided for @kioskPinEnterTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the PIN'**
  String get kioskPinEnterTitle;

  /// No description provided for @kioskPinHint.
  ///
  /// In en, this message translates to:
  /// **'4 digits'**
  String get kioskPinHint;

  /// No description provided for @kioskPinConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Again'**
  String get kioskPinConfirmHint;

  /// No description provided for @kioskPinMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two PINs differ.'**
  String get kioskPinMismatch;

  /// No description provided for @kioskPinWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN.'**
  String get kioskPinWrong;

  /// No description provided for @kioskPinForgot.
  ///
  /// In en, this message translates to:
  /// **'Forgot the PIN?'**
  String get kioskPinForgot;

  /// No description provided for @kioskPinForgotBody.
  ///
  /// In en, this message translates to:
  /// **'A forgotten PIN can only be reset by clearing ZigDash\'s data in Android\'s settings, which removes this Home unless you have a backup. Export one before setting a PIN.'**
  String get kioskPinForgotBody;

  /// No description provided for @kioskExportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export backup'**
  String get kioskExportBackup;

  /// No description provided for @kioskOsPin.
  ///
  /// In en, this message translates to:
  /// **'Also pin ZigDash on Android'**
  String get kioskOsPin;

  /// No description provided for @kioskOsPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Android blocks Home and recent apps until ZigDash is unpinned. A tablet without a lock screen unpins with a gesture, so this is not the lock.'**
  String get kioskOsPinSubtitle;

  /// No description provided for @kioskOn.
  ///
  /// In en, this message translates to:
  /// **'Kiosk on. Long-press the title to leave.'**
  String get kioskOn;

  /// No description provided for @kioskLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave kiosk?'**
  String get kioskLeaveTitle;

  /// No description provided for @kioskLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get kioskLeave;

  /// No description provided for @kioskStay.
  ///
  /// In en, this message translates to:
  /// **'Stay'**
  String get kioskStay;

  /// No description provided for @a11yKioskLeave.
  ///
  /// In en, this message translates to:
  /// **'Long-press to leave kiosk'**
  String get a11yKioskLeave;

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyTitle;

  /// No description provided for @historyRangeDay.
  ///
  /// In en, this message translates to:
  /// **'24 hours'**
  String get historyRangeDay;

  /// No description provided for @historyRangeWeek.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get historyRangeWeek;

  /// No description provided for @historyRangeMonth.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get historyRangeMonth;

  /// No description provided for @historySetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Record history on your hub'**
  String get historySetupTitle;

  /// No description provided for @historySetupBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash has no server, so ZigDash Engine on your hub records the numbers on your dashboards every 15 minutes. It keeps 30 days, on your own broker.'**
  String get historySetupBody;

  /// No description provided for @historySetupAction.
  ///
  /// In en, this message translates to:
  /// **'Set up on the hub'**
  String get historySetupAction;

  /// No description provided for @historyInstalled.
  ///
  /// In en, this message translates to:
  /// **'Recording. The first values appear within 15 minutes.'**
  String get historyInstalled;

  /// No description provided for @historyNoNodeRed.
  ///
  /// In en, this message translates to:
  /// **'History needs Node-RED on the hub, and nothing answers on port 1880 at {host}. On an SMLIGHT SMHUB, install it under Apps.'**
  String historyNoNodeRed(String host);

  /// No description provided for @historyRecordingSince.
  ///
  /// In en, this message translates to:
  /// **'Recording since {date}'**
  String historyRecordingSince(String date);

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No values yet. The recorder saves every 15 minutes.'**
  String get historyEmpty;

  /// No description provided for @historyRecorderOffline.
  ///
  /// In en, this message translates to:
  /// **'The recorder on the hub isn\'t answering, so recent values may be missing.'**
  String get historyRecorderOffline;

  /// No description provided for @historyLocked.
  ///
  /// In en, this message translates to:
  /// **'Longer history is part of ZigDash Pro, a one-time purchase.'**
  String get historyLocked;

  /// No description provided for @historyUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get historyUnlock;

  /// No description provided for @proTitle.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Pro'**
  String get proTitle;

  /// No description provided for @proAbout.
  ///
  /// In en, this message translates to:
  /// **'Unlimited automations, longer history and wall tablet extras. Supports the open-source project.'**
  String get proAbout;

  /// No description provided for @proUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Unlocked. Thank you for supporting ZigDash.'**
  String get proUnlocked;

  /// No description provided for @proScreenIntro.
  ///
  /// In en, this message translates to:
  /// **'ZigDash is free and open source, built by one person in their spare time. Pro is a one-time purchase that keeps it going.'**
  String get proScreenIntro;

  /// No description provided for @proWhatYouGet.
  ///
  /// In en, this message translates to:
  /// **'What you get'**
  String get proWhatYouGet;

  /// No description provided for @proGetHistory.
  ///
  /// In en, this message translates to:
  /// **'History for 7 and 30 days, not just today'**
  String get proGetHistory;

  /// No description provided for @proGetWall.
  ///
  /// In en, this message translates to:
  /// **'Wall tablet: readings on the clock, wake on motion, a night schedule and alarms'**
  String get proGetWall;

  /// No description provided for @proGetFuture.
  ///
  /// In en, this message translates to:
  /// **'Every Pro feature that comes later, at no extra cost'**
  String get proGetFuture;

  /// No description provided for @proFreeTitle.
  ///
  /// In en, this message translates to:
  /// **'Free forever'**
  String get proFreeTitle;

  /// No description provided for @proFreeBody.
  ///
  /// In en, this message translates to:
  /// **'Setup, dashboards, every device control, widgets, Quick Settings tiles, alerts, three automations per home and the wall tablet itself stay free. Nothing that is free today becomes paid.'**
  String get proFreeBody;

  /// No description provided for @proBuy.
  ///
  /// In en, this message translates to:
  /// **'Get Pro'**
  String get proBuy;

  /// No description provided for @proBuyPrice.
  ///
  /// In en, this message translates to:
  /// **'Get Pro · {price}'**
  String proBuyPrice(String price);

  /// No description provided for @proOnce.
  ///
  /// In en, this message translates to:
  /// **'One payment, no subscription. Bought on another phone with the same Google account? It unlocks automatically.'**
  String get proOnce;

  /// No description provided for @proRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore purchase'**
  String get proRestore;

  /// No description provided for @proRestored.
  ///
  /// In en, this message translates to:
  /// **'Pro is unlocked on this phone.'**
  String get proRestored;

  /// No description provided for @proRestoreNone.
  ///
  /// In en, this message translates to:
  /// **'Google Play has no Pro purchase for this Google account. Bought it with another account? Switch accounts in the Play Store, then try again.'**
  String get proRestoreNone;

  /// No description provided for @proRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach Google Play. Try again in a moment.'**
  String get proRestoreFailed;

  /// Pro screen while a Play payment is pending (slow card, cash): the only line shown.
  ///
  /// In en, this message translates to:
  /// **'Your payment is waiting in Google Play. Pro unlocks when it goes through.'**
  String get proPending;

  /// Google Play answered that it can't sell Pro on this phone (no billing, product unavailable).
  ///
  /// In en, this message translates to:
  /// **'Google Play can\'t sell Pro on this phone right now.'**
  String get proPlayCantSell;

  /// Pro screen: Google Play has not answered; shown with a Try again button.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach Google Play.'**
  String get proPlayUnreachable;

  /// No description provided for @historyNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Only numbers shown on a dashboard are recorded. Add this one as a tile to start its history.'**
  String get historyNotRecorded;

  /// No description provided for @historyRecordHere.
  ///
  /// In en, this message translates to:
  /// **'Record on this device'**
  String get historyRecordHere;

  /// No description provided for @historyRecordHereHint.
  ///
  /// In en, this message translates to:
  /// **'Can\'t use ZigDash Engine on your hub? ZigDash can record on a phone or tablet that stays open, like a wall tablet. Every phone of this Home sees the history.'**
  String get historyRecordHereHint;

  /// No description provided for @historyRecordingHere.
  ///
  /// In en, this message translates to:
  /// **'This device records history while ZigDash is open. The first values appear within 15 minutes.'**
  String get historyRecordingHere;

  /// No description provided for @wallRecordHistory.
  ///
  /// In en, this message translates to:
  /// **'Record history on this device'**
  String get wallRecordHistory;

  /// No description provided for @wallRecordHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every 15 minutes while ZigDash is open, for every phone of this Home. Not needed when ZigDash Engine on your hub records.'**
  String get wallRecordHistorySubtitle;

  /// No description provided for @historyNeedsPassword.
  ///
  /// In en, this message translates to:
  /// **'One more step: your broker asks for a login. Open Node-RED at {host}:1880, double-click \"ZigDash history broker\", type the MQTT password on its Security tab, then Deploy. ZigDash never sends your password to the hub.'**
  String historyNeedsPassword(String host);

  /// No description provided for @historyNotConnected.
  ///
  /// In en, this message translates to:
  /// **'The recorder isn\'t reporting. Open Automations to check ZigDash Engine on your hub.'**
  String get historyNotConnected;

  /// No description provided for @historyPersistence.
  ///
  /// In en, this message translates to:
  /// **'History lives on your broker. If you run Mosquitto yourself, make sure its config has \"persistence true\", or history is lost when the broker restarts.'**
  String get historyPersistence;

  /// No description provided for @haImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import from Home Assistant'**
  String get haImportTitle;

  /// No description provided for @haImportSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Names and rooms you set up in Home Assistant'**
  String get haImportSettingsSubtitle;

  /// No description provided for @haImportIntro.
  ///
  /// In en, this message translates to:
  /// **'Bring the names and rooms you set up in Home Assistant. ZigDash reads them once and keeps nothing else from Home Assistant.'**
  String get haImportIntro;

  /// No description provided for @haImportAddress.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant address'**
  String get haImportAddress;

  /// No description provided for @haImportAddressHelp.
  ///
  /// In en, this message translates to:
  /// **'The address you open Home Assistant with, like 192.168.1.20:8123'**
  String get haImportAddressHelp;

  /// No description provided for @haImportToken.
  ///
  /// In en, this message translates to:
  /// **'Long-lived access token'**
  String get haImportToken;

  /// No description provided for @haImportTokenHelp.
  ///
  /// In en, this message translates to:
  /// **'In Home Assistant, open your profile, then Security › Long-lived access tokens › Create token. Copy it and paste it here. ZigDash uses it once and doesn\'t keep it; you can delete it in Home Assistant afterwards.'**
  String get haImportTokenHelp;

  /// No description provided for @haImportRead.
  ///
  /// In en, this message translates to:
  /// **'Read from Home Assistant'**
  String get haImportRead;

  /// No description provided for @haImportReading.
  ///
  /// In en, this message translates to:
  /// **'Reading Home Assistant…'**
  String get haImportReading;

  /// No description provided for @haImportApplying.
  ///
  /// In en, this message translates to:
  /// **'Importing…'**
  String get haImportApplying;

  /// No description provided for @haImportNoAddress.
  ///
  /// In en, this message translates to:
  /// **'Type the address you open Home Assistant with.'**
  String get haImportNoAddress;

  /// No description provided for @haImportNoToken.
  ///
  /// In en, this message translates to:
  /// **'Paste a long-lived access token.'**
  String get haImportNoToken;

  /// No description provided for @haImportUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Nothing answered at that address. Check it, and that your phone is on your home network. It\'s the address you open Home Assistant with in your browser, which may not be your broker\'s.'**
  String get haImportUnreachable;

  /// No description provided for @haImportNotHa.
  ///
  /// In en, this message translates to:
  /// **'Something answered at that address, but it isn\'t Home Assistant.'**
  String get haImportNotHa;

  /// No description provided for @haImportBadToken.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant refused that token. Create a new one and paste it again.'**
  String get haImportBadToken;

  /// No description provided for @haImportCertificate.
  ///
  /// In en, this message translates to:
  /// **'Your phone doesn\'t trust this Home Assistant\'s certificate. Try its http:// address on your home network.'**
  String get haImportCertificate;

  /// No description provided for @haImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant answered, but reading it failed. Try again.'**
  String get haImportFailed;

  /// No description provided for @haImportNoDevices.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can\'t see this home\'s devices right now. Connect to the home, then try again.'**
  String get haImportNoDevices;

  /// No description provided for @haImportAutomations.
  ///
  /// In en, this message translates to:
  /// **'Your automations stay in Home Assistant and keep running.'**
  String get haImportAutomations;

  /// No description provided for @haImportFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device found in Home Assistant} other{{count} devices found in Home Assistant}}'**
  String haImportFound(int count);

  /// No description provided for @haImportRenameNote.
  ///
  /// In en, this message translates to:
  /// **'Tiles still named after their device take the name from Home Assistant. Dashboards you built stay as they are.'**
  String get haImportRenameNote;

  /// No description provided for @haImportMakeDashboards.
  ///
  /// In en, this message translates to:
  /// **'Also add dashboards from your floors and rooms'**
  String get haImportMakeDashboards;

  /// No description provided for @haImportOtherRooms.
  ///
  /// In en, this message translates to:
  /// **'Other rooms'**
  String get haImportOtherRooms;

  /// No description provided for @haImportNoRoom.
  ///
  /// In en, this message translates to:
  /// **'No room'**
  String get haImportNoRoom;

  /// No description provided for @haImportApply.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get haImportApply;

  /// No description provided for @haImportBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get haImportBack;

  /// No description provided for @haImportZhaOnly.
  ///
  /// In en, this message translates to:
  /// **'These devices run on ZHA, Home Assistant\'s own Zigbee, not on Zigbee2MQTT, so ZigDash can\'t show them.'**
  String get haImportZhaOnly;

  /// No description provided for @haImportNothing.
  ///
  /// In en, this message translates to:
  /// **'None of this home\'s Zigbee2MQTT devices are in Home Assistant.'**
  String get haImportNothing;

  /// No description provided for @haImportDone.
  ///
  /// In en, this message translates to:
  /// **'Done. Tiles renamed: {renamed}. Dashboards added: {dashboards}.'**
  String haImportDone(int renamed, int dashboards);

  /// No description provided for @haImportOpen.
  ///
  /// In en, this message translates to:
  /// **'Open dashboards'**
  String get haImportOpen;

  /// No description provided for @haImportOfferTitle.
  ///
  /// In en, this message translates to:
  /// **'Bring your names and rooms from Home Assistant?'**
  String get haImportOfferTitle;

  /// No description provided for @haImportOfferBody.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant is on your network. ZigDash can name your tiles and add a dashboard per floor and room, the way you set them up there.'**
  String get haImportOfferBody;

  /// No description provided for @haImportOfferBodyZha.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can name your tiles and add a dashboard per floor and room, from the names and rooms you gave your devices in Home Assistant, ZHA\'s included.'**
  String get haImportOfferBodyZha;

  /// No description provided for @haImportNoZ2mDevices.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT has no devices yet. Pair your devices there first, then open Import from Home Assistant in this home\'s settings.'**
  String get haImportNoZ2mDevices;

  /// No description provided for @haImportOfferLater.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get haImportOfferLater;

  /// No description provided for @haImportOfferGo.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get haImportOfferGo;

  /// No description provided for @haImportSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Home Assistant'**
  String get haImportSignIn;

  /// No description provided for @haImportSignInHelp.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant\'s own login opens in your browser. ZigDash never sees your password and signs out again after reading.'**
  String get haImportSignInHelp;

  /// No description provided for @haImportOrToken.
  ///
  /// In en, this message translates to:
  /// **'Or use a long-lived token'**
  String get haImportOrToken;

  /// No description provided for @haImportReadToken.
  ///
  /// In en, this message translates to:
  /// **'Read with token'**
  String get haImportReadToken;

  /// No description provided for @haImportSignInRefused.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant didn\'t accept the sign-in. This happens when Home Assistant has no internet access. Use a long-lived token below instead.'**
  String get haImportSignInRefused;

  /// Import from Home Assistant (3.2.9): the browser came back without signing in.
  ///
  /// In en, this message translates to:
  /// **'Sign-in didn\'t finish. If the page didn\'t open, check the address: it\'s the one you open Home Assistant with in your browser, which may not be your broker\'s. Or use a long-lived token below.'**
  String get haImportSignInUnfinished;

  /// No description provided for @setupIsolatedHint.
  ///
  /// In en, this message translates to:
  /// **'Your phone can see almost nothing else on this Wi-Fi. It may be on a guest network, or the router may keep devices apart (often called client or AP isolation). Join your main Wi-Fi, or turn that off, then try again.'**
  String get setupIsolatedHint;

  /// No description provided for @setupAuthTrust.
  ///
  /// In en, this message translates to:
  /// **'Your login stays on this phone and goes only to your own broker. ZigDash has no server and no account, and every MQTT app logs in this way. Safest: a separate MQTT user just for ZigDash, which you can remove any time.'**
  String get setupAuthTrust;

  /// No description provided for @setupAuthWhatKept.
  ///
  /// In en, this message translates to:
  /// **'What ZigDash keeps'**
  String get setupAuthWhatKept;

  /// No description provided for @setupAuthDemoFirst.
  ///
  /// In en, this message translates to:
  /// **'Try the demo first'**
  String get setupAuthDemoFirst;

  /// No description provided for @automationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Automations'**
  String get automationsTitle;

  /// No description provided for @engineRunningOnHub.
  ///
  /// In en, this message translates to:
  /// **'Running on hub'**
  String get engineRunningOnHub;

  /// No description provided for @engineChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking your hub…'**
  String get engineChecking;

  /// No description provided for @engineAwayNoHubTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach your hub right now'**
  String get engineAwayNoHubTitle;

  /// No description provided for @engineAwayNoHubBody.
  ///
  /// In en, this message translates to:
  /// **'You\'re away, and your hub isn\'t connected to ZigDash\'s remote access, or its internet is down. Your automations keep running on the hub.'**
  String get engineAwayNoHubBody;

  /// Automations tab on the Demo home, which has no hub: one line.
  ///
  /// In en, this message translates to:
  /// **'Automations run on your own hub.'**
  String get engineDemoHub;

  /// No description provided for @engineAwayReinstallAtHome.
  ///
  /// In en, this message translates to:
  /// **'You can reinstall the Engine when you\'re at home.'**
  String get engineAwayReinstallAtHome;

  /// No description provided for @engineNoConnection.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can\'t reach this Home\'s broker right now. Automations are set up while connected at home.'**
  String get engineNoConnection;

  /// No description provided for @engineCheckNoBrokerTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach your hub\'s broker'**
  String get engineCheckNoBrokerTitle;

  /// No description provided for @engineCheckNoBrokerBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can\'t connect to your broker. Are you on your home Wi-Fi? Away from home, Automations need Remote control.'**
  String get engineCheckNoBrokerBody;

  /// No description provided for @engineCheckNoZ2mTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT isn\'t answering'**
  String get engineCheckNoZ2mTitle;

  /// No description provided for @engineCheckNoZ2mBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash is connected to your broker but hears nothing from Zigbee2MQTT on \"{base}\". Check that Zigbee2MQTT is running and uses this broker, then restart it.'**
  String engineCheckNoZ2mBody(String base);

  /// No description provided for @engineCheckNoExtensionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t finish answering'**
  String get engineCheckNoExtensionsTitle;

  /// No description provided for @engineCheckNoExtensionsBody.
  ///
  /// In en, this message translates to:
  /// **'Restart Zigbee2MQTT, then try again. If it happens again, update Zigbee2MQTT.'**
  String get engineCheckNoExtensionsBody;

  /// No description provided for @engineCheckNoAnswerTitle.
  ///
  /// In en, this message translates to:
  /// **'Your hub didn\'t answer'**
  String get engineCheckNoAnswerTitle;

  /// No description provided for @engineCheckNoAnswerBody.
  ///
  /// In en, this message translates to:
  /// **'Restart Zigbee2MQTT, then try again.'**
  String get engineCheckNoAnswerBody;

  /// No description provided for @engineCheckBrokerSettings.
  ///
  /// In en, this message translates to:
  /// **'Broker settings'**
  String get engineCheckBrokerSettings;

  /// No description provided for @engineRestarting.
  ///
  /// In en, this message translates to:
  /// **'Restarting Zigbee2MQTT… Your devices are back in about 30 seconds.'**
  String get engineRestarting;

  /// No description provided for @engineInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing on your hub…'**
  String get engineInstalling;

  /// No description provided for @engineTooOldTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT needs an update'**
  String get engineTooOldTitle;

  /// No description provided for @engineTooOldBody.
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee2MQTT is version {version}. Automations need 2.4 or newer. Update Zigbee2MQTT on your hub, then come back here.'**
  String engineTooOldBody(Object version);

  /// No description provided for @engineInstall.
  ///
  /// In en, this message translates to:
  /// **'Install on hub'**
  String get engineInstall;

  /// No description provided for @engineDeclinedTitle.
  ///
  /// In en, this message translates to:
  /// **'No automations on this hub'**
  String get engineDeclinedTitle;

  /// No description provided for @engineDeclinedBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT on your hub doesn\'t allow add-ons, so nothing can run your rules while your phone is away. Scenes, alerts and the dashboard work as before.'**
  String get engineDeclinedBody;

  /// No description provided for @engineAllowAfterAll.
  ///
  /// In en, this message translates to:
  /// **'Allow add-ons after all'**
  String get engineAllowAfterAll;

  /// No description provided for @engineConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT needs one setting changed'**
  String get engineConsentTitle;

  /// No description provided for @engineConsentBody.
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee2MQTT blocks add-ons like ZigDash Engine, as new installs do. To run automations on your hub, ZigDash would turn on \"Allow external JavaScript\" in Zigbee2MQTT and restart it.'**
  String get engineConsentBody;

  /// No description provided for @engineConsentOutage.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT restarts once. Your lights and sensors can\'t be reached for about 30 seconds.'**
  String get engineConsentOutage;

  /// No description provided for @engineConsentOpen.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Engine is open source. You can read it on your Zigbee2MQTT page under Extensions.'**
  String get engineConsentOpen;

  /// No description provided for @engineConsentUndo.
  ///
  /// In en, this message translates to:
  /// **'You can turn the setting off again later. Automations stop then.'**
  String get engineConsentUndo;

  /// No description provided for @engineConsentYes.
  ///
  /// In en, this message translates to:
  /// **'Change the setting and restart'**
  String get engineConsentYes;

  /// No description provided for @engineConsentNo.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get engineConsentNo;

  /// No description provided for @automationsPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'Automations paused'**
  String get automationsPausedTitle;

  /// No description provided for @automationsPausedBody.
  ///
  /// In en, this message translates to:
  /// **'Your hub hasn\'t reported in for over a minute, so no automation can run until it does. Your rules are kept.'**
  String get automationsPausedBody;

  /// No description provided for @engineReinstall.
  ///
  /// In en, this message translates to:
  /// **'Reinstall on hub'**
  String get engineReinstall;

  /// No description provided for @engineStoppedTitle.
  ///
  /// In en, this message translates to:
  /// **'Automations paused: ZigDash Engine stopped itself'**
  String get engineStoppedTitle;

  /// No description provided for @engineStoppedBody.
  ///
  /// In en, this message translates to:
  /// **'It ran into errors three times in an hour and switched off so Zigbee2MQTT keeps running. Your rules are kept.'**
  String get engineStoppedBody;

  /// No description provided for @engineStartAgain.
  ///
  /// In en, this message translates to:
  /// **'Start again'**
  String get engineStartAgain;

  /// No description provided for @engineReportProblem.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get engineReportProblem;

  /// No description provided for @engineRunningTitle.
  ///
  /// In en, this message translates to:
  /// **'Your hub is ready for automations'**
  String get engineRunningTitle;

  /// No description provided for @engineRunningBody.
  ///
  /// In en, this message translates to:
  /// **'Rules loaded on the hub: {count}. Creating automations comes in the next step of this release.'**
  String engineRunningBody(Object count);

  /// No description provided for @engineClockOff.
  ///
  /// In en, this message translates to:
  /// **'Your hub\'s clock is more than five minutes off. Time-based automations will run at the wrong time until it is fixed.'**
  String get engineClockOff;

  /// No description provided for @engineRulesUnknown.
  ///
  /// In en, this message translates to:
  /// **'Rules ZigDash Engine on your hub can\'t run yet: {count}. Update it by reinstalling.'**
  String engineRulesUnknown(Object count);

  /// No description provided for @engineInstallRefused.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT refused ZigDash Engine: {error}'**
  String engineInstallRefused(Object error);

  /// No description provided for @engineInstallNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t answer. Check that the Home is connected and try again.'**
  String get engineInstallNoAnswer;

  /// No description provided for @engineConsentFailed.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t accept the change or didn\'t come back. Check your hub and try again.'**
  String get engineConsentFailed;

  /// No description provided for @autoValMotion.
  ///
  /// In en, this message translates to:
  /// **'motion'**
  String get autoValMotion;

  /// No description provided for @autoValNoMotion.
  ///
  /// In en, this message translates to:
  /// **'no motion'**
  String get autoValNoMotion;

  /// No description provided for @autoValClosed.
  ///
  /// In en, this message translates to:
  /// **'closed'**
  String get autoValClosed;

  /// No description provided for @autoValOpened.
  ///
  /// In en, this message translates to:
  /// **'opened'**
  String get autoValOpened;

  /// No description provided for @autoValLeak.
  ///
  /// In en, this message translates to:
  /// **'leak'**
  String get autoValLeak;

  /// No description provided for @autoValDry.
  ///
  /// In en, this message translates to:
  /// **'dry'**
  String get autoValDry;

  /// No description provided for @autoValSmoke.
  ///
  /// In en, this message translates to:
  /// **'smoke'**
  String get autoValSmoke;

  /// No description provided for @autoValNoSmoke.
  ///
  /// In en, this message translates to:
  /// **'no smoke'**
  String get autoValNoSmoke;

  /// No description provided for @autoValOn.
  ///
  /// In en, this message translates to:
  /// **'on'**
  String get autoValOn;

  /// No description provided for @autoValOff.
  ///
  /// In en, this message translates to:
  /// **'off'**
  String get autoValOff;

  /// No description provided for @autoValToggle.
  ///
  /// In en, this message translates to:
  /// **'toggle'**
  String get autoValToggle;

  /// No description provided for @autoValOpen.
  ///
  /// In en, this message translates to:
  /// **'open'**
  String get autoValOpen;

  /// No description provided for @autoValClose.
  ///
  /// In en, this message translates to:
  /// **'close'**
  String get autoValClose;

  /// No description provided for @autoValStop.
  ///
  /// In en, this message translates to:
  /// **'stop'**
  String get autoValStop;

  /// No description provided for @autoWhenAbove.
  ///
  /// In en, this message translates to:
  /// **'When {device}: {property} above {value}'**
  String autoWhenAbove(Object device, Object property, Object value);

  /// No description provided for @autoWhenBelow.
  ///
  /// In en, this message translates to:
  /// **'When {device}: {property} below {value}'**
  String autoWhenBelow(Object device, Object property, Object value);

  /// No description provided for @autoWhenDevice.
  ///
  /// In en, this message translates to:
  /// **'When {device}: {what}'**
  String autoWhenDevice(Object device, Object what);

  /// No description provided for @autoAtTime.
  ///
  /// In en, this message translates to:
  /// **'At {time}'**
  String autoAtTime(Object time);

  /// No description provided for @autoSunrise.
  ///
  /// In en, this message translates to:
  /// **'sunrise'**
  String get autoSunrise;

  /// No description provided for @autoSunset.
  ///
  /// In en, this message translates to:
  /// **'sunset'**
  String get autoSunset;

  /// No description provided for @autoAfterSun.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min after {sun}'**
  String autoAfterSun(Object minutes, Object sun);

  /// No description provided for @autoBeforeSun.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min before {sun}'**
  String autoBeforeSun(Object minutes, Object sun);

  /// No description provided for @autoAtSun.
  ///
  /// In en, this message translates to:
  /// **'At {sun}'**
  String autoAtSun(Object sun);

  /// No description provided for @autoEveryDay.
  ///
  /// In en, this message translates to:
  /// **'every day'**
  String get autoEveryDay;

  /// No description provided for @autoWeekdays.
  ///
  /// In en, this message translates to:
  /// **'weekdays'**
  String get autoWeekdays;

  /// No description provided for @autoWeekends.
  ///
  /// In en, this message translates to:
  /// **'weekends'**
  String get autoWeekends;

  /// No description provided for @autoBetween.
  ///
  /// In en, this message translates to:
  /// **'between {from} and {to}'**
  String autoBetween(Object from, Object to);

  /// No description provided for @autoDeviceIs.
  ///
  /// In en, this message translates to:
  /// **'{device} is {value}'**
  String autoDeviceIs(Object device, Object value);

  /// No description provided for @autoRunScene.
  ///
  /// In en, this message translates to:
  /// **'Run “{scene}”'**
  String autoRunScene(Object scene);

  /// No description provided for @autoSetDevice.
  ///
  /// In en, this message translates to:
  /// **'{device}: {state}'**
  String autoSetDevice(Object device, Object state);

  /// No description provided for @autoOffAfter.
  ///
  /// In en, this message translates to:
  /// **'{action}, off again after {minutes} min'**
  String autoOffAfter(Object action, Object minutes);

  /// No description provided for @autoErrPickTrigger.
  ///
  /// In en, this message translates to:
  /// **'Pick a device and what it does.'**
  String get autoErrPickTrigger;

  /// No description provided for @autoErrValue.
  ///
  /// In en, this message translates to:
  /// **'Type a number for the reading.'**
  String get autoErrValue;

  /// No description provided for @autoErrDays.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one day.'**
  String get autoErrDays;

  /// No description provided for @autoErrTown.
  ///
  /// In en, this message translates to:
  /// **'Set your town for sunrise and sunset.'**
  String get autoErrTown;

  /// No description provided for @autoErrPickAction.
  ///
  /// In en, this message translates to:
  /// **'Pick what should happen.'**
  String get autoErrPickAction;

  /// No description provided for @autoErrEmptyScene.
  ///
  /// In en, this message translates to:
  /// **'That scene has nothing to send.'**
  String get autoErrEmptyScene;

  /// No description provided for @autoSceneTilesSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 of this scene\'s actions runs only from this phone at home, not from Automations.} other{{count} of this scene\'s actions run only from this phone at home, not from Automations.}}'**
  String autoSceneTilesSkipped(int count);

  /// No description provided for @autoErrNotConnected.
  ///
  /// In en, this message translates to:
  /// **'ZigDash isn\'t connected to this Home. Try again at home.'**
  String get autoErrNotConnected;

  /// No description provided for @autoNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New automation'**
  String get autoNewTitle;

  /// No description provided for @autoEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit automation'**
  String get autoEditTitle;

  /// No description provided for @autoName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get autoName;

  /// No description provided for @autoNameHint.
  ///
  /// In en, this message translates to:
  /// **'What this does (optional)'**
  String get autoNameHint;

  /// No description provided for @autoWhen.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get autoWhen;

  /// No description provided for @autoOnlyIf.
  ///
  /// In en, this message translates to:
  /// **'Only if'**
  String get autoOnlyIf;

  /// No description provided for @autoThen.
  ///
  /// In en, this message translates to:
  /// **'Then'**
  String get autoThen;

  /// No description provided for @autoEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get autoEnabled;

  /// No description provided for @autoDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete automation'**
  String get autoDelete;

  /// No description provided for @autoSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get autoSave;

  /// No description provided for @autoDeviceChanges.
  ///
  /// In en, this message translates to:
  /// **'A device changes'**
  String get autoDeviceChanges;

  /// No description provided for @autoTimeComes.
  ///
  /// In en, this message translates to:
  /// **'A time comes'**
  String get autoTimeComes;

  /// No description provided for @autoDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get autoDevice;

  /// No description provided for @autoAbove.
  ///
  /// In en, this message translates to:
  /// **'above'**
  String get autoAbove;

  /// No description provided for @autoBelow.
  ///
  /// In en, this message translates to:
  /// **'below'**
  String get autoBelow;

  /// No description provided for @autoClockTime.
  ///
  /// In en, this message translates to:
  /// **'Clock time'**
  String get autoClockTime;

  /// No description provided for @autoAt.
  ///
  /// In en, this message translates to:
  /// **'At'**
  String get autoAt;

  /// No description provided for @autoShift.
  ///
  /// In en, this message translates to:
  /// **'Shift in minutes (minus is before)'**
  String get autoShift;

  /// No description provided for @autoTownNone.
  ///
  /// In en, this message translates to:
  /// **'No town set'**
  String get autoTownNone;

  /// No description provided for @autoTownIs.
  ///
  /// In en, this message translates to:
  /// **'Sun times for {town}'**
  String autoTownIs(Object town);

  /// No description provided for @autoTownSet.
  ///
  /// In en, this message translates to:
  /// **'Set town'**
  String get autoTownSet;

  /// No description provided for @autoTownChange.
  ///
  /// In en, this message translates to:
  /// **'Change town'**
  String get autoTownChange;

  /// No description provided for @autoDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get autoDays;

  /// No description provided for @autoNoConditions.
  ///
  /// In en, this message translates to:
  /// **'No conditions. It runs every time.'**
  String get autoNoConditions;

  /// No description provided for @autoAddHours.
  ///
  /// In en, this message translates to:
  /// **'Between hours'**
  String get autoAddHours;

  /// No description provided for @autoFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get autoFrom;

  /// No description provided for @autoTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get autoTo;

  /// No description provided for @autoAddDeviceCondition.
  ///
  /// In en, this message translates to:
  /// **'A device is…'**
  String get autoAddDeviceCondition;

  /// No description provided for @autoRunASceneOption.
  ///
  /// In en, this message translates to:
  /// **'Run a scene'**
  String get autoRunASceneOption;

  /// No description provided for @autoSetADevice.
  ///
  /// In en, this message translates to:
  /// **'Set a device'**
  String get autoSetADevice;

  /// No description provided for @autoScene.
  ///
  /// In en, this message translates to:
  /// **'Scene'**
  String get autoScene;

  /// No description provided for @autoTurnOffAgain.
  ///
  /// In en, this message translates to:
  /// **'Turn off again'**
  String get autoTurnOffAgain;

  /// No description provided for @autoStaysAsSet.
  ///
  /// In en, this message translates to:
  /// **'Stays as set'**
  String get autoStaysAsSet;

  /// No description provided for @autoOffAfterMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} minutes after it ran'**
  String autoOffAfterMinutes(Object minutes);

  /// No description provided for @autoTownSearch.
  ///
  /// In en, this message translates to:
  /// **'Town'**
  String get autoTownSearch;

  /// No description provided for @autoTownWhy.
  ///
  /// In en, this message translates to:
  /// **'Used only for sunrise and sunset. Stored on your hub, never your location.'**
  String get autoTownWhy;

  /// No description provided for @autoNewButton.
  ///
  /// In en, this message translates to:
  /// **'New automation'**
  String get autoNewButton;

  /// No description provided for @autoEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing runs yet. Tap New automation to make the first one.'**
  String get autoEmptyBody;

  /// No description provided for @autoOnlyIfList.
  ///
  /// In en, this message translates to:
  /// **'only if {list}'**
  String autoOnlyIfList(Object list);

  /// No description provided for @autoEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get autoEdit;

  /// No description provided for @autoNeverRan.
  ///
  /// In en, this message translates to:
  /// **'never ran'**
  String get autoNeverRan;

  /// No description provided for @autoRanAt.
  ///
  /// In en, this message translates to:
  /// **'ran {time}'**
  String autoRanAt(Object time);

  /// No description provided for @autoFreeCount.
  ///
  /// In en, this message translates to:
  /// **'{count} of {max} free automations'**
  String autoFreeCount(Object count, Object max);

  /// No description provided for @autoRecentRuns.
  ///
  /// In en, this message translates to:
  /// **'Recent runs'**
  String get autoRecentRuns;

  /// No description provided for @autoDeleted.
  ///
  /// In en, this message translates to:
  /// **'(deleted)'**
  String get autoDeleted;

  /// No description provided for @autoCeilingTitle.
  ///
  /// In en, this message translates to:
  /// **'{count} automations are free. Want more?'**
  String autoCeilingTitle(Object count);

  /// No description provided for @autoCeilingBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash is free and open source, built by one person. Pro is a one-time purchase: unlimited automations, history for 7 and 30 days and the wall tablet extras. Your automations keep running whatever you choose.'**
  String get autoCeilingBody;

  /// No description provided for @autoCeilingSeePro.
  ///
  /// In en, this message translates to:
  /// **'See Pro'**
  String get autoCeilingSeePro;

  /// No description provided for @engineRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from hub'**
  String get engineRemove;

  /// No description provided for @engineRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove ZigDash Engine from your hub?'**
  String get engineRemoveTitle;

  /// No description provided for @engineRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'Automations stop running. Your rules stay on the hub, so installing ZigDash Engine again brings them back.'**
  String get engineRemoveBody;

  /// No description provided for @autoNoTargets.
  ///
  /// In en, this message translates to:
  /// **'This Home has no light, plug, switch or shutter to control yet.'**
  String get autoNoTargets;

  /// No description provided for @proGetAutomations.
  ///
  /// In en, this message translates to:
  /// **'Unlimited automations; three per home are free'**
  String get proGetAutomations;

  /// No description provided for @proGetRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote control from anywhere, through the ZigDash relay, with no monthly fee'**
  String get proGetRemote;

  /// No description provided for @proRemoteFair.
  ///
  /// In en, this message translates to:
  /// **'Remote access is included while the ZigDash relay runs, for one home, up to five phones and normal household use. It may change or end with notice.'**
  String get proRemoteFair;

  /// No description provided for @autoDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this automation? It stops running on your hub.'**
  String get autoDeleteConfirm;

  /// No description provided for @statusConnectedRelay.
  ///
  /// In en, this message translates to:
  /// **'Connected · Away via ZigDash'**
  String get statusConnectedRelay;

  /// No description provided for @shareHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Share with another phone'**
  String get shareHomeTitle;

  /// No description provided for @shareHomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add this home to another phone with one QR code'**
  String get shareHomeSubtitle;

  /// No description provided for @shareHomeIntro.
  ///
  /// In en, this message translates to:
  /// **'On the other phone, at home on the same Wi-Fi, scan the code with the camera. ZigDash adds this home with its login and your dashboards.'**
  String get shareHomeIntro;

  /// No description provided for @shareHomeLoginWarning.
  ///
  /// In en, this message translates to:
  /// **'The code includes this home\'s broker login. It shows for 2 minutes; show it only to people you trust.'**
  String get shareHomeLoginWarning;

  /// No description provided for @shareHomeShow.
  ///
  /// In en, this message translates to:
  /// **'Show the code'**
  String get shareHomeShow;

  /// No description provided for @shareHomeAtHome.
  ///
  /// In en, this message translates to:
  /// **'Connect at home first: sharing works only on your home network.'**
  String get shareHomeAtHome;

  /// No description provided for @shareHomeScanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan with the other phone\'s camera. The code hides in 2 minutes.'**
  String get shareHomeScanHint;

  /// No description provided for @shareHomeHide.
  ///
  /// In en, this message translates to:
  /// **'Hide the code'**
  String get shareHomeHide;

  /// No description provided for @shareHomeViaHa.
  ///
  /// In en, this message translates to:
  /// **'This home connects through Home Assistant. On the other phone, install ZigDash and sign in with Home Assistant.'**
  String get shareHomeViaHa;

  /// No description provided for @joinHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a shared home'**
  String get joinHomeTitle;

  /// No description provided for @joinHomeInvalid.
  ///
  /// In en, this message translates to:
  /// **'This code isn\'t a ZigDash home invitation, or it\'s damaged.'**
  String get joinHomeInvalid;

  /// No description provided for @joinHomeAlready.
  ///
  /// In en, this message translates to:
  /// **'{name} is already on this phone.'**
  String joinHomeAlready(String name);

  /// No description provided for @joinHomeOpen.
  ///
  /// In en, this message translates to:
  /// **'Open it'**
  String get joinHomeOpen;

  /// No description provided for @joinHomeAsk.
  ///
  /// In en, this message translates to:
  /// **'Add {name} to this phone?'**
  String joinHomeAsk(String name);

  /// No description provided for @joinHomeBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash adds the home with the same connection and login, and takes the dashboards from the other phone. Keep this phone on your home Wi-Fi.'**
  String get joinHomeBody;

  /// No description provided for @joinHomeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add home'**
  String get joinHomeAdd;

  /// No description provided for @joinHomeNoDashboards.
  ///
  /// In en, this message translates to:
  /// **'Home added. The dashboards didn\'t arrive; your devices are on the Devices tab.'**
  String get joinHomeNoDashboards;

  /// No description provided for @remoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote control'**
  String get remoteTitle;

  /// No description provided for @remoteSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Control this home from anywhere, with Pro'**
  String get remoteSettingsSubtitle;

  /// No description provided for @remoteIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Control your home from anywhere'**
  String get remoteIntroTitle;

  /// No description provided for @remoteIntroBody.
  ///
  /// In en, this message translates to:
  /// **'Your hub keeps one connection to ZigDash\'s relay. Away from home, this phone reaches your devices through it. Everything is encrypted on your hub and your phone, so the relay can\'t read your devices or what they do.'**
  String get remoteIntroBody;

  /// No description provided for @remoteNeedsEngine.
  ///
  /// In en, this message translates to:
  /// **'Remote control runs in ZigDash Engine. Install it under Automations first.'**
  String get remoteNeedsEngine;

  /// No description provided for @remoteSetUp.
  ///
  /// In en, this message translates to:
  /// **'Turn on remote control'**
  String get remoteSetUp;

  /// No description provided for @remoteNeedsPro.
  ///
  /// In en, this message translates to:
  /// **'Remote control is part of Pro.'**
  String get remoteNeedsPro;

  /// No description provided for @remoteNotAtHome.
  ///
  /// In en, this message translates to:
  /// **'Turn this on at home, connected to your broker.'**
  String get remoteNotAtHome;

  /// No description provided for @remoteUnreachable.
  ///
  /// In en, this message translates to:
  /// **'ZigDash\'s relay didn\'t answer. Try again later.'**
  String get remoteUnreachable;

  /// No description provided for @remoteRefused.
  ///
  /// In en, this message translates to:
  /// **'The relay refused. Try again, or report a problem.'**
  String get remoteRefused;

  /// No description provided for @remoteOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote control is on'**
  String get remoteOnTitle;

  /// No description provided for @remoteOnBody.
  ///
  /// In en, this message translates to:
  /// **'Away from home, ZigDash connects through the relay by itself.'**
  String get remoteOnBody;

  /// No description provided for @remoteHubOnline.
  ///
  /// In en, this message translates to:
  /// **'Your hub is connected to the relay'**
  String get remoteHubOnline;

  /// No description provided for @remoteHubOffline.
  ///
  /// In en, this message translates to:
  /// **'Your hub isn\'t connected to the relay'**
  String get remoteHubOffline;

  /// No description provided for @remoteTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off remote control'**
  String get remoteTurnOff;

  /// No description provided for @remoteViaRelayNow.
  ///
  /// In en, this message translates to:
  /// **'This phone is connected through the relay right now.'**
  String get remoteViaRelayNow;

  /// No description provided for @remotePhones.
  ///
  /// In en, this message translates to:
  /// **'Phones with remote access'**
  String get remotePhones;

  /// No description provided for @remoteThisPhone.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get remoteThisPhone;

  /// No description provided for @remoteOtherPhone.
  ///
  /// In en, this message translates to:
  /// **'Another phone'**
  String get remoteOtherPhone;

  /// No description provided for @remotePhoneAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {date}'**
  String remotePhoneAdded(Object date);

  /// No description provided for @remoteRemovePhone.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remoteRemovePhone;

  /// No description provided for @remoteRemovePhoneConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this phone? It can no longer reach this home from away.'**
  String get remoteRemovePhoneConfirm;

  /// No description provided for @remoteAddPhone.
  ///
  /// In en, this message translates to:
  /// **'Add a phone'**
  String get remoteAddPhone;

  /// No description provided for @remoteAddPhoneHint.
  ///
  /// In en, this message translates to:
  /// **'At home, scan this with the other phone\'s camera. It opens ZigDash and adds remote control there. Show it only to your own phones.'**
  String get remoteAddPhoneHint;

  /// No description provided for @remoteAddPhoneFailed.
  ///
  /// In en, this message translates to:
  /// **'The relay didn\'t give a login for another phone. A home can have up to five.'**
  String get remoteAddPhoneFailed;

  /// No description provided for @remoteBackupSave.
  ///
  /// In en, this message translates to:
  /// **'Save a key backup'**
  String get remoteBackupSave;

  /// No description provided for @remoteBackupRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore from a key backup'**
  String get remoteBackupRestore;

  /// No description provided for @remoteBackupPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Backup passphrase'**
  String get remoteBackupPassphrase;

  /// No description provided for @remoteBackupPassphraseHint.
  ///
  /// In en, this message translates to:
  /// **'If you lose this phone, the backup and this passphrase bring remote control back on a new one. Use at least 8 characters, and keep the passphrase somewhere else than the file.'**
  String get remoteBackupPassphraseHint;

  /// No description provided for @remoteBackupPassphraseAsk.
  ///
  /// In en, this message translates to:
  /// **'The passphrase you chose when you saved the backup.'**
  String get remoteBackupPassphraseAsk;

  /// No description provided for @remoteBackupPassphraseAgain.
  ///
  /// In en, this message translates to:
  /// **'Passphrase again'**
  String get remoteBackupPassphraseAgain;

  /// No description provided for @remoteBackupSaved.
  ///
  /// In en, this message translates to:
  /// **'Key backup saved'**
  String get remoteBackupSaved;

  /// No description provided for @remoteBackupWrong.
  ///
  /// In en, this message translates to:
  /// **'That passphrase doesn\'t open this backup.'**
  String get remoteBackupWrong;

  /// No description provided for @remoteBackupWrongFile.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a ZigDash key backup.'**
  String get remoteBackupWrongFile;

  /// No description provided for @remotePlayOnly.
  ///
  /// In en, this message translates to:
  /// **'Remote control is in the Google Play version of ZigDash for now.'**
  String get remotePlayOnly;

  /// No description provided for @remotePairTitle.
  ///
  /// In en, this message translates to:
  /// **'Add remote control'**
  String get remotePairTitle;

  /// No description provided for @remotePairBody.
  ///
  /// In en, this message translates to:
  /// **'Which home is this? ZigDash keeps the remote login for it.'**
  String get remotePairBody;

  /// No description provided for @remotePairNoHomes.
  ///
  /// In en, this message translates to:
  /// **'Set this home up on this phone first, at home. Then scan the code again.'**
  String get remotePairNoHomes;

  /// No description provided for @remotePairInvalid.
  ///
  /// In en, this message translates to:
  /// **'This code isn\'t a ZigDash remote control code, or it was cut off.'**
  String get remotePairInvalid;

  /// No description provided for @remotePairDone.
  ///
  /// In en, this message translates to:
  /// **'Remote control is on for {home}'**
  String remotePairDone(Object home);

  /// No description provided for @remoteReconnectHub.
  ///
  /// In en, this message translates to:
  /// **'Reconnect the hub'**
  String get remoteReconnectHub;

  /// No description provided for @remoteTurnOffConfirm.
  ///
  /// In en, this message translates to:
  /// **'This phone leaves remote control and your hub disconnects from the relay. A key backup saved from this phone stops working; other phones keep their access until you remove them.'**
  String get remoteTurnOffConfirm;

  /// No description provided for @remoteHomeId.
  ///
  /// In en, this message translates to:
  /// **'Home ID {id}'**
  String remoteHomeId(Object id);

  /// Automations tab: card pointing to Alerts (3.2.1).
  ///
  /// In en, this message translates to:
  /// **'Get notified on this phone'**
  String get alertsHintTitle;

  /// Automations tab: card pointing to Alerts (3.2.1).
  ///
  /// In en, this message translates to:
  /// **'A leak, smoke, carbon monoxide, a reading limit, an opened door or a low battery can send a notification to this phone, even with ZigDash closed.'**
  String get alertsHintBody;

  /// Automations tab: card pointing to Alerts (3.2.1).
  ///
  /// In en, this message translates to:
  /// **'Set up Alerts'**
  String get alertsHintButton;

  /// Automations tab: card pointing to Alerts (3.2.1).
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get alertsHintNotNow;

  /// Test & connect: a broker with no Zigbee2MQTT on it (3.2.1).
  ///
  /// In en, this message translates to:
  /// **'An MQTT broker answers here, but Zigbee2MQTT isn\'t sending anything on it. Check that Zigbee2MQTT is started and uses this broker, and that the base topic matches its settings. If your Zigbee devices are in Home Assistant\'s ZHA, ZigDash can\'t see them: it works with Zigbee2MQTT.'**
  String get guidedNoZ2mBody;

  /// Devices tab: Zigbee2MQTT found under another base topic (3.2.2).
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT is on this broker with the base topic “{found}”, but this Home looks for “{current}”.'**
  String devicesOtherBaseBody(String found, String current);

  /// Devices tab: button that switches the Home to the base topic found (3.2.2).
  ///
  /// In en, this message translates to:
  /// **'Use “{found}”'**
  String devicesUseBase(String found);

  /// Devices tab: no Zigbee2MQTT on the broker, opens the connection settings (3.2.2).
  ///
  /// In en, this message translates to:
  /// **'Change connection'**
  String get devicesChangeConnection;

  /// Dashboard: Play in-app update banner (3.2.3).
  ///
  /// In en, this message translates to:
  /// **'A new version of ZigDash is ready'**
  String get updateAvailableTitle;

  /// Dashboard: Play in-app update banner (3.2.3).
  ///
  /// In en, this message translates to:
  /// **'It downloads while you keep using ZigDash.'**
  String get updateAvailableBody;

  /// Dashboard: Play in-app update banner (3.2.3).
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateAvailableButton;

  /// Dashboard: Play in-app update banner (3.2.3).
  ///
  /// In en, this message translates to:
  /// **'Downloading the update…'**
  String get updateDownloading;

  /// Dashboard: Play in-app update banner (3.2.3).
  ///
  /// In en, this message translates to:
  /// **'Update downloaded'**
  String get updateReadyTitle;

  /// Dashboard: Play in-app update banner (3.2.3).
  ///
  /// In en, this message translates to:
  /// **'Restart to finish'**
  String get updateReadyButton;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Write to NFC tag'**
  String get nfcWriteTag;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Hold a tag to your phone'**
  String get nfcHoldTitle;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Hold a blank NFC sticker to the back of your phone. Tapping it later runs {name}.'**
  String nfcHoldBody(String name);

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Tag ready'**
  String get nfcWrittenTitle;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Tap your phone on this tag to run {name}. It works with ZigDash closed.'**
  String nfcWrittenBody(String name);

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t write the tag'**
  String get nfcFailedTitle;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'This tag is locked and can\'t be changed. Try another one.'**
  String get nfcReadonlyBody;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'This tag is too small. Use an NTAG213 sticker or larger.'**
  String get nfcTooSmallBody;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Hold the tag still against the back of the phone and try again.'**
  String get nfcFailedBody;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'NFC is off'**
  String get nfcOffTitle;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Turn on NFC in Android\'s settings, then try again.'**
  String get nfcOffBody;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'No NFC on this phone'**
  String get nfcNoneTitle;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t read or write NFC tags.'**
  String get nfcNoneBody;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'Write another tag'**
  String get nfcWriteAnother;

  /// NFC tags (3.3).
  ///
  /// In en, this message translates to:
  /// **'This kind of tag can\'t be written by this phone (often MIFARE Classic). Use an NTAG213, 215 or 216 sticker.'**
  String get nfcUnsupportedBody;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'NFC tags'**
  String get nfcTagsTitle;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'Tags that run a scene or switch a device'**
  String get nfcTagsSubtitle;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'No tags yet. Long-press a scene, light, plug or shutter tile and choose Write to NFC tag.'**
  String get nfcTagsEmpty;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'Runs the scene'**
  String get nfcTagRunsScene;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'Switches on and off'**
  String get nfcTagSwitches;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'written {when}'**
  String nfcTagWritten(String when);

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'last tapped {when}'**
  String nfcTagLastTap(String when);

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'not tapped yet'**
  String get nfcTagNeverTapped;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get nfcTagOffLabel;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'Rewrite'**
  String get nfcTagRewrite;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get nfcTagForget;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'This tag is turned off in ZigDash'**
  String get nfcTagOffToast;

  /// NFC tags list (3.3).
  ///
  /// In en, this message translates to:
  /// **'A tag you turn off does nothing on this phone. Tags written before this list aren\'t shown: rewrite them once.'**
  String get nfcTagsNote;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'ZigDash tag'**
  String get nfcPopupHeader;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'Running…'**
  String get nfcPopupRunning;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'Switching…'**
  String get nfcPopupSwitching;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get nfcPopupDone;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'Closes in 2 seconds'**
  String get nfcPopupClosing;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t reach the home right now. Check the Wi-Fi, or turn on remote control.'**
  String get nfcPopupUnreachable;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'Nothing was switched. Turn it back on in the Home\'s settings, under NFC tags.'**
  String get nfcPopupOffBody;

  /// NFC tag popup (3.3), shown by Android outside the app.
  ///
  /// In en, this message translates to:
  /// **'Open ZigDash'**
  String get nfcPopupOpenApp;

  /// Settings › Home (3.3): copies of Zigbee2MQTT's data folder kept on the phone (hub-backup.md).
  ///
  /// In en, this message translates to:
  /// **'Hub backup'**
  String get hubBackupTitle;

  /// No description provided for @hubBackupSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A daily copy of Zigbee2MQTT\'s network and device names'**
  String get hubBackupSettingsSubtitle;

  /// No description provided for @hubBackupIntro.
  ///
  /// In en, this message translates to:
  /// **'ZigDash keeps a copy of Zigbee2MQTT\'s settings, Zigbee network and device names from your hub, so a hub that was reset or wiped can get its network back. A new copy is taken each day you open ZigDash at home, and the last 7 are kept on this phone.'**
  String get hubBackupIntro;

  /// No description provided for @hubBackupNone.
  ///
  /// In en, this message translates to:
  /// **'No backup yet'**
  String get hubBackupNone;

  /// No description provided for @hubBackupLast.
  ///
  /// In en, this message translates to:
  /// **'Last backup: {when}'**
  String hubBackupLast(String when);

  /// No description provided for @hubBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get hubBackupNow;

  /// No description provided for @hubBackupMade.
  ///
  /// In en, this message translates to:
  /// **'Backed up.'**
  String get hubBackupMade;

  /// No description provided for @hubBackupRefused.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT on this hub can\'t make backups.'**
  String get hubBackupRefused;

  /// No description provided for @hubBackupNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t answer. Check that it\'s running, then try again.'**
  String get hubBackupNoAnswer;

  /// No description provided for @hubBackupOffline.
  ///
  /// In en, this message translates to:
  /// **'This home isn\'t connected right now. Connect to it, then try again.'**
  String get hubBackupOffline;

  /// No description provided for @hubBackupAway.
  ///
  /// In en, this message translates to:
  /// **'Backups are taken at home: the relay doesn\'t carry them.'**
  String get hubBackupAway;

  /// No description provided for @hubBackupNoBroker.
  ///
  /// In en, this message translates to:
  /// **'This home connects through Zigbee2MQTT\'s web page. Backups need its MQTT broker.'**
  String get hubBackupNoBroker;

  /// No description provided for @hubBackupKept.
  ///
  /// In en, this message translates to:
  /// **'Kept on this phone'**
  String get hubBackupKept;

  /// No description provided for @hubBackupSaveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save a copy'**
  String get hubBackupSaveCopy;

  /// No description provided for @hubBackupSaved.
  ///
  /// In en, this message translates to:
  /// **'Copy saved.'**
  String get hubBackupSaved;

  /// No description provided for @hubBackupUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This backup can\'t be opened on this phone.'**
  String get hubBackupUnreadable;

  /// No description provided for @hubBackupRestoreNote.
  ///
  /// In en, this message translates to:
  /// **'Restore puts a backup back on the hub and restarts Zigbee2MQTT. Save a copy gives you Zigbee2MQTT\'s own backup zip to keep somewhere else.'**
  String get hubBackupRestoreNote;

  /// No description provided for @hubBackupPrivate.
  ///
  /// In en, this message translates to:
  /// **'A backup holds your Zigbee network key. Keep saved copies private.'**
  String get hubBackupPrivate;

  /// No description provided for @hubBackupRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get hubBackupRestore;

  /// No description provided for @hubBackupRestoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get hubBackupRestoreTitle;

  /// No description provided for @hubBackupRestoreBody.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT\'s settings, Zigbee network and device list go back to {when}. Zigbee2MQTT restarts, which takes about a minute. Devices paired after this backup will need pairing again.'**
  String hubBackupRestoreBody(String when);

  /// No description provided for @hubBackupRestoreExtensions.
  ///
  /// In en, this message translates to:
  /// **'To write the backup, ZigDash adds a small one-time extension to Zigbee2MQTT. If extensions are off, it turns them on first, which restarts Zigbee2MQTT once more.'**
  String get hubBackupRestoreExtensions;

  /// No description provided for @hubBackupRestoreStageAllow.
  ///
  /// In en, this message translates to:
  /// **'Allowing extensions and restarting Zigbee2MQTT…'**
  String get hubBackupRestoreStageAllow;

  /// No description provided for @hubBackupRestoreStageSend.
  ///
  /// In en, this message translates to:
  /// **'Sending the backup to the hub…'**
  String get hubBackupRestoreStageSend;

  /// No description provided for @hubBackupRestoreStageRestart.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT is starting again on the backup…'**
  String get hubBackupRestoreStageRestart;

  /// No description provided for @hubBackupRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored. Zigbee2MQTT is running on the backup.'**
  String get hubBackupRestored;

  /// No description provided for @hubBackupRestoreNotWritten.
  ///
  /// In en, this message translates to:
  /// **'The restore didn\'t go through, and nothing was changed on the hub. Try again.'**
  String get hubBackupRestoreNotWritten;

  /// No description provided for @hubBackupRestoreRefused.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t accept ZigDash\'s restore extension. Nothing was changed on the hub.'**
  String get hubBackupRestoreRefused;

  /// No description provided for @hubBackupRestoreNotBack.
  ///
  /// In en, this message translates to:
  /// **'The backup was written, but Zigbee2MQTT hasn\'t started again. Restart it on the hub, then check it here.'**
  String get hubBackupRestoreNotBack;

  /// No description provided for @guideIntro.
  ///
  /// In en, this message translates to:
  /// **'Let\'s find it together, one step at a time.'**
  String get guideIntro;

  /// No description provided for @guideStep.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String guideStep(int step, int total);

  /// No description provided for @guideNotHelped.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t help'**
  String get guideNotHelped;

  /// No description provided for @guideBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get guideBack;

  /// No description provided for @guideSkipToHelp.
  ///
  /// In en, this message translates to:
  /// **'Skip to help'**
  String get guideSkipToHelp;

  /// No description provided for @guideVpnTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn off the VPN'**
  String get guideVpnTitle;

  /// No description provided for @guideIsolatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Join your main Wi-Fi'**
  String get guideIsolatedTitle;

  /// No description provided for @guideHubTitle.
  ///
  /// In en, this message translates to:
  /// **'Your hub is here'**
  String get guideHubTitle;

  /// No description provided for @guideWhichTitle.
  ///
  /// In en, this message translates to:
  /// **'What do you open to add a Zigbee device?'**
  String get guideWhichTitle;

  /// No description provided for @guideWhichHa.
  ///
  /// In en, this message translates to:
  /// **'Home Assistant'**
  String get guideWhichHa;

  /// No description provided for @guideWhichZ2m.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT\'s own page'**
  String get guideWhichZ2m;

  /// No description provided for @guideWhichSmlight.
  ///
  /// In en, this message translates to:
  /// **'My SMLIGHT hub\'s page'**
  String get guideWhichSmlight;

  /// No description provided for @guideWhichNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet'**
  String get guideWhichNothing;

  /// No description provided for @guideHaTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Home Assistant'**
  String get guideHaTitle;

  /// No description provided for @guideHaBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can connect through Home Assistant with the login you already use there. No broker password needed.'**
  String get guideHaBody;

  /// No description provided for @guideZhaTitle.
  ///
  /// In en, this message translates to:
  /// **'Using ZHA?'**
  String get guideZhaTitle;

  /// No description provided for @guideRunningTitle.
  ///
  /// In en, this message translates to:
  /// **'Is Zigbee2MQTT running?'**
  String get guideRunningTitle;

  /// No description provided for @guideNotYetTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up Zigbee2MQTT first'**
  String get guideNotYetTitle;

  /// No description provided for @guideZ2mPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Open Zigbee2MQTT\'s page'**
  String get guideZ2mPageTitle;

  /// No description provided for @guideZ2mPageBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash asks Zigbee2MQTT where its broker is. Type the page\'s address as your browser shows it, for example 192.168.1.20:8080.'**
  String get guideZ2mPageBody;

  /// No description provided for @guideWiderTitle.
  ///
  /// In en, this message translates to:
  /// **'Look on the whole network'**
  String get guideWiderTitle;

  /// No description provided for @guideWiderBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash looked at the addresses next to your phone. Mesh Wi-Fi and bigger routers use more of them. Looking at all of them takes about a minute.'**
  String get guideWiderBody;

  /// No description provided for @guideAddressTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the address yourself'**
  String get guideAddressTitle;

  /// No description provided for @guideHelpTitle.
  ///
  /// In en, this message translates to:
  /// **'Let\'s get you help'**
  String get guideHelpTitle;

  /// No description provided for @guideHelpBody.
  ///
  /// In en, this message translates to:
  /// **'Still nothing? Don\'t stop here. Ask your AI assistant with the write-up ZigDash prepares, or ask us: every message gets an answer.'**
  String get guideHelpBody;

  /// No description provided for @loginGuideTitle.
  ///
  /// In en, this message translates to:
  /// **'No MQTT login? Make one'**
  String get loginGuideTitle;

  /// No description provided for @loginGuidePick.
  ///
  /// In en, this message translates to:
  /// **'Where does your broker run?'**
  String get loginGuidePick;

  /// No description provided for @loginGuideHa1.
  ///
  /// In en, this message translates to:
  /// **'In Home Assistant, open your profile (your name at the bottom of the sidebar) and turn on Advanced mode.'**
  String get loginGuideHa1;

  /// No description provided for @loginGuideHa2.
  ///
  /// In en, this message translates to:
  /// **'Go to Settings › People, open the Users tab and tap Add user.'**
  String get loginGuideHa2;

  /// No description provided for @loginGuideHa3.
  ///
  /// In en, this message translates to:
  /// **'Name it, for example zigdash, set a password and create it. It doesn\'t need to be an administrator.'**
  String get loginGuideHa3;

  /// No description provided for @loginGuideHa4.
  ///
  /// In en, this message translates to:
  /// **'Type its username here (the one under Username, in small letters, not the display name) and its password. The names homeassistant and addons don\'t work.'**
  String get loginGuideHa4;

  /// No description provided for @loginGuidePi1.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT already logs in: its configuration.yaml has the user and password under mqtt. You can use those.'**
  String get loginGuidePi1;

  /// No description provided for @loginGuidePi2.
  ///
  /// In en, this message translates to:
  /// **'Or make a new user on the machine that runs Mosquitto. It asks for the password twice:'**
  String get loginGuidePi2;

  /// No description provided for @loginGuidePi3.
  ///
  /// In en, this message translates to:
  /// **'Then restart Mosquitto:'**
  String get loginGuidePi3;

  /// No description provided for @loginGuidePi4.
  ///
  /// In en, this message translates to:
  /// **'In Docker, run both inside the container, with the file that mosquitto.conf names under password_file:'**
  String get loginGuidePi4;

  /// No description provided for @loginGuideSmlight1.
  ///
  /// In en, this message translates to:
  /// **'Open the hub\'s web page and go to Settings › MQTT.'**
  String get loginGuideSmlight1;

  /// No description provided for @loginGuideSmlight2.
  ///
  /// In en, this message translates to:
  /// **'Copy the username and password shown there, or turn on Allow Anonymous and save.'**
  String get loginGuideSmlight2;

  /// No description provided for @loginGuideSmlight3.
  ///
  /// In en, this message translates to:
  /// **'With Allow Anonymous on, no login is needed:'**
  String get loginGuideSmlight3;

  /// No description provided for @loginTryAnonymous.
  ///
  /// In en, this message translates to:
  /// **'Try without a login'**
  String get loginTryAnonymous;

  /// No description provided for @loginCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get loginCopied;

  /// Banner after a device was switched from the app in a few sessions; offers a home-screen widget or a Quick Settings tile.
  ///
  /// In en, this message translates to:
  /// **'Switch {name} without opening ZigDash'**
  String shortcutNudge(Object name);

  /// No description provided for @shortcutNudgeLater.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get shortcutNudgeLater;

  /// No description provided for @shortcutNudgeTile.
  ///
  /// In en, this message translates to:
  /// **'Quick Settings'**
  String get shortcutNudgeTile;

  /// No description provided for @shortcutNudgeWidget.
  ///
  /// In en, this message translates to:
  /// **'Home screen'**
  String get shortcutNudgeWidget;

  /// No description provided for @haWhereAsk.
  ///
  /// In en, this message translates to:
  /// **'Where do you open Home Assistant?'**
  String get haWhereAsk;

  /// No description provided for @haWhereHome.
  ///
  /// In en, this message translates to:
  /// **'At home'**
  String get haWhereHome;

  /// No description provided for @haWhereNabuCasa.
  ///
  /// In en, this message translates to:
  /// **'Nabu Casa'**
  String get haWhereNabuCasa;

  /// No description provided for @haWhereDuckDns.
  ///
  /// In en, this message translates to:
  /// **'DuckDNS'**
  String get haWhereDuckDns;

  /// No description provided for @haWhereOwnDomain.
  ///
  /// In en, this message translates to:
  /// **'Own domain / Cloudflare'**
  String get haWhereOwnDomain;

  /// No description provided for @haWhereHomeHelp.
  ///
  /// In en, this message translates to:
  /// **'At home its address looks like 192.168.1.20:8123. Find it in Home Assistant under Settings › System › Network, or in the Home Assistant app under Settings › Companion app › your server. This phone must be on the same Wi-Fi.'**
  String get haWhereHomeHelp;

  /// No description provided for @haWhereNabuCasaHelp.
  ///
  /// In en, this message translates to:
  /// **'In Home Assistant, open Settings › Home Assistant Cloud and copy the address under Remote access: https://….ui.nabu.casa. It works from anywhere.'**
  String get haWhereNabuCasaHelp;

  /// No description provided for @haWhereDuckDnsHelp.
  ///
  /// In en, this message translates to:
  /// **'The name you chose on duckdns.org, with Home Assistant\'s port: myhome.duckdns.org:8123. It works from anywhere.'**
  String get haWhereDuckDnsHelp;

  /// No description provided for @haWhereOwnDomainHelp.
  ///
  /// In en, this message translates to:
  /// **'The address you open Home Assistant with away from home, like ha.example.com. With a Cloudflare tunnel, it\'s the hostname you set for Home Assistant in Cloudflare. It works from anywhere.'**
  String get haWhereOwnDomainHelp;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'How this phone reaches home'**
  String get remoteNowTitle;

  /// No description provided for @remoteNowHome.
  ///
  /// In en, this message translates to:
  /// **'At home, straight to your broker at {address}'**
  String remoteNowHome(String address);

  /// No description provided for @remoteNowHomePage.
  ///
  /// In en, this message translates to:
  /// **'At home, through Zigbee2MQTT\'s page at {address}'**
  String remoteNowHomePage(String address);

  /// No description provided for @remoteNowHomeHa.
  ///
  /// In en, this message translates to:
  /// **'At home, through Home Assistant at {address}'**
  String remoteNowHomeHa(String address);

  /// No description provided for @remoteNowOwn.
  ///
  /// In en, this message translates to:
  /// **'Away, through your own address {address}'**
  String remoteNowOwn(String address);

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Away, through ZigDash\'s relay'**
  String get remoteNowRelay;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Not connected to your home right now'**
  String get remoteNowOffline;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Two ways to reach home from away'**
  String get remoteWaysTitle;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Your own address'**
  String get remoteWayOwnTitle;

  /// No description provided for @remoteWayOwnSet.
  ///
  /// In en, this message translates to:
  /// **'Free. Set to {address}.'**
  String remoteWayOwnSet(String address);

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Free. Tailscale, a VPN or a forwarded port: add its address to this home\'s connection.'**
  String get remoteWayOwnUnset;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Through ZigDash\'s encrypted relay. No VPN, nothing to open on your router. Part of Pro.'**
  String get remoteWayRelayBody;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'What it takes'**
  String get remoteStepsTitle;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'ZigDash Engine on your hub (free)'**
  String get remoteStepEngine;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Not installed yet. Install it under Automations.'**
  String get remoteStepEngineInstall;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'This hub\'s Zigbee2MQTT is too old for it. Update Zigbee2MQTT first.'**
  String get remoteStepEngineTooOld;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Checked when you\'re home'**
  String get remoteStepEngineLater;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Installed when this phone last saw your hub'**
  String get remoteStepEngineSeen;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get remoteStepDone;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'One payment, no monthly fee'**
  String get remoteStepProNeeded;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'Turn it on when you\'re home'**
  String get remoteStepOnLater;

  /// No description provided for @remoteSeePro.
  ///
  /// In en, this message translates to:
  /// **'See Pro · {price}'**
  String remoteSeePro(String price);

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'This home is reached through Home Assistant. Away from home it works when your Home Assistant address does.'**
  String get remoteUnfitHa;

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'This home is reached through Zigbee2MQTT\'s own page. Remote control needs a home connected to its broker.'**
  String get remoteUnfitZ2m;

  /// No description provided for @proSale.
  ///
  /// In en, this message translates to:
  /// **'Sale: {percent}% off until {date}'**
  String proSale(int percent, String date);

  /// No description provided for @proSaleNoEnd.
  ///
  /// In en, this message translates to:
  /// **'Sale: {percent}% off'**
  String proSaleNoEnd(int percent);

  /// Remote control page and the Pro sale (3.4.4, docs/design/remote-tab.md).
  ///
  /// In en, this message translates to:
  /// **'The sale has ended. This is the price now.'**
  String get proSaleEnded;

  /// Sale card on the Devices tab (3.4.6, docs/design/devices-sale-card.md).
  ///
  /// In en, this message translates to:
  /// **'ZigDash Pro: control your home from anywhere, and more.'**
  String get saleCardRemote;

  /// No description provided for @saleCardHomeAssistant.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Pro: longer history, more automations, and more.'**
  String get saleCardHomeAssistant;

  /// Turn on History card (3.6, docs/design/pro-trial-360.md §2).
  ///
  /// In en, this message translates to:
  /// **'See your home over days'**
  String get historyOnTitle;

  /// No description provided for @historyOnBody.
  ///
  /// In en, this message translates to:
  /// **'Turn on History to see temperatures, power and doors over days and weeks, not just now. ZigDash Engine records on your hub, even when your phone is off.'**
  String get historyOnBody;

  /// No description provided for @historyOnTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on History'**
  String get historyOnTurnOn;

  /// No description provided for @historyOnLater.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get historyOnLater;

  /// No description provided for @historyOnWorking.
  ///
  /// In en, this message translates to:
  /// **'Turning on History…'**
  String get historyOnWorking;

  /// No description provided for @historyOnConsentBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Engine records History on your hub, so it keeps going when your phone is off. Your Zigbee2MQTT blocks add-ons, as new installs do: ZigDash would turn on \"Allow external JavaScript\" and restart it.'**
  String get historyOnConsentBody;

  /// No description provided for @historyOnAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow and restart'**
  String get historyOnAllow;

  /// No description provided for @historyOnBrokerBody.
  ///
  /// In en, this message translates to:
  /// **'History is recorded through your MQTT broker. ZigDash reaches this home through Zigbee2MQTT\'s page, so add the broker first.'**
  String get historyOnBrokerBody;

  /// No description provided for @historyOnAddBroker.
  ///
  /// In en, this message translates to:
  /// **'Add the broker'**
  String get historyOnAddBroker;

  /// No description provided for @historyOnPhoneBody.
  ///
  /// In en, this message translates to:
  /// **'Your hub can\'t run ZigDash Engine. This phone can record instead, while ZigDash is open: best on a wall tablet that stays on.'**
  String get historyOnPhoneBody;

  /// No description provided for @historyOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Record on this phone'**
  String get historyOnPhone;

  /// The 14-day Pro trial (3.6, docs/design/pro-trial-360.md §3).
  ///
  /// In en, this message translates to:
  /// **'Pro is on for 14 days'**
  String get proTrialStartedTitle;

  /// No description provided for @proTrialOfferTitle.
  ///
  /// In en, this message translates to:
  /// **'Try ZigDash Pro free for 14 days'**
  String get proTrialOfferTitle;

  /// No description provided for @proTrialWhat.
  ///
  /// In en, this message translates to:
  /// **'History for 7 and 30 days, the wall tablet extras, and more than three automations.'**
  String get proTrialWhat;

  /// No description provided for @proTrialNoPayment.
  ///
  /// In en, this message translates to:
  /// **'No payment, nothing renews.'**
  String get proTrialNoPayment;

  /// No description provided for @proTrialStart.
  ///
  /// In en, this message translates to:
  /// **'Start the trial'**
  String get proTrialStart;

  /// No description provided for @proTrialEndingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your Pro trial ends in 2 days'**
  String get proTrialEndingTitle;

  /// No description provided for @proTrialKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep Pro · {price}'**
  String proTrialKeep(String price);

  /// No description provided for @proTrialUsedHistory.
  ///
  /// In en, this message translates to:
  /// **'the week and month History'**
  String get proTrialUsedHistory;

  /// No description provided for @proTrialUsedWall.
  ///
  /// In en, this message translates to:
  /// **'the wall tablet extras'**
  String get proTrialUsedWall;

  /// No description provided for @proTrialUsedAutomation.
  ///
  /// In en, this message translates to:
  /// **'more than three automations'**
  String get proTrialUsedAutomation;

  /// No description provided for @proTrialYouUsed.
  ///
  /// In en, this message translates to:
  /// **'You used {features}.'**
  String proTrialYouUsed(String features);

  /// No description provided for @proTrialAfterEnd.
  ///
  /// In en, this message translates to:
  /// **'After it ends, everything you set up stays; the week and month views and new automations past three need Pro.'**
  String get proTrialAfterEnd;

  /// No description provided for @proTrialDaysLeft.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Trial: 1 day left} other{Trial: {days} days left}}'**
  String proTrialDaysLeft(int days);

  /// No description provided for @proTrialEnded.
  ///
  /// In en, this message translates to:
  /// **'Your trial ended. Everything you set up is still there.'**
  String get proTrialEnded;

  /// No description provided for @engineSlimCard.
  ///
  /// In en, this message translates to:
  /// **'Automations run on your hub with ZigDash Engine. ZigDash puts it there when you save your first one.'**
  String get engineSlimCard;

  /// No description provided for @engineAwayMakeAtHome.
  ///
  /// In en, this message translates to:
  /// **'Make automations at home: ZigDash puts its Engine on your hub then, over your home network.'**
  String get engineAwayMakeAtHome;

  /// No description provided for @engineSheetSource.
  ///
  /// In en, this message translates to:
  /// **'See its source on GitHub'**
  String get engineSheetSource;

  /// No description provided for @engineSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Engine runs your automations'**
  String get engineSheetTitle;

  /// No description provided for @engineSheetBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Engine is one open-source file that ZigDash adds to Zigbee2MQTT\'s folder on your hub. It runs your automations there, with your phone off. Remove it any time from the Automations tab.'**
  String get engineSheetBody;

  /// No description provided for @engineSheetInstallSave.
  ///
  /// In en, this message translates to:
  /// **'Install and save'**
  String get engineSheetInstallSave;

  /// No description provided for @engineSheetSaveOnly.
  ///
  /// In en, this message translates to:
  /// **'Save without running'**
  String get engineSheetSaveOnly;

  /// No description provided for @engineSheetSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get engineSheetSave;

  /// No description provided for @engineSheetNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT on your hub didn\'t answer in time, so ZigDash can\'t install its Engine now. Save now, and install it from the Automations tab when your hub answers.'**
  String get engineSheetNoAnswer;

  /// No description provided for @engineSheetSavedNotRunning.
  ///
  /// In en, this message translates to:
  /// **'Your automation is saved. It runs once ZigDash Engine is on your hub.'**
  String get engineSheetSavedNotRunning;

  /// No description provided for @engineWaitingTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved earlier, waiting for ZigDash Engine'**
  String get engineWaitingTitle;

  /// No description provided for @engineWaitingRun.
  ///
  /// In en, this message translates to:
  /// **'Runs once installed'**
  String get engineWaitingRun;

  /// No description provided for @engineWaitingPaused.
  ///
  /// In en, this message translates to:
  /// **'Stays paused'**
  String get engineWaitingPaused;

  /// No description provided for @autoNotRunTitle.
  ///
  /// In en, this message translates to:
  /// **'None of these run yet'**
  String get autoNotRunTitle;

  /// No description provided for @autoNotRunBody.
  ///
  /// In en, this message translates to:
  /// **'Not running: ZigDash Engine isn\'t on your hub. Until it is, your MQTT broker keeps these, and a broker without persistence loses them when it restarts.'**
  String get autoNotRunBody;

  /// No description provided for @autoNotRunning.
  ///
  /// In en, this message translates to:
  /// **'Not running'**
  String get autoNotRunning;

  /// No description provided for @historyUsePhoneInstead.
  ///
  /// In en, this message translates to:
  /// **'Use this phone instead'**
  String get historyUsePhoneInstead;

  /// ZigDash Chat (3.7.0, docs/design/chat-linking.md §3): Home settings row and screen title.
  ///
  /// In en, this message translates to:
  /// **'Chat (beta)'**
  String get chatTitle;

  /// No description provided for @chatRowReady.
  ///
  /// In en, this message translates to:
  /// **'Talk to your home from Telegram'**
  String get chatRowReady;

  /// No description provided for @chatRowNoPro.
  ///
  /// In en, this message translates to:
  /// **'Part of ZigDash Pro (not included in the trial)'**
  String get chatRowNoPro;

  /// No description provided for @chatRowNoRemote.
  ///
  /// In en, this message translates to:
  /// **'Turn on remote control first'**
  String get chatRowNoRemote;

  /// No description provided for @chatRowNoEngine.
  ///
  /// In en, this message translates to:
  /// **'Needs ZigDash Engine on your hub'**
  String get chatRowNoEngine;

  /// No description provided for @chatIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Talk to your home from Telegram'**
  String get chatIntroTitle;

  /// No description provided for @chatIntroBody.
  ///
  /// In en, this message translates to:
  /// **'Send the ZigDash Home bot on Telegram a message like \"is the back door open?\" or \"close the office shutter\", and your home answers. It reads what your devices report and their history; with Read and control, it can also switch the lights, covers, switches, plugs and thermostats you choose.'**
  String get chatIntroBody;

  /// No description provided for @chatIntroNever.
  ///
  /// In en, this message translates to:
  /// **'It never opens, closes or changes locks, valves or sirens, and never changes automations or settings: for those it tells you to open ZigDash.'**
  String get chatIntroNever;

  /// No description provided for @chatIntroBeta.
  ///
  /// In en, this message translates to:
  /// **'Free during the beta: up to 300 messages a month for this Home.'**
  String get chatIntroBeta;

  /// No description provided for @chatIntroWho.
  ///
  /// In en, this message translates to:
  /// **'Who reads the messages: Telegram, which carries them; our server in the EU, which keeps the conversation for 24 hours; and Anthropic (Claude) in the US, which writes the answers. What Chat reads about your home goes the same way.'**
  String get chatIntroWho;

  /// No description provided for @chatPolicy.
  ///
  /// In en, this message translates to:
  /// **'How Chat handles your data'**
  String get chatPolicy;

  /// No description provided for @chatLinkedTitle.
  ///
  /// In en, this message translates to:
  /// **'Linked accounts'**
  String get chatLinkedTitle;

  /// No description provided for @chatLinkedNone.
  ///
  /// In en, this message translates to:
  /// **'No Telegram account linked yet.'**
  String get chatLinkedNone;

  /// No description provided for @chatLinkedLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the linked accounts. Check the internet connection.'**
  String get chatLinkedLoadFailed;

  /// No description provided for @chatLinkedLine.
  ///
  /// In en, this message translates to:
  /// **'{scope} · last used {when}'**
  String chatLinkedLine(String scope, String when);

  /// No description provided for @chatLinkedNeverUsed.
  ///
  /// In en, this message translates to:
  /// **'{scope} · not used yet'**
  String chatLinkedNeverUsed(String scope);

  /// No description provided for @chatRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get chatRemove;

  /// No description provided for @chatRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String chatRemoveTitle(String name);

  /// No description provided for @chatRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'This Telegram account can no longer reach your home, and its conversation is deleted.'**
  String get chatRemoveBody;

  /// No description provided for @chatRemovedLater.
  ///
  /// In en, this message translates to:
  /// **'Removed. Your hub forgets it the next time ZigDash is open at home.'**
  String get chatRemovedLater;

  /// No description provided for @chatAuditTitle.
  ///
  /// In en, this message translates to:
  /// **'What Chat did'**
  String get chatAuditTitle;

  /// No description provided for @chatAuditShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get chatAuditShow;

  /// No description provided for @chatAuditEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet.'**
  String get chatAuditEmpty;

  /// No description provided for @chatAuditFailed.
  ///
  /// In en, this message translates to:
  /// **'Your hub didn\'t answer. Try again later.'**
  String get chatAuditFailed;

  /// No description provided for @chatAuditSent.
  ///
  /// In en, this message translates to:
  /// **'set {what}'**
  String chatAuditSent(String what);

  /// No description provided for @chatAuditNotSent.
  ///
  /// In en, this message translates to:
  /// **'couldn\'t send'**
  String get chatAuditNotSent;

  /// No description provided for @chatLinkNew.
  ///
  /// In en, this message translates to:
  /// **'Link a Telegram account'**
  String get chatLinkNew;

  /// No description provided for @chatLinkAnother.
  ///
  /// In en, this message translates to:
  /// **'Link another Telegram account'**
  String get chatLinkAnother;

  /// No description provided for @chatScopeRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get chatScopeRead;

  /// No description provided for @chatScopeReadHelp.
  ///
  /// In en, this message translates to:
  /// **'Answers questions. Changes nothing.'**
  String get chatScopeReadHelp;

  /// No description provided for @chatScopeControl.
  ///
  /// In en, this message translates to:
  /// **'Read and control'**
  String get chatScopeControl;

  /// No description provided for @chatScopeControlHelp.
  ///
  /// In en, this message translates to:
  /// **'Also switches the devices you choose below.'**
  String get chatScopeControlHelp;

  /// No description provided for @chatControlsTitle.
  ///
  /// In en, this message translates to:
  /// **'What Chat may switch'**
  String get chatControlsTitle;

  /// No description provided for @chatControlsHelp.
  ///
  /// In en, this message translates to:
  /// **'On to start: lights and covers on your dashboards. Off to start: switches and plugs (they can run a heater, a boiler or a pump), thermostats, gates and garage doors. Locks, valves and sirens are never listed.'**
  String get chatControlsHelp;

  /// No description provided for @chatControlsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No devices to choose from yet.'**
  String get chatControlsEmpty;

  /// No description provided for @chatKindLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get chatKindLight;

  /// No description provided for @chatKindCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get chatKindCover;

  /// No description provided for @chatKindSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch or plug'**
  String get chatKindSwitch;

  /// No description provided for @chatKindThermostat.
  ///
  /// In en, this message translates to:
  /// **'Thermostat'**
  String get chatKindThermostat;

  /// No description provided for @chatGateNote.
  ///
  /// In en, this message translates to:
  /// **'gate or door, off to start'**
  String get chatGateNote;

  /// No description provided for @chatAgeAndAccount.
  ///
  /// In en, this message translates to:
  /// **'Each person links their own Telegram account, with its own scope. Linked people must be 16 or older. Anyone using a linked Telegram account can do what its scope allows. Even Read shows whether anyone is home and which doors and windows are open.'**
  String get chatAgeAndAccount;

  /// No description provided for @chatEngineOld.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Engine on your hub is updating to the version with Chat. Try again in a minute.'**
  String get chatEngineOld;

  /// No description provided for @chatLinkButton.
  ///
  /// In en, this message translates to:
  /// **'Link Telegram'**
  String get chatLinkButton;

  /// No description provided for @chatLinkAway.
  ///
  /// In en, this message translates to:
  /// **'Link at home: ZigDash sets this up on your hub over your home network.'**
  String get chatLinkAway;

  /// No description provided for @chatCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Finish in Telegram'**
  String get chatCodeTitle;

  /// No description provided for @chatCodeBody.
  ///
  /// In en, this message translates to:
  /// **'In Telegram, tap Start in the ZigDash Home bot. It sends you a 4-digit code: type it here within 10 minutes.'**
  String get chatCodeBody;

  /// No description provided for @chatCodeHint.
  ///
  /// In en, this message translates to:
  /// **'4-digit code'**
  String get chatCodeHint;

  /// No description provided for @chatCodeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get chatCodeConfirm;

  /// No description provided for @chatOpenTelegram.
  ///
  /// In en, this message translates to:
  /// **'Open Telegram again'**
  String get chatOpenTelegram;

  /// No description provided for @chatLinkedDone.
  ///
  /// In en, this message translates to:
  /// **'Linked. Send the bot a message to try it.'**
  String get chatLinkedDone;

  /// No description provided for @chatFailUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach ZigDash\'s servers. Check the internet connection and try again.'**
  String get chatFailUnreachable;

  /// No description provided for @chatFailLogin.
  ///
  /// In en, this message translates to:
  /// **'The relay didn\'t accept this phone\'s remote login. Open Remote control and turn it off and on again.'**
  String get chatFailLogin;

  /// No description provided for @chatFailPurchase.
  ///
  /// In en, this message translates to:
  /// **'Google Play doesn\'t confirm a ZigDash Pro purchase for this Home.'**
  String get chatFailPurchase;

  /// No description provided for @chatFailTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Try again in an hour.'**
  String get chatFailTooMany;

  /// No description provided for @chatFailExpired.
  ///
  /// In en, this message translates to:
  /// **'The code ran out. Start again.'**
  String get chatFailExpired;

  /// No description provided for @chatFailWrongCode.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t the code the bot sent. Check it and try again.'**
  String get chatFailWrongCode;

  /// No description provided for @chatFailRefused.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work. Try again later.'**
  String get chatFailRefused;

  /// No description provided for @chatFailNotClaimed.
  ///
  /// In en, this message translates to:
  /// **'The bot hasn\'t got the code yet. Open Telegram, tap Start in the ZigDash Home bot, then type the code it sends.'**
  String get chatFailNotClaimed;

  /// No description provided for @chatFailWrongCodeLeft.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t the code the bot sent. Tries left: {count}.'**
  String chatFailWrongCodeLeft(int count);

  /// Founder's pass (docs/design/founders-pass.md): Remote control page, Chat screen and Home settings.
  ///
  /// In en, this message translates to:
  /// **'Have a founder\'s code?'**
  String get founderCodeAsk;

  /// No description provided for @founderCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Founder\'s code'**
  String get founderCodeLabel;

  /// No description provided for @founderCodeUse.
  ///
  /// In en, this message translates to:
  /// **'Use the code'**
  String get founderCodeUse;

  /// No description provided for @founderCodeAtHome.
  ///
  /// In en, this message translates to:
  /// **'Enter it at home, with ZigDash Engine on your hub: ZigDash sets remote control up over your home network.'**
  String get founderCodeAtHome;

  /// No description provided for @founderCodeWrong.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a founder\'s code. Check it and try again.'**
  String get founderCodeWrong;

  /// No description provided for @founderCodeUsed.
  ///
  /// In en, this message translates to:
  /// **'That code was already used. Each code works once.'**
  String get founderCodeUsed;

  /// No description provided for @founderCodeDeadline.
  ///
  /// In en, this message translates to:
  /// **'The date to enter that code has passed. Ask for more time from Get help.'**
  String get founderCodeDeadline;

  /// No description provided for @founderCodeRevoked.
  ///
  /// In en, this message translates to:
  /// **'That code was withdrawn.'**
  String get founderCodeRevoked;

  /// No description provided for @founderCodeDone.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass is on: remote control and Chat for this Home until {date}.'**
  String founderCodeDone(String date);

  /// No description provided for @founderEndsOn.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass ends on {date}. ZigDash Pro keeps remote control and Chat, with nothing to set up again.'**
  String founderEndsOn(String date);

  /// No description provided for @founderGetPro.
  ///
  /// In en, this message translates to:
  /// **'Get Pro'**
  String get founderGetPro;

  /// No description provided for @founderEnded.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass ended on {date}. ZigDash Pro brings remote control and Chat back, with nothing to set up again.'**
  String founderEnded(String date);

  /// No description provided for @founderEndedNoDate.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass ended. ZigDash Pro brings remote control and Chat back, with nothing to set up again.'**
  String get founderEndedNoDate;

  /// No description provided for @founderDeleted.
  ///
  /// In en, this message translates to:
  /// **'This Home\'s founder\'s pass ended and its remote control was removed.'**
  String get founderDeleted;

  /// No description provided for @remoteRemoved.
  ///
  /// In en, this message translates to:
  /// **'This Home\'s remote control was removed from the relay.'**
  String get remoteRemoved;

  /// No description provided for @founderSetUpWithPro.
  ///
  /// In en, this message translates to:
  /// **'Set up with Pro'**
  String get founderSetUpWithPro;

  /// No description provided for @founderUseProTitle.
  ///
  /// In en, this message translates to:
  /// **'Use your Pro purchase for this Home?'**
  String get founderUseProTitle;

  /// No description provided for @founderUseProBody.
  ///
  /// In en, this message translates to:
  /// **'Remote control and Chat for this Home move to your Pro purchase: the same phones and Chat links, nothing to set up again. A purchase covers one Home.'**
  String get founderUseProBody;

  /// No description provided for @founderUsePro.
  ///
  /// In en, this message translates to:
  /// **'Use Pro for this Home'**
  String get founderUsePro;

  /// No description provided for @founderUpgraded.
  ///
  /// In en, this message translates to:
  /// **'This Home now runs on your Pro purchase.'**
  String get founderUpgraded;

  /// No description provided for @founderUpgradeTaken.
  ///
  /// In en, this message translates to:
  /// **'That purchase already belongs to another Home.'**
  String get founderUpgradeTaken;

  /// No description provided for @founderUpgradeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t move this Home to your Pro purchase. Try again later.'**
  String get founderUpgradeFailed;

  /// No description provided for @remoteHubRefused.
  ///
  /// In en, this message translates to:
  /// **'The relay refused this hub\'s login'**
  String get remoteHubRefused;

  /// No description provided for @chatRowPassEnded.
  ///
  /// In en, this message translates to:
  /// **'Founder\'s pass ended: links can still be removed'**
  String get chatRowPassEnded;

  /// No description provided for @chatFailPassEnded.
  ///
  /// In en, this message translates to:
  /// **'This Home\'s founder\'s pass ended, so no new Telegram account can be linked.'**
  String get chatFailPassEnded;

  /// No description provided for @gateChipClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get gateChipClosed;

  /// No description provided for @gateChipOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get gateChipOpen;

  /// No description provided for @gateChipOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening'**
  String get gateChipOpening;

  /// No description provided for @gateChipNoSensor.
  ///
  /// In en, this message translates to:
  /// **'No sensor'**
  String get gateChipNoSensor;

  /// A gate's state when its door sensor is silent or has no reading yet.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get gateChipUnknown;

  /// No description provided for @gateChipNotPressed.
  ///
  /// In en, this message translates to:
  /// **'Not pressed'**
  String get gateChipNotPressed;

  /// A gate's state when the hub, its Engine or the connection keeps it from pressing; nothing to press.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the gate'**
  String get gateChipCantReach;

  /// No description provided for @gateChipNotResponding.
  ///
  /// In en, this message translates to:
  /// **'Not responding'**
  String get gateChipNotResponding;

  /// No description provided for @gateChipUpdateApp.
  ///
  /// In en, this message translates to:
  /// **'Update ZigDash'**
  String get gateChipUpdateApp;

  /// No description provided for @gateChipChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get gateChipChecking;

  /// No description provided for @gateActionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open gate'**
  String get gateActionOpen;

  /// No description provided for @gateActionHold.
  ///
  /// In en, this message translates to:
  /// **'Hold to press'**
  String get gateActionHold;

  /// No description provided for @gateActionPressed.
  ///
  /// In en, this message translates to:
  /// **'Pressed'**
  String get gateActionPressed;

  /// No description provided for @gateActionTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get gateActionTryAgain;

  /// No description provided for @gateActionPressing.
  ///
  /// In en, this message translates to:
  /// **'Pressing…'**
  String get gateActionPressing;

  /// No description provided for @gateWarnMayClose.
  ///
  /// In en, this message translates to:
  /// **'May stop or close the gate'**
  String get gateWarnMayClose;

  /// Screen-reader label of a gate tile's hold button; warning is the line shown under it.
  ///
  /// In en, this message translates to:
  /// **'Long-press to press the gate. {warning}'**
  String gateHoldSemantics(String warning);

  /// A gate's button when this phone presses a step-by-step gate with one tap: the gate may open, stop or close, so never 'Open'.
  ///
  /// In en, this message translates to:
  /// **'Press'**
  String get gateActionPress;

  /// Screen-reader label of a gate's one-tap Press button; warning is the line shown under it.
  ///
  /// In en, this message translates to:
  /// **'Press the gate. {warning}'**
  String gatePressSemantics(String warning);

  /// Switch on a gate's page: this phone presses the gate with one tap, without the one-second hold.
  ///
  /// In en, this message translates to:
  /// **'Press with one tap'**
  String get gateOneTap;

  /// No description provided for @gatePinWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN'**
  String get gatePinWrong;

  /// No description provided for @gateSetupBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get gateSetupBack;

  /// No description provided for @gateSetupNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get gateSetupNext;

  /// No description provided for @gateSetupDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get gateSetupDone;

  /// No description provided for @gateSetupEnterPin.
  ///
  /// In en, this message translates to:
  /// **'Enter the gate PIN'**
  String get gateSetupEnterPin;

  /// No description provided for @gateSetupPinLabel.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get gateSetupPinLabel;

  /// No description provided for @gateSetupTestTitle.
  ///
  /// In en, this message translates to:
  /// **'Test the relay'**
  String get gateSetupTestTitle;

  /// No description provided for @gateSetupTestBody.
  ///
  /// In en, this message translates to:
  /// **'Disconnect the relay\'s wire from the gate board first.'**
  String get gateSetupTestBody;

  /// No description provided for @gateSetupTestButton.
  ///
  /// In en, this message translates to:
  /// **'Wire is off: Test'**
  String get gateSetupTestButton;

  /// No description provided for @gateSetupTestAgain.
  ///
  /// In en, this message translates to:
  /// **'Test again'**
  String get gateSetupTestAgain;

  /// No description provided for @gateSetupTestWorks.
  ///
  /// In en, this message translates to:
  /// **'Works: off by itself after {seconds} s'**
  String gateSetupTestWorks(String seconds);

  /// No description provided for @gateSetupTestDidNotEnd.
  ///
  /// In en, this message translates to:
  /// **'The relay didn\'t end the press by itself'**
  String get gateSetupTestDidNotEnd;

  /// No description provided for @gateSetupTestNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'No answer from the relay'**
  String get gateSetupTestNoAnswer;

  /// No description provided for @gateSetupTestSettings.
  ///
  /// In en, this message translates to:
  /// **'The relay didn\'t keep its power settings'**
  String get gateSetupTestSettings;

  /// No description provided for @gateSetupInputTitle.
  ///
  /// In en, this message translates to:
  /// **'Press twice'**
  String get gateSetupInputTitle;

  /// No description provided for @gateSetupInputBody.
  ///
  /// In en, this message translates to:
  /// **'Connect the wire. Gate closed, nobody near it.'**
  String get gateSetupInputBody;

  /// No description provided for @gateSetupPress.
  ///
  /// In en, this message translates to:
  /// **'Press'**
  String get gateSetupPress;

  /// No description provided for @gateSetupPressAgain.
  ///
  /// In en, this message translates to:
  /// **'Press again'**
  String get gateSetupPressAgain;

  /// No description provided for @gateSetupPressAgainIn.
  ///
  /// In en, this message translates to:
  /// **'Press again in {seconds} s'**
  String gateSetupPressAgainIn(int seconds);

  /// No description provided for @gateSetupPress1Done.
  ///
  /// In en, this message translates to:
  /// **'Press 1: Pressed. Press again while it moves.'**
  String get gateSetupPress1Done;

  /// No description provided for @gateSetupAfterSecond.
  ///
  /// In en, this message translates to:
  /// **'After the second press, the gate…'**
  String get gateSetupAfterSecond;

  /// No description provided for @gateSetupStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped or turned back'**
  String get gateSetupStopped;

  /// No description provided for @gateSetupKeptOpening.
  ///
  /// In en, this message translates to:
  /// **'Kept opening'**
  String get gateSetupKeptOpening;

  /// No description provided for @gateSetupDidNotMove.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t move: check the wiring'**
  String get gateSetupDidNotMove;

  /// No description provided for @gateSetupFullyOpenBody.
  ///
  /// In en, this message translates to:
  /// **'Wait until it\'s fully open, then press once more.'**
  String get gateSetupFullyOpenBody;

  /// No description provided for @gateSetupAfterFullyOpen.
  ///
  /// In en, this message translates to:
  /// **'After that press, the gate…'**
  String get gateSetupAfterFullyOpen;

  /// No description provided for @gateSetupStayedOpen.
  ///
  /// In en, this message translates to:
  /// **'Stayed open'**
  String get gateSetupStayedOpen;

  /// No description provided for @gateSetupInputOpen.
  ///
  /// In en, this message translates to:
  /// **'OPEN input: one tap opens'**
  String get gateSetupInputOpen;

  /// No description provided for @gateSetupInputStep.
  ///
  /// In en, this message translates to:
  /// **'Step-by-step input'**
  String get gateSetupInputStep;

  /// No description provided for @gateSetupSensorTitle.
  ///
  /// In en, this message translates to:
  /// **'Door sensor'**
  String get gateSetupSensorTitle;

  /// No description provided for @gateSetupSensorBody.
  ///
  /// In en, this message translates to:
  /// **'Wait until the gate is fully closed.'**
  String get gateSetupSensorBody;

  /// No description provided for @gateSetupNoSensor.
  ///
  /// In en, this message translates to:
  /// **'No sensor'**
  String get gateSetupNoSensor;

  /// No description provided for @gateSetupNoSensorStep.
  ///
  /// In en, this message translates to:
  /// **'Every press needs a 1 s hold'**
  String get gateSetupNoSensorStep;

  /// No description provided for @gateSetupSensorWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get gateSetupSensorWaiting;

  /// No description provided for @gateSetupSensorReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get gateSetupSensorReady;

  /// No description provided for @gateSetupSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save on the hub'**
  String get gateSetupSaveFailed;

  /// No description provided for @gateSetupBlockersTitle.
  ///
  /// In en, this message translates to:
  /// **'Before you start'**
  String get gateSetupBlockersTitle;

  /// No description provided for @gateSetupCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get gateSetupCheckAgain;

  /// No description provided for @gateSetupBlockEngineOff.
  ///
  /// In en, this message translates to:
  /// **'Turn on the ZigDash Engine'**
  String get gateSetupBlockEngineOff;

  /// No description provided for @gateSetupBlockNotHome.
  ///
  /// In en, this message translates to:
  /// **'Connect to the home\'s Wi-Fi'**
  String get gateSetupBlockNotHome;

  /// No description provided for @gateSetupBlockRule.
  ///
  /// In en, this message translates to:
  /// **'Remove the rules, schedules and auto-close that use this relay'**
  String get gateSetupBlockRule;

  /// No description provided for @gateSetupBlockGroup.
  ///
  /// In en, this message translates to:
  /// **'Take this relay out of its Zigbee groups'**
  String get gateSetupBlockGroup;

  /// No description provided for @gateSetupErrExpired.
  ///
  /// In en, this message translates to:
  /// **'Too long since the presses: press twice again'**
  String get gateSetupErrExpired;

  /// No description provided for @gateSetupErrNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'The hub didn\'t answer'**
  String get gateSetupErrNoAnswer;

  /// No description provided for @gateSetupRewire.
  ///
  /// In en, this message translates to:
  /// **'Check the wiring, then press twice again.'**
  String get gateSetupRewire;

  /// No description provided for @gateSetupFullyOpenPress.
  ///
  /// In en, this message translates to:
  /// **'It\'s fully open: Press'**
  String get gateSetupFullyOpenPress;

  /// No description provided for @gateSetupSensorClosedButton.
  ///
  /// In en, this message translates to:
  /// **'It\'s fully closed'**
  String get gateSetupSensorClosedButton;

  /// No description provided for @gateSetupSensorCycle.
  ///
  /// In en, this message translates to:
  /// **'Now open it and close it again with its own remote.'**
  String get gateSetupSensorCycle;

  /// No description provided for @gateSetupSensorClosedAgain.
  ///
  /// In en, this message translates to:
  /// **'It\'s closed again'**
  String get gateSetupSensorClosedAgain;

  /// No description provided for @gateSetupSensorMismatch.
  ///
  /// In en, this message translates to:
  /// **'The sensor didn\'t match. Close the gate fully and start again.'**
  String get gateSetupSensorMismatch;

  /// No description provided for @gateSetupSensorNoReading.
  ///
  /// In en, this message translates to:
  /// **'No reading from the sensor yet'**
  String get gateSetupSensorNoReading;

  /// No description provided for @gateSetupErrPinExists.
  ///
  /// In en, this message translates to:
  /// **'This home already has a gate PIN: enter it'**
  String get gateSetupErrPinExists;

  /// No description provided for @gateSetupStartAgain.
  ///
  /// In en, this message translates to:
  /// **'Start again'**
  String get gateSetupStartAgain;

  /// No description provided for @gateSetupStillOpen.
  ///
  /// In en, this message translates to:
  /// **'Still saved as OPEN input: try again'**
  String get gateSetupStillOpen;

  /// No description provided for @shortcutGateOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open ZigDash to press'**
  String get shortcutGateOpenApp;

  /// Widget, Quick Settings tile, Device Controls or NFC line: the hub refused a press because the gate was pressed moments ago (by another phone or an automation).
  ///
  /// In en, this message translates to:
  /// **'Just pressed'**
  String get shortcutGateJustPressed;

  /// Chip in the shortcut pickers (Quick Settings tile, widget, NFC tag) on a gate that only the app can press: step-by-step with no door sensor.
  ///
  /// In en, this message translates to:
  /// **'App only'**
  String get shortcutAppOnly;

  /// No description provided for @scenesGatesSkipped.
  ///
  /// In en, this message translates to:
  /// **'Gates are left out of scenes'**
  String get scenesGatesSkipped;

  /// Snackbar when a tap in the app would switch a relay marked as a gate: gates are pressed only from their gate tile.
  ///
  /// In en, this message translates to:
  /// **'Gates open from their gate tile'**
  String get controlGateRefused;

  /// Snackbar when the app could not check whether a tap reaches a gate, so it sent nothing.
  ///
  /// In en, this message translates to:
  /// **'Change not sent, try again'**
  String get controlNotSent;

  /// Snackbar when saving an own tile whose MQTT topic could switch a gate (a gate opens only from its gate tile).
  ///
  /// In en, this message translates to:
  /// **'This topic can switch a gate'**
  String get panelFormGateTopic;

  /// Button in a relay's device sheet that starts the gate setup (the relay is wired to a gate board).
  ///
  /// In en, this message translates to:
  /// **'This relay opens a gate'**
  String get gateSetupEntry;

  /// Chip in the pairing sheet: pair any device.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get pairChipDevice;

  /// Chip in the pairing sheet: the device pairing now is a gate relay. Also the device kind shown for a gate relay in Add tile ("Gate · SONOFF MINI-ZBD") and as the title of its add sheet.
  ///
  /// In en, this message translates to:
  /// **'Gate'**
  String get pairChipGate;

  /// Button on the card of a joined relay in the pairing sheet (starts the gate setup), and beside "Hub needs setting up" in a gate page's gear sheet.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get gatePairSetUp;

  /// The pressed Set up button on a joined relay's card while pairing stops, the relay is named and gets a tile, before the gate setup opens. Shown with a spinner.
  ///
  /// In en, this message translates to:
  /// **'Setting up…'**
  String get gatePairSettingUp;

  /// Line on a joined device in the pairing sheet that is already a gate.
  ///
  /// In en, this message translates to:
  /// **'Already a gate'**
  String get gatePairAlreadyGate;

  /// Line on a joined device in the pairing sheet that cannot become a gate.
  ///
  /// In en, this message translates to:
  /// **'Not a gate switch'**
  String get gatePairNotRelay;

  /// Line on a device whose Zigbee2MQTT interview failed while pairing.
  ///
  /// In en, this message translates to:
  /// **'Pairing failed'**
  String get pairFailed;

  /// The pairing sheet when its time ran out and no device joined; a Try again button follows.
  ///
  /// In en, this message translates to:
  /// **'Nothing joined'**
  String get pairNothingJoined;

  /// Name a new gate relay gets in Zigbee2MQTT; a second one becomes "Gate 2".
  ///
  /// In en, this message translates to:
  /// **'Gate'**
  String get gateDefaultName;

  /// Tooltip of the gear on a gate's page; it opens the gate setup.
  ///
  /// In en, this message translates to:
  /// **'Gate setup'**
  String get gatePageSetup;

  /// Tooltip of the gear on a gate's page: opens a sheet with why the gate can't be reached, Gate setup and Door sensor.
  ///
  /// In en, this message translates to:
  /// **'Gate settings'**
  String get gatePageSettings;

  /// Switch on a gate's page: this phone gets a notice when the gate is opened or left open.
  ///
  /// In en, this message translates to:
  /// **'Gate alerts'**
  String get gateNotifications;

  /// Row on a gate's page when this phone has no Alerts yet; it opens Alerts.
  ///
  /// In en, this message translates to:
  /// **'Set up alerts'**
  String get gateNotificationsSetUp;

  /// Under a gate's Unknown state on its page: when its silent door sensor last reported, e.g. "Last seen 3 h ago".
  ///
  /// In en, this message translates to:
  /// **'Last seen {age}'**
  String gateLastSeen(String age);

  /// Gate page, under the state and in the gear sheet: why the gate can't be reached, the hub's ZigDash Engine stopped itself; a Turn on button beside it in the sheet.
  ///
  /// In en, this message translates to:
  /// **'Hub is off'**
  String get gateCauseHubOff;

  /// Gate page, under the state, in the gear sheet and on the gate setup blockers screen: the hub's ZigDash Engine (or Zigbee2MQTT) needs an update for gates; an Update button beside it.
  ///
  /// In en, this message translates to:
  /// **'Hub needs an update'**
  String get gateCauseHubOutdated;

  /// Gate page, under the state and in the gear sheet: why the gate can't be reached, the hub's ZigDash Engine isn't installed or set up yet; a Set up button beside it in the sheet.
  ///
  /// In en, this message translates to:
  /// **'Hub needs setting up'**
  String get gateCauseHubNotSetUp;

  /// Gate page gear sheet: why the gate can't be reached, the hub doesn't have this gate as the phone has it; Gate setup is the row under it.
  ///
  /// In en, this message translates to:
  /// **'Gate settings missing on the hub'**
  String get gateCauseSettingsMissing;

  /// Body of the "Press twice" step when setup is run again on a gate that is already set up (its wire is connected).
  ///
  /// In en, this message translates to:
  /// **'Gate closed, nobody near it.'**
  String get gateSetupInputBodyAgain;

  /// Button beside "Hub is off" in a gate page's gear sheet, and under "Turn on the ZigDash Engine" on the gate setup blockers screen.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get gateEngineTurnOn;

  /// Button beside "Hub needs an update": in a gate page's gear sheet (opens Automations) and on the gate setup blockers screen.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get gateEngineUpdate;

  /// Line in the pairing sheet in Gate mode when the phone is away from home.
  ///
  /// In en, this message translates to:
  /// **'At home only'**
  String get gateChipAtHomeOnly;

  /// Button on the gate setup blockers screen when the Engine is turned on from Automations (consent, waiting rules, an old Zigbee2MQTT).
  ///
  /// In en, this message translates to:
  /// **'Open Automations'**
  String get gateOpenAutomations;

  /// Gate history row: the door sensor saw the gate open.
  ///
  /// In en, this message translates to:
  /// **'Opened'**
  String get gateHistoryOpened;

  /// Gate history row: the gate stayed open for 5 minutes.
  ///
  /// In en, this message translates to:
  /// **'Left open'**
  String get gateHistoryLeftOpen;

  /// Second line of a gate history "Left open" row: how long, e.g. "5 min".
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String gateHistoryMinutes(int minutes);

  /// Second line of a gate history "Opened" row when no ZigDash press opened it.
  ///
  /// In en, this message translates to:
  /// **'Remote or gate button'**
  String get gateHistoryRemote;

  /// Gate history: why a press was not pressed, after who pressed.
  ///
  /// In en, this message translates to:
  /// **'Gate may be open'**
  String get gateHistoryMayBeOpen;

  /// Gate history: who pressed, from away through the relay, e.g. "Dana · away".
  ///
  /// In en, this message translates to:
  /// **'{name} · away'**
  String gateHistoryNameAway(String name);

  /// Who pressed a gate when the phone sent no name (gate history and gate notifications).
  ///
  /// In en, this message translates to:
  /// **'a phone'**
  String get gateHistoryAPhone;

  /// Settings row and its dialog's title: the name this phone's gate presses carry (gate history and gate notifications).
  ///
  /// In en, this message translates to:
  /// **'This phone\'s name'**
  String get settingsPhoneName;

  /// Notification: gate {name} was opened by a press from {by} (a phone's name, or "a phone").
  ///
  /// In en, this message translates to:
  /// **'🚪 {name} opened by {by}'**
  String alertGateOpened(String name, String by);

  /// Notification: gate {name} (no door sensor) was pressed by {by}.
  ///
  /// In en, this message translates to:
  /// **'🚪 {name} pressed by {by}'**
  String alertGatePressed(String name, String by);

  /// Notification: gate {name} has been open for 5 minutes.
  ///
  /// In en, this message translates to:
  /// **'🚪 {name} left open'**
  String alertGateLeftOpen(String name);

  /// Tooltip of the amber + button in the dashboards top bar; it opens the Add menu (device, scene, automation, dashboard, share, home).
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get topBarAdd;

  /// Tooltip of the ⋯ button in the dashboards top bar; it opens the menu with Edit dashboard, Wall display, Export and import, Settings.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get topBarManage;

  /// Row of the Add (+) menu: opens the new-scene editor.
  ///
  /// In en, this message translates to:
  /// **'Add scene'**
  String get addMenuScene;

  /// Row of the Add (+) menu: opens the Automations tab and starts a new automation.
  ///
  /// In en, this message translates to:
  /// **'Add automation'**
  String get addMenuAutomation;

  /// Row of the Add (+) menu: opens the screen that shares this home with another phone (QR code).
  ///
  /// In en, this message translates to:
  /// **'Share this home'**
  String get addMenuShareHome;

  /// Row of the ⋯ menu: opens a choice between exporting and importing this home's dashboards.
  ///
  /// In en, this message translates to:
  /// **'Export and import'**
  String get moreMenuExportImport;

  /// Screen-reader label and tooltip of the × that closes the open Add (+) or ⋯ menu in the dashboards top bar.
  ///
  /// In en, this message translates to:
  /// **'Close menu'**
  String get topBarCloseMenu;

  /// Instruction above the countdown on the Add device (pairing) screen, while Zigbee2MQTT searches and nothing has joined yet.
  ///
  /// In en, this message translates to:
  /// **'Press the device\'s button'**
  String get pairPressButton;

  /// Card title on the pairing screen for a device that joined and whose Zigbee2MQTT interview is still running; its name is on the line below.
  ///
  /// In en, this message translates to:
  /// **'Joining…'**
  String get pairJoining;

  /// Add device: under the radar while Zigbee2MQTT lets devices join (no countdown).
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get pairSearching;

  /// Button on a ready device's card on the pairing screen: opens the sheet that puts the device on a dashboard as a tile.
  ///
  /// In en, this message translates to:
  /// **'Add to dashboard'**
  String get pairAddToDashboard;

  /// Label on a ready device's card on the pairing screen once Add to dashboard made its tile.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get pairAdded;

  /// Label on a ready device's card on the pairing screen when the device already has a tile on one of this home's dashboards.
  ///
  /// In en, this message translates to:
  /// **'On a dashboard'**
  String get pairOnDashboard;

  /// Notification: a Zigbee button that presses gate {name} has a low battery.
  ///
  /// In en, this message translates to:
  /// **'🔋 The button for {name} needs a new battery'**
  String alertGateButtonBattery(String name);

  /// Gate history row: a button press was refused because the gate was pressed a moment ago.
  ///
  /// In en, this message translates to:
  /// **'Not pressed: pressed a moment ago'**
  String get gateHistoryJustPressed;

  /// Gate history row: a press reached the hub too late and wasn't pressed.
  ///
  /// In en, this message translates to:
  /// **'Not pressed: arrived too late'**
  String get gateHistoryTooLate;

  /// Gate history row: a button press was refused because the gate's buttons pressed it 20 times in the last hour.
  ///
  /// In en, this message translates to:
  /// **'Not pressed: too many presses this hour'**
  String get gateHistoryTooMany;

  /// Gate settings row and screen title: the Zigbee buttons that can press this gate.
  ///
  /// In en, this message translates to:
  /// **'Buttons'**
  String get gateButtonsTitle;

  /// Subtitle when the gate has no buttons.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get gateButtonsNone;

  /// Subtitle: how many buttons the gate has.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 button} other{{n} buttons}}'**
  String gateButtonsCount(int n);

  /// Button: add a Zigbee button to this gate.
  ///
  /// In en, this message translates to:
  /// **'Add a button'**
  String get gateButtonsAdd;

  /// Button: remove this button from the gate.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get gateButtonsRemove;

  /// Title: choose which paired Zigbee button to add.
  ///
  /// In en, this message translates to:
  /// **'Which button?'**
  String get gateButtonsPick;

  /// No suitable button is paired yet.
  ///
  /// In en, this message translates to:
  /// **'Pair a SONOFF SNZB-01P button first.'**
  String get gateButtonsPairFirst;

  /// Title: press the chosen button once so we know it's the one in hand.
  ///
  /// In en, this message translates to:
  /// **'Press the button once'**
  String get gateButtonsPressOnce;

  /// One line: whoever holds the button can open the gate, like a remote.
  ///
  /// In en, this message translates to:
  /// **'Anyone holding it can open the gate.'**
  String get gateButtonsAnyone;

  /// Title: test the button's range by pressing it 3 times from where it will be used (e.g. the car at the gate).
  ///
  /// In en, this message translates to:
  /// **'Now press it 3 times from where you\'ll use it'**
  String get gateButtonsTest;

  /// How many of the 3 test presses were heard.
  ///
  /// In en, this message translates to:
  /// **'{n} of 3'**
  String gateButtonsTestCount(int n);

  /// Title after 3 test presses were heard: the button works from that spot.
  ///
  /// In en, this message translates to:
  /// **'Works from there'**
  String get gateButtonsWorks;

  /// How the button works: one press is the gate's next step, like its own remote.
  ///
  /// In en, this message translates to:
  /// **'A press works like the gate\'s remote.'**
  String get gateButtonsHowTo;

  /// Button: finish.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get gateButtonsDone;

  /// Button: skip the range test for now.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get gateButtonsLater;

  /// Error: buttons can only be set on the home Wi-Fi.
  ///
  /// In en, this message translates to:
  /// **'Buttons are set at home, on the home Wi-Fi.'**
  String get gateButtonsAtHome;

  /// Error: the hub didn't save the change.
  ///
  /// In en, this message translates to:
  /// **'Not saved. Try again.'**
  String get gateButtonsNotSaved;

  /// Gate setup (people-invite-simple.md A3): after a saved change took the gate off People; the owner confirms "closes by itself" again on the People screen. One OK button.
  ///
  /// In en, this message translates to:
  /// **'{gate} no longer opens for People.'**
  String gatePeopleStopped(String gate);

  /// Gate setup and Buttons (A3): asked before a save that would take the gate off People. Buttons: Save anyway (connSaveAnyway) and Cancel.
  ///
  /// In en, this message translates to:
  /// **'{gate} will stop opening for People.'**
  String gatePeopleWillStop(String gate);

  /// Row on the Remote control page and title of the screen that turns ZigGate People on: people who open the gate with their own phone number.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get peopleTitle;

  /// Turning People on: while the app checks whether the home broker lets anyone in without a login.
  ///
  /// In en, this message translates to:
  /// **'Checking your broker…'**
  String get peopleCheckingBroker;

  /// Turning People on: the broker check got no answer.
  ///
  /// In en, this message translates to:
  /// **'Your broker didn\'t answer. Try again at home.'**
  String get peopleBrokerNoAnswer;

  /// Button under the verifier's notice before People sign-in.
  ///
  /// In en, this message translates to:
  /// **'Agree'**
  String get peopleAgree;

  /// Label of the phone number field in People sign-in (SMS sign-in, not shown while email is the only way in).
  ///
  /// In en, this message translates to:
  /// **'Your mobile number'**
  String get peopleNumber;

  /// Label of the email address field in People sign-in.
  ///
  /// In en, this message translates to:
  /// **'Your email address'**
  String get peopleEmail;

  /// Label of the code field in People sign-in, once a code was emailed.
  ///
  /// In en, this message translates to:
  /// **'Code from the email'**
  String get peopleEmailCode;

  /// People sign-in: what was typed is not an email address.
  ///
  /// In en, this message translates to:
  /// **'Enter an email address'**
  String get peopleBadEmail;

  /// Button: sends a sign-in code by email to the address typed.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get peopleSendCode;

  /// People sign-in, under the code field: sends a new code to the same address (off for 30 s after each code).
  ///
  /// In en, this message translates to:
  /// **'Send a new code'**
  String get peopleCodeAgain;

  /// Label of the code field in People sign-in (SMS sign-in, not shown while email is the only way in).
  ///
  /// In en, this message translates to:
  /// **'Code from the SMS'**
  String get peopleCode;

  /// Button: signs in with the code from the email.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get peopleSignIn;

  /// People sign-in: the number typed isn't an Israeli mobile number.
  ///
  /// In en, this message translates to:
  /// **'Enter an Israeli mobile number (05…).'**
  String get peopleBadNumber;

  /// People sign-in: too many codes were asked for this email address (or number) or network.
  ///
  /// In en, this message translates to:
  /// **'Too many codes. Try again later.'**
  String get peopleTooMany;

  /// People sign-in: the email (or SMS) service is off, busy or failed.
  ///
  /// In en, this message translates to:
  /// **'Codes can\'t be sent right now. Try again later.'**
  String get peopleSendDown;

  /// People sign-in: the code typed is wrong or expired.
  ///
  /// In en, this message translates to:
  /// **'Wrong code.'**
  String get peopleWrongCode;

  /// People sign-in, back on the address step: the code was right, but this phone's key belongs to another person; the next code goes with a key of their own.
  ///
  /// In en, this message translates to:
  /// **'This phone needs a new code. Send it again.'**
  String get peopleDeviceTaken;

  /// People: the ZigDash server didn't answer.
  ///
  /// In en, this message translates to:
  /// **'ZigDash can\'t be reached. Try again.'**
  String get peopleUnreachable;

  /// People: the ZigDash server refused the request.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t work. Try again.'**
  String get peopleRefused;

  /// Turning People on stops here: another person owns this home's People.
  ///
  /// In en, this message translates to:
  /// **'This home already has an owner.'**
  String get peopleOwned;

  /// Turning People on stops here: People can be turned on only for a hub that a ZigDash installer set up. One line, with only Back.
  ///
  /// In en, this message translates to:
  /// **'People is set up by an installer for now.'**
  String get peopleNotOffered;

  /// Turning People on: while the app sets up the keys with the server and the hub.
  ///
  /// In en, this message translates to:
  /// **'Turning People on…'**
  String get peopleTurningOn;

  /// People: ZigDash Engine on the hub didn't answer.
  ///
  /// In en, this message translates to:
  /// **'The hub didn\'t answer. Try again.'**
  String get peopleHubNoAnswer;

  /// Turning People on: asked for each step-by-step gate with a door sensor. People may open it only if it closes by itself.
  ///
  /// In en, this message translates to:
  /// **'Does {gate} close by itself?'**
  String peopleAutoClose(String gate);

  /// Answer to 'Does <gate> close by itself?'.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get peopleYes;

  /// Answer to 'Does <gate> close by itself?'.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get peopleNo;

  /// Turning People on, last step: the phones that are told about every People press are listed below.
  ///
  /// In en, this message translates to:
  /// **'Is this everyone?'**
  String get peopleEveryone;

  /// Turning People on: no phone of this home has gate notices on.
  ///
  /// In en, this message translates to:
  /// **'No phone gets gate notices yet.'**
  String get peopleEveryoneNone;

  /// Button confirming the list of phones told about every People press.
  ///
  /// In en, this message translates to:
  /// **'That\'s everyone'**
  String get peopleEveryoneYes;

  /// Title of the dialog confirming People off.
  ///
  /// In en, this message translates to:
  /// **'Turn People off?'**
  String get peopleTurnOff;

  /// Button of the dialog confirming People off.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get peopleTurnOffYes;

  /// Card on the gate page: People is on and the home broker accepts connections with no login again.
  ///
  /// In en, this message translates to:
  /// **'Your broker lets anyone in. Turn on a password.'**
  String get peopleBrokerWarning;

  /// People: the owner's phone isn't approved for this home yet.
  ///
  /// In en, this message translates to:
  /// **'This phone waits for approval.'**
  String get peopleWaiting;

  /// People sign-in: this phone was revoked and can't sign in again.
  ///
  /// In en, this message translates to:
  /// **'This phone was removed.'**
  String get peopleRevoked;

  /// Turning People on, before the owner claim: the email address (or number) this phone is signed in with, masked.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {contact}'**
  String peopleSignedInAs(String contact);

  /// Turning People on: go on as the email address shown.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get peopleContinue;

  /// Turning People on: the email address shown isn't the owner's; sign in with another one.
  ///
  /// In en, this message translates to:
  /// **'Not you? Sign in again'**
  String get peopleNotYou;

  /// People off: the hub is off, but ZigDash's server wasn't reached; the app tells it again at the next start.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server; it will finish later'**
  String get peopleDropLater;

  /// Title of the screen a ZigGate invite link opens: sign in, then join the home whose gate the person was invited to open.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get peopleInviteTitle;

  /// A ZigGate invite link that is wrong, expired, used or revoked: one message for every case.
  ///
  /// In en, this message translates to:
  /// **'This invite no longer works'**
  String get peopleInviteGone;

  /// Small link on the first screen: for someone who was given access to a gate before, on a new phone or after signing out.
  ///
  /// In en, this message translates to:
  /// **'Invited to a gate? Sign in'**
  String get setupGateSignIn;

  /// Signed in to open a gate without an invite link, and no gate is shared with this person (an invite not yet accepted needs its link).
  ///
  /// In en, this message translates to:
  /// **'No gate is shared with you here. If you have an invite, open its link.'**
  String get peopleSignInNone;

  /// Under the email field when signing in to open a gate without an invite link: only an invited address gets a code.
  ///
  /// In en, this message translates to:
  /// **'The address your invite was sent to'**
  String get peopleSignInEmailHint;

  /// A ZigGate people Home whose owner hasn't approved this phone yet: shown instead of its gates.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the owner to approve this phone'**
  String get peopleHomePending;

  /// A person's gate press (ZigGate people): the gate was being pressed just now; nothing was sent.
  ///
  /// In en, this message translates to:
  /// **'Just pressed'**
  String get peoplePressBusy;

  /// A person's gate press: the hub saw the gate open or couldn't read its sensor, so it didn't press.
  ///
  /// In en, this message translates to:
  /// **'May be open already'**
  String get peoplePressMayBeOpen;

  /// A person's gate press: the press reached the hub too late to be safe, so it wasn't pressed.
  ///
  /// In en, this message translates to:
  /// **'Too late. Try again'**
  String get peoplePressLate;

  /// A person's gate press: the gate's press limit is reached for now.
  ///
  /// In en, this message translates to:
  /// **'Too many presses for now'**
  String get peoplePressLimit;

  /// A person's gate press: the owner no longer lets People press this gate.
  ///
  /// In en, this message translates to:
  /// **'Not open to you'**
  String get peoplePressNotPeople;

  /// A person's gate press: refused for another reason.
  ///
  /// In en, this message translates to:
  /// **'Not pressed'**
  String get peoplePressRefused;

  /// A person's gate press: the press may have gone out but the relay never confirmed it.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t confirm, check the gate'**
  String get peoplePressNotConfirmed;

  /// A person's gate press: too many presses in a short time; try again in a few seconds.
  ///
  /// In en, this message translates to:
  /// **'Wait a moment'**
  String get peoplePressWait;

  /// Settings row and screen title (ZigGate people): this phone's sign-in as a person who opens gates in other people's homes.
  ///
  /// In en, this message translates to:
  /// **'Gate access'**
  String get peopleGateAccess;

  /// Settings › Gate access: sign this phone out of ZigGate people; the gates it opens disappear until signed in again.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get peopleSignOut;

  /// Settings › Gate access: delete this person's ZigGate account, their phones and their access to every home.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get peopleDeleteAccount;

  /// Confirm dialog title before deleting the person's ZigGate account.
  ///
  /// In en, this message translates to:
  /// **'Delete your gate account?'**
  String get peopleDeleteConfirm;

  /// Deleting the account was refused: this phone isn't approved yet in every home of the person's.
  ///
  /// In en, this message translates to:
  /// **'Approve this phone first'**
  String get peopleDeletePending;

  /// Deleting the account was refused: the person owns a home; its ownership must move to someone else first.
  ///
  /// In en, this message translates to:
  /// **'You own a home; move it first'**
  String get peopleDeleteOwner;

  /// Delete-account confirm, shown to a home owner: deleting turns People (gate sharing) off in the homes they own and everyone they invited loses access.
  ///
  /// In en, this message translates to:
  /// **'Your homes\' People turn off and everyone you invited loses access.'**
  String get peopleDeleteOwnerConfirm;

  /// Deleting the account: ZigDash's server no longer knows this phone's sign-in, so the phone is signed out; sign in again to delete.
  ///
  /// In en, this message translates to:
  /// **'Signed out. Sign in again first'**
  String get peopleDeleteSignedOut;

  /// Notification to a home's owner (ZigGate people): a person's new phone waits for the owner's approval in the home. name: the owner's name for that person.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s new phone waits for approval'**
  String peopleNoticePhoneWaiting(String name);

  /// Notification to a home's owner (ZigGate people): a person's new phone waits for approval; the owner gave the person no name.
  ///
  /// In en, this message translates to:
  /// **'A new phone waits for approval'**
  String get peopleNoticePhoneWaitingAnon;

  /// Notification to a home's owner (ZigGate people): the person they invited joined the home. name: the owner's name for that person.
  ///
  /// In en, this message translates to:
  /// **'{name} accepted your invite'**
  String peopleNoticeInviteAccepted(String name);

  /// Notification to a home's owner (ZigGate people): an invite was accepted; the owner gave the person no name.
  ///
  /// In en, this message translates to:
  /// **'Your invite was accepted'**
  String get peopleNoticeInviteAcceptedAnon;

  /// Stands in for a gate link's label in a notification when the link has none.
  ///
  /// In en, this message translates to:
  /// **'A link'**
  String get peopleNoticeLink;

  /// Notification to a gate link's creator (ZigGate people): someone pressed the gate through the link. label: the link's label; gate: the gate's name.
  ///
  /// In en, this message translates to:
  /// **'{label} opened {gate}'**
  String peopleNoticeLinkOpened(String label, String gate);

  /// Notification to a gate link's creator: a press through the link may have gone out, but the relay never confirmed it.
  ///
  /// In en, this message translates to:
  /// **'{label} pressed {gate}, not confirmed'**
  String peopleNoticeLinkUnconfirmed(String label, String gate);

  /// Notification to a gate link's creator: a press through the link was refused.
  ///
  /// In en, this message translates to:
  /// **'{label} couldn\'t open {gate}'**
  String peopleNoticeLinkRefused(String label, String gate);

  /// Notification (ZigGate people): a move of the home's ownership to another person is set; it takes effect on date.
  ///
  /// In en, this message translates to:
  /// **'The home\'s owner changes on {date}'**
  String peopleNoticeMovePending(DateTime date);

  /// Notification (ZigGate people): a move of the home's ownership is set; its date is unknown.
  ///
  /// In en, this message translates to:
  /// **'The home\'s owner changes soon'**
  String get peopleNoticeMovePendingSoon;

  /// Notification (ZigGate people): the owner's own new phone is being added as the owner's phone; it takes effect on date.
  ///
  /// In en, this message translates to:
  /// **'A new phone is being added as the owner\'s on {date}'**
  String peopleNoticePhonePending(DateTime date);

  /// Notification (ZigGate people): the owner's own new phone is being added as the owner's phone; its date is unknown.
  ///
  /// In en, this message translates to:
  /// **'A new phone is being added as the owner\'s'**
  String get peopleNoticePhonePendingSoon;

  /// Android notification channel name for ZigGate people notices (phones waiting, invites accepted, links used, ownership moves).
  ///
  /// In en, this message translates to:
  /// **'Gate access'**
  String get peopleNoticesChannel;

  /// Android notification channel description for ZigGate people notices.
  ///
  /// In en, this message translates to:
  /// **'Phones waiting, invites, links and moves'**
  String get peopleNoticesChannelDescription;

  /// Above Accept the invite, when an invite link is opened on a phone already signed in.
  ///
  /// In en, this message translates to:
  /// **'You\'re invited to open a gate'**
  String get peopleInviteIntro;

  /// Button on an invite link screen when already signed in: the person accepts the gate invite with this tap.
  ///
  /// In en, this message translates to:
  /// **'Accept the invite'**
  String get peopleInviteAccept;

  /// People screen (ZigGate people, the home's owner): the title shown when the owner hasn't named the home yet; tap to name it.
  ///
  /// In en, this message translates to:
  /// **'Name this home'**
  String get peopleHomeNameEmpty;

  /// Title of the dialog where the owner names the home people see in their app.
  ///
  /// In en, this message translates to:
  /// **'Home name'**
  String get peopleHomeName;

  /// People screen: heading of the list of phones waiting for the owner's approval.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get peopleWaitingList;

  /// People screen: heading of the list of people in the home.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get peopleMembersList;

  /// People screen: the hint in the search field over a long list of people, invites and links.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get peopleSearch;

  /// People screen: the one line when the search matches no person, invite or link.
  ///
  /// In en, this message translates to:
  /// **'Nobody found'**
  String get peopleSearchNone;

  /// People screen: heading of the one-time links that ended (used up, expired or revoked) in the last 30 days, at the bottom of the list.
  ///
  /// In en, this message translates to:
  /// **'Ended links'**
  String get peopleLinksEnded;

  /// People screen: heading of the list of invites not yet accepted.
  ///
  /// In en, this message translates to:
  /// **'Invited'**
  String get peopleInvitedList;

  /// People screen: button on a waiting phone; lets it open the home's gates.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get peopleApprove;

  /// People screen: button on a waiting phone; keeps it out of the home.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get peopleReject;

  /// People screen: a waiting phone's model, as that phone said it when it signed in (anyone can type anything there). model: the phone's model.
  ///
  /// In en, this message translates to:
  /// **'Says: {model}'**
  String peopleSaysModel(String model);

  /// Confirm dialog before approving a waiting phone. name: the person's name; model: the phone's model, as it said at sign-in.
  ///
  /// In en, this message translates to:
  /// **'Let {name}\'s phone ({model}) open your gates?'**
  String peopleApproveConfirm(String name, String model);

  /// Confirm dialog before approving a waiting phone that gave no model. name: the person's name.
  ///
  /// In en, this message translates to:
  /// **'Let {name}\'s phone open your gates?'**
  String peopleApproveConfirmNoModel(String name);

  /// People screen: the role of the home's owner, under their name.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get peopleOwnerRole;

  /// People screen: the role of a person invited to the home, under their name.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get peopleMemberRole;

  /// People screen: shown for a person the owner hasn't named.
  ///
  /// In en, this message translates to:
  /// **'No name'**
  String get peopleNoName;

  /// Title of the dialog where the owner renames a person in the home.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get peopleMemberName;

  /// People screen: button that removes a person from the home (asks first).
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get peopleRemove;

  /// Confirm dialog before removing a person from the home. name: the person's name.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String peopleRemoveConfirm(String name);

  /// People screen: button on an invite not yet accepted; its link stops working.
  ///
  /// In en, this message translates to:
  /// **'Cancel invite'**
  String get peopleCancelInvite;

  /// People screen: when an invite stops working. when: a short date and time.
  ///
  /// In en, this message translates to:
  /// **'Until {when}'**
  String peopleInviteUntil(String when);

  /// People screen: the + button's label; starts inviting a person to the home by email address.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get peopleInviteAdd;

  /// Invite step 1: field for the invited person's name, as the owner will see it.
  ///
  /// In en, this message translates to:
  /// **'Their name'**
  String get peopleInviteName;

  /// Invite step 2: field for the invited person's mobile number (an SMS with the invite link goes there; SMS sign-in, not shown while email is the only way in).
  ///
  /// In en, this message translates to:
  /// **'Their mobile number'**
  String get peopleInviteNumber;

  /// Invite step 2: field for the invited person's email address (an email with the invite link goes there).
  ///
  /// In en, this message translates to:
  /// **'Their email address'**
  String get peopleInviteEmail;

  /// Invite step 1: button to go on to the email address.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get peopleNext;

  /// Invite step 2: button that sends the invite by email.
  ///
  /// In en, this message translates to:
  /// **'Send invite'**
  String get peopleInviteSend;

  /// Invite: the name was refused (empty or too long).
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get peopleInviteBadName;

  /// Invite: the email address belongs to someone already in the home.
  ///
  /// In en, this message translates to:
  /// **'Already in this home'**
  String get peopleInviteMember;

  /// Invite: the daily invite limit is reached.
  ///
  /// In en, this message translates to:
  /// **'Too many invites today'**
  String get peopleInviteTooMany;

  /// Invite: the email (or SMS) service can't send now.
  ///
  /// In en, this message translates to:
  /// **'Can\'t send the invite right now'**
  String get peopleInviteSendDown;

  /// People screen: this phone's gate sign-in has ended; the owner signs in again.
  ///
  /// In en, this message translates to:
  /// **'Signed out. Sign in again'**
  String get peopleSignedOut;

  /// People screen: too many requests in a short time; try again shortly.
  ///
  /// In en, this message translates to:
  /// **'Wait a moment'**
  String get peopleWaitMoment;

  /// People screen: heading of the list of one-time links to a gate.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get peopleLinksList;

  /// People screen: opens the screen that makes a one-time link to a gate.
  ///
  /// In en, this message translates to:
  /// **'New link'**
  String get peopleLinkNew;

  /// New link: title of the step where the owner picks the gate the link opens.
  ///
  /// In en, this message translates to:
  /// **'Which gate?'**
  String get peopleLinkGate;

  /// A gate the owner hasn't named, in the links list and the New link screen.
  ///
  /// In en, this message translates to:
  /// **'Gate'**
  String get peopleLinkGateNoName;

  /// New link: the field for who the link is for (for example Courier); 1 to 30 letters, digits and spaces.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get peopleLinkLabel;

  /// New link: the label is empty, too long, or has other characters.
  ///
  /// In en, this message translates to:
  /// **'Letters, digits and spaces'**
  String get peopleLinkBadLabel;

  /// New link: heading of the choice of how many days the link works (1 to 7).
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get peopleLinkDays;

  /// New link: heading of the choice of how many times the link can open the gate (1 to 10).
  ///
  /// In en, this message translates to:
  /// **'Presses'**
  String get peopleLinkPresses;

  /// New link: button that makes the link.
  ///
  /// In en, this message translates to:
  /// **'Make link'**
  String get peopleLinkMake;

  /// New link, once made: a warning under the link.
  ///
  /// In en, this message translates to:
  /// **'Anyone with this link can open the gate'**
  String get peopleLinkAnyone;

  /// New link, once made: email scanners open links, which would use up a press.
  ///
  /// In en, this message translates to:
  /// **'Send it by WhatsApp or SMS, not email'**
  String get peopleLinkSendBy;

  /// New link, once made: opens the phone's share sheet with the link.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get peopleLinkShare;

  /// Links list: a link that expired, was used up or was revoked.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get peopleLinkEnded;

  /// Links list: button that stops a link working (asks first).
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get peopleLinkRevoke;

  /// New link: the gate is no longer one of the home's People gates.
  ///
  /// In en, this message translates to:
  /// **'This gate isn\'t open to People'**
  String get peopleLinkNotPeopleGate;

  /// New link: the home's hub isn't heard, so the gate can't be checked.
  ///
  /// In en, this message translates to:
  /// **'The hub can\'t be reached'**
  String get peopleLinkOffline;

  /// New link: the home already has 20 links that still work.
  ///
  /// In en, this message translates to:
  /// **'Too many live links'**
  String get peopleLinkTooManyLive;

  /// New link or revoke: too many links made and revoked in the last hour.
  ///
  /// In en, this message translates to:
  /// **'Too many links this hour'**
  String get peopleLinkTooMany;

  /// Links list: how many more times a link can open the gate. count: presses left.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 press left} other{{count} presses left}}'**
  String peopleLinkPressesLeft(int count);

  /// Confirm dialog before revoking a link. label: the link's label, as the owner typed it.
  ///
  /// In en, this message translates to:
  /// **'Revoke {label}?'**
  String peopleLinkRevokeConfirm(String label);

  /// New link: the phone has no share sheet, so the link was copied to paste in a chat.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get peopleLinkCopied;

  /// Links list: when a link stops working. when: a short date and time.
  ///
  /// In en, this message translates to:
  /// **'Until {when}'**
  String peopleLinkUntil(String when);

  /// People: a limit on texts was reached; asking again works later (up to a day).
  ///
  /// In en, this message translates to:
  /// **'Try again later'**
  String get peopleTryLater;

  /// Notification: gate {name} was opened by a ZigGate person or link whose name is unknown.
  ///
  /// In en, this message translates to:
  /// **'🚪 {name} opened via People'**
  String alertGateOpenedViaPeople(String name);

  /// Notification: a ZigGate person's press on gate {name} was refused by the hourly or daily limit of People presses.
  ///
  /// In en, this message translates to:
  /// **'🚪 {name}: People limit reached'**
  String alertPeopleCapReached(String name);

  /// Daily notification (ZigGate people): how many times People pressed the home's gates in the last 24 hours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Today: 1 press by People} other{Today: {count} presses by People}}'**
  String alertPeopleDigestPresses(int count);

  /// Daily notification (ZigGate people): how many times a People limit refused a press in the last 24 hours (no presses went through).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Today: People limit reached once} other{Today: People limit reached {count} times}}'**
  String alertPeopleDigestCapHits(int count);

  /// Daily notification (ZigGate people): how many times People asked whether the gate is open in the last 24 hours (no presses, no limits reached).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Today: gate state asked once} other{Today: gate state asked {count} times}}'**
  String alertPeopleDigestStateAnswers(int count);

  /// Notification (ZigGate people): the home's ownership moves to the email address or phone number {masked} (partly hidden, e.g. n***@g***.com or +97250****123) on date.
  ///
  /// In en, this message translates to:
  /// **'Ownership moving to {masked} on {date}'**
  String alertPeopleOwnerMove(String masked, DateTime date);

  /// Notification (ZigGate people): the home's ownership moves to the email address or phone number {masked} (partly hidden); its date is unknown.
  ///
  /// In en, this message translates to:
  /// **'Ownership moving to {masked}'**
  String alertPeopleOwnerMoveSoon(String masked);

  /// Notification (ZigGate people): a new phone becomes the owner's phone on date.
  ///
  /// In en, this message translates to:
  /// **'A new owner phone on {date}'**
  String alertPeopleOwnerPhone(DateTime date);

  /// Notification (ZigGate people): a pending move of the home's ownership, or of the owner's phone, was cancelled.
  ///
  /// In en, this message translates to:
  /// **'Ownership move cancelled'**
  String get alertPeopleMoveCancelled;

  /// Title of the screen a pending ownership move's notification opens (ZigGate people).
  ///
  /// In en, this message translates to:
  /// **'Ownership move'**
  String get peopleMoveTitle;

  /// Button (and its confirm's button) on the ownership move screen: cancels the pending move of the home's ownership.
  ///
  /// In en, this message translates to:
  /// **'Cancel it'**
  String get peopleMoveCancel;

  /// Confirm dialog title before cancelling a pending ownership move.
  ///
  /// In en, this message translates to:
  /// **'Cancel this move?'**
  String get peopleMoveCancelConfirm;

  /// Confirm dialog button: don't cancel the pending ownership move.
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get peopleMoveKeep;

  /// Ownership move screen: the move was cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get peopleMoveCancelled;

  /// Ownership move screen: there was no pending move to cancel (already cancelled or done).
  ///
  /// In en, this message translates to:
  /// **'Nothing to cancel'**
  String get peopleMoveNothing;

  /// Ownership move screen: the server didn't accept this phone as one of the home's phones.
  ///
  /// In en, this message translates to:
  /// **'Not a phone of this home'**
  String get peopleMoveNotPhone;

  /// Remote control row and screen title (ZigGate people): how many times People may open each gate an hour and a day.
  ///
  /// In en, this message translates to:
  /// **'Limits'**
  String get peopleLimits;

  /// People limits screen: one choice of caps. hour: presses a gate takes an hour; day: presses a day.
  ///
  /// In en, this message translates to:
  /// **'{hour}/h · {day}/day'**
  String peopleLimitsChip(int hour, int day);

  /// People limits screen: the hub took the new limits.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get peopleLimitsSaved;

  /// People limits screen: the hub didn't confirm the new limits.
  ///
  /// In en, this message translates to:
  /// **'Not saved'**
  String get peopleLimitsNotSaved;

  /// People limits screen, away from home: the new limits were sent to the hub through the internet.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get peopleLimitsSent;

  /// Gate history row's second line: the press came through ZigGate people, from a person or link with no name.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get gateHistoryPeople;

  /// Gate history row's second line: the press came through ZigGate people. name: the person's or link's name.
  ///
  /// In en, this message translates to:
  /// **'{name} · People'**
  String gateHistoryNamePeople(String name);

  /// Chip on the gate page's History row: how many times the gate opened today (a gate with no sensor: presses the relay confirmed). A number and the word for today only, no noun.
  ///
  /// In en, this message translates to:
  /// **'{count} today'**
  String gateHistoryToday(int count);

  /// People's broker-login guide, screen 1: the hub's broker takes logins with no password. The owner adds a user and password on the hub, then types them in the two fields below.
  ///
  /// In en, this message translates to:
  /// **'Your hub lets anyone in. Add a user and password on your hub, then type them here.'**
  String get peopleBrokerAddLogin;

  /// Screen 1, shown only on an SMLIGHT hub: where the hub's page sets the user. Keep 'Settings › MQTT › MQTT User Settings' and 'Save' in English, as on the hub's page.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT: Settings › MQTT › MQTT User Settings, then Save'**
  String get peopleBrokerAddLoginSmlight;

  /// Label of the broker password field on the broker-login screen.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get peopleBrokerPassword;

  /// People's broker-login guide, screen 2: Zigbee2MQTT has the login; now the owner turns anonymous logins off on the hub. Keep 'Allow Anonymous' in English, as on the hub's page.
  ///
  /// In en, this message translates to:
  /// **'Now turn off Allow Anonymous on your hub.'**
  String get peopleBrokerAnonOff;

  /// Screen 2, shown only on an SMLIGHT hub: where Allow Anonymous is. Keep 'Settings › MQTT › Mosquitto MQTT Broker' in English, as on the hub's page.
  ///
  /// In en, this message translates to:
  /// **'SMLIGHT: Settings › MQTT › Mosquitto MQTT Broker'**
  String get peopleBrokerAnonOffSmlight;

  /// Screen 2's only button: checks the broker again after the owner turned Allow Anonymous off.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get peopleBrokerCheckAgain;

  /// Spinner text while the broker-login guide checks the login and gives it to Zigbee2MQTT.
  ///
  /// In en, this message translates to:
  /// **'One moment…'**
  String get peopleBrokerOneMoment;

  /// Error line under Save: the broker took a made-up login, so the hub has no user saved yet.
  ///
  /// In en, this message translates to:
  /// **'Your hub doesn\'t check passwords yet. Save the user on the hub first.'**
  String get peopleBrokerNotChecked;

  /// Error line under Save: the broker refused the username and password typed.
  ///
  /// In en, this message translates to:
  /// **'That login didn\'t work.'**
  String get peopleBrokerLoginRefused;

  /// Error line under Save: Zigbee2MQTT didn't answer on this broker; nothing in it changed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach Zigbee2MQTT.'**
  String get peopleZ2mUnreached;

  /// Error line under Save: Zigbee2MQTT refused to take the broker login; nothing in it changed.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t take the login.'**
  String get peopleZ2mRefused;

  /// Error line under Save: Zigbee2MQTT restarted without the login. Keep 'Zigbee2MQTT › Settings › MQTT' in English, as in its frontend.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t keep the login. Set it in Zigbee2MQTT › Settings › MQTT.'**
  String get peopleZ2mNotKept;

  /// Error line under Save: Zigbee2MQTT didn't come back after its restart. Keep 'Zigbee2MQTT › Settings › MQTT' in English, as in its frontend.
  ///
  /// In en, this message translates to:
  /// **'Zigbee2MQTT didn\'t come back. In Zigbee2MQTT › Settings › MQTT, check the user.'**
  String get peopleZ2mNotBack;

  /// Error line under Check again: the broker still takes logins with no password.
  ///
  /// In en, this message translates to:
  /// **'Still lets anyone in.'**
  String get peopleBrokerStillOpen;

  /// Share this home, on a phone that already has the home: the invite carries a new broker login; tap saves it and opens the home.
  ///
  /// In en, this message translates to:
  /// **'Update the login'**
  String get joinHomeUpdateLogin;

  /// People member's gate page: no gates to show and the home's hub can't be heard.
  ///
  /// In en, this message translates to:
  /// **'The home is offline.'**
  String get peopleHomeOffline;

  /// People member's gate page: the home is online but none of its gates is ready for People yet (the owner has to finish a gate's setup). The person is told to ask the owner.
  ///
  /// In en, this message translates to:
  /// **'No gate is ready yet. Ask the home\'s owner.'**
  String get peopleHomeNoGateReady;

  /// Owner's People screen: no gate can be used by People or shared by link yet.
  ///
  /// In en, this message translates to:
  /// **'No gate can be shared yet.'**
  String get peopleNoGateShareable;

  /// Owner's People screen: no gate can be shared yet; tapping opens the setup of the one gate, to add an Open input or a door sensor.
  ///
  /// In en, this message translates to:
  /// **'No gate can be shared yet. Set up {gate}.'**
  String peopleNoGateSetUp(String gate);

  /// Remote control page: the hub already has remote control and this phone has no login. The placeholders are the page title and the Add a phone button.
  ///
  /// In en, this message translates to:
  /// **'This home already has remote control. On a phone that has it: {remote} → {add}.'**
  String remoteAlready(String remote, String add);

  /// No description provided for @remoteStartOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get remoteStartOver;

  /// No description provided for @remoteStartOverAsk.
  ///
  /// In en, this message translates to:
  /// **'Other phones lose remote control. People turns off.'**
  String get remoteStartOverAsk;

  /// Devices tab menu entry and the title of the screen that draws the Zigbee network: the hub, the routers and the battery devices, joined by lines.
  ///
  /// In en, this message translates to:
  /// **'Network map'**
  String get networkMapTitle;

  /// Network map: title while the first scan runs.
  ///
  /// In en, this message translates to:
  /// **'Reading your Zigbee network'**
  String get networkMapReading;

  /// Network map: under the title while the first scan runs.
  ///
  /// In en, this message translates to:
  /// **'This can take a few minutes.'**
  String get networkMapReadingHint;

  /// Network map: the scan failed or got no answer.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the network. Try again.'**
  String get networkMapFailed;

  /// Network map: the phone reaches the home through Remote control, where the network can't be scanned, and no map is kept yet.
  ///
  /// In en, this message translates to:
  /// **'Open this at home to read the network.'**
  String get networkMapAway;

  /// Network map: how many devices the map holds, above the map.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 device} other{{count} devices}}'**
  String networkMapDevices(int count);

  /// Network map: the name under the Zigbee coordinator in the middle of the map. One short word.
  ///
  /// In en, this message translates to:
  /// **'Hub'**
  String get networkMapHub;

  /// Network map, a device's sheet: label of the row naming the device this one talks through. The device name follows.
  ///
  /// In en, this message translates to:
  /// **'Connects through'**
  String get networkMapThrough;

  /// Network map, a device's sheet: label of the link quality row.
  ///
  /// In en, this message translates to:
  /// **'Signal'**
  String get networkMapSignal;

  /// Network map, a device's sheet: label of the row saying when the device last reported, e.g. 3 min ago.
  ///
  /// In en, this message translates to:
  /// **'Last seen'**
  String get networkMapLastSeen;

  /// Network map: the legend for the red dashed line, and the status under a device's name in its sheet.
  ///
  /// In en, this message translates to:
  /// **'Weak signal'**
  String get networkMapWeak;

  /// Network map, a router's sheet: it did not answer the scan.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t answer'**
  String get networkMapNoReply;

  /// Network map, a device's sheet: Zigbee2MQTT knows the device but the scan did not find it.
  ///
  /// In en, this message translates to:
  /// **'Not seen in this scan'**
  String get networkMapNotSeen;

  /// Network map, a device's sheet: the scan found the device but no chain of devices linking it to the hub.
  ///
  /// In en, this message translates to:
  /// **'No path to the hub'**
  String get networkMapNoPath;

  /// Network map: tooltip of the top-bar icon that makes a picture of the map and opens the share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share picture'**
  String get networkMapShare;

  /// The title on the shared picture of the network map. Short: it is drawn very large, on at most two lines.
  ///
  /// In en, this message translates to:
  /// **'My Zigbee network'**
  String get networkMapShareTitle;

  /// Shared picture: the word under the number of devices. Only the word, lower case; the number is drawn above it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{device} other{devices}}'**
  String networkMapShareDevices(int count);

  /// Shared picture: the word under the number of routers (mains-powered Zigbee devices that pass messages on). Only the word.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{router} other{routers}}'**
  String networkMapShareRouters(int count);

  /// Shared picture: the words under the number of weak links. Only the words, as short as possible.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{weak link} other{weak links}}'**
  String networkMapShareWeak(int count);

  /// Marks the demo home: on the shared picture of its network, and under its name in Settings. One word.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get networkMapDemo;

  /// The text sent along with the shared picture. {link} is the address of zigdash.app; keep it at the end.
  ///
  /// In en, this message translates to:
  /// **'My Zigbee network, made with ZigDash {link}'**
  String networkMapShareText(String link);

  /// Network map: the picture could not be made or the share sheet could not be opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share the picture.'**
  String get networkMapShareFailed;

  /// Network map: shown once after the user shared the picture and came back. Asks for a star on the GitHub repository.
  ///
  /// In en, this message translates to:
  /// **'Like ZigDash? Give it a star on GitHub.'**
  String get networkMapStarAsk;

  /// Network map: the button beside the star ask; opens the GitHub repository.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get networkMapStar;

  /// Shared picture: the name drawn under a router that was never given a name.
  ///
  /// In en, this message translates to:
  /// **'Router'**
  String get networkMapRouter;

  /// Shared picture: the name drawn under a battery device that was never given a name.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get networkMapDevice;

  /// Restore purchase on the App Store build: the Apple ID owns no Pro.
  ///
  /// In en, this message translates to:
  /// **'No ZigDash Pro purchase found for this Apple ID.'**
  String get proRestoreNoneIos;

  /// Restore purchase on the App Store build: the App Store did not answer.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the App Store. Try again in a moment.'**
  String get proRestoreFailedIos;

  /// No description provided for @panelToggleNoState.
  ///
  /// In en, this message translates to:
  /// **'(no state)'**
  String get panelToggleNoState;

  /// No description provided for @panelToggleError.
  ///
  /// In en, this message translates to:
  /// **'err'**
  String get panelToggleError;

  /// iOS variant of diagResolveLocalName: iOS resolves .local, so no Android claim. Settings › System › Network is Home Assistant's own menu path.
  ///
  /// In en, this message translates to:
  /// **'Your phone couldn\'t find this name. Check that it\'s spelled right, or enter the IP address instead (Home Assistant shows it under Settings › System › Network).'**
  String get diagResolveLocalNameIos;

  /// No description provided for @reminderNoPermissionIos.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off for ZigDash, so there\'s no reminder. You can turn them on in Settings › ZigDash › Notifications.'**
  String get reminderNoPermissionIos;

  /// No description provided for @setupLocalNetworkIos.
  ///
  /// In en, this message translates to:
  /// **'ZigDash needs Local Network access to find your hub. If you said no, allow it in Settings › Privacy & Security › Local Network.'**
  String get setupLocalNetworkIos;

  /// No description provided for @setupAddressNotResolvedHaIos.
  ///
  /// In en, this message translates to:
  /// **'{host} can\'t be found from this phone. Tap {button} above and use the address you open Home Assistant with in your browser, or type its IP address here. Home Assistant shows it under Settings › System › Network.'**
  String setupAddressNotResolvedHaIos(String host, String button);

  /// No description provided for @setupAddressNotResolvedIos.
  ///
  /// In en, this message translates to:
  /// **'{host} could not be looked up. Check the name, or try the IP address instead. Home Assistant shows it under Settings › System › Network.'**
  String setupAddressNotResolvedIos(String host);

  /// No description provided for @tipNumberAddressBodyIos.
  ///
  /// In en, this message translates to:
  /// **'If the name doesn\'t work, try the hub\'s number address, like 192.168.1.20.'**
  String get tipNumberAddressBodyIos;

  /// No description provided for @wallFullscreenSubtitleIos.
  ///
  /// In en, this message translates to:
  /// **'Hides the status bar too; the Home indicator dims.'**
  String get wallFullscreenSubtitleIos;

  /// No description provided for @kioskPinForgotBodyIos.
  ///
  /// In en, this message translates to:
  /// **'A forgotten PIN can only be reset by deleting and reinstalling ZigDash, which removes this Home unless you have a backup. Export one before setting a PIN.'**
  String get kioskPinForgotBodyIos;

  /// No description provided for @kioskGuidedAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Lock to ZigDash with Guided Access'**
  String get kioskGuidedAccessTitle;

  /// No description provided for @kioskGuidedAccess.
  ///
  /// In en, this message translates to:
  /// **'iOS keeps ZigDash on screen until you end Guided Access: turn it on in Settings › Accessibility › Guided Access, then triple-click the side button in ZigDash.'**
  String get kioskGuidedAccess;

  /// No description provided for @proFreeBodyIos.
  ///
  /// In en, this message translates to:
  /// **'Setup, dashboards, every device control, three automations per home and the wall tablet itself stay free. Nothing you use today gets locked.'**
  String get proFreeBodyIos;

  /// No description provided for @proOnceIos.
  ///
  /// In en, this message translates to:
  /// **'One payment, no subscription. Bought on another iPhone or iPad with the same Apple Account? It unlocks automatically, or tap Restore purchase.'**
  String get proOnceIos;

  /// No description provided for @engineIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Automations run on your hub, not on your phone'**
  String get engineIntroTitle;

  /// No description provided for @engineIntroBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash puts ZigDash Engine inside Zigbee2MQTT on your hub. It watches your devices and runs your rules, so a light turns on when the door opens even with your phone off and the internet down.'**
  String get engineIntroBody;

  /// No description provided for @engineIntroNothingByHand.
  ///
  /// In en, this message translates to:
  /// **'Nothing to install by hand. ZigDash does it over your home network.'**
  String get engineIntroNothingByHand;

  /// No description provided for @engineIntroVersion.
  ///
  /// In en, this message translates to:
  /// **'Your Zigbee2MQTT is version {version}.'**
  String engineIntroVersion(Object version);

  /// No description provided for @engineIntroRemove.
  ///
  /// In en, this message translates to:
  /// **'You can remove it any time from this screen.'**
  String get engineIntroRemove;

  /// No description provided for @proPendingIos.
  ///
  /// In en, this message translates to:
  /// **'Your purchase is waiting for approval. Pro unlocks when it goes through.'**
  String get proPendingIos;

  /// No description provided for @proPlayCantSellIos.
  ///
  /// In en, this message translates to:
  /// **'The App Store can\'t sell Pro on this device right now.'**
  String get proPlayCantSellIos;

  /// No description provided for @proPlayUnreachableIos.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the App Store.'**
  String get proPlayUnreachableIos;

  /// No description provided for @plusTitle.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Plus'**
  String get plusTitle;

  /// No description provided for @plusBadge.
  ///
  /// In en, this message translates to:
  /// **'Plus'**
  String get plusBadge;

  /// No description provided for @plusIntro.
  ///
  /// In en, this message translates to:
  /// **'ZigDash is free and open source, built by one person. Plus keeps the app and its servers going.'**
  String get plusIntro;

  /// No description provided for @plusGetRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote control from anywhere, through the ZigDash relay'**
  String get plusGetRemote;

  /// No description provided for @plusGetChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get plusGetChat;

  /// No description provided for @plusMonthPrice.
  ///
  /// In en, this message translates to:
  /// **'{price} a month'**
  String plusMonthPrice(String price);

  /// No description provided for @plusYearPrice.
  ///
  /// In en, this message translates to:
  /// **'{price} a year'**
  String plusYearPrice(String price);

  /// No description provided for @plusTrialThenMonth.
  ///
  /// In en, this message translates to:
  /// **'{days} days free, then {price} a month'**
  String plusTrialThenMonth(int days, String price);

  /// No description provided for @plusTrialThenYear.
  ///
  /// In en, this message translates to:
  /// **'{days} days free, then {price} a year'**
  String plusTrialThenYear(int days, String price);

  /// No description provided for @plusRenews.
  ///
  /// In en, this message translates to:
  /// **'Renews until you cancel.'**
  String get plusRenews;

  /// No description provided for @plusManage.
  ///
  /// In en, this message translates to:
  /// **'Manage in Google Play'**
  String get plusManage;

  /// No description provided for @plusAfterChange.
  ///
  /// In en, this message translates to:
  /// **'After a change in Google Play, open ZigDash once.'**
  String get plusAfterChange;

  /// No description provided for @plusOwner.
  ///
  /// In en, this message translates to:
  /// **'You have everything, for good.'**
  String get plusOwner;

  /// No description provided for @plusOn.
  ///
  /// In en, this message translates to:
  /// **'ZigDash Plus is on.'**
  String get plusOn;

  /// No description provided for @plusAbout.
  ///
  /// In en, this message translates to:
  /// **'Remote control, longer history and more'**
  String get plusAbout;

  /// No description provided for @plusPending.
  ///
  /// In en, this message translates to:
  /// **'Your payment is waiting in Google Play. Plus turns on when it goes through.'**
  String get plusPending;

  /// No description provided for @plusCantSell.
  ///
  /// In en, this message translates to:
  /// **'Google Play can\'t sell Plus on this phone right now.'**
  String get plusCantSell;

  /// No description provided for @plusTrialKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep it with Plus'**
  String get plusTrialKeep;

  /// No description provided for @plusEnded.
  ///
  /// In en, this message translates to:
  /// **'Your plan ended. Everything is kept until {date}.'**
  String plusEnded(String date);

  /// No description provided for @plusEndedNoDate.
  ///
  /// In en, this message translates to:
  /// **'Your plan ended. Everything is kept for now.'**
  String get plusEndedNoDate;

  /// No description provided for @plusGet.
  ///
  /// In en, this message translates to:
  /// **'Get Plus'**
  String get plusGet;

  /// No description provided for @plusSee.
  ///
  /// In en, this message translates to:
  /// **'See Plus'**
  String get plusSee;

  /// No description provided for @plusPaymentFailed.
  ///
  /// In en, this message translates to:
  /// **'Your payment didn\'t go through.'**
  String get plusPaymentFailed;

  /// No description provided for @plusFixInPlay.
  ///
  /// In en, this message translates to:
  /// **'Fix it in Google Play'**
  String get plusFixInPlay;

  /// No description provided for @peoplePlanEnded.
  ///
  /// In en, this message translates to:
  /// **'This home\'s plan has ended. Tell the owner.'**
  String get peoplePlanEnded;

  /// No description provided for @plusHomeBack.
  ///
  /// In en, this message translates to:
  /// **'This home is back on.'**
  String get plusHomeBack;

  /// No description provided for @plusHomeTaken.
  ///
  /// In en, this message translates to:
  /// **'Your Plus already runs another home.'**
  String get plusHomeTaken;

  /// No description provided for @plusHomeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t bring this home back. Try again later.'**
  String get plusHomeFailed;

  /// No description provided for @plusHistoryLocked.
  ///
  /// In en, this message translates to:
  /// **'Longer history is part of ZigDash Plus.'**
  String get plusHistoryLocked;

  /// No description provided for @plusWallNote.
  ///
  /// In en, this message translates to:
  /// **'Readings on the clock, wake on motion, the night schedule and alarms are part of ZigDash Plus.'**
  String get plusWallNote;

  /// No description provided for @plusAutoCeilingBody.
  ///
  /// In en, this message translates to:
  /// **'ZigDash is free and open source, built by one person. Plus gives unlimited automations, history for 7 and 30 days and the wall tablet extras. Your automations keep running whatever you choose.'**
  String get plusAutoCeilingBody;

  /// No description provided for @plusRemoteNeeds.
  ///
  /// In en, this message translates to:
  /// **'Remote control is part of Plus.'**
  String get plusRemoteNeeds;

  /// No description provided for @plusChatRowNo.
  ///
  /// In en, this message translates to:
  /// **'Part of ZigDash Plus'**
  String get plusChatRowNo;

  /// No description provided for @plusStepNeeded.
  ///
  /// In en, this message translates to:
  /// **'By the month or the year'**
  String get plusStepNeeded;

  /// No description provided for @plusWayRelayBody.
  ///
  /// In en, this message translates to:
  /// **'Through ZigDash\'s encrypted relay. No VPN, nothing to open on your router. Part of Plus.'**
  String get plusWayRelayBody;

  /// No description provided for @plusRemoteSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Control this home from anywhere, with Plus'**
  String get plusRemoteSettingsSubtitle;

  /// No description provided for @plusSetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up with Plus'**
  String get plusSetUp;

  /// No description provided for @plusFounderEndsOn.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass ends on {date}. ZigDash Plus keeps remote control and Chat, with nothing to set up again.'**
  String plusFounderEndsOn(String date);

  /// No description provided for @plusFounderEnded.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass ended on {date}. ZigDash Plus brings remote control and Chat back, with nothing to set up again.'**
  String plusFounderEnded(String date);

  /// No description provided for @plusFounderEndedNoDate.
  ///
  /// In en, this message translates to:
  /// **'Your founder\'s pass ended. ZigDash Plus brings remote control and Chat back, with nothing to set up again.'**
  String get plusFounderEndedNoDate;

  /// No description provided for @plusUseTitle.
  ///
  /// In en, this message translates to:
  /// **'Use your Plus purchase for this Home?'**
  String get plusUseTitle;

  /// No description provided for @plusUseBody.
  ///
  /// In en, this message translates to:
  /// **'Remote control and Chat for this Home move to your Plus purchase: the same phones and Chat links, nothing to set up again. A purchase covers one Home.'**
  String get plusUseBody;

  /// No description provided for @plusUse.
  ///
  /// In en, this message translates to:
  /// **'Use Plus for this Home'**
  String get plusUse;

  /// No description provided for @plusTrialStartedTitle.
  ///
  /// In en, this message translates to:
  /// **'Your trial is on for 14 days'**
  String get plusTrialStartedTitle;

  /// No description provided for @plusTrialEndingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your trial ends in 2 days'**
  String get plusTrialEndingTitle;

  /// No description provided for @plusTrialAfterEnd.
  ///
  /// In en, this message translates to:
  /// **'After it ends, everything you set up stays; the week and month views and new automations past three need Plus.'**
  String get plusTrialAfterEnd;

  /// No description provided for @plusChatFailPurchase.
  ///
  /// In en, this message translates to:
  /// **'Google Play doesn\'t confirm a ZigDash Plus purchase for this Home.'**
  String get plusChatFailPurchase;

  /// Link to the Terms of Use on the ZigDash Plus screen.
  ///
  /// In en, this message translates to:
  /// **'Terms of use'**
  String get plusTerms;

  /// Alert kind chip: carbon monoxide.
  ///
  /// In en, this message translates to:
  /// **'Carbon monoxide'**
  String get alertKindCo;

  /// Alert kind chip: reading limit.
  ///
  /// In en, this message translates to:
  /// **'Reading limit'**
  String get alertKindLimit;

  /// Notification: carbon monoxide detected. {name} is the device's name.
  ///
  /// In en, this message translates to:
  /// **'⚠️ Carbon monoxide — {name}'**
  String alertCo(Object name);

  /// Notification: carbon monoxide detected with a ppm reading.
  ///
  /// In en, this message translates to:
  /// **'⚠️ Carbon monoxide — {name}, {value} ppm'**
  String alertCoValue(Object name, Object value);

  /// Notification: carbon monoxide cleared.
  ///
  /// In en, this message translates to:
  /// **'✅ No more carbon monoxide at {name}'**
  String alertCoCleared(Object name);

  /// Notification: a numeric reading rose above a set limit.
  ///
  /// In en, this message translates to:
  /// **'📈 {name} — {reading} {value} (above {limit})'**
  String alertLimitAbove(
    Object name,
    Object reading,
    Object value,
    Object limit,
  );

  /// Notification: a numeric reading fell below a set limit.
  ///
  /// In en, this message translates to:
  /// **'📉 {name} — {reading} {value} (below {limit})'**
  String alertLimitBelow(
    Object name,
    Object reading,
    Object value,
    Object limit,
  );

  /// Alerts screen row title for an above-limit alert.
  ///
  /// In en, this message translates to:
  /// **'{reading} above {limit}'**
  String alertLimitRuleAbove(Object reading, Object limit);

  /// Alerts screen row title for a below-limit alert.
  ///
  /// In en, this message translates to:
  /// **'{reading} below {limit}'**
  String alertLimitRuleBelow(Object reading, Object limit);

  /// Alert editor section: which sensor reading to watch.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get alertsReading;

  /// Alert editor direction chip: above.
  ///
  /// In en, this message translates to:
  /// **'Above'**
  String get alertsLimitAbove;

  /// Alert editor direction chip: below.
  ///
  /// In en, this message translates to:
  /// **'Below'**
  String get alertsLimitBelow;

  /// Alert editor numeric threshold field label.
  ///
  /// In en, this message translates to:
  /// **'Limit'**
  String get alertsLimitValue;

  /// Shown when trying to edit alerts while away over the relay.
  ///
  /// In en, this message translates to:
  /// **'Connect at home to change alerts.'**
  String get alertsNeedHome;

  /// Shown when the hub runs an older Engine that does not support CO or reading-limit alerts.
  ///
  /// In en, this message translates to:
  /// **'Update ZigDash Engine on your hub to use carbon monoxide and reading-limit alerts.'**
  String get alertsHubNeedsUpdate;

  /// Button to update ZigDash Engine on the hub.
  ///
  /// In en, this message translates to:
  /// **'Update hub'**
  String get alertsUpdateHub;

  /// Shown when a legacy Node-RED alerts tab keeps the Engine passive.
  ///
  /// In en, this message translates to:
  /// **'Alerts are running in Node-RED. Stop the ZigDash alerts tab in Node-RED so ZigDash Engine can take over.'**
  String get alertsNodeRedRunning;

  /// Shown when ZigDash Engine is not set up on the hub yet.
  ///
  /// In en, this message translates to:
  /// **'Set up ZigDash Engine on your hub to use carbon monoxide and reading-limit alerts.'**
  String get alertsHubNotReady;

  /// Device tile status when carbon monoxide is detected.
  ///
  /// In en, this message translates to:
  /// **'CO detected'**
  String get deviceCoDetected;

  /// Sensor reading label: temperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get readingTemperature;

  /// Sensor reading label: humidity.
  ///
  /// In en, this message translates to:
  /// **'Humidity'**
  String get readingHumidity;

  /// Sensor reading label: formaldehyde.
  ///
  /// In en, this message translates to:
  /// **'Formaldehyde'**
  String get readingFormaldehyde;

  /// Sensor reading label: power.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get readingPower;

  /// Sensor reading label: energy.
  ///
  /// In en, this message translates to:
  /// **'Energy'**
  String get readingEnergy;

  /// Sensor reading label: pressure.
  ///
  /// In en, this message translates to:
  /// **'Pressure'**
  String get readingPressure;

  /// Sensor reading label: illuminance / light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get readingLight;

  /// Sensor reading label: voltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get readingVoltage;

  /// Sensor reading label: electrical current.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get readingCurrent;

  /// Sensor reading label: soil moisture.
  ///
  /// In en, this message translates to:
  /// **'Soil moisture'**
  String get readingSoilMoisture;

  /// Sensor reading label: air quality index.
  ///
  /// In en, this message translates to:
  /// **'Air quality'**
  String get readingAirQuality;

  /// A home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 2).
  ///
  /// In en, this message translates to:
  /// **'Update ZigDash Engine'**
  String get engineUpdateTitle;

  /// A home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 2).
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get engineUpdateButton;

  /// A home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 2).
  ///
  /// In en, this message translates to:
  /// **'Update the Engine'**
  String get remoteStepEngineUpdate;

  /// A home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 2).
  ///
  /// In en, this message translates to:
  /// **'Remote needs your MQTT broker here'**
  String get remoteNeedsBroker;

  /// A home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 2).
  ///
  /// In en, this message translates to:
  /// **'Alerts need your MQTT broker'**
  String get alertsNeedBroker;

  /// A home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 2).
  ///
  /// In en, this message translates to:
  /// **'History needs your MQTT broker'**
  String get historyNeedsBroker;

  /// Remote control on a home connected through Zigbee2MQTT's page or Home Assistant (docs/design/plus-all-z2m.md, stage 3).
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the hub. Tap Reconnect hub.'**
  String get remoteHubNotReached;

  /// Remote control on a home connected through Zigbee2MQTT's page or Home Assistant (docs/design/plus-all-z2m.md, stage 3).
  ///
  /// In en, this message translates to:
  /// **'Turn Remote on at home'**
  String get remoteOnAtHome;

  /// Remote control on a home connected through Zigbee2MQTT's page or Home Assistant (docs/design/plus-all-z2m.md, stage 3).
  ///
  /// In en, this message translates to:
  /// **'The hub will stop by itself'**
  String get remoteOffHubLater;

  /// History on a home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 4).
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load history'**
  String get historyLoadFailed;

  /// History on a home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 4).
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the hub. Try again.'**
  String get historyHubNotReached;

  /// History on a home connected through Zigbee2MQTT's page (docs/design/plus-all-z2m.md, stage 4).
  ///
  /// In en, this message translates to:
  /// **'History shows when you\'re at home'**
  String get historyAway;

  /// The weather card (docs/design/weather-card.md, "Switching it on").
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get weatherTitle;

  /// The weather card (docs/design/weather-card.md, "Switching it on"). The weather row's subtitle: the provider, a name, not translated.
  ///
  /// In en, this message translates to:
  /// **'MET Norway'**
  String get weatherSource;

  /// The weather card (docs/design/weather-card.md, "Switching it on"). The weather row's subtitle once a town is chosen; town without its country.
  ///
  /// In en, this message translates to:
  /// **'{town} · MET Norway'**
  String weatherSourceTown(String town);

  /// The weather card (docs/design/weather-card.md, "Switching it on").
  ///
  /// In en, this message translates to:
  /// **'Sent to MET Norway to get the weather.'**
  String get weatherTownWhy;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get weatherClear;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Partly cloudy'**
  String get weatherPartlyCloudy;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Cloudy'**
  String get weatherCloudy;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Fog'**
  String get weatherFog;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Rain'**
  String get weatherRain;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Snow'**
  String get weatherSnow;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Sleet'**
  String get weatherSleet;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). The condition word.
  ///
  /// In en, this message translates to:
  /// **'Thunder'**
  String get weatherThunder;

  /// The weather card (docs/design/weather-card.md, "What the user sees"). A chip: the humidity now, value already formatted as a percent ("63%").
  ///
  /// In en, this message translates to:
  /// **'Humidity {value}'**
  String weatherHumidity(String value);

  /// The weather card (docs/design/weather-card.md, "What the user sees"). A chip: tomorrow's highest temperature, value already formatted ("19°").
  ///
  /// In en, this message translates to:
  /// **'Tomorrow {value}'**
  String weatherTomorrow(String value);

  /// The weather card (docs/design/weather-card.md, "What the user sees"). Screen reader, when there is no value to show.
  ///
  /// In en, this message translates to:
  /// **'Weather in {town}'**
  String weatherA11yTown(String town);

  /// The weather card (docs/design/weather-card.md, "What the user sees"). Screen reader: the whole card in one sentence; details are the parts below, joined by ", ".
  ///
  /// In en, this message translates to:
  /// **'Weather in {town}: {details}'**
  String weatherA11y(String town, String details);

  /// The weather card (docs/design/weather-card.md, "What the user sees"). Screen reader: the temperature now.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 degree} other{{n} degrees}}'**
  String weatherA11yDegrees(int n);

  /// The weather card (docs/design/weather-card.md, "What the user sees"). Screen reader: the humidity now.
  ///
  /// In en, this message translates to:
  /// **'humidity {n} percent'**
  String weatherA11yHumidity(int n);

  /// The weather card (docs/design/weather-card.md, "What the user sees"). Screen reader: tomorrow's highest temperature.
  ///
  /// In en, this message translates to:
  /// **'tomorrow {n}'**
  String weatherA11yTomorrow(int n);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'cs',
    'de',
    'en',
    'es',
    'fr',
    'he',
    'it',
    'nb',
    'nl',
    'pl',
    'pt',
    'ru',
    'sv',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'cs':
      return AppLocalizationsCs();
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
    case 'he':
      return AppLocalizationsHe();
    case 'it':
      return AppLocalizationsIt();
    case 'nb':
      return AppLocalizationsNb();
    case 'nl':
      return AppLocalizationsNl();
    case 'pl':
      return AppLocalizationsPl();
    case 'pt':
      return AppLocalizationsPt();
    case 'ru':
      return AppLocalizationsRu();
    case 'sv':
      return AppLocalizationsSv();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
