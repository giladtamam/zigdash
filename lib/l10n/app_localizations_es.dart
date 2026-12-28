// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get reliabilityLastKnown => 'Último valor conocido';

  @override
  String get reliabilityControlsUnavailable => 'Controles no disponibles';

  @override
  String get appTitle => 'ZigDash';

  @override
  String get onboardingDemo => 'Probar demo';

  @override
  String get navBrokers => 'Brokers';

  @override
  String get navDashboards => 'Tableros';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get settingsAppearance => 'Apariencia';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get settingsDynamicColor => 'Usar colores de Material You';

  @override
  String get settingsDynamicColorSubtitle =>
      'Android 12+; de lo contrario usa el color de la app';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get languageSystem => 'Sistema';

  @override
  String get languageEnglish => 'Inglés';

  @override
  String get languageHebrew => 'עברית';

  @override
  String get connectionsTitle => 'Casas';

  @override
  String connLoadFailed(Object error) {
    return 'No se pudo cargar: $error';
  }

  @override
  String get connAddBroker => 'Añadir broker';

  @override
  String get connEmpty =>
      'Aún no hay conexiones.\nToca «Añadir broker» para apuntar ZigDash a tu servidor MQTT.';

  @override
  String get connNew => 'Nueva conexión';

  @override
  String get connEdit => 'Editar conexión';

  @override
  String get save => 'Guardar';

  @override
  String get saving => 'Guardando…';

  @override
  String get fieldRequired => 'Obligatorio';

  @override
  String get connName => 'Nombre';

  @override
  String get connNameHint => 'Broker de casa';

  @override
  String get connHost => 'Host';

  @override
  String get connHostHint => '192.168.1.10';

  @override
  String get connLocalHost => 'Host local';

  @override
  String get connFindBrokers => 'Buscar brokers';

  @override
  String get connHowToFind => '¿Cómo encuentro esto?';

  @override
  String get connRescan => 'Volver a escanear';

  @override
  String get connBrokerNeedsLogin => 'Requiere inicio de sesión';

  @override
  String connFindBrokersScanning(Object subnet) {
    return 'Escaneando $subnet…';
  }

  @override
  String connFindBrokersFound(int count) {
    return '$count broker(s) encontrados: toca para usar';
  }

  @override
  String get connFindBrokersNone => 'No se encontraron brokers en tu Wi-Fi.';

  @override
  String get connFindBrokersNoIp =>
      'No se pudo leer tu dirección Wi-Fi. Asegúrate de que el Wi-Fi esté activado e inténtalo de nuevo.';

  @override
  String get connHelpTitle => 'Encontrar la IP de tu broker';

  @override
  String get connHelpDockerTitle => 'Zigbee2MQTT en Docker';

  @override
  String get connHelpDockerBody =>
      'La IP del broker es la dirección LAN de la máquina donde corre Docker (tu NAS, Raspberry Pi, etc.). Encuéntrala en la lista de dispositivos de tu router, o ejecuta \'hostname -I\' / \'ip addr\' en esa máquina. El puerto suele ser 1883 (Mosquitto). Usa la IP LAN del host, no 127.0.0.1, incluso si Mosquitto corre en su propio contenedor.';

  @override
  String get connHelpSmhubTitle => 'SMLIGHT SMHUB';

  @override
  String get connHelpSmhubBody =>
      'La IP del broker es la IP del hub. Abre la página web del hub (smhub.local): en el Dashboard, el recuadro Network la muestra junto a IPv4. La app de tu router también muestra el hub como SMHUB. El puerto es 1883, sin usuario/contraseña por defecto.';

  @override
  String get connHelpZhaTitle => 'Home Assistant ZHA';

  @override
  String get connHelpZhaBody =>
      'ZHA no tiene broker MQTT: habla directamente con Home Assistant, así que ZigDash no puede conectarse. Para usar ZigDash, cambia a Zigbee2MQTT (disponible como aplicación de Home Assistant o como contenedor Docker), que funciona con un broker MQTT como Mosquitto.';

  @override
  String get connHelpSameNetwork =>
      'Tu teléfono y el broker deben estar en la misma red Wi-Fi (no en una VLAN de invitados o aislada).';

  @override
  String get connRemoteHost => 'Host remoto (Tailscale)';

  @override
  String get connRemoteHostHint =>
      'Se usa cuando el host local no es accesible. Prefiere la IP de Tailscale del hub, p. ej. 100.x.y.z';

  @override
  String get connPort => 'Puerto';

  @override
  String get connPortRange => '1–65535';

  @override
  String get connUsername => 'Usuario';

  @override
  String get connUsernameOptional => 'Usuario (opcional)';

  @override
  String get connPasswordOptional => 'Contraseña (opcional)';

  @override
  String get connPasswordKeepHint => 'Déjalo vacío para conservar la existente';

  @override
  String get connAutoConnect => 'Conectar automáticamente al iniciar la app';

  @override
  String get advanced => 'Avanzado';

  @override
  String get connKeepAlive => 'Keep-alive (segundos)';

  @override
  String get connKeepAliveRange => '5–3600';

  @override
  String get connProtocol => 'Protocolo';

  @override
  String get edit => 'Editar';

  @override
  String get delete => 'Eliminar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get connDeleteTitle => '¿Eliminar la conexión?';

  @override
  String connDeleteContent(Object name) {
    return 'Elimina «$name», sus tableros/paneles y la contraseña guardada.';
  }

  @override
  String get statusDisconnected => 'Desconectado';

  @override
  String get statusConnecting => 'Conectando…';

  @override
  String get statusConnected => 'Conectado';

  @override
  String get statusReconnecting => 'Reconectando…';

  @override
  String get statusError => 'Error';

  @override
  String get statusConnectedRemote => 'Conectado · Remoto';

  @override
  String get dashPlaceholder =>
      'Abre un broker desde la pestaña Brokers para ver y gestionar sus tableros.';

  @override
  String get dashAddDashboard => 'Añadir tablero';

  @override
  String get dashEditDashboard => 'Editar tablero';

  @override
  String get dashAddPanel => 'Añadir panel';

  @override
  String get dashEmpty =>
      'Aún no hay tableros.\nToca «Añadir tablero» para crear uno para este broker.';

  @override
  String dashLoadFailed(Object error) {
    return 'Error: $error';
  }

  @override
  String get panelPickerTitle => 'Añadir panel';

  @override
  String get panelPickerSectionControl => 'Control';

  @override
  String get panelPickerSectionState => 'Estado';

  @override
  String get panelPickerToggleTitle => 'Interruptor';

  @override
  String get panelPickerToggleSubtitle =>
      'Interruptor de encendido/apagado para el estado de un dispositivo';

  @override
  String get panelPickerSliderBrightnessTitle => 'Deslizador — Brillo';

  @override
  String get panelPickerSliderBrightnessSubtitle =>
      'Atenuar luz (0–254, brightness:N)';

  @override
  String get panelPickerSliderPositionTitle => 'Deslizador — Posición';

  @override
  String get panelPickerSliderPositionSubtitle =>
      'Persiana (0–100, position:N)';

  @override
  String get panelPickerCoverTitle => 'Persiana';

  @override
  String get panelPickerCoverSubtitle =>
      'Persiana: ABRIR·PARAR·CERRAR + deslizador de posición';

  @override
  String get panelPickerScheduleTitle => 'Programación';

  @override
  String get panelPickerScheduleSubtitle =>
      'Horarios diarios de apertura/cierre, se ejecutan en el hub (Node-RED)';

  @override
  String get panelPickerAutoCloseTitle => 'Regla de cierre automático';

  @override
  String get panelPickerAutoCloseSubtitle =>
      'Cierra un dispositivo automáticamente N segundos después de encenderse, se ejecuta en el hub (Node-RED)';

  @override
  String get panelPickerMultiStateTitle => 'Multiestado';

  @override
  String get panelPickerMultiStateSubtitle =>
      'Botones segmentados para una enumeración (p. ej. ABRIR/PARAR/CERRAR)';

  @override
  String get panelPickerComboTitle => 'Desplegable';

  @override
  String get panelPickerComboSubtitle =>
      'Selector desplegable para una enumeración';

  @override
  String get panelPickerRadioTitle => 'Radio';

  @override
  String get panelPickerRadioSubtitle =>
      'Lista de botones de opción para una enumeración';

  @override
  String get panelPickerButtonTitle => 'Botón';

  @override
  String get panelPickerButtonSubtitle => 'Envía un comando único';

  @override
  String get panelPickerTextInputTitle => 'Entrada de texto';

  @override
  String get panelPickerTextInputSubtitle => 'Publica un valor libre o JSON';

  @override
  String get panelPickerLedTitle => 'LED';

  @override
  String get panelPickerLedSubtitle =>
      'Indicador de color para un estado booleano (contacto, fuga)';

  @override
  String get panelPickerNodeStatusTitle => 'Estado del nodo';

  @override
  String get panelPickerNodeStatusSubtitle =>
      'Disponibilidad de dispositivos Z2M (en línea/desconectado)';

  @override
  String get panelPickerProgressTitle => 'Progreso';

  @override
  String get panelPickerProgressSubtitle =>
      'Barra numérica para batería, calidad del enlace, etc.';

  @override
  String get panelPickerTextLogTitle => 'Registro de texto';

  @override
  String get panelPickerTextLogSubtitle => 'Historial de mensajes en un tema';

  @override
  String get dashExportMenu => 'Exportar tableros';

  @override
  String get dashImportMenu => 'Importar tableros';

  @override
  String get dashExportTitle => 'Exportar tableros';

  @override
  String get dashExportClose => 'Cerrar';

  @override
  String get dashExportCopy => 'Copiar';

  @override
  String get dashExportCopied => 'Copiado al portapapeles';

  @override
  String get dashImportTitle => 'Importar tableros';

  @override
  String get dashImportHint => 'Pega aquí el JSON exportado';

  @override
  String get dashImportButton => 'Importar';

  @override
  String dashImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se importaron $count tableros',
      one: 'Se importó 1 tablero',
    );
    return '$_temp0';
  }

  @override
  String dashImportFailed(Object error) {
    return 'No se pudo importar: $error';
  }

  @override
  String get dashFormNew => 'Nuevo tablero';

  @override
  String get dashFormEdit => 'Editar tablero';

  @override
  String get dashFormName => 'Nombre';

  @override
  String get dashFormNameHint => 'Oficina';

  @override
  String get dashFormTopicPrefix => 'Prefijo de tema (opcional)';

  @override
  String get dashFormTopicPrefixHint => 'zigbee2mqtt/salon';

  @override
  String get dashFormTopicPrefixHelper =>
      'Se antepone a cada tema de panel en este tablero';

  @override
  String get dashFormColorSeed => 'Color';

  @override
  String get dashFormIcon => 'Icono';

  @override
  String get dashFormLock => 'Bloqueo de edición';

  @override
  String get dashFormLockSubtitle => 'Oculta Editar en este panel';

  @override
  String get dashFormDelete => 'Eliminar tablero';

  @override
  String get dashDeleteTitle => '¿Eliminar este tablero?';

  @override
  String get dashDeleteContent =>
      'Todos los paneles que contiene también se eliminarán.';

  @override
  String get dashDeleteConfirm => 'Eliminar';

  @override
  String panelFormNew(Object type) {
    return 'Nuevo $type';
  }

  @override
  String panelFormEdit(Object type) {
    return 'Editar $type';
  }

  @override
  String get panelTypeButton => 'Botón';

  @override
  String get panelTypeToggle => 'Interruptor';

  @override
  String get panelTypeSlider => 'Deslizador';

  @override
  String get panelTypeLed => 'LED';

  @override
  String get panelTypeNodeStatus => 'Estado del nodo';

  @override
  String get panelTypeProgress => 'Progreso';

  @override
  String get panelTypeMultiState => 'Multiestado';

  @override
  String get panelTypeCombo => 'Desplegable';

  @override
  String get panelTypeRadio => 'Radio';

  @override
  String get panelTypeCover => 'Persiana';

  @override
  String get panelTypeTextInput => 'Entrada de texto';

  @override
  String get panelTypeTextLog => 'Registro de texto';

  @override
  String get panelTypeSchedule => 'Programación';

  @override
  String get panelTypeAutoClose => 'Cierre automático';

  @override
  String get panelTypeDevice => 'Dispositivo';

  @override
  String get panelTypeReading => 'Lectura';

  @override
  String get panelFormName => 'Nombre';

  @override
  String panelFormDashboardPrefix(Object prefix) {
    return 'Prefijo del tablero: $prefix/ (se usa salvo que se anule abajo)';
  }

  @override
  String get panelFormTopicPrefixOverride =>
      'Anular prefijo de tema (opcional)';

  @override
  String get panelFormTopicPrefixOverrideHint => 'zigbee2mqtt/persiana';

  @override
  String get panelFormTopicPrefixOverrideHelper =>
      'Usar otro dispositivo en este tablero. Vacío = usar el prefijo del tablero.';

  @override
  String get panelFormPublishTopic => 'Tema de publicación (sufijo)';

  @override
  String get panelFormPublishTopicHint => 'set';

  @override
  String get panelFormPublishTopicHelper =>
      'Se añade al prefijo efectivo. Déjalo vacío para publicar en el propio prefijo.';

  @override
  String get panelFormTopicSuffix => 'Tema (sufijo)';

  @override
  String get panelFormSubscribeTopic =>
      'Tema de suscripción (sufijo, opcional)';

  @override
  String get panelFormSubscribeTopicHelperReadOnly =>
      'Se añade al prefijo del tablero. Vacío = suscribirse al propio prefijo (estado Z2M).';

  @override
  String get panelFormSubscribeTopicHelper =>
      'Vacío = suscribirse al propio prefijo (estado Z2M). Igual que Tema de publicación = usar ese.';

  @override
  String get tileSize => 'Tamaño';

  @override
  String get tileSizeSmall => 'Pequeño';

  @override
  String get tileSizeWide => 'Ancho';

  @override
  String get tileSizeFull => 'Completo';

  @override
  String get panelFormQos => 'QoS';

  @override
  String get panelFormQos0 => '0 — como máximo una vez';

  @override
  String get panelFormQos1 => '1 — al menos una vez';

  @override
  String get panelFormQos2 => '2 — exactamente una vez';

  @override
  String get panelFormRetain => 'Retener';

  @override
  String get panelToggleOnPayload => 'Payload de encendido';

  @override
  String get panelToggleOffPayload => 'Payload de apagado';

  @override
  String get panelToggleJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelToggleJsonPathHint => 'state';

  @override
  String get panelToggleOnMatch => 'Coincidencia de encendido';

  @override
  String get panelToggleOnMatchHelper =>
      'Valor en la ruta JSON que significa «encendido» (p. ej. «ON»)';

  @override
  String get panelSliderMin => 'Mín';

  @override
  String get panelSliderMax => 'Máx';

  @override
  String get panelSliderStep => 'Paso';

  @override
  String get panelSliderTemplate => 'Plantilla de valor';

  @override
  String get panelSliderTemplateHelper =>
      'Usa la palabra value como marcador de posición: se sustituye por el valor del deslizador';

  @override
  String get panelSliderJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelSliderJsonPathHint => 'brightness';

  @override
  String get panelButtonPayload => 'Payload';

  @override
  String get panelLedJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelLedJsonPathHint => 'contact';

  @override
  String get panelLedJsonPathHelper =>
      'p. ej. «contact», «occupancy», «water_leak»';

  @override
  String get panelLedOnMatch => 'Coincidencia de encendido';

  @override
  String get panelLedOnMatchHelper =>
      'Valor en la ruta JSON que enciende el LED (p. ej. «true», «ON»)';

  @override
  String get panelLedOnLabel => 'Etiqueta de encendido (opcional)';

  @override
  String get panelLedOnLabelHint => 'ON';

  @override
  String get panelLedOffLabel => 'Etiqueta de apagado (opcional)';

  @override
  String get panelLedOffLabelHint => 'OFF';

  @override
  String get panelNodeOnlinePayload => 'Payload de en línea';

  @override
  String get panelNodeOnlinePayloadHelper =>
      'Valor que significa «en línea» (estándar Z2M: «online»)';

  @override
  String get panelNodeJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelNodeJsonPathHelper =>
      'Déjalo vacío para el estándar Z2M (cadena «online»/«offline» sin procesar)';

  @override
  String get panelProgressMin => 'Mín';

  @override
  String get panelProgressMax => 'Máx';

  @override
  String get panelProgressUnit => 'Unidad';

  @override
  String get panelProgressUnitHint => '%';

  @override
  String get panelProgressJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelProgressJsonPathHint => 'battery';

  @override
  String get panelProgressJsonPathHelper => 'p. ej. «battery», «linkquality»';

  @override
  String get panelOptionsJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelOptionsJsonPathHint => 'state';

  @override
  String get panelOptionsJsonPathHelper =>
      'Campo del payload recibido que contiene el valor actual';

  @override
  String get panelOptionsHeader => 'Opciones';

  @override
  String get panelOptionsLabel => 'Etiqueta';

  @override
  String get panelOptionsPayload => 'Payload';

  @override
  String get panelOptionsMatch => 'Coincidencia (valor actual)';

  @override
  String get panelOptionsAdd => 'Añadir opción';

  @override
  String get panelCoverDescription =>
      'Botones ABRIR/PARAR/CERRAR más una fila de posiciones predefinidas. Usa los payloads estándar de Z2M para persianas (state y position).';

  @override
  String get panelCoverPresets => 'Posiciones predefinidas';

  @override
  String get panelCoverPresetsHint => '0, 25, 50, 100';

  @override
  String get panelCoverPresetsHelper =>
      'Porcentajes separados por comas (0–100). Vacío = sin fila de predefinidos.';

  @override
  String get panelCoverShowSlider => 'Mostrar deslizador de posición';

  @override
  String get panelTextInputHint => 'Sugerencia (opcional)';

  @override
  String get panelTextInputHintHint => 'Escribe un valor…';

  @override
  String get panelTextInputTemplate => 'Plantilla';

  @override
  String get panelTextInputTemplateHelper =>
      'Usa la palabra value como marcador de posición: se sustituye por el texto escrito. Por defecto publica el texto sin procesar.';

  @override
  String get panelTextInputClearAfterSend => 'Vaciar después de enviar';

  @override
  String get panelTextLogMaxLines => 'Máx. de líneas';

  @override
  String get panelTextLogMaxLinesHelper =>
      'Cuántos mensajes recientes conservar';

  @override
  String get panelTextLogJsonPath => 'Ruta JSON (opcional)';

  @override
  String get panelTextLogJsonPathHelper =>
      'Registrar solo este campo en lugar de todo el payload';

  @override
  String get panelScheduleDescription =>
      'Se ejecuta en el SMHUB mediante Node-RED, incluso con el teléfono apagado. El tema de publicación anterior es el destino del comando de la persiana.';

  @override
  String get panelScheduleOpenTime => 'Hora de apertura';

  @override
  String get panelScheduleCloseTime => 'Hora de cierre';

  @override
  String get panelScheduleOpenPayload => 'Payload de apertura';

  @override
  String get panelScheduleClosePayload => 'Payload de cierre';

  @override
  String get panelScheduleEnabled => 'Activado';

  @override
  String get panelScheduleSavedOffline =>
      'Guardado: sin conexión; la programación se sincronizará al conectarse.';

  @override
  String get panelAutoCloseDescription =>
      'Se ejecuta en el SMHUB mediante Node-RED, incluso con el teléfono apagado. El tema de publicación anterior es el destino del comando del dispositivo (p. ej. puerta).';

  @override
  String get panelAutoCloseTriggerPath => 'Ruta JSON del disparador';

  @override
  String get panelAutoCloseTriggerPathHelper =>
      'Campo del JSON de estado del dispositivo a vigilar (por defecto: state)';

  @override
  String get panelAutoCloseTriggerValue => 'Valor del disparador';

  @override
  String get panelAutoCloseTriggerValueHelper =>
      'Activa el temporizador cuando el campo del disparador sea igual a este valor (por defecto: ON)';

  @override
  String get panelAutoCloseClosePayload => 'Payload de cierre';

  @override
  String get panelAutoCloseDelaySeconds => 'Retardo (segundos)';

  @override
  String get panelAutoCloseDelaySecondsHelper =>
      '1–3600. Tiempo de espera tras encenderse el dispositivo antes de publicar el payload de cierre.';

  @override
  String get panelAutoCloseEnabled => 'Activado';

  @override
  String get panelAutoCloseSavedOffline =>
      'Guardado: sin conexión; la regla se sincronizará al conectarse.';

  @override
  String get panelTileEdit => 'Editar panel';

  @override
  String get panelTileDuplicate => 'Duplicar panel';

  @override
  String get panelTileMoveUp => 'Subir';

  @override
  String get panelTileMoveDown => 'Bajar';

  @override
  String get panelTileDelete => 'Eliminar panel';

  @override
  String get panelCoverOpen => 'Abrir';

  @override
  String get panelCoverStop => 'Parar';

  @override
  String get panelCoverClose => 'Cerrar';

  @override
  String get panelStateOn => 'ON';

  @override
  String get panelStateOff => 'OFF';

  @override
  String get panelNodeStatusOnline => 'en línea';

  @override
  String get panelNodeStatusOffline => 'sin conexión';

  @override
  String get panelNodeStatusUnknown => 'desconocido';

  @override
  String get panelNodeStatusError => 'error';

  @override
  String get panelMultiStateNoOptions => 'No hay opciones configuradas';

  @override
  String get panelTextInputDefaultHint => 'Escribe un valor…';

  @override
  String get panelTextLogWaiting => 'Esperando mensajes…';

  @override
  String panelScheduleOpensAt(Object time) {
    return 'Abre $time';
  }

  @override
  String panelScheduleClosesAt(Object time) {
    return 'Cierra $time';
  }

  @override
  String get panelScheduleOfflineWarning =>
      'Programador sin conexión: no se ejecutará';

  @override
  String get panelScheduleDisabled => 'Desactivado';

  @override
  String panelScheduleNext(Object action, Object at) {
    return 'Siguiente: $action a las $at';
  }

  @override
  String get panelScheduleActionOpen => 'abrir';

  @override
  String get panelScheduleActionClose => 'cerrar';

  @override
  String get panelAutoCloseIdle => 'Inactivo';

  @override
  String get panelAutoCloseDisabled => 'Desactivado';

  @override
  String get panelAutoCloseOffline =>
      'Automatización sin conexión: la regla no se ejecutará';

  @override
  String panelAutoCloseClosingIn(int seconds) {
    return 'Se cierra en ${seconds}s';
  }

  @override
  String get panelAutoCloseClosingNow => 'Cerrando…';

  @override
  String get panelGridEmpty =>
      'Aún no hay mosaicos.\nToca Añadir mosaico para poner aquí tus dispositivos.';

  @override
  String get panelsOffline => 'Sin conexión: mostrando últimos valores';

  @override
  String get connectionConnecting => 'Conectando…';

  @override
  String get connectionReconnecting => 'Reconectando…';

  @override
  String get connectionShowingLastKnownValues =>
      'Mostrando los últimos valores conocidos';

  @override
  String get connectionFailed => 'Error de conexión';

  @override
  String get connectionAutomaticRetry =>
      'Los reintentos automáticos continuarán';

  @override
  String get connectionReconnectNow => 'Reconectar ahora';

  @override
  String get settingsAbout => 'Acerca de';

  @override
  String get settingsHelp => 'Ayuda y guía';

  @override
  String get settingsVersion => 'Versión';

  @override
  String get settingsRateApp => 'Califica ZigDash';

  @override
  String get settingsRateAppSubtitle =>
      '¿Te gusta? Una reseña rápida ayuda a otros a encontrarla.';

  @override
  String get settingsFeatureRequest => 'Proponer una función';

  @override
  String get settingsFeatureRequestSubtitle =>
      'Cuéntame qué haría mejor a ZigDash.';

  @override
  String get featureRequestGithub => 'En GitHub';

  @override
  String get featureRequestGithubSubtitle =>
      'Público: otros pueden verlo y votarlo.';

  @override
  String get featureRequestEmail => 'Por correo';

  @override
  String get featureRequestEmailSubtitle =>
      'Privado, directo al desarrollador.';

  @override
  String get featureRequestEmailSubject => 'ZigDash: solicitud de función';

  @override
  String get featureRequestEmailPrompt =>
      '¿Qué te gustaría que hiciera ZigDash y por qué?';

  @override
  String get settingsReportProblem => 'Informar de un problema';

  @override
  String get settingsReportProblemSubtitle =>
      '¿Algo falla o confunde? Cuéntamelo.';

  @override
  String get reportProblemEmailSubject => 'ZigDash: informe de problema';

  @override
  String get reportProblemEmailPrompt => '¿Qué pasó y qué esperabas?';

  @override
  String get settingsBuyCoffee => 'Invítame un café';

  @override
  String get settingsBuyCoffeeSubtitle =>
      'Gratis y de código abierto — las propinas mantienen el café fluyendo.';

  @override
  String get a11yBackupMenu => 'Copia de seguridad y restauración';

  @override
  String get a11ySelectColor => 'Seleccionar color';

  @override
  String get a11ySelectIcon => 'Seleccionar icono';

  @override
  String get a11yDeleteOption => 'Eliminar opción';

  @override
  String get a11yPanelOptions => 'Opciones del panel';

  @override
  String get a11yMoreOptions => 'Más opciones';

  @override
  String get a11yRefresh => 'Actualizar';

  @override
  String get a11yDeleteConnection => 'Eliminar conexión';

  @override
  String get controlNotConnected => 'Sin conexión: cambio no enviado';

  @override
  String get discoverFromDevice => 'Añadir desde un dispositivo…';

  @override
  String get discoverFromDeviceSubtitle =>
      'Detectar automáticamente un dispositivo Zigbee2MQTT';

  @override
  String get discoverTitle => 'Añadir desde dispositivo';

  @override
  String get discoverBaseTopic => 'Tema base de Zigbee2MQTT';

  @override
  String get discoverScanning => 'Buscando dispositivos…';

  @override
  String get discoverNone => 'No se encontraron dispositivos.';

  @override
  String get discoverFailed =>
      'No se encontró la lista de dispositivos. Comprueba el tema base y que el broker esté conectado.';

  @override
  String get retry => 'Reintentar';

  @override
  String get previewTitle => 'Vista previa en vivo';

  @override
  String previewWaiting(Object topic) {
    return 'Esperando un mensaje en $topic…';
  }

  @override
  String previewExtracted(Object path, Object value) {
    return 'Extraído ($path): $value';
  }

  @override
  String get previewNoValue => '(sin valor en esta ruta)';

  @override
  String get connErrorTitle => 'Error de conexión';

  @override
  String get connErrorUnknown => 'No hay detalles del error disponibles.';

  @override
  String get connTestButton => 'Probar conexión';

  @override
  String get connTestOk => 'Conexión correcta';

  @override
  String connTestFailed(Object error) {
    return 'Conexión fallida: $error';
  }

  @override
  String get devicesTitle => 'Dispositivos';

  @override
  String get devicesAddButton => 'Añadir dispositivo';

  @override
  String get devicesPairingStop => 'Detener';

  @override
  String get devicesNone => 'No se encontraron dispositivos.';

  @override
  String get devicesListMissing =>
      'Zigbee2MQTT no ha enviado su lista de dispositivos. Puede pasar después de reiniciar el bróker MQTT.';

  @override
  String get devicesRestartZ2m => 'Reiniciar Zigbee2MQTT';

  @override
  String get devicesRestartingZ2m =>
      'Reiniciando Zigbee2MQTT. Tus dispositivos deberían aparecer en unos segundos.';

  @override
  String get devicesBattery => 'Batería';

  @override
  String get devicesLinkQuality => 'Enlace';

  @override
  String get devicesOnline => 'En línea';

  @override
  String get devicesOffline => 'Desconectado';

  @override
  String devicesPaired(Object name) {
    return 'Listo: $name';
  }

  @override
  String get scenesTitle => 'Escenas';

  @override
  String get scenesNone =>
      'Aún no hay escenas. Configura tus dispositivos como quieras y luego captúralos como escena.';

  @override
  String get scenesNewButton => 'Nueva escena';

  @override
  String scenesActivated(Object name) {
    return '$name activada';
  }

  @override
  String get scenesActivateOffline =>
      'Sin conexión: no se puede activar la escena';

  @override
  String get sceneFormNewTitle => 'Nueva escena';

  @override
  String get sceneFormEditTitle => 'Editar escena';

  @override
  String get sceneFormNameLabel => 'Nombre de la escena';

  @override
  String get sceneFormDevicesHeader => 'Dispositivos a capturar';

  @override
  String get sceneFormCaptureHint =>
      'Se guarda el estado configurable actual de cada dispositivo seleccionado (encendido/apagado, brillo, color, posición…). Los valores de solo lectura se ignoran.';

  @override
  String get sceneFormNoDevices =>
      'No se encontraron dispositivos ni mosaicos controlables. Asegúrate de que estén emparejados y toca actualizar.';

  @override
  String get sceneFormReadingState => 'Leyendo el estado actual…';

  @override
  String get sceneCtrlPower => 'Encendido';

  @override
  String get sceneCtrlBrightness => 'Brillo';

  @override
  String get sceneCtrlPosition => 'Posición';

  @override
  String sceneFormSelectedCount(int count) {
    return '$count seleccionados';
  }

  @override
  String get sceneFormNoDevicesSelected =>
      'Selecciona al menos un dispositivo o mosaico.';

  @override
  String get sceneFormNothingCaptured =>
      'No se capturó nada configurable de los dispositivos seleccionados.';

  @override
  String get sceneFormTilesHeader => 'Tus mosaicos';

  @override
  String get sceneFormTilesHint =>
      'Mosaicos que creaste tú. La escena envía lo que envía el mosaico.';

  @override
  String get sceneTileHomeOnly =>
      'Solo funciona desde este teléfono en casa: no desde Automatizaciones ni desde fuera.';

  @override
  String sceneFormKeptActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se conservan $count acciones más',
      one: 'Se conserva 1 acción más',
    );
    return '$_temp0';
  }

  @override
  String get sceneFormRemoveKept => 'Quitar';

  @override
  String get sceneDeleteTitle => '¿Eliminar la escena?';

  @override
  String sceneDeleteMessage(Object name) {
    return 'Se eliminará «$name». Los dispositivos conservan su estado actual.';
  }

  @override
  String get sceneEditAction => 'Editar';

  @override
  String get sceneDeleteAction => 'Eliminar';

  @override
  String get sceneAddToDashboard => 'Añadir al tablero';

  @override
  String sceneAddedToDashboard(Object name) {
    return 'Añadida a $name';
  }

  @override
  String sceneActionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count acciones',
      one: '1 acción',
    );
    return '$_temp0';
  }

  @override
  String get scenesAllShutters => 'Todas las persianas';

  @override
  String get sceneCloseAllShutters => 'Cerrar todas las persianas';

  @override
  String get sceneOpenAllShutters => 'Abrir todas las persianas';

  @override
  String get sceneStopAllShutters => 'Detener todas las persianas';

  @override
  String sceneShuttersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persianas',
      one: '1 persiana',
    );
    return '$_temp0';
  }

  @override
  String get sceneWhichShutters => 'Qué persianas…';

  @override
  String get sceneWhichShuttersHint =>
      'Se incluyen todas las persianas de esta casa. Desmarca las que deban quedar fuera, como una puerta de garaje.';

  @override
  String get scenesYours => 'Tus escenas';

  @override
  String get panelTypeScene => 'Escena';

  @override
  String get panelPickerSceneTitle => 'Botón de escena';

  @override
  String get panelPickerSceneSubtitle => 'Un toque activa una escena guardada';

  @override
  String get panelSceneChoose => 'Escena';

  @override
  String get panelSceneMissing => 'Escena no encontrada: vuelve a elegirla';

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
  String get guidedConnectTitle => 'Configurar broker';

  @override
  String get guidedConnectIntro =>
      'Probaremos cada paso de la conexión y mostraremos tus dispositivos Zigbee.';

  @override
  String get guidedBaseTopic => 'Tema base';

  @override
  String get guidedBaseTopicHint => 'zigbee2mqtt';

  @override
  String get guidedConnect => 'Probar y conectar';

  @override
  String get guidedTesting => 'Probando la conexión…';

  @override
  String get stepResolve => 'Resolver host';

  @override
  String get stepTcp => 'Conexión TCP';

  @override
  String get stepConnack => 'Handshake MQTT';

  @override
  String get stepAuth => 'Autenticación';

  @override
  String get stepDevices => 'Buscando dispositivos';

  @override
  String get diagResolveFail =>
      'No se pudo resolver el nombre del host. Comprueba la dirección introducida.';

  @override
  String get diagResolveTimeout =>
      'Se agotó el tiempo al resolver el host. Comprueba la dirección y la red.';

  @override
  String get diagTcpFail =>
      'El broker no aceptó la conexión. Comprueba que tu broker MQTT (normalmente Mosquitto) está en marcha y acepta conexiones de otros dispositivos, y que la dirección y el puerto (normalmente 1883) son correctos.';

  @override
  String get diagTcpTimeout =>
      'Se agotó el tiempo de conexión con el broker. Puede estar desconectado o ser inalcanzable.';

  @override
  String get diagConnackFail =>
      'El broker no completó el handshake MQTT. Asegúrate de que es un broker MQTT (Mosquitto, Zigbee2MQTT).';

  @override
  String get diagLoginNoAnswer =>
      'El broker no respondió al inicio de sesión a tiempo. Home Assistant puede tardar unos segundos en comprobarlo; inténtalo de nuevo.';

  @override
  String get diagTlsUntrusted =>
      'Tu móvil no confía en el certificado de cifrado de este broker: está autofirmado, caducado o hecho para otro nombre. ZigDash todavía no puede usarlo. En la red de casa, usa en su lugar el puerto sin cifrar 1883 del broker, o dale al broker un certificado de una autoridad pública.';

  @override
  String get diagTlsFailed =>
      'La conexión cifrada no se inició. Puede que el broker pida un certificado de cliente, algo que ZigDash no admite. En la red de casa, conéctate sin cifrado: TCP en lugar de TLS, normalmente en el puerto 1883.';

  @override
  String get diagAuthRejected =>
      'El broker rechazó el usuario o la contraseña. Comprueba tus credenciales.';

  @override
  String get diagAuthRefused =>
      'El broker rechazó la conexión. Comprueba la configuración de conexión.';

  @override
  String get diagResolveLocalName =>
      'Tu teléfono no encontró este nombre. Android a menudo no resuelve nombres que terminan en .local; escribe la dirección IP (Home Assistant la muestra en Ajustes › Sistema › Red).';

  @override
  String get diagTcpHaNoBroker =>
      'Este es tu Home Assistant, pero no tiene ningún broker MQTT en marcha. Instala e inicia la aplicación Mosquitto broker (Configuración › Aplicaciones) y vuelve a intentarlo.';

  @override
  String get diagTcpSmlightClosed =>
      'Este es tu hub SMLIGHT, pero su broker MQTT no acepta conexiones de otros dispositivos. En la página web del hub, abre Settings › MQTT, activa Allow External, guarda y vuelve a intentarlo.';

  @override
  String get diagTcpZ2mBrokerElsewhere =>
      'En esta dirección corre Zigbee2MQTT, pero llega a su broker con otro nombre (ver Zigbee2MQTT › Settings › MQTT › Server). Si es otra máquina, escribe su dirección, normalmente con el puerto 1883. Si es un contenedor en esta máquina, publica su puerto (ports: \"1883:1883\") y deja que escuche en la red; luego vuelve a intentarlo.';

  @override
  String get diagTcpZ2mNoBroker =>
      'En esta dirección funciona Zigbee2MQTT, pero su broker MQTT no acepta conexiones de otros dispositivos. Mosquitto solo escucha en su propia máquina hasta que añades las líneas \"listener 1883\" y \"allow_anonymous true\" a mosquitto.conf (o configuras una contraseña). Reinicia Mosquitto y vuelve a intentarlo.';

  @override
  String get diagAuthRejectedHa =>
      'El broker de Home Assistant rechazó este inicio de sesión. Usa el nombre y la contraseña de un usuario de Home Assistant (Ajustes › Personas › Usuarios); lo mejor es un usuario solo para MQTT.';

  @override
  String foundDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se encontraron $count dispositivos',
      one: 'Se encontró 1 dispositivo',
    );
    return '$_temp0';
  }

  @override
  String get foundDevicesHint =>
      'Tus dispositivos Zigbee son visibles. Continúa para crear tu panel.';

  @override
  String get noDevicesTitle => 'Conectado: aún no se encontraron dispositivos';

  @override
  String get noDevicesHint =>
      'ZigDash ve el broker, pero aún no ha encontrado dispositivos Zigbee. Puedes iniciar el emparejamiento.';

  @override
  String get startPairing => 'Iniciar emparejamiento';

  @override
  String get pairingEnabled =>
      'El emparejamiento está activado. Pulsa el botón de emparejamiento en tu dispositivo.';

  @override
  String get continueToDashboard => 'Continuar al panel';

  @override
  String get guidedBackToForm => 'Editar configuración';

  @override
  String get guidedStuckTitle => '¿Atascado? Pregunta a una persona';

  @override
  String get guidedStuckBody =>
      'Dos intentos sin conexión. Dinos qué hub tienes y qué escribiste, y te ayudamos a encontrarlo.';

  @override
  String ladderTriedHint(Object count) {
    return 'Se probaron $count direcciones';
  }

  @override
  String get guidedSaveFailed =>
      'No se pudo guardar la conexión. Inténtalo de nuevo.';

  @override
  String get setupWelcomeTitle => 'Bienvenido a ZigDash';

  @override
  String get setupWelcomeHeadline => 'Tu hogar Zigbee, en tu móvil';

  @override
  String get setupWelcomeBody =>
      'Solo necesitas un hub pequeño con Zigbee2MQTT: un hub SMLIGHT, una Raspberry Pi o cualquier equipo Linux. No hace falta Home Assistant, y si lo tienes, ZigDash también funciona con él. Todo queda en local, sin nube.';

  @override
  String get setupFindMySetup => 'Encontrar mi instalación';

  @override
  String get setupErrPageTitle => 'La página de Zigbee2MQTT no respondió';

  @override
  String get setupErrPageBody =>
      'Ninguna página de Zigbee2MQTT respondió en esa dirección. Ábrela en el navegador de este teléfono para comprobarla y copia la dirección exacta (con su puerto, a menudo 8080). Si la página pide un token, introduce los datos de tu broker.';

  @override
  String get setupErrPageAction => 'Reintentar';

  @override
  String get setupLookWider => 'Buscar en toda la red';

  @override
  String get setupAsk => '¿Qué mueve tu Zigbee?';

  @override
  String get setupAskZ2m => 'Zigbee2MQTT';

  @override
  String get setupAskZ2mSub => 'En una Raspberry Pi, un servidor o Docker';

  @override
  String get setupAskHa => 'Home Assistant';

  @override
  String get setupAskHaSub => 'Con la aplicación Zigbee2MQTT, o ZHA';

  @override
  String get setupAskSmlight => 'SMLIGHT';

  @override
  String get setupAskSmlightSub => 'Un SMHUB o un adaptador SLZB';

  @override
  String get setupAskSmlightWhich => '¿Qué dispositivo SMLIGHT tienes?';

  @override
  String get setupAskSmhub => 'SMHUB';

  @override
  String get setupAskSmhubSub => 'Zigbee2MQTT funciona en el propio hub';

  @override
  String get setupAskSlzb => 'Un adaptador SLZB';

  @override
  String get setupAskSlzbSub =>
      'SLZB-06, SLZB-MR y otros: solo la radio Zigbee';

  @override
  String get setupSlzbWhere =>
      'Tu SLZB es la radio Zigbee. Zigbee2MQTT funciona en otro equipo: ¿en cuál?';

  @override
  String get setupRunningAsk => '¿Zigbee2MQTT ya está funcionando?';

  @override
  String get setupRunningYes => 'Sí, funciona';

  @override
  String get setupRunningNotYet => 'Todavía no';

  @override
  String get setupRunningNotSure => 'No estoy seguro';

  @override
  String get setupRunningYesNote =>
      'Entonces este teléfono no lo alcanza desde aquí. Lo más habitual es que el teléfono esté en una red de invitados u otra Wi-Fi, o que el bróker solo acepte conexiones de su propia máquina (Mosquitto 2 lo hace hasta que su configuración tenga \"listener 1883\"). Escribe su dirección abajo para comprobarla.';

  @override
  String get setupRunningNotYetNote =>
      'ZigDash se conecta a un Zigbee2MQTT que ya funciona. Mira lo que necesitas para empezar y, mientras tanto, prueba la demo.';

  @override
  String setupRunningNotSureNote(String button) {
    return 'Zigbee2MQTT tiene su propia página web, donde emparejas tus dispositivos Zigbee. Si la has abierto, funciona: toca \"$button\" abajo. Si nunca la has visto, aún no está configurado.';
  }

  @override
  String get setupRunningWhatToGet => 'Lo que necesitas';

  @override
  String get setupAskNothing => 'Nada todavía';

  @override
  String get setupAskNothingSub =>
      'Aún sin hub ni Zigbee2MQTT, o todavía eligiendo';

  @override
  String get noHubTitle => 'Nada todavía';

  @override
  String get noHubHeadline => 'Consigue un hub que ejecute Zigbee2MQTT';

  @override
  String get noHubIntro =>
      'ZigDash necesita una pequeña caja en casa que ejecute Zigbee2MQTT, el software libre que habla con los dispositivos Zigbee. Elige una de las tres vías de abajo, empareja tus dispositivos en su página y ZigDash construye el panel. Sin nube, sin cuenta.';

  @override
  String get noHubSmhub => 'SMLIGHT SMHUB: el comienzo fácil';

  @override
  String get noHubSmhubBody =>
      'Una pequeña caja con Zigbee2MQTT y el broker integrados. Conéctala al router y empareja desde su página web. Nada que instalar.';

  @override
  String get noHubPi => 'Una Raspberry Pi o cualquier equipo Linux';

  @override
  String get noHubPiBody =>
      'Instala tú mismo Zigbee2MQTT y el broker Mosquitto. Alrededor de una hora, con la guía de Zigbee2MQTT.';

  @override
  String get noHubHa => 'Home Assistant';

  @override
  String get noHubHaBody =>
      'Añade las aplicaciones Mosquitto broker y Zigbee2MQTT (Configuración › Aplicaciones), y luego inicia sesión desde ZigDash con tu usuario de Home Assistant.';

  @override
  String get noHubRadio =>
      'Una Pi o Home Assistant también necesita un adaptador Zigbee, como un SLZB-06 o un dongle Sonoff. El SMHUB lo lleva integrado.';

  @override
  String get noHubDemoNote =>
      'Mientras tanto, mira cómo funciona ZigDash con una casa de ejemplo.';

  @override
  String get noHubRemind => 'Recordármelo en una semana';

  @override
  String get noHubRemindSet =>
      'Te lo recordaremos en una semana, en este teléfono.';

  @override
  String get noHubHaveOne => 'Ya tengo uno';

  @override
  String get reminderHubTitle => '¿Ya tienes tu hub?';

  @override
  String get reminderHubBody =>
      'ZigDash lo configura en un minuto. Abre la app en casa, con tu Wi-Fi.';

  @override
  String get setupAskHaWhich => '¿Cómo maneja Zigbee tu Home Assistant?';

  @override
  String get setupAskHaZ2m => 'La aplicación Zigbee2MQTT';

  @override
  String get setupAskHaZ2mSub => 'Iniciar sesión con Home Assistant';

  @override
  String get setupAskHaZha => 'ZHA, el Zigbee propio de Home Assistant';

  @override
  String get setupAskHaZhaSub => 'Zigbee Home Automation, sin Zigbee2MQTT';

  @override
  String get setupZ2mPageEntry => 'Conectar a mi página de Zigbee2MQTT';

  @override
  String get setupManualEntryAdvanced => 'Datos del broker (avanzado)';

  @override
  String get z2mPageTitle => 'Tu página de Zigbee2MQTT';

  @override
  String get z2mPageBody =>
      'La dirección en tu navegador cuando la página de Zigbee2MQTT está abierta, la que usas para emparejar dispositivos. No hace falta usuario ni contraseña MQTT.';

  @override
  String get z2mPageLabel => 'Dirección de la página';

  @override
  String get z2mPageConnect => 'Conectar';

  @override
  String z2mPageFoundName(String host, String ip) {
    return '$host encontrado en $ip';
  }

  @override
  String z2mPageNoName(String host) {
    return 'Nada respondió por $host en esta red';
  }

  @override
  String get engineNeedsBrokerTitle =>
      'Las automatizaciones necesitan tu broker MQTT';

  @override
  String get engineNeedsBrokerBody =>
      'Esta casa se conecta por la página de Zigbee2MQTT, suficiente para tus paneles. Las automatizaciones, alertas e historial funcionan en el ZigDash Engine de tu hub, que habla a través de tu broker MQTT. Añade sus datos una vez y ZigDash se conectará por el broker desde entonces.';

  @override
  String get engineNeedsBrokerButton => 'Añadir datos del broker';

  @override
  String get connFromPageNote =>
      'Esta casa se conecta por la página de Zigbee2MQTT. Introduce tu broker MQTT (normalmente el mismo equipo, puerto 1883) para activar automatizaciones, alertas e historial. Cuando el broker tenga tus dispositivos, ZigDash pasa a usarlo.';

  @override
  String get connBrokerNoDevices =>
      'Conectado, pero este broker no tiene ninguno de tus dispositivos. Si acabas de activar el broker, reinicia Zigbee2MQTT para que se conecte a él.';

  @override
  String connZ2mUses(String server) {
    return 'Zigbee2MQTT usa $server';
  }

  @override
  String get connReadingZ2m => 'Leyendo los ajustes de Zigbee2MQTT…';

  @override
  String get connKeepPageTitle => '¿Seguir usando la página de Zigbee2MQTT?';

  @override
  String get connKeepPageBodyEmpty =>
      'Este broker respondió, pero no tiene ninguno de tus dispositivos, así que tus tableros quedarían vacíos. Puede que Zigbee2MQTT use otro broker o necesite reiniciarse tras activar el broker.';

  @override
  String get connKeepPageBodyNoAnswer =>
      'El broker no respondió, así que tus tableros quedarían vacíos.';

  @override
  String get connKeepPageBodyRefused =>
      'El broker rechazó el inicio de sesión, así que tus tableros quedarían vacíos.';

  @override
  String get connKeepPage => 'Mantener la página de Zigbee2MQTT';

  @override
  String get connSaveAnyway => 'Guardar de todos modos';

  @override
  String get connChecking => 'Comprobando el broker…';

  @override
  String get setupManualEntry => 'Introducir datos manualmente';

  @override
  String get setupScanningTitle => 'Buscando una conexión…';

  @override
  String get setupScanningHint =>
      'Mantén este dispositivo en la misma red local que tu host de Zigbee2MQTT.';

  @override
  String get setupCandidateFound => 'Posible conexión encontrada';

  @override
  String get setupNoCandidatesTitle => 'No se encontró ninguna conexión';

  @override
  String get setupNoCandidatesBody => '¿Dónde se ejecuta Zigbee2MQTT?';

  @override
  String get setupGuideHa =>
      'Home Assistant: comprueba que las aplicaciones Mosquitto broker y Zigbee2MQTT están instaladas y en marcha (Configuración › Aplicaciones).';

  @override
  String get setupGuidePi =>
      'Raspberry Pi / Linux: comprueba que tu broker (p. ej. Mosquitto) y el servicio Zigbee2MQTT estén en ejecución y que el puerto 1883 sea accesible.';

  @override
  String get setupGuideSmlight =>
      'SMLIGHT / SMHUB: abre la interfaz web, ve a Settings > MQTT, activa Allow External para que el móvil llegue al bróker y comprueba que Zigbee2MQTT está en marcha.';

  @override
  String get setupTryAgain => 'Reintentar';

  @override
  String get reminderButton => 'Recuérdamelo mañana';

  @override
  String get reminderSet => 'Te lo recordaremos mañana, en este teléfono.';

  @override
  String get reminderNoPermission =>
      'Las notificaciones de ZigDash están desactivadas, así que no habrá recordatorio. Puedes activarlas en los ajustes de Android.';

  @override
  String get reminderChannel => 'Recordatorio de configuración';

  @override
  String get reminderTitle => 'Termina de configurar ZigDash';

  @override
  String get reminderBody =>
      '¿En casa con tu Wi-Fi? Toca para volver a intentarlo: tarda un minuto.';

  @override
  String get setupWelcomeNoZ2m => '¿Aún no tienes Zigbee2MQTT?';

  @override
  String get setupWelcomeDemo => 'Prueba la casa de demostración';

  @override
  String get setupWelcomeHubs => 'Qué hub elegir';

  @override
  String get haConnectTitle => 'Conectar a través de Home Assistant';

  @override
  String get haConnectIntro =>
      'Inicia sesión una vez con Home Assistant y ZigDash habla con Zigbee2MQTT a través de él: en casa o fuera, sin ajustes de bróker.';

  @override
  String get haNoneTitle =>
      'ZigDash no encontró Home Assistant desde este teléfono';

  @override
  String get haNoneOffWifi =>
      'Este teléfono no está en Wi-Fi. Conéctate al Wi-Fi de casa y toca Buscar de nuevo, o usa la dirección con la que abres Home Assistant desde fuera.';

  @override
  String get haNoneOnWifi =>
      'Puede estar en otra red, o lo abres desde fuera (Nabu Casa, DuckDNS, tu propio dominio).';

  @override
  String get haNoneGetAddress => 'Consigue su dirección desde Home Assistant:';

  @override
  String get haNoneOpenApp => 'Abrir la app de Home Assistant';

  @override
  String get haNoneAppStep1 => 'En la app, abre Ajustes › Companion app.';

  @override
  String get haNoneAppStep2Share =>
      'Toca tu servidor, luego el icono de compartir arriba, y elige ZigDash.';

  @override
  String get haNoneAppStep2Copy =>
      'Toca tu servidor, luego el icono de compartir arriba, y Copiar enlace. Vuelve y toca Pegar.';

  @override
  String get haNoneBrowserShare =>
      'Abre Home Assistant en el navegador que usas para ello y luego Compartir › ZigDash.';

  @override
  String get haNoneBrowserCopy =>
      'Abre Home Assistant en el navegador que usas para ello, copia la dirección de la barra de direcciones, vuelve y toca Pegar.';

  @override
  String get haNoneTypeLabel => 'O escribe la dirección';

  @override
  String get haNoneLookAgain => 'Buscar de nuevo';

  @override
  String get haNoneAssistant => '¿No estás seguro? Pregunta al asistente';

  @override
  String get haConnectAddressHelp =>
      'La dirección con la que abres Home Assistant: 192.168.1.20:8123, o una dirección remota como la de Nabu Casa o Cloudflare';

  @override
  String get haConnectSignInHelp =>
      'El inicio de sesión de Home Assistant se abre en tu navegador. ZigDash nunca ve tu contraseña.';

  @override
  String get haConnectKeeps =>
      'ZigDash guarda este inicio de sesión en tu teléfono y actúa como tú en Home Assistant, solo para MQTT. Puedes terminarlo cuando quieras en Home Assistant, en Perfil › Seguridad.';

  @override
  String get haConnectTokenHelp =>
      'En Home Assistant, abre tu perfil y luego Seguridad › Tokens de acceso de larga duración › Crear token. Cópialo y pégalo aquí. ZigDash lo guarda en este teléfono para conectarse; bórralo en Home Assistant cuando quieras terminar.';

  @override
  String get haConnectWithToken => 'Conectar con token';

  @override
  String get haConnectChecking => 'Comprobando Home Assistant…';

  @override
  String get setupStillChecking =>
      'Seguimos comprobando. Puede tardar hasta 30 segundos.';

  @override
  String get aiHelpTitle => '¿Atascado? Pregunta a tu asistente de IA';

  @override
  String get aiHelpBody =>
      'ZigDash resume lo que encontró para ChatGPT, Claude, Gemini o cualquier app de IA, sin contraseñas ni direcciones. Lo ves antes de compartirlo.';

  @override
  String get aiHelpButton => 'Preguntar a una IA';

  @override
  String get aiHelpPreviewTitle => 'Lo que se compartirá';

  @override
  String get aiHelpShare => 'Compartir con una app de IA';

  @override
  String get aiHelpCopied => 'Copiado. Pégalo en cualquier chat de IA.';

  @override
  String get haConnectWhereAddress =>
      '¿No sabes cuál es? En la app de Home Assistant, abre Ajustes › Companion app y toca tu servidor: ahí está la dirección. En un ordenador, es la que muestra el navegador con Home Assistant abierto.';

  @override
  String get haFindLooking => 'Buscando Home Assistant en esta red…';

  @override
  String get haFindSeveral =>
      'Se encontró más de un Home Assistant. Toca el que quieras usar:';

  @override
  String get haFindNone =>
      'Este teléfono no ve Home Assistant en esta Wi-Fi. Usa la dirección que abre tu app de Home Assistant: a menudo una remota, como https://abcd1234.ui.nabu.casa o https://micasa.duckdns.org.';

  @override
  String get haPaste => 'Pegar';

  @override
  String get haPasteNothing =>
      'No hay ninguna dirección en lo que has copiado.';

  @override
  String get haSharedNote =>
      'Esta es la dirección que has compartido. Inicia sesión para conectar.';

  @override
  String get haShareNothing =>
      'Eso no contenía ninguna dirección. En la app de Home Assistant, abre Ajustes › Companion app, toca tu servidor y luego el icono de compartir de arriba.';

  @override
  String get haLinkNote =>
      'Esta es la dirección de tu enlace. Inicia sesión para conectar.';

  @override
  String get haLinkReferrerNote =>
      'Esta es la dirección del enlace que abriste antes de instalar ZigDash. Inicia sesión para conectar.';

  @override
  String get haLinkNothing =>
      'Ese enlace no contenía una dirección de Home Assistant. Crea uno nuevo en zigdash.app/connect.';

  @override
  String get haNoneComputer => 'Usar un ordenador';

  @override
  String get haComputerTitle => 'Usar un ordenador';

  @override
  String get haComputerBody =>
      'En un ordenador con Home Assistant abierto, ve a esta página y pega allí la dirección de Home Assistant. Después escanea el código con la cámara de este teléfono.';

  @override
  String get haComputerCopy => 'Copiar enlace';

  @override
  String get setupLinkPending =>
      'Tu enlace trajo una dirección de Home Assistant. Toca Home Assistant para usarla.';

  @override
  String get setupLinkPendingNothing =>
      'Tu enlace no contenía una dirección de Home Assistant. Crea uno nuevo en zigdash.app/connect.';

  @override
  String get haHandoverShare =>
      'Lo más rápido: en la app de Home Assistant, abre Ajustes › Companion app, toca tu servidor, luego el icono de compartir de arriba, y elige ZigDash. Desde un navegador, comparte la página con ZigDash.';

  @override
  String get haHandoverCopy =>
      'Lo más rápido: en la app de Home Assistant, abre Ajustes › Companion app, toca tu servidor, luego el icono de compartir de arriba y Copiar enlace. Vuelve y toca Pegar.';

  @override
  String haConnectOtherNetwork(String network) {
    return 'Esa dirección está en una red distinta a la de este teléfono, que está en $network. Usa la dirección que abre tu app de Home Assistant, a menudo una remota, o conecta el teléfono a la red de Home Assistant.';
  }

  @override
  String get haConnectLocalNameUnreachable =>
      'Este teléfono no encontró ese nombre: Android a menudo no abre los nombres .local. Escribe la dirección IP de Home Assistant (como 192.168.1.20:8123) o su dirección remota.';

  @override
  String get haConnectRemoteUnreachable =>
      'Nada respondió en esa dirección remota. Ábrela en el navegador de este teléfono para comprobar que funciona y cópiala tal como la muestra tu app de Home Assistant.';

  @override
  String get setupNoWifiHa => '¿Usas Home Assistant? Inicia sesión';

  @override
  String get haConnectNotAdmin =>
      'Tu usuario de Home Assistant no es administrador. ZigDash necesita uno para el MQTT de Home Assistant. Inicia sesión como administrador o pega un token creado por un administrador.';

  @override
  String get haConnectNoMqtt =>
      'Este Home Assistant no tiene integración MQTT. Zigbee2MQTT también la necesita: en Home Assistant, añade la aplicación Mosquitto broker (Configuración › Aplicaciones) y la integración MQTT, y vuelve a intentarlo.';

  @override
  String haConnectZhaFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos',
      one: '1 dispositivo',
    );
    return 'Tu Zigbee funciona en ZHA, el Zigbee propio de Home Assistant ($_temp0). ZigDash funciona con Zigbee2MQTT, así que no puede mostrarlos. Pasar a Zigbee2MQTT significa volver a emparejar tus dispositivos; la guía muestra dos formas.';
  }

  @override
  String get haConnectZhaMove => 'Pasar de ZHA';

  @override
  String get haConnectNoMqttNoApps =>
      'Este Home Assistant no tiene integración MQTT ni aplicaciones (funciona como contenedor), así que Mosquitto y Zigbee2MQTT funcionan como contenedores propios a su lado. Si ya funcionan, conecta ZigDash directamente a Mosquitto. O añade la integración MQTT en Home Assistant y vuelve a intentarlo.';

  @override
  String get haConnectNoAppsGuide => 'Cómo conectar';

  @override
  String get zhaMoveBody =>
      'ZigDash funciona con Zigbee2MQTT. Pasarse significa volver a emparejar tus dispositivos. Home Assistant puede seguir usándolos cuando añadas su integración MQTT.';

  @override
  String get zhaMoveWaySecond =>
      'Segundo adaptador: habitación por habitación, ZHA sigue funcionando';

  @override
  String get zhaMoveWaySame => 'Mismo adaptador: gratis, todo de una vez';

  @override
  String get zhaMoveReadSteps => 'Leer los pasos';

  @override
  String get zhaMoveImMoving => 'Me paso';

  @override
  String get zhaMoveNotNow => 'Ahora no';

  @override
  String get zhaMovingNoted =>
      'Anotado. Cuando Zigbee2MQTT funcione, abre la configuración: ZigDash lo encuentra y te ofrece tus nombres y habitaciones de Home Assistant.';

  @override
  String get setupMovingTitle => 'Conectar con tu nuevo Zigbee2MQTT';

  @override
  String get setupMovingBody =>
      '¿Te pasas desde ZHA? Cuando Zigbee2MQTT funcione, ZigDash lo busca en tu red.';

  @override
  String get haConnectSignInFailed =>
      'El inicio de sesión no se completó. Inténtalo de nuevo o usa un token de larga duración.';

  @override
  String get setupHaShortcut =>
      '¿Zigbee2MQTT funciona en Home Assistant? Olvídate del broker y su usuario: inicia sesión con tu cuenta de administrador de Home Assistant. Funciona desde cualquier red.';

  @override
  String get haConnectButton => 'Conectar a través de Home Assistant';

  @override
  String get haConnectManualLink =>
      '¿Usas Home Assistant? Conéctate a través de él';

  @override
  String get haConnectEmptyNote =>
      '¿Este teléfono no alcanza el broker? Home Assistant puede llevar la conexión por ti.';

  @override
  String get haHomeConnected => 'Conectado a través de Home Assistant';

  @override
  String get haHomeChange =>
      'Si el inicio de sesión deja de funcionar, en un teléfono nuevo o tras quitar el token en Home Assistant, vuelve a iniciar sesión aquí. También puedes terminarlo en Home Assistant, en Perfil › Seguridad.';

  @override
  String get haHomeSignInAgain => 'Iniciar sesión de nuevo';

  @override
  String get haHomeRemote => 'Dirección remota de Home Assistant (opcional)';

  @override
  String get setupAuthTitle => 'Este broker requiere inicio de sesión';

  @override
  String setupAuthBody(Object host) {
    return 'Introduce el usuario y la contraseña de MQTT para $host.';
  }

  @override
  String get setupAuthRejectedBody =>
      'El usuario o la contraseña fueron rechazados. Compruébalos e inténtalo de nuevo.';

  @override
  String get setupAuthRejectedZ2m =>
      'Zigbee2MQTT ya inicia sesión en este broker: su página web muestra el usuario en Ajustes › MQTT. Usa ese usuario y su contraseña.';

  @override
  String get setupAuthWhich =>
      'Es el acceso MQTT, no la contraseña de la página web de tu hub.';

  @override
  String get setupAuthHintHa =>
      'Home Assistant: usa un usuario de Home Assistant. La mayoría crea uno solo para MQTT en Configuración › Personas › Usuarios, y la aplicación Mosquitto broker lo acepta.';

  @override
  String get setupAuthHintPi =>
      'Raspberry Pi o Docker: el usuario y la contraseña del archivo de contraseñas de Mosquitto, los mismos que en configuration.yaml de Zigbee2MQTT bajo mqtt.';

  @override
  String get setupAuthHintSmlight =>
      'SMLIGHT: el acceso que aparece en la página web del hub en Settings › MQTT. O activa ahí Allow Anonymous y guarda: así no hace falta acceso.';

  @override
  String get setupVerifyingTitle => 'Comprobando la conexión…';

  @override
  String get setupReviewTitle => 'Tus dispositivos';

  @override
  String setupReviewSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos encontrados.',
      one: '1 dispositivo encontrado.',
    );
    return '$_temp0 Elige qué va en tu primer panel.';
  }

  @override
  String get setupReviewLastStep =>
      'Último paso: marca los dispositivos que quieras y toca Crear panel abajo.';

  @override
  String get setupLeaveTitle => '¿Crear tu panel?';

  @override
  String get setupLeaveBody =>
      'Tus dispositivos ya están encontrados. Crea el panel ahora o empieza de nuevo y pierde esta lista.';

  @override
  String get setupStartOver => 'Empezar de nuevo';

  @override
  String setupCreateWithCount(Object count) {
    return 'Crear panel con $count';
  }

  @override
  String get setupReviewNoneSelected =>
      'Aún no hay nada marcado. Marca los dispositivos que quieras en el panel, o créalo vacío y añade mosaicos más tarde.';

  @override
  String get setupCreateEmpty => 'Crear un panel vacío';

  @override
  String get setupGroupOther => 'Otros dispositivos';

  @override
  String get setupGroupUnsupported => 'Dispositivos no compatibles';

  @override
  String get setupCreatingTitle => 'Creando tu panel…';

  @override
  String get setupReadyTitle => 'Tu panel está listo';

  @override
  String setupReadyBody(Object count) {
    return '$count controles creados.';
  }

  @override
  String get setupOpenDashboard => 'Abrir panel';

  @override
  String get setupErrUnreachableTitle => 'No se puede alcanzar esta dirección';

  @override
  String get setupErrUnreachableBody =>
      'Este dispositivo y el host de Zigbee2MQTT no pueden comunicarse. Comprueba que ambos estén en la misma red local.';

  @override
  String get setupErrUnreachableAction => 'Reintentar';

  @override
  String get setupErrPortClosedTitle => 'Nada responde en este puerto';

  @override
  String get setupErrPortClosedBody =>
      'El host es accesible, pero ningún broker MQTT respondió. Comprueba que el broker esté en ejecución y que el puerto sea correcto.';

  @override
  String get setupErrPortClosedAction => 'Reintentar';

  @override
  String get setupErrAuthRequiredTitle => 'Inicio de sesión requerido';

  @override
  String get setupErrAuthRequiredBody =>
      'Este broker requiere un usuario y una contraseña.';

  @override
  String get setupErrAuthRequiredAction => 'Introducir inicio de sesión';

  @override
  String get setupErrAuthRejectedTitle => 'Inicio de sesión rechazado';

  @override
  String get setupErrAuthRejectedBody =>
      'El broker rechazó estas credenciales.';

  @override
  String get setupErrAuthRejectedAction => 'Reintentar';

  @override
  String get setupErrNotZ2mTitle => 'Aquí no hay Zigbee2MQTT';

  @override
  String get setupErrNotZ2mBody =>
      'Un broker MQTT responde aquí, pero no se encontraron topics de Zigbee2MQTT. Puede ser un broker diferente.';

  @override
  String get setupErrNotZ2mAction => 'Elegir otro';

  @override
  String get setupErrNoDevicesBody =>
      'Zigbee2MQTT está en marcha y aún no tiene dispositivos. Empareja el primero aquí.';

  @override
  String get setupErrNoDevicesAction => 'Comprobar de nuevo';

  @override
  String get setupErrZ2mStoppedTitle => 'Zigbee2MQTT está detenido';

  @override
  String get setupErrZ2mStoppedBody =>
      'Tu broker MQTT responde, pero Zigbee2MQTT no está en marcha. Inicia Zigbee2MQTT y vuelve a intentarlo.';

  @override
  String get setupErrListMissingTitle =>
      'Zigbee2MQTT no envió su lista de dispositivos';

  @override
  String get setupErrListMissingBody =>
      'Zigbee2MQTT responde, pero su lista de dispositivos no llegó. Suele pasar tras reiniciar el broker MQTT: antes de la 2.14.2, Zigbee2MQTT solo vuelve a enviar la lista cuando se reinicia. Reinicia Zigbee2MQTT (o actualízalo) y vuelve a intentarlo.';

  @override
  String get setupErrListMissingAction => 'Reintentar';

  @override
  String get setupErrHaNoZ2mTitle =>
      'No hay Zigbee2MQTT en este Home Assistant';

  @override
  String get setupErrHaNoZ2mBody =>
      'Has iniciado sesión en Home Assistant, pero Zigbee2MQTT no está enviando nada por su MQTT. Si tus dispositivos Zigbee están en ZHA (el Zigbee integrado de Home Assistant), ZigDash no puede verlos: funciona con Zigbee2MQTT. Si usas la aplicación Zigbee2MQTT, ábrela en Configuración › Aplicaciones, comprueba que está iniciada y vuelve a intentarlo.';

  @override
  String get setupErrHaNoZ2mAction => 'Reintentar';

  @override
  String get setupErrScanFailedTitle => 'Sin red local';

  @override
  String get setupErrScanFailedBody =>
      'No se pudo determinar la red local de este dispositivo. Conéctate al Wi-Fi e inténtalo de nuevo.';

  @override
  String get setupErrScanFailedAction => 'Reintentar';

  @override
  String get setupNoWifiTitle => 'Tu teléfono no está en Wi-Fi';

  @override
  String get setupNoWifiMobileData =>
      'Está usando datos móviles, así que no ve los dispositivos de casa. Activa el Wi-Fi y conéctate a la red de casa: la configuración se reinicia sola.';

  @override
  String get setupNoWifiOffline =>
      'Tu teléfono no tiene conexión de red. Activa el Wi-Fi y conéctate a la red de casa: la configuración se reinicia sola.';

  @override
  String get setupNoWifiUnknown =>
      'ZigDash no encuentra la dirección Wi-Fi de tu teléfono. Comprueba que el Wi-Fi esté activado y conectado a la red de casa: la configuración se reinicia sola. ¿Con VPN o fuera de casa? Introduce los datos manualmente.';

  @override
  String get setupOpenWifiSettings => 'Abrir ajustes de Wi-Fi';

  @override
  String get setupWaitingForWifi => 'Esperando Wi-Fi…';

  @override
  String get setupErrSaveFailedTitle => 'No se pudo guardar';

  @override
  String get setupErrSaveFailedBody =>
      'Error al guardar tu instalación. Nada se guardó a medias — puedes reintentarlo con seguridad.';

  @override
  String get setupErrSaveFailedAction => 'Reintentar';

  @override
  String get setupErrUnknownTitle => 'Algo salió mal';

  @override
  String get setupErrUnknownBody => 'Ocurrió un error inesperado.';

  @override
  String get setupErrUnknownAction => 'Reintentar';

  @override
  String get setupErrLoginNoAnswerTitle =>
      'El broker no respondió al inicio de sesión';

  @override
  String get setupErrLoginNoAnswerBody =>
      'Se encontró tu broker, pero no respondió a tiempo al usuario y la contraseña. La aplicación Mosquitto broker de Home Assistant comprueba los inicios de sesión con Home Assistant, lo que puede tardar unos segundos en una Raspberry Pi. Vuelve a intentarlo y comprueba que este usuario existe en Home Assistant. En un hub SMLIGHT, activa en su lugar Allow Anonymous en Settings › MQTT y no hará falta acceso.';

  @override
  String get setupErrLoginNoAnswerAction => 'Reintentar';

  @override
  String get setupErrTlsUntrustedTitle =>
      'Tu móvil no confía en el certificado de este broker';

  @override
  String get setupErrTlsFailedTitle => 'La conexión cifrada falló';

  @override
  String get setupErrTlsAction => 'Editar configuración';

  @override
  String get setupNoZ2mTitle =>
      'Tu bróker funciona, pero Zigbee2MQTT no publica aquí';

  @override
  String setupNoZ2mBody(String base) {
    return 'Escuchamos en $base/bridge y no llegó nada.';
  }

  @override
  String get setupBaseTopicQuestion => '¿Usas otro tema base?';

  @override
  String get setupGuidesTitle => 'Configurar Zigbee2MQTT';

  @override
  String get setupTryDemoMeanwhile => 'Prueba la demo mientras tanto';

  @override
  String get setupPlatformQuestion =>
      'Mientras buscamos: ¿dónde se ejecuta Zigbee2MQTT?';

  @override
  String get setupPlatformQuestionDone => '¿Dónde se ejecuta Zigbee2MQTT?';

  @override
  String get setupScanDoneTitle => 'Elige una conexión';

  @override
  String get setupScanDoneHint =>
      'Respondió más de un broker. Elige el que usa Zigbee2MQTT.';

  @override
  String get setupPlatformHa => 'Home Assistant';

  @override
  String get setupPlatformSmlight => 'SMHUB';

  @override
  String get setupPlatformPi => 'Raspberry Pi o Docker';

  @override
  String get setupPlatformZha => 'ZHA, sin Zigbee2MQTT';

  @override
  String get setupZhaNote =>
      'ZigDash muestra dispositivos de Zigbee2MQTT, así que no ve los dispositivos de ZHA, el Zigbee propio de Home Assistant. Puedes probar la casa de demostración para ver cómo funciona ZigDash.';

  @override
  String get setupPlatformNotSure => 'No lo sé';

  @override
  String setupScanProgress(int checked, int total) {
    return '$checked de $total direcciones comprobadas';
  }

  @override
  String get setupScanHintHa => 'Buscando Home Assistant y su broker MQTT…';

  @override
  String get setupScanHintSmlight => 'Buscando tu SMHUB…';

  @override
  String get setupScanHintPi => 'Buscando un broker MQTT en tu red…';

  @override
  String setupHubSeenHa(String host) {
    return 'Home Assistant encontrado en $host';
  }

  @override
  String setupHubSeenZ2m(String host) {
    return 'Zigbee2MQTT encontrado en $host';
  }

  @override
  String setupHubSeenSmlight(String host) {
    return 'Tu hub SMLIGHT encontrado en $host';
  }

  @override
  String get setupHubSeenHint => 'Seguimos buscando su broker MQTT…';

  @override
  String get setupNoBrokerHaTitle =>
      'Home Assistant encontrado, pero sin broker MQTT';

  @override
  String setupNoBrokerHaBody(String host) {
    return 'Home Assistant está en $host, pero nada responde en el puerto MQTT 1883. En Home Assistant, abre Configuración › Aplicaciones, instala e inicia la aplicación Mosquitto broker y vuelve a intentarlo.';
  }

  @override
  String get setupNoBrokerHaZha =>
      '¿Usas el Zigbee propio de Home Assistant (ZHA) en lugar de Zigbee2MQTT? ZigDash solo funciona con Zigbee2MQTT, así que no ve los dispositivos de ZHA. La demo muestra lo que tendrías.';

  @override
  String get setupNoBrokerHaDocker =>
      '¿No hay Aplicaciones en la Configuración de tu Home Assistant? Entonces funciona en Docker (Home Assistant Container), que no tiene aplicaciones: Mosquitto funciona en su propio contenedor. Escribe abajo la dirección del equipo donde funciona.';

  @override
  String get setupVpnHint =>
      'Hay una VPN activa, y puede ocultar tu red de casa a la búsqueda. Si estás en casa, desactiva la VPN y pulsa Reintentar. O déjala activa y permite el acceso a la red local (LAN) en los ajustes de la app de VPN.';

  @override
  String get setupNoBrokerZ2mTitle =>
      'Zigbee2MQTT encontrado, pero su broker no es accesible';

  @override
  String setupNoBrokerZ2mBody(String host) {
    return 'Zigbee2MQTT está en $host, pero su broker MQTT no acepta conexiones desde tu teléfono. Mosquitto 2 solo escucha en el propio hub hasta que su configuración tenga \'listener 1883\' y \'allow_anonymous true\' (o un usuario). Reinícialo y vuelve a intentarlo.';
  }

  @override
  String get setupNoBrokerSmlightTitle =>
      'Hub SMLIGHT encontrado, pero MQTT está apagado';

  @override
  String setupNoBrokerSmlightBody(String host) {
    return 'Tu hub está en $host, pero su broker MQTT no es accesible. En la interfaz web del hub, abre Settings › MQTT, activa Allow External y comprueba que Zigbee2MQTT está en marcha. Luego vuelve a intentarlo.';
  }

  @override
  String get setupZ2mAsking =>
      'Preguntando a Zigbee2MQTT dónde está su broker…';

  @override
  String get setupZ2mLocalOnlyTitle =>
      'Tu broker solo acepta conexiones desde su propio equipo';

  @override
  String setupZ2mLocalOnlyBody(String server) {
    return 'Zigbee2MQTT usa $server, y desde tu móvil no responde nada ahí. Mosquitto 2 lo hace así por defecto. Añade estas dos líneas a mosquitto.conf, reinicia Mosquitto y vuelve a intentarlo:';
  }

  @override
  String get setupZ2mLocalOnlyNote =>
      '¿Prefieres usuario y contraseña en lugar de acceso abierto? Usa un password_file en vez de allow_anonymous.';

  @override
  String get setupZ2mNameOnlyTitle =>
      'Zigbee2MQTT llega a su broker por un nombre que tu teléfono no puede usar';

  @override
  String setupZ2mNameOnlyBody(String server, String name, int port) {
    return 'Zigbee2MQTT usa $server. \"$name\" es un nombre que solo conoce la máquina de Zigbee2MQTT, un servicio de Docker o un nombre de host. Escribe en su lugar la dirección IP de la máquina del broker con el puerto $port. Si el broker corre en un contenedor, su puerto también debe estar publicado en la máquina (ports: \"$port:$port\").';
  }

  @override
  String get setupZ2mTokenRequired =>
      'La página web de Zigbee2MQTT está protegida con un token, así que la app no pudo leer dónde está su broker. Escribe la dirección del broker que aparece en Zigbee2MQTT › Settings › MQTT.';

  @override
  String setupZ2mUnreachable(String server) {
    return 'Zigbee2MQTT usa el broker en $server, pero no respondió desde tu móvil. Comprueba que el broker esté en marcha y que tu móvil esté en la misma red.';
  }

  @override
  String setupConnectTo(String host) {
    return 'Conectar a $host';
  }

  @override
  String get setupNotFoundHa =>
      'No se encontró Home Assistant en esta red. Comprueba que tu teléfono esté en la misma Wi-Fi que Home Assistant (no una red de invitados) y vuelve a intentarlo. Si conoces su dirección, introdúcela abajo.';

  @override
  String get setupNotFoundSmlight =>
      'No se encontró ningún hub SMLIGHT en esta red. Comprueba que el hub esté encendido y tu teléfono en la misma Wi-Fi, y vuelve a intentarlo. Si conoces su dirección, introdúcela abajo.';

  @override
  String get setupNotFoundPi =>
      'No se encontró ningún broker MQTT en esta red. Comprueba que Mosquitto está en marcha y escucha en la red (puerto 1883) y que tu teléfono está en la misma Wi-Fi. Luego vuelve a intentarlo.';

  @override
  String get setupAddressQuestionHa => '¿Dónde abres Home Assistant?';

  @override
  String get setupAddressQuestionSmlight =>
      '¿Cuál es la dirección de tu hub SMLIGHT?';

  @override
  String get setupAddressWhereSmlight =>
      'Abre la página web de tu hub: smhub.local, o smhub.local:3000 en los primeros hubs. En el Dashboard, el recuadro Network muestra la dirección junto a IPv4. Escríbela aquí. Si la página no se abre, la app de tu router muestra el hub como SMHUB, con su IP.';

  @override
  String get setupAddressSlzbSmlight =>
      'Un SLZB-06, MR o UltimaX es solo la radio Zigbee y no tiene broker. Escribe en su lugar la dirección del ordenador que ejecuta Zigbee2MQTT y Mosquitto.';

  @override
  String get setupAddressQuestionPi =>
      '¿Cuál es la dirección de la máquina donde corre Mosquitto?';

  @override
  String get setupAddressQuestionAny =>
      '¿Cuál es la dirección de tu hub, o de la máquina donde corre Zigbee2MQTT?';

  @override
  String get setupAddressHint =>
      'Una dirección como 192.168.1.20, un nombre o el enlace de tu navegador';

  @override
  String get setupAddressCheck => 'Comprobar esta dirección';

  @override
  String setupAddressNothing(String host) {
    return 'Nada respondió en $host. Comprueba la dirección y que tu teléfono esté en la misma Wi-Fi.';
  }

  @override
  String setupAddressNotResolved(String host) {
    return 'No se pudo resolver $host. Los nombres acabados en .local suelen fallar en Android; prueba con la dirección IP. Home Assistant la muestra en Ajustes › Sistema › Red.';
  }

  @override
  String setupAddressNotResolvedHa(String host, String button) {
    return 'No se encuentra $host desde este teléfono; Android a menudo no puede resolver los nombres .local. Toca $button arriba y usa la dirección con la que abres Home Assistant en el navegador, o escribe aquí su dirección IP. Home Assistant la muestra en Ajustes › Sistema › Red.';
  }

  @override
  String setupAddressNotLocal(String host) {
    return '$host no está en tu red doméstica. Usa la dirección que funciona en tu Wi-Fi, no un enlace remoto como Nabu Casa o DuckDNS.';
  }

  @override
  String get setupAddressInvalid => 'Introduce primero una dirección.';

  @override
  String get setupChoicesTitle => '¿Cuál de estas encaja contigo?';

  @override
  String get setupChoiceNoHub => 'Aún no tengo un hub';

  @override
  String get setupChoiceNoHubSub =>
      'Ver los hubs pequeños que ejecutan Zigbee2MQTT';

  @override
  String get setupChoiceHa => 'Uso Home Assistant';

  @override
  String get setupChoiceHaSub => 'Buscarlo en homeassistant.local';

  @override
  String get setupChoiceHaNote =>
      'ZigDash se conecta al broker MQTT de Home Assistant, la aplicación Mosquitto broker en Configuración › Aplicaciones, y Zigbee2MQTT también tiene que usarlo. Si no se encuentra homeassistant.local, escribe abajo la dirección IP de Home Assistant. Está en Configuración › Sistema › Red.';

  @override
  String get setupChoiceOther => 'Mi hub está en otra red';

  @override
  String get setupChoiceOtherSub =>
      'Una Wi-Fi de invitados o un segundo router';

  @override
  String get setupChoiceOtherNote =>
      'Tu teléfono tiene que poder llegar a tu hub. Una Wi-Fi de invitados, o un segundo router con su propia Wi-Fi, los separa. Conéctate a la Wi-Fi en la que está tu hub y toca Reintentar. O introduce abajo la dirección IP del hub, o prueba uno de estos nombres habituales:';

  @override
  String guidedHostYourPhone(String ip, String prefix) {
    return 'Tu teléfono es $ip, así que el hub suele empezar por $prefix.';
  }

  @override
  String get guidedHostHa =>
      '¿Usas Home Assistant? El host es la dirección con la que abres Home Assistant, puerto 1883.';

  @override
  String get demoBannerText => 'Estás en modo demo';

  @override
  String get demoBannerAction => 'Conecta tu hogar';

  @override
  String get deviceOn => 'Encendido';

  @override
  String get deviceOff => 'Apagado';

  @override
  String get deviceOpen => 'Abierto';

  @override
  String get deviceClosed => 'Cerrado';

  @override
  String get deviceMotion => 'Movimiento';

  @override
  String get deviceClear => 'Sin novedad';

  @override
  String get deviceLeakDetected => 'Fuga detectada';

  @override
  String get deviceSmokeDetected => 'Humo detectado';

  @override
  String get deviceGasDetected => 'Gas detectado';

  @override
  String get deviceWaiting => 'Esperando el primer informe';

  @override
  String deviceEndpointsOnOff(int on, int off) {
    return '$on encendidos · $off apagados';
  }

  @override
  String get deviceBrightness => 'Brillo';

  @override
  String get deviceWhite => 'Blanco';

  @override
  String get deviceColor => 'Color';

  @override
  String get deviceHue => 'Tono';

  @override
  String get devicePosition => 'Posición';

  @override
  String get deviceControls => 'Controles';

  @override
  String deviceBattery(int percent) {
    return 'Batería $percent %';
  }

  @override
  String get deviceToggle => 'Encender o apagar';

  @override
  String get deviceMore => 'Más';

  @override
  String get sectionLights => 'Luces';

  @override
  String get sectionSwitchesCovers => 'Interruptores y persianas';

  @override
  String get sectionSensors => 'Sensores';

  @override
  String get sectionOther => 'Otros';

  @override
  String get homeFirstName => 'Mi casa';

  @override
  String homeNumberedName(int number) {
    return 'Casa $number';
  }

  @override
  String get dashAddTile => 'Añadir mosaico';

  @override
  String get addTileSearch => 'Buscar dispositivos';

  @override
  String get addTileNotOnDashboard => 'En ningún panel';

  @override
  String get addTileAllDevices => 'Todos los dispositivos';

  @override
  String get addTileReading => 'Lectura';

  @override
  String get addTileReadingSubtitle => 'Un valor de un dispositivo o topic';

  @override
  String get readingShowAs => 'Mostrar como';

  @override
  String get readingStyleValue => 'Valor';

  @override
  String get readingStyleGauge => 'Indicador';

  @override
  String get gaugeBands => 'Franjas de color';

  @override
  String get gaugeBandsHelper =>
      'Hasta tres. La franja en la que está el valor colorea el arco.';

  @override
  String get gaugeBandFrom => 'Desde';

  @override
  String get gaugeBandTo => 'Hasta';

  @override
  String get gaugeBandAdd => 'Añadir franja';

  @override
  String get gaugeBandRemove => 'Quitar franja';

  @override
  String get gaugeToneNormal => 'Normal';

  @override
  String get gaugeToneGood => 'Bueno';

  @override
  String get gaugeToneAttention => 'Atención';

  @override
  String get addTileCustom => 'Mosaico MQTT personalizado';

  @override
  String get addTileCustomSubtitle =>
      'Cualquier tipo de mosaico, configurado por topic';

  @override
  String get addTileNoDevices =>
      'No hay dispositivos. Conéctate a tu broker o empareja un dispositivo en Zigbee2MQTT.';

  @override
  String get addTileAdd => 'Añadir';

  @override
  String get addTileName => 'Nombre';

  @override
  String addTileNameHint(String model) {
    return 'p. ej. $model';
  }

  @override
  String get addTileSection => 'Sección';

  @override
  String get addTileNoSection => 'Sin sección';

  @override
  String get addTileSize => 'Tamaño';

  @override
  String get deviceClassColorLight => 'Luz de color';

  @override
  String get deviceClassLight => 'Luz';

  @override
  String get deviceClassSwitch => 'Interruptor o enchufe';

  @override
  String get deviceClassCover => 'Persiana';

  @override
  String get deviceClassLeak => 'Fuga o humo';

  @override
  String get deviceClassContact => 'Contacto';

  @override
  String get deviceClassMotion => 'Movimiento';

  @override
  String get deviceClassClimate => 'Sensor de clima';

  @override
  String get deviceClassGeneric => 'Dispositivo';

  @override
  String get deviceNotResponding => 'No responde';

  @override
  String get homeAdd => 'Añadir una casa';

  @override
  String get homeManage => 'Gestionar casas';

  @override
  String get homeSwitch => 'Cambiar de casa';

  @override
  String get navDevices => 'Dispositivos';

  @override
  String get navScenes => 'Escenas';

  @override
  String get devicesNewDot => 'Dispositivos nuevos';

  @override
  String get editEditing => 'Editando';

  @override
  String get editDashboard => 'Panel';

  @override
  String get editDone => 'Listo';

  @override
  String get editAddSection => 'Añadir sección';

  @override
  String get editSectionName => 'Nombre de la sección';

  @override
  String get editRenameSection => 'Renombrar sección';

  @override
  String get editDeleteSection => 'Eliminar sección';

  @override
  String get editDeleteSectionBody => '¿Qué pasa con sus mosaicos?';

  @override
  String get editKeepTiles => 'Conservar mosaicos, quitar sección';

  @override
  String get editDeleteTiles => 'Eliminar también los mosaicos';

  @override
  String get editMoveToSection => 'Mover a sección';

  @override
  String get editEditTile => 'Editar mosaico';

  @override
  String get editRemove => 'Quitar del panel';

  @override
  String get editRemoved => 'Mosaico quitado';

  @override
  String get editUndo => 'Deshacer';

  @override
  String get editReplaceWithDevice => 'Sustituir por mosaico de dispositivo';

  @override
  String get editMoveEarlier => 'Mover antes';

  @override
  String get editMoveLater => 'Mover después';

  @override
  String editUnassigned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos no están en ningún panel',
      one: '1 dispositivo no está en ningún panel',
    );
    return '$_temp0';
  }

  @override
  String get editTileActions => 'Opciones del mosaico';

  @override
  String get editSave => 'Guardar';

  @override
  String get editCancel => 'Cancelar';

  @override
  String get ageJustNow => 'Ahora mismo';

  @override
  String ageMinutes(int n) {
    return 'hace $n min';
  }

  @override
  String ageHours(int n) {
    return 'hace $n h';
  }

  @override
  String get statusCantReach => 'No se puede contactar con el broker';

  @override
  String get statusWhy => '¿Por qué?';

  @override
  String get statusWhyTitle => 'Tu broker no responde';

  @override
  String get statusWhyBody =>
      'ZigDash sigue intentándolo solo. Mientras tanto, los mosaicos muestran sus últimos valores conocidos, atenuados y con su antigüedad. Comprueba que el broker esté encendido y el teléfono en la misma red, o prueba la conexión en sus ajustes.';

  @override
  String get statusSettings => 'Ajustes de conexión';

  @override
  String get deviceAddToDashboard => 'Añadir a un panel';

  @override
  String get deviceDismiss => 'Descartar';

  @override
  String get devicesFilterAll => 'Todos';

  @override
  String devicesFilterAttention(int count) {
    return 'Requieren atención · $count';
  }

  @override
  String devicesFilterUnassigned(int count) {
    return 'En ningún panel · $count';
  }

  @override
  String get devicesNoMatch => 'Ningún dispositivo coincide';

  @override
  String get deviceBatteryLow => 'Batería baja';

  @override
  String get deviceLinkWeak => 'Débil';

  @override
  String get deviceUnsupported => 'No compatible con Zigbee2MQTT';

  @override
  String get deviceInterviewFailed => 'El emparejamiento no terminó';

  @override
  String get deviceNoReport => 'Sin datos todavía';

  @override
  String get devicesAvailabilityOff =>
      'La disponibilidad de Zigbee2MQTT está desactivada, así que los dispositivos desconectados aparecen como No responde.';

  @override
  String get devicesAvailabilityHow => 'Cómo activarla';

  @override
  String get devicesDotBattery => 'Batería baja';

  @override
  String get deviceDetails => 'Detalles del dispositivo';

  @override
  String get deviceGone => 'Este dispositivo ya no está en Zigbee2MQTT.';

  @override
  String get deviceControlTitle => 'Control';

  @override
  String get deviceReadingsTitle => 'Lecturas';

  @override
  String get deviceHealthTitle => 'Estado';

  @override
  String get deviceOnDashboards => 'En paneles';

  @override
  String get deviceUnsupportedBody =>
      'Zigbee2MQTT aún no es compatible con este dispositivo, así que no hay nada que controlar.';

  @override
  String get deviceAddReadingTile => 'Añadir como mosaico de lectura';

  @override
  String get deviceAddReadingTo => '¿A qué panel añadirlo?';

  @override
  String deviceAddedTo(Object dashboard) {
    return 'Añadido a $dashboard';
  }

  @override
  String get deviceLinkQuality => 'Calidad del enlace';

  @override
  String get deviceLinkGood => 'Buena';

  @override
  String get devicePowerSource => 'Alimentación';

  @override
  String get devicePowerBattery => 'Batería';

  @override
  String get devicePowerMains => 'Red eléctrica';

  @override
  String get deviceLastHeard => 'Última señal';

  @override
  String get deviceAvailability => 'Disponibilidad';

  @override
  String get deviceAvailabilityOff => 'Desactivada en Zigbee2MQTT';

  @override
  String get settingsPrivacy => 'Política de privacidad';

  @override
  String get settingsPrivacySubtitle =>
      'Sin telemetría. Todo se queda en este teléfono.';

  @override
  String get homeCurrent => 'Casa actual';

  @override
  String get homeConnection => 'Conexión';

  @override
  String get homeSwitchTo => 'Cambiar a esta casa';

  @override
  String get homeDelete => 'Eliminar casa';

  @override
  String get devicesSelect => 'Elige un dispositivo';

  @override
  String get scenesSelect => 'Elige una escena para editar';

  @override
  String get panelFormTopic => 'Topic';

  @override
  String get panelFormPickDevice => 'Elegir un dispositivo';

  @override
  String get panelFormStateTopic => 'Topic de estado';

  @override
  String get panelFormCommandTopic => 'Topic de comando';

  @override
  String get panelFormCommandTopicDerived =>
      'Se rellena a partir del topic de estado hasta que lo cambies.';

  @override
  String panelFormLinkedTo(Object device) {
    return 'Vinculado a $device';
  }

  @override
  String get panelFormOpenDevice => 'Abrir dispositivo';

  @override
  String get panelFormUnlink => 'Desvincular';

  @override
  String get panelFormValueChoices => 'Valores de este dispositivo';

  @override
  String get panelFormAdvanced => 'Avanzado';

  @override
  String get panelFormAdvancedSubtitle => 'Anular prefijo, QoS, retener';

  @override
  String get panelFormStateTopicHelper =>
      'Vacío = el propio prefijo (estado de un dispositivo Zigbee2MQTT).';

  @override
  String get dashWallDisplay => 'Pantalla de pared';

  @override
  String get analyticsSetupCheckbox =>
      'Compartir datos de uso anónimos para mejorar la configuración';

  @override
  String get analyticsWhatsShared => 'Qué se comparte';

  @override
  String get analyticsCardTitle => '¿Ayudar a mejorar ZigDash?';

  @override
  String get analyticsCardBody =>
      'Compartir datos de uso anónimos: qué pasos de configuración fallan y qué funciones se usan. Nunca tus dispositivos, topics ni tu broker.';

  @override
  String get analyticsShare => 'Compartir';

  @override
  String get analyticsNoThanks => 'No, gracias';

  @override
  String get settingsAnalytics => 'Compartir datos de uso anónimos';

  @override
  String get settingsAnalyticsSubtitle =>
      'Pasos de configuración y funciones usadas. Nunca tus dispositivos, topics ni tu broker.';

  @override
  String get settingsPrivacySubtitleOptIn =>
      'Datos de uso anónimos. Desactívalos con el interruptor de arriba.';

  @override
  String get dashDefaultName => 'Casa';

  @override
  String get dashExportSaveFile => 'Guardar archivo';

  @override
  String get dashExportSaved => 'Copia guardada';

  @override
  String get dashImportChooseFile => 'Elegir archivo';

  @override
  String get dashImportFileUnreadable => 'No se pudo leer ese archivo';

  @override
  String get getHelpTitle => 'Obtener ayuda';

  @override
  String get getHelpTryFirst => 'Prueba esto primero';

  @override
  String get getHelpPromise =>
      '¿Sigues atascado? Suelo responder en menos de 3 días, en inglés o en hebreo. Nunca te pediré tus contraseñas.';

  @override
  String get getHelpIncluded => 'Qué se incluye';

  @override
  String get getHelpContact => 'Contactar con soporte';

  @override
  String get getHelpCopy => 'Copiar datos';

  @override
  String get getHelpCopied => 'Datos copiados';

  @override
  String get getHelpLink => '¿Sigues atascado? Obtén ayuda';

  @override
  String get getHelpEmailSubject => 'ZigDash: ayuda para que funcione';

  @override
  String get getHelpEmailPrompt => '¿Qué intentabas hacer y qué pasó?';

  @override
  String get settingsHelpSupport => 'Ayuda y soporte';

  @override
  String get settingsGetHelp => 'Obtener ayuda';

  @override
  String get settingsGetHelpSubtitle =>
      '¿No consigues que funcione? Primero consejos, luego contacto';

  @override
  String get getHelpWarm => '¿No se encontró nada? Tranquilo, te ayudo';

  @override
  String get getHelpAskRunning =>
      '¿Zigbee2MQTT está funcionando ahora mismo en algún sitio de tu casa?';

  @override
  String get getHelpEmailHint => 'Tu correo, si quieres respuesta';

  @override
  String get getHelpSend => 'Enviar';

  @override
  String get getHelpSending => 'Enviando…';

  @override
  String get getHelpSent =>
      'Enviado. Suelo responder en 3 días si dejaste un correo.';

  @override
  String get getHelpSendFailed => 'No se pudo enviar. Compartir en su lugar';

  @override
  String get getHelpSendFailedNote =>
      'Inténtalo de nuevo en una hora o comparte los detalles de otra forma.';

  @override
  String get getHelpTooLarge => 'Demasiado largo para enviar. Compártelo.';

  @override
  String get getHelpRetry => 'Intentar enviar de nuevo';

  @override
  String get getHelpShare => 'Compartir detalles';

  @override
  String get haConnectLooking => 'Buscando Home Assistant…';

  @override
  String get assistantTitle => 'Asistente de ZigDash';

  @override
  String get assistantNotice =>
      'Esta respuesta viene de un servicio de IA que ve tus detalles de soporte. Nunca necesita tus contraseñas ni direcciones.';

  @override
  String get assistantPrivacy => 'Privacidad';

  @override
  String assistantOpeningScan(Object network, Object hosts, Object brokers) {
    return 'Tu búsqueda por $network probó $hosts direcciones y encontró $brokers brokers.';
  }

  @override
  String get assistantOpeningRunningYes =>
      'Dijiste que Zigbee2MQTT está funcionando. Vamos a encontrarlo.';

  @override
  String get assistantOpeningRunningNotSure =>
      'No estabas seguro de si Zigbee2MQTT funciona. Vamos a averiguarlo.';

  @override
  String get assistantOpeningGeneric =>
      'Cuéntame qué intentabas hacer y te ayudo a conectarte.';

  @override
  String get assistantHomeOpeningGeneric => '¿En qué te ayudo?';

  @override
  String get assistantThinking => 'Pensando…';

  @override
  String get assistantResting =>
      'El asistente está descansando. Una persona sigue disponible abajo.';

  @override
  String get assistantRefused =>
      'El asistente no puede responder a eso. Una persona sí, abajo.';

  @override
  String get assistantFailed =>
      'No se pudo contactar con el asistente. Revisa tu conexión o pregunta a una persona abajo.';

  @override
  String get assistantRetry => 'Intentar de nuevo';

  @override
  String get assistantTruncated => 'Respuesta cortada. Pídeme que siga.';

  @override
  String get assistantReplyHint => 'Pregunta o responde aquí…';

  @override
  String get assistantTurnsUsed =>
      'Aquí termina esta conversación. Una persona puede seguir desde aquí.';

  @override
  String get assistantHelped => '¿Te ayudó?';

  @override
  String get assistantHelpedYes => 'Sí';

  @override
  String get assistantHelpedNo => 'No';

  @override
  String get assistantTalkToPerson => 'Hablar con una persona';

  @override
  String assistantHomeOpening(String home, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos informan',
      one: '1 dispositivo informa',
      zero: 'ningún dispositivo informa',
    );
    return '$home está conectado y $_temp0. ¿Qué necesitas?';
  }

  @override
  String assistantHomeOpeningOffline(String home) {
    return 'ZigDash no puede conectar con $home ahora mismo. ¿Qué necesitas?';
  }

  @override
  String get assistantChipDevice => 'Un dispositivo dejó de responder';

  @override
  String get assistantChipTile => 'Añadir un mosaico';

  @override
  String get assistantChipAutomations => 'Automatizaciones';

  @override
  String get assistantChipUnreachable => 'No se puede acceder al hogar';

  @override
  String get helpBubbleLabel => '¿Necesitas ayuda?';

  @override
  String get helpBubbleHide => 'Ocultar';

  @override
  String get helpBubbleHideSheet => 'Ocultar esta burbuja';

  @override
  String get helpBubbleHidden =>
      'Oculto. Vuelve a activarlo en Ajustes › Ayuda y soporte.';

  @override
  String get settingsHelpBubble => 'Burbuja de ayuda en la pantalla de inicio';

  @override
  String get settingsHelpBubbleSubtitle =>
      'Pregunta al asistente desde un panel';

  @override
  String get getHelpReportPrompt =>
      '¿Qué estaba mal en la respuesta del asistente?';

  @override
  String get demoBannerHelp => 'Obtener ayuda';

  @override
  String get tipSameWifiTitle => 'La misma Wi-Fi que tu hub';

  @override
  String get tipSameWifiBody =>
      'Tu teléfono debe estar en la misma red que el hub, no en una red de invitados. Desactiva los datos móviles mientras lo configuras.';

  @override
  String get tipBrokerRunningTitle => 'El broker está en marcha';

  @override
  String get tipBrokerRunningBody =>
      'Home Assistant: la aplicación Mosquitto broker está iniciada. Raspberry Pi: Mosquitto está en marcha. SMLIGHT: Settings › MQTT está activado.';

  @override
  String get tipBrokerAcceptsTitle => 'El broker acepta tu teléfono';

  @override
  String get tipBrokerAcceptsBody =>
      'SMLIGHT: activa Allow External. Mosquitto 2 solo acepta conexiones del propio hub hasta que se configura para escuchar en la red (puerto 1883).';

  @override
  String get tipMeshTitle => '¿Wi-Fi en malla o dos routers?';

  @override
  String get tipMeshBody =>
      'Si el hub cuelga de un segundo router, puede que tu teléfono no lo vea. Conecta el hub al router principal o conéctate por su dirección.';

  @override
  String get tipByAddressTitle => 'Conectar por dirección';

  @override
  String get tipByAddressBody =>
      'Busca la dirección del hub en la app de tu router y luego toca «Introducir datos manualmente».';

  @override
  String get tipSameNetworkTitle => 'La misma red';

  @override
  String get tipSameNetworkBody =>
      'El teléfono y el hub deben estar en la misma Wi-Fi. Desactiva los datos móviles.';

  @override
  String get tipAddressChangedTitle => 'La dirección ha cambiado';

  @override
  String get tipAddressChangedBody =>
      'Los hubs pueden recibir una dirección nueva tras reiniciarse. Compruébala en la app de tu router y resérvala allí para que no cambie.';

  @override
  String get tipRightPortTitle => 'El puerto correcto';

  @override
  String get tipRightPortBody =>
      'MQTT suele ir en el 1883 (8883 con TLS). El 8080 o el 80 es la interfaz web del hub, no MQTT.';

  @override
  String get tipStartBrokerTitle => 'El broker está en marcha';

  @override
  String get tipStartBrokerBody =>
      'Inicia Mosquitto o la aplicación Mosquitto broker y vuelve a intentarlo.';

  @override
  String get tipMosquitto2Title => 'Mosquitto 2';

  @override
  String get tipMosquitto2Body =>
      'Mosquitto 2 solo acepta conexiones del propio hub hasta que se configura para escuchar en la red (puerto 1883).';

  @override
  String get tipMqttLoginTitle => 'El acceso de MQTT, no el de la web';

  @override
  String get tipMqttLoginBody =>
      'La contraseña de la página web de tu hub no suele ser la de MQTT. Home Assistant: usa un usuario de Home Assistant, o el inicio de sesión configurado en la aplicación Mosquitto broker.';

  @override
  String get tipSpacesTitle => 'Revisa los espacios';

  @override
  String get tipSpacesBody =>
      'Al copiar una contraseña se puede colar un espacio al final.';

  @override
  String get tipZ2mBrokerTitle => 'Zigbee2MQTT usa este broker';

  @override
  String get tipZ2mBrokerBody =>
      'En los ajustes de Zigbee2MQTT, comprueba que su servidor MQTT es este mismo broker.';

  @override
  String get tipBaseTopicTitle => 'Tema base';

  @override
  String get tipBaseTopicBody =>
      'Si cambiaste el tema base «zigbee2mqtt», introdúcelo en la configuración manual.';

  @override
  String get tipPairFirstTitle => 'Primero empareja dispositivos';

  @override
  String get tipPairFirstBody =>
      'Abre la interfaz web de Zigbee2MQTT, empareja al menos un dispositivo y vuelve a comprobarlo.';

  @override
  String get tipRestartZ2mTitle => 'Reiniciar Zigbee2MQTT';

  @override
  String get tipRestartZ2mBody =>
      'Si hay dispositivos emparejados pero no llega ninguno, reinicia Zigbee2MQTT para que publique su lista de dispositivos.';

  @override
  String get tipNumberAddressTitle => 'Usa la dirección numérica';

  @override
  String get tipNumberAddressBody =>
      'Los nombres que terminan en .local no funcionan en todos los teléfonos Android. Prueba la dirección numérica del hub, como 192.168.1.20.';

  @override
  String get tipPortProtocolTitle => 'Puerto y protocolo';

  @override
  String get tipPortProtocolBody =>
      'Lo habitual es TCP en el 1883. Elige TLS o WebSocket solo si tu broker está configurado para ello.';

  @override
  String get tipManualLoginTitle => 'Usuario y contraseña';

  @override
  String get tipManualLoginBody =>
      'Deja el usuario y la contraseña vacíos si tu broker no los tiene. Si no, usa el acceso de MQTT, no el de la web del hub.';

  @override
  String get tipHubOnTitle => '¿Está encendido el hub?';

  @override
  String get tipHubOnBody =>
      'Un corte de luz o una actualización puede haberlo reiniciado. Dale un minuto cuando vuelva.';

  @override
  String get tipAwayTitle => '¿Estás en casa?';

  @override
  String get tipAwayBody =>
      'Fuera de casa, la app necesita una dirección remota (por ejemplo, Tailscale). Configúrala en los ajustes de conexión de la casa.';

  @override
  String get tipTailscaleIpTitle => 'Usa la IP de Tailscale, no el nombre';

  @override
  String get tipTailscaleIpBody =>
      'Los nombres que terminan en .ts.net a menudo no se resuelven dentro de las apps. Abre la app de Tailscale en el móvil y comprueba que está conectada; luego usa la dirección 100.x.y.z del hub como host remoto.';

  @override
  String get tipHomeAddressChangedTitle => '¿Ha cambiado la dirección?';

  @override
  String get tipHomeAddressChangedBody =>
      'Tras reiniciar el router, el hub puede recibir una dirección nueva. Reserva su dirección en la app de tu router y luego actualiza la casa.';

  @override
  String get tipRestartZ2mButtonTitle => 'Reiniciar Zigbee2MQTT';

  @override
  String get tipRestartZ2mButtonBody =>
      'Si el broker se reinició, la lista de dispositivos de Zigbee2MQTT desaparece hasta que Zigbee2MQTT se reinicia. Usa el botón «Reiniciar Zigbee2MQTT» de la pestaña Dispositivos.';

  @override
  String get tipZ2mRunningTitle => '¿Está en marcha Zigbee2MQTT?';

  @override
  String get tipZ2mRunningBody =>
      'Abre su interfaz web. Si no carga, reinícialo en tu hub.';

  @override
  String get tipCantConnectTitle => 'No puedo conectar con mi hub';

  @override
  String get tipCantConnectBody =>
      'Misma Wi-Fi, broker en marcha, Allow External activado o Mosquitto escuchando en la red; luego conéctate por dirección.';

  @override
  String get tipDeviceWrongTitle => 'Un dispositivo se ve mal o no responde';

  @override
  String get tipDeviceWrongBody =>
      'Compruébalo primero en la interfaz web de Zigbee2MQTT. Si allí funciona, usa «Informar de un problema».';

  @override
  String get tipHowDoITitle => '¿Cómo hago…?';

  @override
  String get tipHowDoIBody =>
      'Escenas, Pantalla de pared, programaciones y copias de seguridad están en «Ayuda y guía».';

  @override
  String get tipRenameHomeTitle => 'Renombrar una casa';

  @override
  String get tipRenameHomeBody =>
      '¿Una casa con el nombre de su dirección? Ajustes › Casas, toca la casa y luego Nombre.';

  @override
  String get tipWhatYouNeedTitle => 'Qué necesitas';

  @override
  String get tipWhatYouNeedBody =>
      'Un hub pequeño con Zigbee2MQTT y un broker MQTT (Mosquitto): un hub SMLIGHT, una Raspberry Pi o cualquier equipo Linux. Home Assistant también sirve, pero no hace falta.';

  @override
  String get tipSetupAtHomeTitle => 'En la misma Wi-Fi';

  @override
  String get tipSetupAtHomeBody =>
      'Configúralo en casa, con el teléfono en la misma Wi-Fi que el hub.';

  @override
  String get tipFindSetupTitle => 'Después';

  @override
  String get tipFindSetupBody =>
      'Sal de la demo y toca «Encontrar mi instalación». ZigDash busca tu hub por sí solo.';

  @override
  String getHelpNoEmailApp(Object email) {
    return 'No se encontró ninguna app de correo. Copia los datos y escribe a $email.';
  }

  @override
  String get shortcutWorking => 'en curso…';

  @override
  String get shortcutCantReach => 'No se puede alcanzar tu casa';

  @override
  String get shortcutNotConfirmed => 'Sin confirmar';

  @override
  String get shortcutRemoved => 'Eliminado';

  @override
  String get shortcutSceneSent => 'Enviada';

  @override
  String get shortcutSceneConfirmed => 'Confirmada';

  @override
  String get shortcutChooseDevice => 'Elige un dispositivo';

  @override
  String get shortcutChooseScene => 'Elige una escena';

  @override
  String get shortcutOpenAppFirstScene =>
      'Abre ZigDash y crea primero una escena.';

  @override
  String get shortcutChooseGroup => 'Elige un grupo';

  @override
  String get shortcutPickDevices => 'Elegir dispositivos…';

  @override
  String get shortcutGroupName => 'Nombre del grupo';

  @override
  String get shortcutGroupLimit => 'Hasta 5 dispositivos y 3 escenas';

  @override
  String get shortcutAddTile => 'Añadir a Ajustes rápidos';

  @override
  String get shortcutAddShortcut => 'Añadir acceso directo';

  @override
  String get shortcutAddToHome => 'Añadir a la pantalla de inicio';

  @override
  String get shortcutWidgetHowToTitle => 'Añadir el widget';

  @override
  String get shortcutWidgetHowTo =>
      'Mantén pulsado un espacio libre de la pantalla de inicio, toca Widgets, busca ZigDash y arrastra el widget que quieras.';

  @override
  String shortcutTileReady(Object name, Object slot) {
    return '$name está en el mosaico ZigDash $slot de Ajustes rápidos';
  }

  @override
  String shortcutTileAlready(Object name, Object slot) {
    return '$name ya está en el mosaico ZigDash $slot';
  }

  @override
  String get shortcutTileHowToTitle => 'Añadir el mosaico';

  @override
  String shortcutTileHowTo(Object slot) {
    return 'Abre Ajustes rápidos (desliza hacia abajo dos veces), toca el lápiz para editar y arrastra «ZigDash $slot» a tus mosaicos.';
  }

  @override
  String shortcutPickTitle(Object slot) {
    return 'Elige un dispositivo para ZigDash $slot';
  }

  @override
  String get shortcutPickEmpty =>
      'Aún no hay dispositivos que encender. Pon primero una luz, un enchufe o una persiana en un panel.';

  @override
  String get shortcutSlotsFull =>
      'Los 4 mosaicos de ZigDash están en uso. ¿Cuál debería mostrar este dispositivo en su lugar?';

  @override
  String shortcutSlotLabel(Object slot) {
    return 'ZigDash $slot';
  }

  @override
  String get shortcutSlotEmpty => 'Sin usar';

  @override
  String get deviceRename => 'Cambiar nombre';

  @override
  String get deviceRenameTitle => 'Cambiar nombre del dispositivo';

  @override
  String get deviceRenameHint =>
      'Un nombre para la habitación o el dispositivo, como Dormitorio';

  @override
  String deviceRenamed(Object name) {
    return 'Nombre cambiado a $name';
  }

  @override
  String deviceRenameFailed(Object reason) {
    return 'No se pudo cambiar el nombre: $reason';
  }

  @override
  String get deviceRenameNoAnswer => 'Zigbee2MQTT no respondió';

  @override
  String get deviceNamesTitle => 'Nombres';

  @override
  String get deviceNamesFailed =>
      'No se pudieron guardar los nombres. Inténtalo de nuevo.';

  @override
  String get shortcutOpenAppFirst =>
      'Abre ZigDash y pon primero un dispositivo en un panel.';

  @override
  String get pollTitle => '¿Qué debería hacer ZigDash ahora?';

  @override
  String get pollBody =>
      'Elige todo lo que usarías. Tus respuestas se envían con tus datos de uso anónimos.';

  @override
  String get pollNotNow => 'Ahora no';

  @override
  String get pollThanks => '¡Gracias! Eso ayuda a decidir lo siguiente.';

  @override
  String get pollPair => 'Emparejar dispositivos nuevos desde ZigDash';

  @override
  String get pollDeviceSettings =>
      'Ajustes de dispositivos y actualizaciones de firmware';

  @override
  String get pollZha => 'Funcionar con ZHA, sin Zigbee2MQTT';

  @override
  String get pollAiAssistant => 'Controlar mi casa desde mi asistente de IA';

  @override
  String get pollOther => 'Otra cosa';

  @override
  String get pollSend => 'Enviar';

  @override
  String get settingsPollSubtitle => 'Vota qué viene después';

  @override
  String get whyTitle => '¿Por qué probaste ZigDash?';

  @override
  String get whyBody =>
      'Un toque ayuda a decidir qué construir. Tu respuesta se envía con tus datos de uso anónimos.';

  @override
  String get whyFaster => 'Más rápido que mi otra app';

  @override
  String get whyFamily => 'Fácil para la familia';

  @override
  String get whyWallTablet => 'Una tableta en la pared';

  @override
  String get whyWithoutHa => 'Funciona sin Home Assistant';

  @override
  String get whyOther => 'Otra cosa';

  @override
  String get whyThanks => '¡Gracias por contárnoslo!';

  @override
  String get pollNoAnalytics =>
      'Los datos de uso están desactivados, así que no se envía nada desde aquí. Cuéntanoslo con Proponer una función.';

  @override
  String alertLeak(Object name) {
    return '💧 Fuga — $name';
  }

  @override
  String alertLeakCleared(Object name) {
    return '✅ $name vuelve a estar seco';
  }

  @override
  String alertSmoke(Object name) {
    return '🔥 Humo — $name';
  }

  @override
  String alertSmokeCleared(Object name) {
    return '✅ Ya no hay humo en $name';
  }

  @override
  String alertOpened(Object name) {
    return '🚪 $name abierto';
  }

  @override
  String alertBattery(Object name, Object value) {
    return '🔋 Batería baja — $name, $value %';
  }

  @override
  String get alertTest => 'Notificación de prueba de ZigDash';

  @override
  String get alertsChannel => 'Alertas';

  @override
  String get alertsChannelDescription => 'Fugas, humo y monóxido de carbono';

  @override
  String get noticesChannel => 'Avisos';

  @override
  String get noticesChannelDescription =>
      'Puertas, ventanas, baterías y límites de lectura';

  @override
  String get alertsTitle => 'Alertas';

  @override
  String get alertsStatusOn => 'Las alertas están activas';

  @override
  String get alertsStatusPaused =>
      'Alertas en pausa: ZigDash Engine en tu hub no da señales';

  @override
  String get alertsStatusNotSetUp => 'Sin configurar';

  @override
  String get alertsStatusPhoneOff => 'Este móvil no recibe notificaciones';

  @override
  String get alertsIntro =>
      'Recibe una notificación en este teléfono cuando se detecte una fuga, humo, monóxido de carbono, un límite de lectura, una puerta abierta o batería baja, incluso con ZigDash cerrado. ZigDash Engine en tu hub vigila los dispositivos; ZigDash lo configura.';

  @override
  String get alertsSetUpHub => 'Configurar alertas en el hub';

  @override
  String get alertsHubInstalled => 'Las alertas están configuradas en tu hub';

  @override
  String get alertsHubUpdated => 'El flujo de alertas del hub está actualizado';

  @override
  String get alertsHubNeedsLogin =>
      'Node-RED pide iniciar sesión, así que importa el flujo a mano:';

  @override
  String get alertsHubManualSteps =>
      'Abre Node-RED en el hub, elige Importar, pega el flujo copiado, elige tu broker en el nodo del broker y pulsa Deploy.';

  @override
  String get alertsCopyFlow => 'Copiar el flujo';

  @override
  String get alertsFlowCopied => 'Flujo copiado';

  @override
  String alertsNoNodeRed(Object host) {
    return 'Las alertas necesitan Node-RED en el hub, y nada responde en el puerto 1880 de $host. En un SMLIGHT SMHUB, instálalo en Apps.';
  }

  @override
  String get alertsHubFailed => 'Zigbee2MQTT no aceptó ZigDash Engine';

  @override
  String get alertsRecent => 'Alertas recientes';

  @override
  String get alertsRecentNone => 'Nada todavía';

  @override
  String get alertsYourAlerts => 'Tus alertas';

  @override
  String get alertsAdd => 'Añadir alerta';

  @override
  String get alertsNotificationsOnThisPhone => 'Notificaciones en este móvil';

  @override
  String get alertsNoGoogle =>
      'Este móvil no tiene servicios de Google, así que ZigDash no puede recibir pushes aquí.';

  @override
  String get alertsSendTest => 'Enviar notificación de prueba';

  @override
  String get alertsTestSent => 'Prueba enviada. Debería llegar ahora.';

  @override
  String alertsTestFailed(Object status) {
    return 'El hub no pudo enviarla ($status)';
  }

  @override
  String get alertsTestTimedOut =>
      'El hub no responde. ¿Está en marcha el flujo de alertas?';

  @override
  String get alertsNotConnected => 'Sin conexión con el hub';

  @override
  String get alertsTurnOff => 'Desactivar las alertas';

  @override
  String get alertsTurnOffBody =>
      'Las alertas se detienen en todos los móviles de esta casa.';

  @override
  String get alertKindLeak => 'Fuga';

  @override
  String get alertKindSmoke => 'Humo';

  @override
  String get alertKindOpened => 'Puerta o ventana abierta';

  @override
  String get alertKindBattery => 'Batería baja';

  @override
  String get alertsEditTitle => 'Alerta';

  @override
  String get alertsKind => 'Qué';

  @override
  String get alertsDevices => 'Dispositivos';

  @override
  String get alertsNoDevicesForKind =>
      'Ningún dispositivo de esta casa informa de eso.';

  @override
  String get alertsHours => 'Solo entre';

  @override
  String get alertsHoursAny => 'A cualquier hora';

  @override
  String get alertsHoursFrom => 'Desde';

  @override
  String get alertsHoursTo => 'Hasta';

  @override
  String get alertsThreshold => 'Batería por debajo de';

  @override
  String get alertsDelete => 'Eliminar alerta';

  @override
  String get alertsNotifyMe => 'Avisarme…';

  @override
  String get alertsWhatLeaves =>
      'Las alertas a ZigDash van cifradas de extremo a extremo: el servicio push de Google las transporta pero no puede leerlas. Nada más sale de tu hub.';

  @override
  String get alertsRestricted =>
      'Android puede detener ZigDash en segundo plano, y las notificaciones llegarían tarde o se perderían. Permite que se ejecute en segundo plano en los ajustes de Android (en Samsung: Batería › Apps que nunca se suspenden).';

  @override
  String get alertsOpenSettings => 'Abrir ajustes de Android';

  @override
  String get alertsOff => 'Desactivada';

  @override
  String get alertsSuggested => 'Alertas sugeridas';

  @override
  String alertsSuggestedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos',
      one: '1 dispositivo',
    );
    return '$_temp0';
  }

  @override
  String get alertsTurnOn => 'Activar';

  @override
  String get alertsShare => 'Compartir alertas';

  @override
  String get alertsShareBody =>
      'Cualquiera con este enlace recibe las alertas de esta casa en la app ntfy, sin necesidad de ZigDash. El texto de la alerta pasa por ntfy.sh sin cifrar.';

  @override
  String get alertsShareLink => 'Enlace';

  @override
  String get alertsShareNewLink => 'Nuevo enlace';

  @override
  String get alertsShareCopied => 'Enlace copiado';

  @override
  String get alertsShareOff => 'Dejar de compartir';

  @override
  String get alertsGetWithNtfy => 'Recibir notificaciones con ntfy';

  @override
  String get alertsPushover => 'Pushover';

  @override
  String get alertsPushoverBody =>
      'Las alertas de humo, fuga y monóxido de carbono se repiten hasta confirmarlas. Requiere una cuenta Pushover (4,99 \$ una vez tras la prueba); sus claves se guardan en tu broker.';

  @override
  String get alertsPushoverUser => 'Clave de usuario';

  @override
  String get alertsPushoverToken => 'Token de la app';

  @override
  String get alertsHideNames => 'Ocultar nombres de dispositivos';

  @override
  String get alertsNtfyServer => 'Servidor ntfy';

  @override
  String get wallSheetTitle => 'Pantalla de pared';

  @override
  String get wallSheetSubtitle => 'Para una tablet en la pared.';

  @override
  String get wallKeepOn =>
      'Mantener la pantalla encendida y ocultar las barras';

  @override
  String get wallKeepOnSubtitle =>
      'Vuelven al tocar y se ocultan de nuevo tras 10 segundos.';

  @override
  String get wallFullscreen => 'Pantalla completa';

  @override
  String get wallFullscreenSubtitle =>
      'Oculta también las barras de estado y navegación de Android.';

  @override
  String get wallDimAfter => 'Atenuar tras';

  @override
  String get wallDimOff => 'No';

  @override
  String get wallIdleTitle => 'Cuando nadie lo toca';

  @override
  String get wallIdleAfter => 'Después de';

  @override
  String get wallIdleNever => 'Nunca';

  @override
  String get wallIdleShow => 'Mostrar';

  @override
  String get wallIdleShowDim => 'Atenuado';

  @override
  String get wallIdleShowClock => 'Reloj';

  @override
  String get wallIdleShowBlack => 'Negro';

  @override
  String get wallIdleShowReadings => 'Lecturas';

  @override
  String get proBadge => 'Pro';

  @override
  String get wallIdleReadingsNone =>
      'Este panel aún no tiene lecturas. Añade primero una lectura o un mosaico de sensor.';

  @override
  String wallIdleReadingsPick(int count) {
    return 'Lecturas en el reloj (hasta $count)';
  }

  @override
  String get wallProNote =>
      'Las lecturas en el reloj, despertar con movimiento, el horario nocturno y las alarmas forman parte de ZigDash Pro, una compra única.';

  @override
  String get wallAlarmLeak => 'Fuga de agua';

  @override
  String get wallAlarmSmoke => 'Humo';

  @override
  String get wallAlarmGas => 'Gas';

  @override
  String get wallAlarmCo => 'Monóxido de carbono';

  @override
  String get wallAlarmOk => 'OK';

  @override
  String get wallMotionTitle => 'Despertar con movimiento';

  @override
  String get wallMotionSubtitle =>
      'Un sensor que detecta a alguien despierta la pantalla.';

  @override
  String get wallMotionNone =>
      'No hay sensores de movimiento, presencia ni puertas en este hogar.';

  @override
  String get wallAlarmsTitle => 'Las alarmas ocupan la pantalla';

  @override
  String get wallAlarmsSubtitle =>
      'Una fuga, humo, gas o monóxido de carbono llena la pantalla hasta que alguien toca OK. Solo mientras ZigDash está abierto en esta tableta; los avisos llegan a los teléfonos en cualquier lugar.';

  @override
  String get wallAlarmSound => 'Reproducir un sonido';

  @override
  String get wallNightTitle => 'Noche';

  @override
  String get wallNightSubtitle =>
      'Negro entre estas horas. El movimiento solo la enciende tenue; las alarmas, siempre del todo.';

  @override
  String get wallNightFrom => 'De';

  @override
  String get wallNightTo => 'a';

  @override
  String wallDimMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String get kioskLock => 'Bloqueo de quiosco';

  @override
  String get kioskLockSubtitle =>
      'Solo quedan accesibles los paneles de esta casa y sus controles. Mantén pulsado el título para salir.';

  @override
  String get kioskPin => 'PIN';

  @override
  String get kioskPinSet => 'Definir';

  @override
  String get kioskPinNotSet => 'Sin definir';

  @override
  String get kioskPinChange => 'Cambiar';

  @override
  String get kioskPinRemove => 'Quitar';

  @override
  String get kioskPinSetTitle => 'Definir un PIN';

  @override
  String get kioskPinEnterTitle => 'Introduce el PIN';

  @override
  String get kioskPinHint => '4 dígitos';

  @override
  String get kioskPinConfirmHint => 'Otra vez';

  @override
  String get kioskPinMismatch => 'Los dos PIN no coinciden.';

  @override
  String get kioskPinWrong => 'PIN incorrecto.';

  @override
  String get kioskPinForgot => '¿Olvidaste el PIN?';

  @override
  String get kioskPinForgotBody =>
      'Un PIN olvidado solo se puede restablecer borrando los datos de ZigDash en los ajustes de Android, lo que elimina esta casa salvo que tengas una copia de seguridad. Exporta una antes de definir un PIN.';

  @override
  String get kioskExportBackup => 'Exportar copia';

  @override
  String get kioskOsPin => 'Fijar también ZigDash en Android';

  @override
  String get kioskOsPinSubtitle =>
      'Android bloquea Inicio y las apps recientes hasta que ZigDash se desfija. Una tablet sin pantalla de bloqueo se desfija con un gesto, así que esto no es el bloqueo.';

  @override
  String get kioskOn =>
      'Quiosco activado. Mantén pulsado el título para salir.';

  @override
  String get kioskLeaveTitle => '¿Salir del quiosco?';

  @override
  String get kioskLeave => 'Salir';

  @override
  String get kioskStay => 'Quedarse';

  @override
  String get a11yKioskLeave => 'Mantén pulsado para salir del quiosco';

  @override
  String get historyTitle => 'Historial';

  @override
  String get historyRangeDay => '24 horas';

  @override
  String get historyRangeWeek => '7 días';

  @override
  String get historyRangeMonth => '30 días';

  @override
  String get historySetupTitle => 'Guarda el historial en tu hub';

  @override
  String get historySetupBody =>
      'ZigDash no tiene servidor, así que ZigDash Engine en tu hub registra los números de tus paneles cada 15 minutos. Guarda 30 días, en tu propio broker.';

  @override
  String get historySetupAction => 'Configurar en el hub';

  @override
  String get historyInstalled =>
      'Grabando. Los primeros valores aparecen en menos de 15 minutos.';

  @override
  String historyNoNodeRed(String host) {
    return 'El historial necesita Node-RED en el hub, y nada responde en el puerto 1880 de $host. En un SMLIGHT SMHUB, instálalo en Apps.';
  }

  @override
  String historyRecordingSince(String date) {
    return 'Grabando desde $date';
  }

  @override
  String get historyEmpty =>
      'Aún no hay valores. El grabador guarda cada 15 minutos.';

  @override
  String get historyRecorderOffline =>
      'El grabador del hub no responde, así que pueden faltar valores recientes.';

  @override
  String get historyLocked =>
      'El historial más largo forma parte de ZigDash Pro, una compra única.';

  @override
  String get historyUnlock => 'Desbloquear';

  @override
  String get proTitle => 'ZigDash Pro';

  @override
  String get proAbout =>
      'Automatizaciones ilimitadas, más historial y extras para la tablet de pared. Apoya el proyecto de código abierto.';

  @override
  String get proUnlocked => 'Desbloqueado. Gracias por apoyar ZigDash.';

  @override
  String get proScreenIntro =>
      'ZigDash es gratis y de código abierto, hecho por una sola persona en su tiempo libre. Pro es una compra única que lo mantiene en marcha.';

  @override
  String get proWhatYouGet => 'Lo que obtienes';

  @override
  String get proGetHistory => 'Historial de 7 y 30 días, no solo de hoy';

  @override
  String get proGetWall =>
      'Tablet de pared: lecturas en el reloj, activación por movimiento, horario nocturno y alarmas';

  @override
  String get proGetFuture =>
      'Todas las funciones Pro que lleguen después, sin coste extra';

  @override
  String get proFreeTitle => 'Gratis para siempre';

  @override
  String get proFreeBody =>
      'La configuración, los paneles, el control de cada dispositivo, los widgets, los iconos de ajustes rápidos, las alertas, tres automatizaciones por hogar y la tablet de pared siguen siendo gratis. Nada de lo que hoy es gratis pasará a ser de pago.';

  @override
  String get proBuy => 'Obtener Pro';

  @override
  String proBuyPrice(String price) {
    return 'Obtener Pro · $price';
  }

  @override
  String get proOnce =>
      'Un solo pago, sin suscripción. ¿Lo compraste en otro teléfono con la misma cuenta de Google? Se desbloquea solo.';

  @override
  String get proRestore => 'Restaurar compra';

  @override
  String get proRestored => 'Pro está desbloqueado en este teléfono.';

  @override
  String get proRestoreNone =>
      'Google Play no tiene ninguna compra de Pro en esta cuenta de Google. ¿Lo compraste con otra cuenta? Cambia de cuenta en Play Store y vuelve a intentarlo.';

  @override
  String get proRestoreFailed =>
      'No se pudo conectar con Google Play. Inténtalo de nuevo en un momento.';

  @override
  String get proPending =>
      'Tu pago está pendiente en Google Play. Pro se desbloquea cuando se complete.';

  @override
  String get proPlayCantSell =>
      'Google Play no puede vender Pro en este teléfono ahora mismo.';

  @override
  String get proPlayUnreachable => 'No se pudo conectar con Google Play.';

  @override
  String get historyNotRecorded =>
      'Solo se graban los números que aparecen en un panel. Añade este como mosaico para empezar su historial.';

  @override
  String get historyRecordHere => 'Grabar en este dispositivo';

  @override
  String get historyRecordHereHint =>
      '¿No puedes usar ZigDash Engine en tu hub? ZigDash puede registrar en un teléfono o tablet que se quede abierto, como una tablet de pared. Todos los teléfonos de este hogar ven el historial.';

  @override
  String get historyRecordingHere =>
      'Este dispositivo graba el historial mientras ZigDash está abierto. Los primeros valores aparecen en 15 minutos.';

  @override
  String get wallRecordHistory => 'Grabar el historial en este dispositivo';

  @override
  String get wallRecordHistorySubtitle =>
      'Cada 15 minutos mientras ZigDash está abierto, para todos los teléfonos de este hogar. No hace falta si registra ZigDash Engine en tu hub.';

  @override
  String historyNeedsPassword(String host) {
    return 'Un paso más: tu bróker pide inicio de sesión. Abre Node-RED en $host:1880, haz doble clic en \"ZigDash history broker\", escribe la contraseña MQTT en la pestaña Security y pulsa Deploy. ZigDash nunca envía tu contraseña al hub.';
  }

  @override
  String get historyNotConnected =>
      'El registro no da señales. Abre Automatizaciones para revisar ZigDash Engine en tu hub.';

  @override
  String get historyPersistence =>
      'El historial vive en tu bróker. Si gestionas Mosquitto tú mismo, asegúrate de que su configuración tenga \"persistence true\", o el historial se perderá al reiniciar el bróker.';

  @override
  String get haImportTitle => 'Importar desde Home Assistant';

  @override
  String get haImportSettingsSubtitle =>
      'Nombres y estancias de Home Assistant';

  @override
  String get haImportIntro =>
      'Trae los nombres y estancias que configuraste en Home Assistant. ZigDash los lee una vez y no guarda nada más de Home Assistant.';

  @override
  String get haImportAddress => 'Dirección de Home Assistant';

  @override
  String get haImportAddressHelp =>
      'La dirección con la que abres Home Assistant, como 192.168.1.20:8123';

  @override
  String get haImportToken => 'Token de acceso de larga duración';

  @override
  String get haImportTokenHelp =>
      'En Home Assistant, abre tu perfil y ve a Seguridad › Tokens de acceso de larga duración › Crear token. Cópialo y pégalo aquí. ZigDash lo usa una vez y no lo guarda; después puedes borrarlo en Home Assistant.';

  @override
  String get haImportRead => 'Leer de Home Assistant';

  @override
  String get haImportReading => 'Leyendo Home Assistant…';

  @override
  String get haImportApplying => 'Importando…';

  @override
  String get haImportNoAddress =>
      'Escribe la dirección con la que abres Home Assistant.';

  @override
  String get haImportNoToken => 'Pega un token de acceso de larga duración.';

  @override
  String get haImportUnreachable =>
      'Nada respondió en esa dirección. Revísala y comprueba que el móvil esté en la red de casa. Es la dirección con la que abres Home Assistant en el navegador, que puede no ser la de tu bróker.';

  @override
  String get haImportNotHa =>
      'Algo respondió en esa dirección, pero no es Home Assistant.';

  @override
  String get haImportBadToken =>
      'Home Assistant rechazó ese token. Crea uno nuevo y pégalo otra vez.';

  @override
  String get haImportCertificate =>
      'Tu móvil no confía en el certificado de este Home Assistant. Prueba su dirección http:// en la red de casa.';

  @override
  String get haImportFailed =>
      'Home Assistant respondió, pero la lectura falló. Inténtalo de nuevo.';

  @override
  String get haImportNoDevices =>
      'ZigDash no ve ahora los dispositivos de esta casa. Conéctate a ella y vuelve a intentarlo.';

  @override
  String get haImportAutomations =>
      'Tus automatizaciones siguen en Home Assistant y funcionando.';

  @override
  String haImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos encontrados en Home Assistant',
      one: '1 dispositivo encontrado en Home Assistant',
    );
    return '$_temp0';
  }

  @override
  String get haImportRenameNote =>
      'Los mosaicos que aún llevan el nombre de su dispositivo toman el nombre de Home Assistant. Los paneles que creaste quedan igual.';

  @override
  String get haImportMakeDashboards =>
      'Añadir también paneles de tus plantas y estancias';

  @override
  String get haImportOtherRooms => 'Otras estancias';

  @override
  String get haImportNoRoom => 'Sin estancia';

  @override
  String get haImportApply => 'Importar';

  @override
  String get haImportBack => 'Atrás';

  @override
  String get haImportZhaOnly =>
      'Estos dispositivos usan ZHA, el Zigbee propio de Home Assistant, no Zigbee2MQTT, así que ZigDash no puede mostrarlos.';

  @override
  String get haImportNothing =>
      'Ninguno de los dispositivos Zigbee2MQTT de esta casa está en Home Assistant.';

  @override
  String haImportDone(int renamed, int dashboards) {
    return 'Hecho. Mosaicos renombrados: $renamed. Paneles añadidos: $dashboards.';
  }

  @override
  String get haImportOpen => 'Abrir paneles';

  @override
  String get haImportOfferTitle =>
      '¿Traer tus nombres y estancias de Home Assistant?';

  @override
  String get haImportOfferBody =>
      'Home Assistant está en tu red. ZigDash puede nombrar tus mosaicos y añadir un panel por planta y estancia, tal como los configuraste allí.';

  @override
  String get haImportOfferBodyZha =>
      'ZigDash puede nombrar tus mosaicos y añadir un panel por planta y estancia, con los nombres y estancias de tus dispositivos en Home Assistant, también los de ZHA.';

  @override
  String get haImportNoZ2mDevices =>
      'Zigbee2MQTT aún no tiene dispositivos. Empareja primero tus dispositivos allí y luego abre Importar desde Home Assistant en los ajustes de esta casa.';

  @override
  String get haImportOfferLater => 'Ahora no';

  @override
  String get haImportOfferGo => 'Importar';

  @override
  String get haImportSignIn => 'Iniciar sesión con Home Assistant';

  @override
  String get haImportSignInHelp =>
      'El inicio de sesión de Home Assistant se abre en tu navegador. ZigDash nunca ve tu contraseña y cierra la sesión después de leer.';

  @override
  String get haImportOrToken => 'O usa un token de acceso de larga duración';

  @override
  String get haImportReadToken => 'Leer con token';

  @override
  String get haImportSignInRefused =>
      'Home Assistant no aceptó el inicio de sesión. Pasa cuando Home Assistant no tiene acceso a internet. Usa un token de acceso de larga duración aquí debajo.';

  @override
  String get haImportSignInUnfinished =>
      'El inicio de sesión no terminó. Si la página no se abrió, revisa la dirección: es la que usas para abrir Home Assistant en el navegador, que puede no ser la de tu bróker. O usa un token de larga duración abajo.';

  @override
  String get setupIsolatedHint =>
      'Tu móvil apenas ve nada más en esta Wi-Fi. Puede estar en una red de invitados, o el router mantiene los dispositivos separados (suele llamarse aislamiento de clientes o de AP). Conéctate a tu Wi-Fi principal o desactiva eso, y vuelve a intentarlo.';

  @override
  String get setupAuthTrust =>
      'Tu acceso se queda en este móvil y solo va a tu propio broker. ZigDash no tiene servidor ni cuenta, y toda app MQTT inicia sesión así. Lo más seguro: un usuario MQTT aparte solo para ZigDash, que puedes quitar cuando quieras.';

  @override
  String get setupAuthWhatKept => 'Qué guarda ZigDash';

  @override
  String get setupAuthDemoFirst => 'Probar primero la demo';

  @override
  String get automationsTitle => 'Automatizaciones';

  @override
  String get engineRunningOnHub => 'En el hub';

  @override
  String get engineChecking => 'Comprobando el hub…';

  @override
  String get engineAwayNoHubTitle => 'Ahora no se puede llegar a tu hub';

  @override
  String get engineAwayNoHubBody =>
      'Estás fuera y tu hub no está conectado al acceso remoto de ZigDash, o no tiene internet. Tus automatizaciones siguen funcionando en el hub.';

  @override
  String get engineDemoHub =>
      'Las automatizaciones funcionan en tu propio hub.';

  @override
  String get engineAwayReinstallAtHome =>
      'Puedes reinstalar el Engine cuando estés en casa.';

  @override
  String get engineNoConnection =>
      'ZigDash no llega ahora al broker de este hogar. Las automatizaciones se configuran con conexión en casa.';

  @override
  String get engineCheckNoBrokerTitle =>
      'No se puede llegar al broker de tu hub';

  @override
  String get engineCheckNoBrokerBody =>
      'ZigDash no puede conectarse a tu broker. ¿Estás en el Wi-Fi de casa? Fuera de casa, las automatizaciones necesitan el control remoto.';

  @override
  String get engineCheckNoZ2mTitle => 'Zigbee2MQTT no responde';

  @override
  String engineCheckNoZ2mBody(String base) {
    return 'ZigDash está conectado a tu broker pero no oye nada de Zigbee2MQTT en «$base». Comprueba que Zigbee2MQTT está en marcha y usa este broker, y luego reinícialo.';
  }

  @override
  String get engineCheckNoExtensionsTitle =>
      'Zigbee2MQTT no terminó de responder';

  @override
  String get engineCheckNoExtensionsBody =>
      'Reinicia Zigbee2MQTT e inténtalo de nuevo. Si vuelve a pasar, actualiza Zigbee2MQTT.';

  @override
  String get engineCheckNoAnswerTitle => 'Tu hub no respondió';

  @override
  String get engineCheckNoAnswerBody =>
      'Reinicia Zigbee2MQTT e inténtalo de nuevo.';

  @override
  String get engineCheckBrokerSettings => 'Ajustes del broker';

  @override
  String get engineRestarting =>
      'Reiniciando Zigbee2MQTT… Los dispositivos vuelven en unos 30 segundos.';

  @override
  String get engineInstalling => 'Instalando en el hub…';

  @override
  String get engineTooOldTitle => 'Zigbee2MQTT necesita una actualización';

  @override
  String engineTooOldBody(Object version) {
    return 'Tu Zigbee2MQTT es la versión $version. Las automatizaciones necesitan la 2.4 o posterior. Actualiza Zigbee2MQTT en el hub y vuelve aquí.';
  }

  @override
  String get engineInstall => 'Instalar en el hub';

  @override
  String get engineDeclinedTitle => 'Sin automatizaciones en este hub';

  @override
  String get engineDeclinedBody =>
      'Zigbee2MQTT en tu hub no permite complementos, así que nada puede ejecutar tus reglas cuando el teléfono no está. Escenas, alertas y el panel funcionan como antes.';

  @override
  String get engineAllowAfterAll => 'Permitir complementos';

  @override
  String get engineConsentTitle => 'Zigbee2MQTT necesita cambiar un ajuste';

  @override
  String get engineConsentBody =>
      'Tu Zigbee2MQTT bloquea complementos como ZigDash Engine, como hacen las instalaciones nuevas. Para ejecutar automatizaciones en el hub, ZigDash activaría «Permitir JavaScript externo» en Zigbee2MQTT y lo reiniciaría.';

  @override
  String get engineConsentOutage =>
      'Zigbee2MQTT se reinicia una vez. Luces y sensores no responden durante unos 30 segundos.';

  @override
  String get engineConsentOpen =>
      'ZigDash Engine es de código abierto. Puedes leerlo en la página de Zigbee2MQTT, en Extensiones.';

  @override
  String get engineConsentUndo =>
      'Puedes desactivar el ajuste más tarde. Entonces se detienen las automatizaciones.';

  @override
  String get engineConsentYes => 'Cambiar el ajuste y reiniciar';

  @override
  String get engineConsentNo => 'Ahora no';

  @override
  String get automationsPausedTitle => 'Automatizaciones en pausa';

  @override
  String get automationsPausedBody =>
      'Tu hub no da señales desde hace más de un minuto, así que ninguna automatización puede ejecutarse hasta que vuelva. Tus reglas se conservan.';

  @override
  String get engineReinstall => 'Reinstalar en el hub';

  @override
  String get engineStoppedTitle =>
      'Automatizaciones en pausa: ZigDash Engine se detuvo solo';

  @override
  String get engineStoppedBody =>
      'Tuvo errores tres veces en una hora y se apagó para que Zigbee2MQTT siga funcionando. Tus reglas se conservan.';

  @override
  String get engineStartAgain => 'Iniciar de nuevo';

  @override
  String get engineReportProblem => 'Informar de un problema';

  @override
  String get engineRunningTitle => 'Tu hub está listo para automatizaciones';

  @override
  String engineRunningBody(Object count) {
    return 'Reglas cargadas en el hub: $count. Crear automatizaciones llega en el siguiente paso de esta versión.';
  }

  @override
  String get engineClockOff =>
      'El reloj de tu hub va desfasado más de cinco minutos. Las automatizaciones por hora se ejecutarán a destiempo hasta que se corrija.';

  @override
  String engineRulesUnknown(Object count) {
    return 'Reglas que ZigDash Engine en tu hub aún no puede ejecutar: $count. Reinstálalo para actualizarlo.';
  }

  @override
  String engineInstallRefused(Object error) {
    return 'Zigbee2MQTT rechazó ZigDash Engine: $error';
  }

  @override
  String get engineInstallNoAnswer =>
      'Zigbee2MQTT no respondió. Comprueba que el hogar está conectado e inténtalo de nuevo.';

  @override
  String get engineConsentFailed =>
      'Zigbee2MQTT no aceptó el cambio o no volvió. Revisa el hub e inténtalo de nuevo.';

  @override
  String get autoValMotion => 'movimiento';

  @override
  String get autoValNoMotion => 'sin movimiento';

  @override
  String get autoValClosed => 'cerrado';

  @override
  String get autoValOpened => 'abierto';

  @override
  String get autoValLeak => 'fuga';

  @override
  String get autoValDry => 'seco';

  @override
  String get autoValSmoke => 'humo';

  @override
  String get autoValNoSmoke => 'sin humo';

  @override
  String get autoValOn => 'encendido';

  @override
  String get autoValOff => 'apagado';

  @override
  String get autoValToggle => 'alternar';

  @override
  String get autoValOpen => 'abrir';

  @override
  String get autoValClose => 'cerrar';

  @override
  String get autoValStop => 'parar';

  @override
  String autoWhenAbove(Object device, Object property, Object value) {
    return 'Cuando $device: $property por encima de $value';
  }

  @override
  String autoWhenBelow(Object device, Object property, Object value) {
    return 'Cuando $device: $property por debajo de $value';
  }

  @override
  String autoWhenDevice(Object device, Object what) {
    return 'Cuando $device: $what';
  }

  @override
  String autoAtTime(Object time) {
    return 'A las $time';
  }

  @override
  String get autoSunrise => 'amanecer';

  @override
  String get autoSunset => 'atardecer';

  @override
  String autoAfterSun(Object minutes, Object sun) {
    return '$minutes min después del $sun';
  }

  @override
  String autoBeforeSun(Object minutes, Object sun) {
    return '$minutes min antes del $sun';
  }

  @override
  String autoAtSun(Object sun) {
    return 'Al $sun';
  }

  @override
  String get autoEveryDay => 'todos los días';

  @override
  String get autoWeekdays => 'entre semana';

  @override
  String get autoWeekends => 'fines de semana';

  @override
  String autoBetween(Object from, Object to) {
    return 'entre $from y $to';
  }

  @override
  String autoDeviceIs(Object device, Object value) {
    return '$device está $value';
  }

  @override
  String autoRunScene(Object scene) {
    return 'Ejecutar «$scene»';
  }

  @override
  String autoSetDevice(Object device, Object state) {
    return '$device: $state';
  }

  @override
  String autoOffAfter(Object action, Object minutes) {
    return '$action, se apaga a los $minutes min';
  }

  @override
  String get autoErrPickTrigger => 'Elige un dispositivo y lo que hace.';

  @override
  String get autoErrValue => 'Escribe un número para la lectura.';

  @override
  String get autoErrDays => 'Elige al menos un día.';

  @override
  String get autoErrTown => 'Indica tu ciudad para el amanecer y el atardecer.';

  @override
  String get autoErrPickAction => 'Elige qué debe pasar.';

  @override
  String get autoErrEmptyScene => 'Esa escena no tiene nada que enviar.';

  @override
  String autoSceneTilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count acciones de esta escena solo funcionan desde este teléfono en casa, no desde Automatizaciones.',
      one:
          '1 acción de esta escena solo funciona desde este teléfono en casa, no desde Automatizaciones.',
    );
    return '$_temp0';
  }

  @override
  String get autoErrNotConnected =>
      'ZigDash no está conectado a este hogar. Inténtalo en casa.';

  @override
  String get autoNewTitle => 'Nueva automatización';

  @override
  String get autoEditTitle => 'Editar automatización';

  @override
  String get autoName => 'Nombre';

  @override
  String get autoNameHint => 'Qué hace (opcional)';

  @override
  String get autoWhen => 'Cuando';

  @override
  String get autoOnlyIf => 'Solo si';

  @override
  String get autoThen => 'Entonces';

  @override
  String get autoEnabled => 'Activada';

  @override
  String get autoDelete => 'Eliminar automatización';

  @override
  String get autoSave => 'Guardar';

  @override
  String get autoDeviceChanges => 'Un dispositivo cambia';

  @override
  String get autoTimeComes => 'Llega una hora';

  @override
  String get autoDevice => 'Dispositivo';

  @override
  String get autoAbove => 'por encima de';

  @override
  String get autoBelow => 'por debajo de';

  @override
  String get autoClockTime => 'Hora';

  @override
  String get autoAt => 'A las';

  @override
  String get autoShift => 'Desfase en minutos (negativo es antes)';

  @override
  String get autoTownNone => 'Sin ciudad';

  @override
  String autoTownIs(Object town) {
    return 'Horas del sol para $town';
  }

  @override
  String get autoTownSet => 'Indicar ciudad';

  @override
  String get autoTownChange => 'Cambiar ciudad';

  @override
  String get autoDays => 'Días';

  @override
  String get autoNoConditions => 'Sin condiciones. Se ejecuta siempre.';

  @override
  String get autoAddHours => 'Entre horas';

  @override
  String get autoFrom => 'Desde';

  @override
  String get autoTo => 'Hasta';

  @override
  String get autoAddDeviceCondition => 'Un dispositivo está…';

  @override
  String get autoRunASceneOption => 'Ejecutar una escena';

  @override
  String get autoSetADevice => 'Ajustar un dispositivo';

  @override
  String get autoScene => 'Escena';

  @override
  String get autoTurnOffAgain => 'Volver a apagar';

  @override
  String get autoStaysAsSet => 'Se queda así';

  @override
  String autoOffAfterMinutes(Object minutes) {
    return '$minutes minutos después';
  }

  @override
  String get autoTownSearch => 'Ciudad';

  @override
  String get autoTownWhy =>
      'Solo para el amanecer y el atardecer. Se guarda en tu hub, nunca tu ubicación.';

  @override
  String get autoNewButton => 'Nueva automatización';

  @override
  String get autoEmptyBody =>
      'Aún no se ejecuta nada. Toca Nueva automatización para crear la primera.';

  @override
  String autoOnlyIfList(Object list) {
    return 'solo si $list';
  }

  @override
  String get autoEdit => 'Editar';

  @override
  String get autoNeverRan => 'nunca se ejecutó';

  @override
  String autoRanAt(Object time) {
    return 'se ejecutó $time';
  }

  @override
  String autoFreeCount(Object count, Object max) {
    return '$count de $max automatizaciones gratis';
  }

  @override
  String get autoRecentRuns => 'Últimas ejecuciones';

  @override
  String get autoDeleted => '(eliminada)';

  @override
  String autoCeilingTitle(Object count) {
    return '$count automatizaciones son gratis. ¿Quieres más?';
  }

  @override
  String get autoCeilingBody =>
      'ZigDash es gratis y de código abierto, hecho por una persona. Pro es un pago único: automatizaciones ilimitadas, historial de 7 y 30 días y los extras para tablet de pared. Tus automatizaciones siguen funcionando elijas lo que elijas.';

  @override
  String get autoCeilingSeePro => 'Ver Pro';

  @override
  String get engineRemove => 'Quitar del hub';

  @override
  String get engineRemoveTitle => '¿Quitar ZigDash Engine del hub?';

  @override
  String get engineRemoveBody =>
      'Las automatizaciones dejan de ejecutarse. Tus reglas se quedan en el hub, así que al reinstalar ZigDash Engine vuelven.';

  @override
  String get autoNoTargets =>
      'Este hogar aún no tiene luces, enchufes, interruptores ni persianas que controlar.';

  @override
  String get proGetAutomations =>
      'Automatizaciones ilimitadas; tres por hogar son gratis';

  @override
  String get proGetRemote =>
      'Control remoto desde cualquier lugar, a través del relay de ZigDash, sin cuota mensual';

  @override
  String get proRemoteFair =>
      'El acceso remoto está incluido mientras el relay de ZigDash funcione, para un hogar, hasta cinco teléfonos y un uso doméstico normal. Puede cambiar o terminar con aviso previo.';

  @override
  String get autoDeleteConfirm =>
      '¿Eliminar esta automatización? Deja de ejecutarse en tu hub.';

  @override
  String get statusConnectedRelay => 'Conectado · Fuera, vía ZigDash';

  @override
  String get shareHomeTitle => 'Compartir con otro teléfono';

  @override
  String get shareHomeSubtitle =>
      'Añade esta casa a otro teléfono con un código QR';

  @override
  String get shareHomeIntro =>
      'En el otro teléfono, en casa y en la misma Wi-Fi, escanea el código con la cámara. ZigDash añade esta casa con su acceso y tus paneles.';

  @override
  String get shareHomeLoginWarning =>
      'El código incluye el acceso al broker de esta casa. Se muestra 2 minutos; enséñalo solo a gente de confianza.';

  @override
  String get shareHomeShow => 'Mostrar el código';

  @override
  String get shareHomeAtHome =>
      'Conéctate primero en casa: compartir solo funciona en tu red doméstica.';

  @override
  String get shareHomeScanHint =>
      'Escanéalo con la cámara del otro teléfono. El código se oculta en 2 minutos.';

  @override
  String get shareHomeHide => 'Ocultar el código';

  @override
  String get shareHomeViaHa =>
      'Esta casa se conecta a través de Home Assistant. En el otro teléfono, instala ZigDash e inicia sesión con Home Assistant.';

  @override
  String get joinHomeTitle => 'Añadir una casa compartida';

  @override
  String get joinHomeInvalid =>
      'Este código no es una invitación de ZigDash o está dañado.';

  @override
  String joinHomeAlready(String name) {
    return '$name ya está en este teléfono.';
  }

  @override
  String get joinHomeOpen => 'Abrir';

  @override
  String joinHomeAsk(String name) {
    return '¿Añadir $name a este teléfono?';
  }

  @override
  String get joinHomeBody =>
      'ZigDash añade la casa con la misma conexión y acceso, y toma los paneles del otro teléfono. Mantén este teléfono en la Wi-Fi de casa.';

  @override
  String get joinHomeAdd => 'Añadir casa';

  @override
  String get joinHomeNoDashboards =>
      'Casa añadida. Los paneles no llegaron; tus dispositivos están en la pestaña Dispositivos.';

  @override
  String get remoteTitle => 'Control remoto';

  @override
  String get remoteSettingsSubtitle =>
      'Controla este hogar desde cualquier lugar, con Pro';

  @override
  String get remoteIntroTitle => 'Controla tu hogar desde cualquier lugar';

  @override
  String get remoteIntroBody =>
      'Tu hub mantiene una conexión con el relé de ZigDash. Fuera de casa, este teléfono llega a tus dispositivos a través de él. Todo se cifra en tu hub y tu teléfono, así que el relé no puede leer tus dispositivos ni lo que hacen.';

  @override
  String get remoteNeedsEngine =>
      'El control remoto funciona en ZigDash Engine. Instálalo antes en Automatizaciones.';

  @override
  String get remoteSetUp => 'Activar el control remoto';

  @override
  String get remoteNeedsPro => 'El control remoto es parte de Pro.';

  @override
  String get remoteNotAtHome => 'Actívalo en casa, conectado a tu broker.';

  @override
  String get remoteUnreachable =>
      'El relé de ZigDash no respondió. Inténtalo más tarde.';

  @override
  String get remoteRefused =>
      'El relé lo rechazó. Inténtalo de nuevo o informa del problema.';

  @override
  String get remoteOnTitle => 'El control remoto está activado';

  @override
  String get remoteOnBody =>
      'Fuera de casa, ZigDash se conecta por el relé solo.';

  @override
  String get remoteHubOnline => 'Tu hub está conectado al relé';

  @override
  String get remoteHubOffline => 'Tu hub no está conectado al relé';

  @override
  String get remoteTurnOff => 'Desactivar el control remoto';

  @override
  String get remoteViaRelayNow =>
      'Este teléfono está conectado por el relé ahora mismo.';

  @override
  String get remotePhones => 'Teléfonos con acceso remoto';

  @override
  String get remoteThisPhone => 'Este teléfono';

  @override
  String get remoteOtherPhone => 'Otro teléfono';

  @override
  String remotePhoneAdded(Object date) {
    return 'Añadido el $date';
  }

  @override
  String get remoteRemovePhone => 'Quitar';

  @override
  String get remoteRemovePhoneConfirm =>
      '¿Quitar este teléfono? Ya no podrá llegar a este hogar desde fuera.';

  @override
  String get remoteAddPhone => 'Añadir un teléfono';

  @override
  String get remoteAddPhoneHint =>
      'En casa, escanéalo con la cámara del otro teléfono. Abre ZigDash y activa allí el control remoto. Muéstralo solo a tus propios teléfonos.';

  @override
  String get remoteAddPhoneFailed =>
      'El relé no dio un acceso para otro teléfono. Un hogar puede tener hasta cinco.';

  @override
  String get remoteBackupSave => 'Guardar copia de la clave';

  @override
  String get remoteBackupRestore => 'Restaurar desde una copia de la clave';

  @override
  String get remoteBackupPassphrase => 'Frase de contraseña de la copia';

  @override
  String get remoteBackupPassphraseHint =>
      'Si pierdes este teléfono, la copia y esta frase devuelven el control remoto en uno nuevo. Usa al menos 8 caracteres y guarda la frase en otro sitio que el archivo.';

  @override
  String get remoteBackupPassphraseAsk =>
      'La frase que elegiste al guardar la copia.';

  @override
  String get remoteBackupPassphraseAgain => 'Repite la frase';

  @override
  String get remoteBackupSaved => 'Copia de la clave guardada';

  @override
  String get remoteBackupWrong => 'Esa frase no abre esta copia.';

  @override
  String get remoteBackupWrongFile =>
      'Eso no es una copia de clave de ZigDash.';

  @override
  String get remotePlayOnly =>
      'Por ahora el control remoto está en la versión de Google Play de ZigDash.';

  @override
  String get remotePairTitle => 'Añadir control remoto';

  @override
  String get remotePairBody =>
      '¿Qué hogar es este? ZigDash guarda el acceso remoto para él.';

  @override
  String get remotePairNoHomes =>
      'Configura primero este hogar en este teléfono, en casa. Luego escanea el código otra vez.';

  @override
  String get remotePairInvalid =>
      'Este código no es de control remoto de ZigDash, o se cortó.';

  @override
  String remotePairDone(Object home) {
    return 'Control remoto activado para $home';
  }

  @override
  String get remoteReconnectHub => 'Volver a conectar el hub';

  @override
  String get remoteTurnOffConfirm =>
      'Este teléfono deja el control remoto y tu hub se desconecta del relé. Una copia de clave guardada desde este teléfono deja de funcionar; los demás teléfonos conservan su acceso hasta que los quites.';

  @override
  String remoteHomeId(Object id) {
    return 'ID del hogar $id';
  }

  @override
  String get alertsHintTitle => 'Recibe avisos en este teléfono';

  @override
  String get alertsHintBody =>
      'Una fuga, humo, monóxido de carbono, un límite de lectura, una puerta abierta o batería baja pueden enviar una notificación a este teléfono, incluso con ZigDash cerrado.';

  @override
  String get alertsHintButton => 'Configurar alertas';

  @override
  String get alertsHintNotNow => 'Ahora no';

  @override
  String get guidedNoZ2mBody =>
      'Aquí responde un broker MQTT, pero Zigbee2MQTT no envía nada por él. Comprueba que Zigbee2MQTT está iniciado y usa este broker, y que el topic base coincide con su configuración. Si tus dispositivos Zigbee están en ZHA de Home Assistant, ZigDash no puede verlos: funciona con Zigbee2MQTT.';

  @override
  String devicesOtherBaseBody(String found, String current) {
    return 'Zigbee2MQTT está en este broker con el topic base «$found», pero esta casa busca «$current».';
  }

  @override
  String devicesUseBase(String found) {
    return 'Usar «$found»';
  }

  @override
  String get devicesChangeConnection => 'Cambiar conexión';

  @override
  String get updateAvailableTitle => 'Hay una nueva versión de ZigDash';

  @override
  String get updateAvailableBody =>
      'Se descarga mientras sigues usando ZigDash.';

  @override
  String get updateAvailableButton => 'Actualizar';

  @override
  String get updateDownloading => 'Descargando la actualización…';

  @override
  String get updateReadyTitle => 'Actualización descargada';

  @override
  String get updateReadyButton => 'Reiniciar para terminar';

  @override
  String get nfcWriteTag => 'Escribir en etiqueta NFC';

  @override
  String get nfcHoldTitle => 'Acerca una etiqueta al teléfono';

  @override
  String nfcHoldBody(String name) {
    return 'Acerca una pegatina NFC vacía a la parte trasera del teléfono. Al tocarla después se ejecutará $name.';
  }

  @override
  String get nfcWrittenTitle => 'Etiqueta lista';

  @override
  String nfcWrittenBody(String name) {
    return 'Toca esta etiqueta con el teléfono para ejecutar $name. Funciona con ZigDash cerrado.';
  }

  @override
  String get nfcFailedTitle => 'No se pudo escribir la etiqueta';

  @override
  String get nfcReadonlyBody =>
      'Esta etiqueta está bloqueada y no se puede cambiar. Prueba con otra.';

  @override
  String get nfcTooSmallBody =>
      'Esta etiqueta es demasiado pequeña. Usa una pegatina NTAG213 o mayor.';

  @override
  String get nfcFailedBody =>
      'Mantén la etiqueta quieta contra la parte trasera del teléfono e inténtalo de nuevo.';

  @override
  String get nfcOffTitle => 'El NFC está desactivado';

  @override
  String get nfcOffBody =>
      'Activa el NFC en los ajustes de Android y vuelve a intentarlo.';

  @override
  String get nfcNoneTitle => 'Este teléfono no tiene NFC';

  @override
  String get nfcNoneBody =>
      'Este teléfono no puede leer ni escribir etiquetas NFC.';

  @override
  String get nfcWriteAnother => 'Escribir otra etiqueta';

  @override
  String get nfcUnsupportedBody =>
      'Este teléfono no puede escribir este tipo de etiqueta (a menudo MIFARE Classic). Usa una pegatina NTAG213, 215 o 216.';

  @override
  String get nfcTagsTitle => 'Etiquetas NFC';

  @override
  String get nfcTagsSubtitle =>
      'Etiquetas que ejecutan una escena o cambian un dispositivo';

  @override
  String get nfcTagsEmpty =>
      'Aún no hay etiquetas. Mantén pulsada una tarjeta de escena, luz, enchufe o persiana y elige Escribir en etiqueta NFC.';

  @override
  String get nfcTagRunsScene => 'Ejecuta la escena';

  @override
  String get nfcTagSwitches => 'Enciende y apaga';

  @override
  String nfcTagWritten(String when) {
    return 'escrita $when';
  }

  @override
  String nfcTagLastTap(String when) {
    return 'último toque $when';
  }

  @override
  String get nfcTagNeverTapped => 'aún sin usar';

  @override
  String get nfcTagOffLabel => 'Desactivada';

  @override
  String get nfcTagRewrite => 'Reescribir';

  @override
  String get nfcTagForget => 'Quitar de la lista';

  @override
  String get nfcTagOffToast => 'Esta etiqueta está desactivada en ZigDash';

  @override
  String get nfcTagsNote =>
      'Una etiqueta desactivada no hace nada en este teléfono. Las escritas antes de esta lista no aparecen: reescríbelas una vez.';

  @override
  String get nfcPopupHeader => 'Etiqueta ZigDash';

  @override
  String get nfcPopupRunning => 'Ejecutando…';

  @override
  String get nfcPopupSwitching => 'Cambiando…';

  @override
  String get nfcPopupDone => 'Hecho';

  @override
  String get nfcPopupClosing => 'Se cierra en 2 segundos';

  @override
  String get nfcPopupUnreachable =>
      'Este teléfono no llega a la casa ahora mismo. Revisa el Wi-Fi o activa el control remoto.';

  @override
  String get nfcPopupOffBody =>
      'No se cambió nada. Vuelve a activarla en los ajustes de la casa, en Etiquetas NFC.';

  @override
  String get nfcPopupOpenApp => 'Abrir ZigDash';

  @override
  String get hubBackupTitle => 'Copia del hub';

  @override
  String get hubBackupSettingsSubtitle =>
      'Una copia diaria de la red y los nombres de Zigbee2MQTT';

  @override
  String get hubBackupIntro =>
      'ZigDash guarda una copia de los ajustes de Zigbee2MQTT, la red Zigbee y los nombres de los dispositivos de tu hub, para que un hub restablecido o borrado recupere su red. Cada día que abres ZigDash en casa se hace una copia nueva, y las 7 últimas se guardan en este teléfono.';

  @override
  String get hubBackupNone => 'Aún no hay copias';

  @override
  String hubBackupLast(String when) {
    return 'Última copia: $when';
  }

  @override
  String get hubBackupNow => 'Hacer copia ahora';

  @override
  String get hubBackupMade => 'Copia hecha.';

  @override
  String get hubBackupRefused =>
      'Zigbee2MQTT en este hub no puede hacer copias.';

  @override
  String get hubBackupNoAnswer =>
      'Zigbee2MQTT no respondió. Comprueba que está en marcha y vuelve a intentarlo.';

  @override
  String get hubBackupOffline =>
      'Este hogar no está conectado ahora. Conéctate y vuelve a intentarlo.';

  @override
  String get hubBackupAway =>
      'Las copias se hacen en casa: el relay no las transporta.';

  @override
  String get hubBackupNoBroker =>
      'Este hogar se conecta por la página web de Zigbee2MQTT. Las copias necesitan su bróker MQTT.';

  @override
  String get hubBackupKept => 'Guardadas en este teléfono';

  @override
  String get hubBackupSaveCopy => 'Guardar una copia';

  @override
  String get hubBackupSaved => 'Copia guardada.';

  @override
  String get hubBackupUnreadable =>
      'Esta copia no se puede abrir en este teléfono.';

  @override
  String get hubBackupRestoreNote =>
      'Restaurar devuelve una copia al hub y reinicia Zigbee2MQTT. Guardar una copia te da el zip de copia de Zigbee2MQTT para guardarlo en otro sitio.';

  @override
  String get hubBackupPrivate =>
      'Una copia contiene la clave de tu red Zigbee. Guarda las copias en privado.';

  @override
  String get hubBackupRestore => 'Restaurar';

  @override
  String get hubBackupRestoreTitle => '¿Restaurar esta copia?';

  @override
  String hubBackupRestoreBody(String when) {
    return 'Los ajustes de Zigbee2MQTT, la red Zigbee y la lista de dispositivos vuelven al $when. Zigbee2MQTT se reinicia, lo que tarda alrededor de un minuto. Los dispositivos emparejados después de esta copia tendrán que emparejarse de nuevo.';
  }

  @override
  String get hubBackupRestoreExtensions =>
      'Para escribir la copia, ZigDash añade a Zigbee2MQTT una pequeña extensión de un solo uso. Si las extensiones están desactivadas, primero las activa, lo que reinicia Zigbee2MQTT una vez más.';

  @override
  String get hubBackupRestoreStageAllow =>
      'Permitiendo extensiones y reiniciando Zigbee2MQTT…';

  @override
  String get hubBackupRestoreStageSend => 'Enviando la copia al hub…';

  @override
  String get hubBackupRestoreStageRestart =>
      'Zigbee2MQTT está arrancando de nuevo con la copia…';

  @override
  String get hubBackupRestored =>
      'Restaurado. Zigbee2MQTT funciona con la copia.';

  @override
  String get hubBackupRestoreNotWritten =>
      'La restauración no se completó y no se cambió nada en el hub. Vuelve a intentarlo.';

  @override
  String get hubBackupRestoreRefused =>
      'Zigbee2MQTT no aceptó la extensión de restauración de ZigDash. No se cambió nada en el hub.';

  @override
  String get hubBackupRestoreNotBack =>
      'La copia se escribió, pero Zigbee2MQTT no ha vuelto a arrancar. Reinícialo en el hub y compruébalo aquí.';

  @override
  String get guideIntro => 'Vamos a encontrarlo juntos, paso a paso.';

  @override
  String guideStep(int step, int total) {
    return 'Paso $step de $total';
  }

  @override
  String get guideNotHelped => 'No ha servido';

  @override
  String get guideBack => 'Atrás';

  @override
  String get guideSkipToHelp => 'Ir a la ayuda';

  @override
  String get guideVpnTitle => 'Desactiva la VPN';

  @override
  String get guideIsolatedTitle => 'Conéctate a tu Wi-Fi principal';

  @override
  String get guideHubTitle => 'Tu hub está aquí';

  @override
  String get guideWhichTitle => '¿Qué abres para añadir un dispositivo Zigbee?';

  @override
  String get guideWhichHa => 'Home Assistant';

  @override
  String get guideWhichZ2m => 'La página de Zigbee2MQTT';

  @override
  String get guideWhichSmlight => 'La página de mi hub SMLIGHT';

  @override
  String get guideWhichNothing => 'Nada todavía';

  @override
  String get guideHaTitle => 'Inicia sesión en Home Assistant';

  @override
  String get guideHaBody =>
      'ZigDash puede conectarse a través de Home Assistant con el usuario que ya usas allí. No hace falta la contraseña del broker.';

  @override
  String get guideZhaTitle => '¿Usas ZHA?';

  @override
  String get guideRunningTitle => '¿Está funcionando Zigbee2MQTT?';

  @override
  String get guideNotYetTitle => 'Primero configura Zigbee2MQTT';

  @override
  String get guideZ2mPageTitle => 'Abre la página de Zigbee2MQTT';

  @override
  String get guideZ2mPageBody =>
      'ZigDash pregunta a Zigbee2MQTT dónde está su broker. Escribe la dirección de la página tal como la muestra el navegador, por ejemplo 192.168.1.20:8080.';

  @override
  String get guideWiderTitle => 'Buscar en toda la red';

  @override
  String get guideWiderBody =>
      'ZigDash ha buscado en las direcciones cercanas a tu móvil. El Wi-Fi mesh y los routers grandes usan más. Buscar en todas tarda alrededor de un minuto.';

  @override
  String get guideAddressTitle => 'Escribe la dirección tú mismo';

  @override
  String get guideHelpTitle => 'Te ayudamos';

  @override
  String get guideHelpBody =>
      '¿Sigue sin aparecer? No te rindas aquí. Pregunta a tu asistente de IA con el resumen que prepara ZigDash, o pregúntanos: respondemos a todos los mensajes.';

  @override
  String get loginGuideTitle => '¿Sin usuario MQTT? Crea uno';

  @override
  String get loginGuidePick => '¿Dónde funciona tu broker?';

  @override
  String get loginGuideHa1 =>
      'En Home Assistant, abre tu perfil (tu nombre abajo en la barra lateral) y activa el Modo avanzado.';

  @override
  String get loginGuideHa2 =>
      'Ve a Ajustes › Personas, abre la pestaña Usuarios y toca Añadir usuario.';

  @override
  String get loginGuideHa3 =>
      'Ponle un nombre, por ejemplo zigdash, una contraseña y créalo. No hace falta que sea administrador.';

  @override
  String get loginGuideHa4 =>
      'Escribe aquí su nombre de usuario (el de Nombre de usuario, en minúsculas, no el nombre visible) y su contraseña. Los nombres homeassistant y addons no funcionan.';

  @override
  String get loginGuidePi1 =>
      'Zigbee2MQTT ya inicia sesión: su configuration.yaml tiene el usuario y la contraseña en mqtt. Puedes usar esos.';

  @override
  String get loginGuidePi2 =>
      'O crea un usuario nuevo en el equipo donde funciona Mosquitto. Pide la contraseña dos veces:';

  @override
  String get loginGuidePi3 => 'Después reinicia Mosquitto:';

  @override
  String get loginGuidePi4 =>
      'En Docker, ejecuta ambos dentro del contenedor, con el archivo que mosquitto.conf indica en password_file:';

  @override
  String get loginGuideSmlight1 =>
      'Abre la página web del hub y ve a Settings › MQTT.';

  @override
  String get loginGuideSmlight2 =>
      'Copia el usuario y la contraseña que aparecen, o activa Allow Anonymous y guarda.';

  @override
  String get loginGuideSmlight3 =>
      'Con Allow Anonymous activado no hace falta usuario:';

  @override
  String get loginTryAnonymous => 'Probar sin usuario';

  @override
  String get loginCopied => 'Copiado';

  @override
  String shortcutNudge(Object name) {
    return 'Controla $name sin abrir ZigDash';
  }

  @override
  String get shortcutNudgeLater => 'Ahora no';

  @override
  String get shortcutNudgeTile => 'Ajustes rápidos';

  @override
  String get shortcutNudgeWidget => 'Pantalla de inicio';

  @override
  String get haWhereAsk => '¿Dónde abres Home Assistant?';

  @override
  String get haWhereHome => 'En casa';

  @override
  String get haWhereNabuCasa => 'Nabu Casa';

  @override
  String get haWhereDuckDns => 'DuckDNS';

  @override
  String get haWhereOwnDomain => 'Dominio propio / Cloudflare';

  @override
  String get haWhereHomeHelp =>
      'En casa, su dirección es como 192.168.1.20:8123. Búscala en Home Assistant en Ajustes › Sistema › Red, o en la app de Home Assistant en Ajustes › App complementaria › tu servidor. Este teléfono debe estar en la misma Wi-Fi.';

  @override
  String get haWhereNabuCasaHelp =>
      'En Home Assistant, abre Ajustes › Home Assistant Cloud y copia la dirección de Acceso remoto: https://….ui.nabu.casa. Funciona desde cualquier lugar.';

  @override
  String get haWhereDuckDnsHelp =>
      'El nombre que elegiste en duckdns.org, con el puerto de Home Assistant: myhome.duckdns.org:8123. Funciona desde cualquier lugar.';

  @override
  String get haWhereOwnDomainHelp =>
      'La dirección con la que abres Home Assistant fuera de casa, como ha.example.com. Con un túnel de Cloudflare, es el nombre de host que configuraste para Home Assistant en Cloudflare. Funciona desde cualquier lugar.';

  @override
  String get remoteNowTitle => 'Cómo llega este teléfono a casa';

  @override
  String remoteNowHome(String address) {
    return 'En casa, directo a tu broker en $address';
  }

  @override
  String remoteNowHomePage(String address) {
    return 'En casa, por la página de Zigbee2MQTT en $address';
  }

  @override
  String remoteNowHomeHa(String address) {
    return 'En casa, por Home Assistant en $address';
  }

  @override
  String remoteNowOwn(String address) {
    return 'Fuera de casa, por tu propia dirección $address';
  }

  @override
  String get remoteNowRelay => 'Fuera de casa, por el relé de ZigDash';

  @override
  String get remoteNowOffline => 'Sin conexión con tu casa ahora mismo';

  @override
  String get remoteWaysTitle => 'Dos formas de llegar a casa desde fuera';

  @override
  String get remoteWayOwnTitle => 'Tu propia dirección';

  @override
  String remoteWayOwnSet(String address) {
    return 'Gratis. Configurada: $address.';
  }

  @override
  String get remoteWayOwnUnset =>
      'Gratis. Tailscale, una VPN o un puerto redirigido: añade su dirección a la conexión de esta casa.';

  @override
  String get remoteWayRelayBody =>
      'Por el relé cifrado de ZigDash. Sin VPN y sin abrir nada en el router. Parte de Pro.';

  @override
  String get remoteStepsTitle => 'Qué hace falta';

  @override
  String get remoteStepEngine => 'ZigDash Engine en tu hub (gratis)';

  @override
  String get remoteStepEngineInstall =>
      'Aún no está instalado. Instálalo en Automatizaciones.';

  @override
  String get remoteStepEngineTooOld =>
      'El Zigbee2MQTT de este hub es demasiado antiguo. Actualiza antes Zigbee2MQTT.';

  @override
  String get remoteStepEngineLater => 'Se comprueba cuando estés en casa';

  @override
  String get remoteStepEngineSeen =>
      'Instalado la última vez que este teléfono vio tu hub';

  @override
  String get remoteStepDone => 'Hecho';

  @override
  String get remoteStepProNeeded => 'Un solo pago, sin cuota mensual';

  @override
  String get remoteStepOnLater => 'Actívalo cuando estés en casa';

  @override
  String remoteSeePro(String price) {
    return 'Ver Pro · $price';
  }

  @override
  String get remoteUnfitHa =>
      'A esta casa se llega por Home Assistant. Fuera de casa funciona cuando funciona tu dirección de Home Assistant.';

  @override
  String get remoteUnfitZ2m =>
      'A esta casa se llega por la página de Zigbee2MQTT. El control remoto necesita una casa conectada a su broker.';

  @override
  String proSale(int percent, String date) {
    return 'Oferta: $percent % de descuento hasta el $date';
  }

  @override
  String proSaleNoEnd(int percent) {
    return 'Oferta: $percent % de descuento';
  }

  @override
  String get proSaleEnded => 'La oferta ha terminado. Este es el precio ahora.';

  @override
  String get saleCardRemote =>
      'ZigDash Pro: controla tu casa desde cualquier lugar y más.';

  @override
  String get saleCardHomeAssistant =>
      'ZigDash Pro: historial más largo, más automatizaciones y más.';

  @override
  String get historyOnTitle => 'Mira tu casa a lo largo de los días';

  @override
  String get historyOnBody =>
      'Activa el historial para ver temperaturas, consumo y puertas a lo largo de días y semanas, no solo ahora. ZigDash Engine graba en tu hub, aunque el móvil esté apagado.';

  @override
  String get historyOnTurnOn => 'Activar historial';

  @override
  String get historyOnLater => 'Ahora no';

  @override
  String get historyOnWorking => 'Activando el historial…';

  @override
  String get historyOnConsentBody =>
      'ZigDash Engine graba el historial en tu hub, así sigue aunque el móvil esté apagado. Tu Zigbee2MQTT bloquea complementos, como las instalaciones nuevas: ZigDash activaría «Permitir JavaScript externo» y lo reiniciaría.';

  @override
  String get historyOnAllow => 'Permitir y reiniciar';

  @override
  String get historyOnBrokerBody =>
      'El historial se graba a través de tu broker MQTT. ZigDash llega a esta casa por la página de Zigbee2MQTT, así que añade primero el broker.';

  @override
  String get historyOnAddBroker => 'Añadir el broker';

  @override
  String get historyOnPhoneBody =>
      'Tu hub no puede ejecutar ZigDash Engine. Este móvil puede grabar en su lugar mientras ZigDash esté abierto: mejor en una tablet de pared siempre encendida.';

  @override
  String get historyOnPhone => 'Grabar en este móvil';

  @override
  String get proTrialStartedTitle => 'Pro está activo 14 días';

  @override
  String get proTrialOfferTitle => 'Prueba ZigDash Pro gratis durante 14 días';

  @override
  String get proTrialWhat =>
      'Historial de 7 y 30 días, los extras de la tablet de pared y más de tres automatizaciones.';

  @override
  String get proTrialNoPayment => 'Sin pago, nada se renueva.';

  @override
  String get proTrialStart => 'Empezar la prueba';

  @override
  String get proTrialEndingTitle => 'Tu prueba de Pro termina en 2 días';

  @override
  String proTrialKeep(String price) {
    return 'Quedarme con Pro · $price';
  }

  @override
  String get proTrialUsedHistory => 'el historial semanal y mensual';

  @override
  String get proTrialUsedWall => 'los extras de la tablet de pared';

  @override
  String get proTrialUsedAutomation => 'más de tres automatizaciones';

  @override
  String proTrialYouUsed(String features) {
    return 'Usaste $features.';
  }

  @override
  String get proTrialAfterEnd =>
      'Al terminar, todo lo que configuraste se queda; las vistas de semana y mes y las automatizaciones nuevas a partir de la cuarta necesitan Pro.';

  @override
  String proTrialDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Prueba: quedan $days días',
      one: 'Prueba: queda 1 día',
    );
    return '$_temp0';
  }

  @override
  String get proTrialEnded =>
      'Tu prueba terminó. Todo lo que configuraste sigue ahí.';

  @override
  String get engineSlimCard =>
      'Las automatizaciones se ejecutan en tu hub con ZigDash Engine. ZigDash lo instala allí cuando guardas la primera.';

  @override
  String get engineAwayMakeAtHome =>
      'Crea automatizaciones en casa: entonces ZigDash instala su Engine en tu hub, por tu red de casa.';

  @override
  String get engineSheetSource => 'Ver su código en GitHub';

  @override
  String get engineSheetTitle => 'ZigDash Engine ejecuta tus automatizaciones';

  @override
  String get engineSheetBody =>
      'ZigDash Engine es un único archivo de código abierto que ZigDash añade a la carpeta de Zigbee2MQTT en tu hub. Ejecuta tus automatizaciones allí, con el teléfono apagado. Puedes quitarlo cuando quieras desde la pestaña Automatizaciones.';

  @override
  String get engineSheetInstallSave => 'Instalar y guardar';

  @override
  String get engineSheetSaveOnly => 'Guardar sin ejecutar';

  @override
  String get engineSheetSave => 'Guardar';

  @override
  String get engineSheetNoAnswer =>
      'Zigbee2MQTT en tu hub no respondió a tiempo, así que ZigDash no puede instalar su Engine ahora. Guarda ahora e instálalo desde la pestaña Automatizaciones cuando tu hub responda.';

  @override
  String get engineSheetSavedNotRunning =>
      'Tu automatización está guardada. Se ejecutará cuando ZigDash Engine esté en tu hub.';

  @override
  String get engineWaitingTitle =>
      'Guardadas antes, esperando a ZigDash Engine';

  @override
  String get engineWaitingRun => 'Se ejecutará al instalar';

  @override
  String get engineWaitingPaused => 'Sigue en pausa';

  @override
  String get autoNotRunTitle => 'Ninguna se ejecuta todavía';

  @override
  String get autoNotRunBody =>
      'No se ejecuta: ZigDash Engine no está en tu hub. Hasta entonces las guarda tu broker MQTT, y un broker sin persistencia las pierde al reiniciarse.';

  @override
  String get autoNotRunning => 'No se ejecuta';

  @override
  String get historyUsePhoneInstead => 'Usar este teléfono';

  @override
  String get chatTitle => 'Chat (beta)';

  @override
  String get chatRowReady => 'Habla con tu casa desde Telegram';

  @override
  String get chatRowNoPro => 'Parte de ZigDash Pro (no incluido en la prueba)';

  @override
  String get chatRowNoRemote => 'Activa primero el control remoto';

  @override
  String get chatRowNoEngine => 'Necesita ZigDash Engine en tu hub';

  @override
  String get chatIntroTitle => 'Habla con tu casa desde Telegram';

  @override
  String get chatIntroBody =>
      'Envía al bot ZigDash Home en Telegram un mensaje como «¿está abierta la puerta de atrás?» o «cierra la persiana de la oficina», y tu casa responde. Lee lo que informan tus dispositivos y su historial; con Leer y controlar, también puede encender o apagar las luces, persianas, interruptores, enchufes y termostatos que elijas.';

  @override
  String get chatIntroNever =>
      'Nunca abre, cierra ni cambia cerraduras, válvulas ni sirenas, y nunca cambia automatizaciones ni ajustes: para eso te dice que abras ZigDash.';

  @override
  String get chatIntroBeta =>
      'Gratis durante la beta: hasta 300 mensajes al mes para esta casa.';

  @override
  String get chatIntroWho =>
      'Quién lee los mensajes: Telegram, que los transporta; nuestro servidor en la UE, que guarda la conversación 24 horas; y Anthropic (Claude) en EE. UU., que escribe las respuestas. Lo que Chat lee de tu casa sigue el mismo camino.';

  @override
  String get chatPolicy => 'Cómo trata Chat tus datos';

  @override
  String get chatLinkedTitle => 'Cuentas vinculadas';

  @override
  String get chatLinkedNone =>
      'Aún no hay ninguna cuenta de Telegram vinculada.';

  @override
  String get chatLinkedLoadFailed =>
      'No se pudieron cargar las cuentas vinculadas. Comprueba la conexión a internet.';

  @override
  String chatLinkedLine(String scope, String when) {
    return '$scope · usado por última vez $when';
  }

  @override
  String chatLinkedNeverUsed(String scope) {
    return '$scope · aún sin usar';
  }

  @override
  String get chatRemove => 'Quitar';

  @override
  String chatRemoveTitle(String name) {
    return '¿Quitar $name?';
  }

  @override
  String get chatRemoveBody =>
      'Esta cuenta de Telegram ya no podrá llegar a tu casa, y su conversación se borra.';

  @override
  String get chatRemovedLater =>
      'Quitada. Tu hub la olvidará la próxima vez que ZigDash esté abierto en casa.';

  @override
  String get chatAuditTitle => 'Lo que hizo Chat';

  @override
  String get chatAuditShow => 'Mostrar';

  @override
  String get chatAuditEmpty => 'Nada todavía.';

  @override
  String get chatAuditFailed => 'Tu hub no respondió. Inténtalo más tarde.';

  @override
  String chatAuditSent(String what) {
    return 'ajustado: $what';
  }

  @override
  String get chatAuditNotSent => 'no se pudo enviar';

  @override
  String get chatLinkNew => 'Vincular una cuenta de Telegram';

  @override
  String get chatLinkAnother => 'Vincular otra cuenta de Telegram';

  @override
  String get chatScopeRead => 'Leer';

  @override
  String get chatScopeReadHelp => 'Responde preguntas. No cambia nada.';

  @override
  String get chatScopeControl => 'Leer y controlar';

  @override
  String get chatScopeControlHelp =>
      'También acciona los dispositivos que elijas abajo.';

  @override
  String get chatControlsTitle => 'Qué puede accionar Chat';

  @override
  String get chatControlsHelp =>
      'Activados al principio: las luces y persianas de tus paneles. Desactivados al principio: interruptores y enchufes (pueden alimentar una estufa, un calentador o una bomba), termostatos, portones y puertas de garaje. Las cerraduras, válvulas y sirenas nunca aparecen.';

  @override
  String get chatControlsEmpty => 'Aún no hay dispositivos para elegir.';

  @override
  String get chatKindLight => 'Luz';

  @override
  String get chatKindCover => 'Persiana';

  @override
  String get chatKindSwitch => 'Interruptor o enchufe';

  @override
  String get chatKindThermostat => 'Termostato';

  @override
  String get chatGateNote => 'portón o puerta, desactivado al principio';

  @override
  String get chatAgeAndAccount =>
      'Cada persona vincula su propia cuenta de Telegram, con su propio alcance. Las personas vinculadas deben tener 16 años o más. Quien use una cuenta de Telegram vinculada puede hacer lo que su alcance permite. Incluso Leer muestra si hay alguien en casa y qué puertas y ventanas están abiertas.';

  @override
  String get chatEngineOld =>
      'ZigDash Engine se está actualizando en tu hub a la versión con Chat. Inténtalo de nuevo en un minuto.';

  @override
  String get chatLinkButton => 'Vincular Telegram';

  @override
  String get chatLinkAway =>
      'Vincula en casa: ZigDash lo configura en tu hub a través de tu red doméstica.';

  @override
  String get chatCodeTitle => 'Termina en Telegram';

  @override
  String get chatCodeBody =>
      'En Telegram, toca Iniciar en el bot ZigDash Home. Te envía un código de 4 dígitos: escríbelo aquí en 10 minutos.';

  @override
  String get chatCodeHint => 'Código de 4 dígitos';

  @override
  String get chatCodeConfirm => 'Confirmar';

  @override
  String get chatOpenTelegram => 'Abrir Telegram de nuevo';

  @override
  String get chatLinkedDone =>
      'Vinculada. Envía un mensaje al bot para probarlo.';

  @override
  String get chatFailUnreachable =>
      'No se pudo conectar con los servidores de ZigDash. Comprueba la conexión a internet e inténtalo de nuevo.';

  @override
  String get chatFailLogin =>
      'El relay no aceptó el acceso remoto de este teléfono. Abre Control remoto, desactívalo y vuelve a activarlo.';

  @override
  String get chatFailPurchase =>
      'Google Play no confirma una compra de ZigDash Pro para esta casa.';

  @override
  String get chatFailTooMany =>
      'Demasiados intentos. Inténtalo de nuevo en una hora.';

  @override
  String get chatFailExpired => 'El código caducó. Empieza de nuevo.';

  @override
  String get chatFailWrongCode =>
      'Ese no es el código que envió el bot. Revísalo e inténtalo de nuevo.';

  @override
  String get chatFailRefused => 'No funcionó. Inténtalo más tarde.';

  @override
  String get chatFailNotClaimed =>
      'El bot aún no ha recibido el código. Abre Telegram, toca Iniciar en el bot ZigDash Home y escribe el código que te envíe.';

  @override
  String chatFailWrongCodeLeft(int count) {
    return 'Ese no es el código que envió el bot. Intentos restantes: $count.';
  }

  @override
  String get founderCodeAsk => '¿Tienes un código de fundador?';

  @override
  String get founderCodeLabel => 'Código de fundador';

  @override
  String get founderCodeUse => 'Usar el código';

  @override
  String get founderCodeAtHome =>
      'Introdúcelo en casa, con ZigDash Engine en tu hub: ZigDash configura el control remoto por tu red doméstica.';

  @override
  String get founderCodeWrong =>
      'Ese no es un código de fundador. Revísalo e inténtalo de nuevo.';

  @override
  String get founderCodeUsed =>
      'Ese código ya se usó. Cada código vale una vez.';

  @override
  String get founderCodeDeadline =>
      'Ya pasó la fecha para introducir ese código. Pide más tiempo desde Obtener ayuda.';

  @override
  String get founderCodeRevoked => 'Ese código se retiró.';

  @override
  String founderCodeDone(String date) {
    return 'Tu pase de fundador está activo: control remoto y Chat para esta casa hasta el $date.';
  }

  @override
  String founderEndsOn(String date) {
    return 'Tu pase de fundador termina el $date. Con ZigDash Pro conservas el control remoto y Chat, sin volver a configurar nada.';
  }

  @override
  String get founderGetPro => 'Obtener Pro';

  @override
  String founderEnded(String date) {
    return 'Tu pase de fundador terminó el $date. ZigDash Pro recupera el control remoto y Chat, sin volver a configurar nada.';
  }

  @override
  String get founderEndedNoDate =>
      'Tu pase de fundador terminó. ZigDash Pro recupera el control remoto y Chat, sin volver a configurar nada.';

  @override
  String get founderDeleted =>
      'El pase de fundador de esta casa terminó y su control remoto se eliminó.';

  @override
  String get remoteRemoved =>
      'El control remoto de esta casa se eliminó del relé.';

  @override
  String get founderSetUpWithPro => 'Configurar con Pro';

  @override
  String get founderUseProTitle => '¿Usar tu compra de Pro para esta casa?';

  @override
  String get founderUseProBody =>
      'El control remoto y Chat de esta casa pasan a tu compra de Pro: los mismos teléfonos y vínculos de Chat, sin volver a configurar nada. Una compra cubre una casa.';

  @override
  String get founderUsePro => 'Usar Pro para esta casa';

  @override
  String get founderUpgraded => 'Esta casa ya funciona con tu compra de Pro.';

  @override
  String get founderUpgradeTaken => 'Esa compra ya pertenece a otra casa.';

  @override
  String get founderUpgradeFailed =>
      'No se pudo pasar esta casa a tu compra de Pro. Inténtalo más tarde.';

  @override
  String get remoteHubRefused => 'El relé rechazó el inicio de sesión del hub';

  @override
  String get chatRowPassEnded =>
      'El pase de fundador terminó: aún puedes quitar vínculos';

  @override
  String get chatFailPassEnded =>
      'El pase de fundador de esta casa terminó, así que no se pueden vincular cuentas de Telegram nuevas.';

  @override
  String get gateChipClosed => 'Cerrada';

  @override
  String get gateChipOpen => 'Abierta';

  @override
  String get gateChipOpening => 'Abriendo';

  @override
  String get gateChipNoSensor => 'Sin sensor';

  @override
  String get gateChipUnknown => 'Desconocido';

  @override
  String get gateChipNotPressed => 'No pulsado';

  @override
  String get gateChipCantReach => 'Sin conexión con la puerta';

  @override
  String get gateChipNotResponding => 'No responde';

  @override
  String get gateChipUpdateApp => 'Actualiza ZigDash';

  @override
  String get gateChipChecking => 'Comprobando…';

  @override
  String get gateActionOpen => 'Abrir puerta';

  @override
  String get gateActionHold => 'Mantén para pulsar';

  @override
  String get gateActionPressed => 'Pulsado';

  @override
  String get gateActionTryAgain => 'Reintentar';

  @override
  String get gateActionPressing => 'Pulsando…';

  @override
  String get gateWarnMayClose => 'Puede parar o cerrar la puerta';

  @override
  String gateHoldSemantics(String warning) {
    return 'Mantén pulsado para accionar la puerta. $warning';
  }

  @override
  String get gateActionPress => 'Pulsar';

  @override
  String gatePressSemantics(String warning) {
    return 'Acciona la puerta. $warning';
  }

  @override
  String get gateOneTap => 'Pulsar con un toque';

  @override
  String get gatePinWrong => 'PIN incorrecto';

  @override
  String get gateSetupBack => 'Atrás';

  @override
  String get gateSetupNext => 'Siguiente';

  @override
  String get gateSetupDone => 'Hecho';

  @override
  String get gateSetupEnterPin => 'Introduce el PIN de la puerta';

  @override
  String get gateSetupPinLabel => 'PIN';

  @override
  String get gateSetupTestTitle => 'Prueba el relé';

  @override
  String get gateSetupTestBody =>
      'Primero desconecta el cable del relé de la placa de la puerta.';

  @override
  String get gateSetupTestButton => 'Cable desconectado: probar';

  @override
  String get gateSetupTestAgain => 'Probar de nuevo';

  @override
  String gateSetupTestWorks(String seconds) {
    return 'Funciona: se apagó solo tras $seconds s';
  }

  @override
  String get gateSetupTestDidNotEnd =>
      'El relé no terminó la pulsación por sí mismo';

  @override
  String get gateSetupTestNoAnswer => 'El relé no responde';

  @override
  String get gateSetupTestSettings =>
      'El relé no guardó sus ajustes de encendido';

  @override
  String get gateSetupInputTitle => 'Pulsa dos veces';

  @override
  String get gateSetupInputBody =>
      'Conecta el cable. Puerta cerrada, nadie cerca.';

  @override
  String get gateSetupPress => 'Pulsar';

  @override
  String get gateSetupPressAgain => 'Pulsar otra vez';

  @override
  String gateSetupPressAgainIn(int seconds) {
    return 'Pulsar otra vez en $seconds s';
  }

  @override
  String get gateSetupPress1Done =>
      'Pulsación 1: hecha. Pulsa otra vez mientras se mueve.';

  @override
  String get gateSetupAfterSecond => 'Tras la segunda pulsación, la puerta…';

  @override
  String get gateSetupStopped => 'Se paró o retrocedió';

  @override
  String get gateSetupKeptOpening => 'Siguió abriéndose';

  @override
  String get gateSetupDidNotMove => 'No se movió: revisa el cableado';

  @override
  String get gateSetupFullyOpenBody =>
      'Espera a que esté abierta del todo y pulsa una vez más.';

  @override
  String get gateSetupAfterFullyOpen => 'Tras esa pulsación, la puerta…';

  @override
  String get gateSetupStayedOpen => 'Se quedó abierta';

  @override
  String get gateSetupInputOpen => 'Entrada ABRIR: un toque abre';

  @override
  String get gateSetupInputStep => 'Entrada paso a paso';

  @override
  String get gateSetupSensorTitle => 'Sensor de puerta';

  @override
  String get gateSetupSensorBody =>
      'Espera a que la puerta esté cerrada del todo.';

  @override
  String get gateSetupNoSensor => 'Sin sensor';

  @override
  String get gateSetupNoSensorStep => 'Cada pulsación necesita mantener 1 s';

  @override
  String get gateSetupSensorWaiting => 'Esperando';

  @override
  String get gateSetupSensorReady => 'Listo';

  @override
  String get gateSetupSaveFailed => 'No se pudo guardar en el hub';

  @override
  String get gateSetupBlockersTitle => 'Antes de empezar';

  @override
  String get gateSetupCheckAgain => 'Comprobar de nuevo';

  @override
  String get gateSetupBlockEngineOff => 'Activa ZigDash Engine';

  @override
  String get gateSetupBlockNotHome => 'Conéctate al Wi-Fi de casa';

  @override
  String get gateSetupBlockRule =>
      'Quita las reglas, programaciones y cierre automático que usan este relé';

  @override
  String get gateSetupBlockGroup => 'Saca este relé de sus grupos Zigbee';

  @override
  String get gateSetupErrExpired =>
      'Pasó demasiado tiempo: pulsa dos veces de nuevo';

  @override
  String get gateSetupErrNoAnswer => 'El hub no respondió';

  @override
  String get gateSetupRewire =>
      'Revisa el cableado y pulsa dos veces de nuevo.';

  @override
  String get gateSetupFullyOpenPress => 'Abierta del todo: pulsar';

  @override
  String get gateSetupSensorClosedButton => 'Cerrada del todo';

  @override
  String get gateSetupSensorCycle =>
      'Ahora ábrela y ciérrala de nuevo con su propio mando.';

  @override
  String get gateSetupSensorClosedAgain => 'Cerrada otra vez';

  @override
  String get gateSetupSensorMismatch =>
      'El sensor no coincidió. Cierra la puerta del todo y empieza de nuevo.';

  @override
  String get gateSetupSensorNoReading => 'Aún no hay lectura del sensor';

  @override
  String get gateSetupErrPinExists =>
      'Esta casa ya tiene un PIN de la puerta: introdúcelo';

  @override
  String get gateSetupStartAgain => 'Empezar de nuevo';

  @override
  String get gateSetupStillOpen =>
      'Aún guardado como entrada ABRIR: inténtalo de nuevo';

  @override
  String get shortcutGateOpenApp => 'Abre ZigDash para pulsar';

  @override
  String get shortcutGateJustPressed => 'Pulsado hace un momento';

  @override
  String get shortcutAppOnly => 'Solo en la app';

  @override
  String get scenesGatesSkipped => 'Las puertas quedan fuera de las escenas';

  @override
  String get controlGateRefused => 'Las puertas se abren desde su mosaico';

  @override
  String get controlNotSent => 'Cambio no enviado, inténtalo de nuevo';

  @override
  String get panelFormGateTopic => 'Este topic puede accionar una puerta';

  @override
  String get gateSetupEntry => 'Este relé abre una puerta';

  @override
  String get pairChipDevice => 'Dispositivo';

  @override
  String get pairChipGate => 'Puerta';

  @override
  String get gatePairSetUp => 'Configurar';

  @override
  String get gatePairSettingUp => 'Configurando…';

  @override
  String get gatePairAlreadyGate => 'Ya es una puerta';

  @override
  String get gatePairNotRelay => 'No es un interruptor de puerta';

  @override
  String get pairFailed => 'Falló el emparejamiento';

  @override
  String get pairNothingJoined => 'No se unió nada';

  @override
  String get gateDefaultName => 'Puerta';

  @override
  String get gatePageSetup => 'Configuración de la puerta';

  @override
  String get gatePageSettings => 'Ajustes de la puerta';

  @override
  String get gateNotifications => 'Alertas de la puerta';

  @override
  String get gateNotificationsSetUp => 'Configurar alertas';

  @override
  String gateLastSeen(String age) {
    return 'Visto por última vez $age';
  }

  @override
  String get gateCauseHubOff => 'El hub está apagado';

  @override
  String get gateCauseHubOutdated => 'El hub necesita una actualización';

  @override
  String get gateCauseHubNotSetUp => 'Hay que configurar el hub';

  @override
  String get gateCauseSettingsMissing =>
      'Faltan los ajustes de la puerta en el hub';

  @override
  String get gateSetupInputBodyAgain => 'Puerta cerrada, nadie cerca.';

  @override
  String get gateEngineTurnOn => 'Activar';

  @override
  String get gateEngineUpdate => 'Actualizar';

  @override
  String get gateChipAtHomeOnly => 'Solo en casa';

  @override
  String get gateOpenAutomations => 'Abrir Automatizaciones';

  @override
  String get gateHistoryOpened => 'Abierta';

  @override
  String get gateHistoryLeftOpen => 'Se quedó abierta';

  @override
  String gateHistoryMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get gateHistoryRemote => 'Mando o botón de la puerta';

  @override
  String get gateHistoryMayBeOpen => 'La puerta puede estar abierta';

  @override
  String gateHistoryNameAway(String name) {
    return '$name · fuera';
  }

  @override
  String get gateHistoryAPhone => 'un teléfono';

  @override
  String get settingsPhoneName => 'Nombre de este teléfono';

  @override
  String alertGateOpened(String name, String by) {
    return '🚪 $by abrió $name';
  }

  @override
  String alertGatePressed(String name, String by) {
    return '🚪 $by pulsó $name';
  }

  @override
  String alertGateLeftOpen(String name) {
    return '🚪 $name se quedó abierta';
  }

  @override
  String get topBarAdd => 'Añadir';

  @override
  String get topBarManage => 'Gestionar';

  @override
  String get addMenuScene => 'Añadir escena';

  @override
  String get addMenuAutomation => 'Añadir automatización';

  @override
  String get addMenuShareHome => 'Compartir esta casa';

  @override
  String get moreMenuExportImport => 'Exportar e importar';

  @override
  String get topBarCloseMenu => 'Cerrar menú';

  @override
  String get pairPressButton => 'Pulsa el botón del dispositivo';

  @override
  String get pairJoining => 'Uniéndose…';

  @override
  String get pairSearching => 'Buscando…';

  @override
  String get pairAddToDashboard => 'Añadir al tablero';

  @override
  String get pairAdded => 'Añadido';

  @override
  String get pairOnDashboard => 'En un tablero';

  @override
  String alertGateButtonBattery(String name) {
    return '🔋 El botón de $name necesita una pila nueva';
  }

  @override
  String get gateHistoryJustPressed => 'No pulsado: se pulsó hace un momento';

  @override
  String get gateHistoryTooLate => 'No pulsado: llegó demasiado tarde';

  @override
  String get gateHistoryTooMany =>
      'No pulsado: demasiadas pulsaciones esta hora';

  @override
  String get gateButtonsTitle => 'Botones';

  @override
  String get gateButtonsNone => 'Ninguno';

  @override
  String gateButtonsCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n botones',
      one: '1 botón',
    );
    return '$_temp0';
  }

  @override
  String get gateButtonsAdd => 'Añadir un botón';

  @override
  String get gateButtonsRemove => 'Quitar';

  @override
  String get gateButtonsPick => '¿Qué botón?';

  @override
  String get gateButtonsPairFirst =>
      'Primero empareja un botón SONOFF SNZB-01P.';

  @override
  String get gateButtonsPressOnce => 'Pulsa el botón una vez';

  @override
  String get gateButtonsAnyone => 'Quien lo tenga puede abrir la puerta.';

  @override
  String get gateButtonsTest => 'Ahora púlsalo 3 veces desde donde lo usarás';

  @override
  String gateButtonsTestCount(int n) {
    return '$n de 3';
  }

  @override
  String get gateButtonsWorks => 'Funciona desde ahí';

  @override
  String get gateButtonsHowTo =>
      'Una pulsación funciona como el mando de la puerta.';

  @override
  String get gateButtonsDone => 'Listo';

  @override
  String get gateButtonsLater => 'Más tarde';

  @override
  String get gateButtonsAtHome =>
      'Los botones se configuran en casa, con el Wi-Fi de casa.';

  @override
  String get gateButtonsNotSaved => 'No se guardó. Inténtalo de nuevo.';

  @override
  String gatePeopleStopped(String gate) {
    return '$gate ya no se abre para People.';
  }

  @override
  String gatePeopleWillStop(String gate) {
    return '$gate dejará de abrirse para People.';
  }

  @override
  String get peopleTitle => 'People';

  @override
  String get peopleCheckingBroker => 'Comprobando tu broker…';

  @override
  String get peopleBrokerNoAnswer =>
      'Tu broker no respondió. Inténtalo de nuevo en casa.';

  @override
  String get peopleAgree => 'Aceptar';

  @override
  String get peopleNumber => 'Tu número de móvil';

  @override
  String get peopleEmail => 'Tu correo electrónico';

  @override
  String get peopleEmailCode => 'Código del correo';

  @override
  String get peopleBadEmail => 'Escribe un correo electrónico';

  @override
  String get peopleSendCode => 'Enviar código';

  @override
  String get peopleCodeAgain => 'Enviar un código nuevo';

  @override
  String get peopleCode => 'Código del SMS';

  @override
  String get peopleSignIn => 'Iniciar sesión';

  @override
  String get peopleBadNumber => 'Escribe un móvil israelí (05…).';

  @override
  String get peopleTooMany => 'Demasiados códigos. Inténtalo más tarde.';

  @override
  String get peopleSendDown =>
      'Ahora no se pueden enviar códigos. Inténtalo más tarde.';

  @override
  String get peopleWrongCode => 'Código incorrecto.';

  @override
  String get peopleDeviceTaken =>
      'Este teléfono necesita un código nuevo. Envíalo otra vez.';

  @override
  String get peopleUnreachable =>
      'No se puede contactar con ZigDash. Inténtalo de nuevo.';

  @override
  String get peopleRefused => 'No ha funcionado. Inténtalo de nuevo.';

  @override
  String get peopleOwned => 'Esta casa ya tiene propietario.';

  @override
  String get peopleNotOffered =>
      'Por ahora, People lo configura un instalador.';

  @override
  String get peopleTurningOn => 'Activando People…';

  @override
  String get peopleHubNoAnswer => 'El hub no respondió. Inténtalo de nuevo.';

  @override
  String peopleAutoClose(String gate) {
    return '¿$gate: cierre automático?';
  }

  @override
  String get peopleYes => 'Sí';

  @override
  String get peopleNo => 'No';

  @override
  String get peopleEveryone => '¿Están todos?';

  @override
  String get peopleEveryoneNone =>
      'Ningún teléfono recibe aún alertas de la puerta.';

  @override
  String get peopleEveryoneYes => 'Están todos';

  @override
  String get peopleTurnOff => '¿Desactivar People?';

  @override
  String get peopleTurnOffYes => 'Desactivar';

  @override
  String get peopleBrokerWarning =>
      'Tu broker deja entrar a cualquiera. Activa una contraseña.';

  @override
  String get peopleWaiting => 'Este teléfono espera aprobación.';

  @override
  String get peopleRevoked => 'Este teléfono se quitó.';

  @override
  String peopleSignedInAs(String contact) {
    return 'Sesión iniciada como $contact';
  }

  @override
  String get peopleContinue => 'Continuar';

  @override
  String get peopleNotYou => '¿No eres tú? Inicia sesión de nuevo';

  @override
  String get peopleDropLater =>
      'No se pudo contactar con el servidor; terminará más tarde';

  @override
  String get peopleInviteTitle => 'Invitación';

  @override
  String get peopleInviteGone => 'Esta invitación ya no funciona';

  @override
  String get setupGateSignIn => '¿Te invitaron a una puerta? Inicia sesión';

  @override
  String get peopleSignInNone =>
      'Aquí no tienes ninguna puerta compartida. Si tienes una invitación, abre su enlace.';

  @override
  String get peopleSignInEmailHint =>
      'La dirección a la que llegó tu invitación';

  @override
  String get peopleHomePending =>
      'Esperando a que el propietario apruebe este teléfono';

  @override
  String get peoplePressBusy => 'Recién pulsado';

  @override
  String get peoplePressMayBeOpen => 'Puede que ya esté abierta';

  @override
  String get peoplePressLate => 'Demasiado tarde. Reintentar';

  @override
  String get peoplePressLimit => 'Demasiadas pulsaciones por ahora';

  @override
  String get peoplePressNotPeople => 'No está abierta para ti';

  @override
  String get peoplePressRefused => 'No pulsado';

  @override
  String get peoplePressNotConfirmed => 'Sin confirmar, revisa la puerta';

  @override
  String get peoplePressWait => 'Espera un momento';

  @override
  String get peopleGateAccess => 'Acceso a puertas';

  @override
  String get peopleSignOut => 'Cerrar sesión';

  @override
  String get peopleDeleteAccount => 'Eliminar mi cuenta';

  @override
  String get peopleDeleteConfirm => '¿Eliminar tu cuenta de puertas?';

  @override
  String get peopleDeletePending => 'Primero aprueba este teléfono';

  @override
  String get peopleDeleteOwner =>
      'Eres propietario de una casa; transfiérela antes';

  @override
  String get peopleDeleteOwnerConfirm =>
      'People se apaga en tus casas y todas las personas que invitaste pierden el acceso.';

  @override
  String get peopleDeleteSignedOut => 'Sesión cerrada. Inicia sesión antes';

  @override
  String peopleNoticePhoneWaiting(String name) {
    return 'El nuevo teléfono de $name espera aprobación';
  }

  @override
  String get peopleNoticePhoneWaitingAnon =>
      'Un teléfono nuevo espera aprobación';

  @override
  String peopleNoticeInviteAccepted(String name) {
    return '$name aceptó tu invitación';
  }

  @override
  String get peopleNoticeInviteAcceptedAnon => 'Aceptaron tu invitación';

  @override
  String get peopleNoticeLink => 'Un enlace';

  @override
  String peopleNoticeLinkOpened(String label, String gate) {
    return '$label abrió $gate';
  }

  @override
  String peopleNoticeLinkUnconfirmed(String label, String gate) {
    return '$label pulsó $gate, sin confirmar';
  }

  @override
  String peopleNoticeLinkRefused(String label, String gate) {
    return '$label no pudo abrir $gate';
  }

  @override
  String peopleNoticeMovePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'El propietario de la casa cambia el $dateString';
  }

  @override
  String get peopleNoticeMovePendingSoon =>
      'El propietario de la casa cambia pronto';

  @override
  String peopleNoticePhonePending(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Un teléfono nuevo pasa a ser el del propietario el $dateString';
  }

  @override
  String get peopleNoticePhonePendingSoon =>
      'Un teléfono nuevo pasa a ser el del propietario';

  @override
  String get peopleNoticesChannel => 'Acceso a puertas';

  @override
  String get peopleNoticesChannelDescription =>
      'Teléfonos en espera, invitaciones, enlaces y traspasos';

  @override
  String get peopleInviteIntro => 'Tienes una invitación para abrir una puerta';

  @override
  String get peopleInviteAccept => 'Aceptar la invitación';

  @override
  String get peopleHomeNameEmpty => 'Ponle nombre a esta casa';

  @override
  String get peopleHomeName => 'Nombre de la casa';

  @override
  String get peopleWaitingList => 'En espera';

  @override
  String get peopleMembersList => 'Personas';

  @override
  String get peopleSearch => 'Buscar';

  @override
  String get peopleSearchNone => 'No se encontró a nadie';

  @override
  String get peopleLinksEnded => 'Enlaces terminados';

  @override
  String get peopleInvitedList => 'Invitados';

  @override
  String get peopleApprove => 'Aprobar';

  @override
  String get peopleReject => 'Rechazar';

  @override
  String peopleSaysModel(String model) {
    return 'Dice: $model';
  }

  @override
  String peopleApproveConfirm(String name, String model) {
    return '¿Dejar que el teléfono de $name ($model) abra tus puertas?';
  }

  @override
  String peopleApproveConfirmNoModel(String name) {
    return '¿Dejar que el teléfono de $name abra tus puertas?';
  }

  @override
  String get peopleOwnerRole => 'Propietario';

  @override
  String get peopleMemberRole => 'Miembro';

  @override
  String get peopleNoName => 'Sin nombre';

  @override
  String get peopleMemberName => 'Nombre';

  @override
  String get peopleRemove => 'Quitar';

  @override
  String peopleRemoveConfirm(String name) {
    return '¿Quitar a $name?';
  }

  @override
  String get peopleCancelInvite => 'Cancelar invitación';

  @override
  String peopleInviteUntil(String when) {
    return 'Hasta $when';
  }

  @override
  String get peopleInviteAdd => 'Invitar';

  @override
  String get peopleInviteName => 'Su nombre';

  @override
  String get peopleInviteNumber => 'Su número de móvil';

  @override
  String get peopleInviteEmail => 'Su correo electrónico';

  @override
  String get peopleNext => 'Siguiente';

  @override
  String get peopleInviteSend => 'Enviar invitación';

  @override
  String get peopleInviteBadName => 'Escribe un nombre';

  @override
  String get peopleInviteMember => 'Ya está en esta casa';

  @override
  String get peopleInviteTooMany => 'Demasiadas invitaciones hoy';

  @override
  String get peopleInviteSendDown => 'Ahora no se puede enviar la invitación';

  @override
  String get peopleSignedOut => 'Sesión cerrada. Inicia sesión de nuevo';

  @override
  String get peopleWaitMoment => 'Espera un momento';

  @override
  String get peopleLinksList => 'Enlaces';

  @override
  String get peopleLinkNew => 'Nuevo enlace';

  @override
  String get peopleLinkGate => '¿Qué puerta?';

  @override
  String get peopleLinkGateNoName => 'Puerta';

  @override
  String get peopleLinkLabel => 'Etiqueta';

  @override
  String get peopleLinkBadLabel => 'Letras, números y espacios';

  @override
  String get peopleLinkDays => 'Días';

  @override
  String get peopleLinkPresses => 'Pulsaciones';

  @override
  String get peopleLinkMake => 'Crear enlace';

  @override
  String get peopleLinkAnyone =>
      'Cualquiera con este enlace puede abrir la puerta';

  @override
  String get peopleLinkSendBy => 'Envíalo por WhatsApp o SMS, no por correo';

  @override
  String get peopleLinkShare => 'Compartir';

  @override
  String get peopleLinkEnded => 'Terminado';

  @override
  String get peopleLinkRevoke => 'Revocar';

  @override
  String get peopleLinkNotPeopleGate => 'Esta puerta no está abierta a People';

  @override
  String get peopleLinkOffline => 'No se puede contactar con el hub';

  @override
  String get peopleLinkTooManyLive => 'Demasiados enlaces activos';

  @override
  String get peopleLinkTooMany => 'Demasiados enlaces en esta hora';

  @override
  String peopleLinkPressesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Quedan $count pulsaciones',
      one: 'Queda 1 pulsación',
    );
    return '$_temp0';
  }

  @override
  String peopleLinkRevokeConfirm(String label) {
    return '¿Revocar $label?';
  }

  @override
  String get peopleLinkCopied => 'Enlace copiado';

  @override
  String peopleLinkUntil(String when) {
    return 'Hasta $when';
  }

  @override
  String get peopleTryLater => 'Inténtalo más tarde';

  @override
  String alertGateOpenedViaPeople(String name) {
    return '🚪 $name se abrió por People';
  }

  @override
  String alertPeopleCapReached(String name) {
    return '🚪 $name: límite de People alcanzado';
  }

  @override
  String alertPeopleDigestPresses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hoy: $count pulsaciones por People',
      one: 'Hoy: 1 pulsación por People',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestCapHits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hoy: límite de People alcanzado $count veces',
      one: 'Hoy: límite de People alcanzado una vez',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleDigestStateAnswers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hoy: estado de la puerta consultado $count veces',
      one: 'Hoy: estado de la puerta consultado una vez',
    );
    return '$_temp0';
  }

  @override
  String alertPeopleOwnerMove(String masked, DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'La propiedad pasa a $masked el $dateString';
  }

  @override
  String alertPeopleOwnerMoveSoon(String masked) {
    return 'La propiedad pasa a $masked';
  }

  @override
  String alertPeopleOwnerPhone(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Nuevo teléfono del propietario el $dateString';
  }

  @override
  String get alertPeopleMoveCancelled => 'Traspaso de propiedad cancelado';

  @override
  String get peopleMoveTitle => 'Traspaso de propiedad';

  @override
  String get peopleMoveCancel => 'Cancelarlo';

  @override
  String get peopleMoveCancelConfirm => '¿Cancelar este traspaso?';

  @override
  String get peopleMoveKeep => 'Mantenerlo';

  @override
  String get peopleMoveCancelled => 'Cancelado';

  @override
  String get peopleMoveNothing => 'Nada que cancelar';

  @override
  String get peopleMoveNotPhone => 'No es un teléfono de esta casa';

  @override
  String get peopleLimits => 'Límites';

  @override
  String peopleLimitsChip(int hour, int day) {
    return '$hour/h · $day/día';
  }

  @override
  String get peopleLimitsSaved => 'Guardado';

  @override
  String get peopleLimitsNotSaved => 'No guardado';

  @override
  String get peopleLimitsSent => 'Enviado';

  @override
  String get gateHistoryPeople => 'People';

  @override
  String gateHistoryNamePeople(String name) {
    return '$name · People';
  }

  @override
  String gateHistoryToday(int count) {
    return '$count hoy';
  }

  @override
  String get peopleBrokerAddLogin =>
      'Tu hub deja entrar a cualquiera. Añade un usuario y una contraseña en el hub y escríbelos aquí.';

  @override
  String get peopleBrokerAddLoginSmlight =>
      'SMLIGHT: Settings › MQTT › MQTT User Settings, y luego Save';

  @override
  String get peopleBrokerPassword => 'Contraseña';

  @override
  String get peopleBrokerAnonOff =>
      'Ahora desactiva Allow Anonymous en tu hub.';

  @override
  String get peopleBrokerAnonOffSmlight =>
      'SMLIGHT: Settings › MQTT › Mosquitto MQTT Broker';

  @override
  String get peopleBrokerCheckAgain => 'Comprobar de nuevo';

  @override
  String get peopleBrokerOneMoment => 'Un momento…';

  @override
  String get peopleBrokerNotChecked =>
      'Tu hub aún no comprueba contraseñas. Guarda primero el usuario en el hub.';

  @override
  String get peopleBrokerLoginRefused => 'Ese inicio de sesión no funcionó.';

  @override
  String get peopleZ2mUnreached => 'No se pudo contactar con Zigbee2MQTT.';

  @override
  String get peopleZ2mRefused => 'Zigbee2MQTT no aceptó el inicio de sesión.';

  @override
  String get peopleZ2mNotKept =>
      'Zigbee2MQTT no conservó el inicio de sesión. Configúralo en Zigbee2MQTT › Settings › MQTT.';

  @override
  String get peopleZ2mNotBack =>
      'Zigbee2MQTT no volvió. En Zigbee2MQTT › Settings › MQTT, revisa el usuario.';

  @override
  String get peopleBrokerStillOpen => 'Sigue dejando entrar a cualquiera.';

  @override
  String get joinHomeUpdateLogin => 'Actualizar el inicio de sesión';

  @override
  String get peopleHomeOffline => 'La casa está sin conexión.';

  @override
  String get peopleHomeNoGateReady =>
      'Aún no hay ninguna puerta lista. Pregunta al propietario de la casa.';

  @override
  String get peopleNoGateShareable =>
      'Aún no se puede compartir ninguna puerta.';

  @override
  String peopleNoGateSetUp(String gate) {
    return 'Aún no se puede compartir ninguna puerta. Configura $gate.';
  }

  @override
  String remoteAlready(String remote, String add) {
    return 'Esta casa ya tiene control remoto. En un teléfono que lo tenga: $remote → $add.';
  }

  @override
  String get remoteStartOver => 'Empezar de nuevo';

  @override
  String get remoteStartOverAsk =>
      'Los otros teléfonos pierden el control remoto. People se desactiva.';

  @override
  String get networkMapTitle => 'Mapa de red';

  @override
  String get networkMapReading => 'Leyendo tu red Zigbee';

  @override
  String get networkMapReadingHint => 'Puede tardar unos minutos.';

  @override
  String get networkMapFailed => 'No se pudo leer la red. Inténtalo de nuevo.';

  @override
  String get networkMapAway => 'Ábrelo en casa para leer la red.';

  @override
  String networkMapDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dispositivos',
      one: '1 dispositivo',
    );
    return '$_temp0';
  }

  @override
  String get networkMapHub => 'Hub';

  @override
  String get networkMapThrough => 'Se conecta por';

  @override
  String get networkMapSignal => 'Señal';

  @override
  String get networkMapLastSeen => 'Visto por última vez';

  @override
  String get networkMapWeak => 'Señal débil';

  @override
  String get networkMapNoReply => 'No respondió';

  @override
  String get networkMapNotSeen => 'No visto en esta lectura';

  @override
  String get networkMapNoPath => 'Sin camino al hub';

  @override
  String get networkMapShare => 'Compartir imagen';

  @override
  String get networkMapShareTitle => 'Mi red Zigbee';

  @override
  String networkMapShareDevices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'dispositivos',
      one: 'dispositivo',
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
      other: 'enlaces débiles',
      one: 'enlace débil',
    );
    return '$_temp0';
  }

  @override
  String get networkMapDemo => 'Demo';

  @override
  String networkMapShareText(String link) {
    return 'Mi red Zigbee, hecha con ZigDash $link';
  }

  @override
  String get networkMapShareFailed => 'No se pudo compartir la imagen.';

  @override
  String get networkMapStarAsk =>
      '¿Te gusta ZigDash? Dale una estrella en GitHub.';

  @override
  String get networkMapStar => 'Estrella';

  @override
  String get networkMapRouter => 'Router';

  @override
  String get networkMapDevice => 'Dispositivo';

  @override
  String get proRestoreNoneIos =>
      'No se encontró ninguna compra de ZigDash Pro para este ID de Apple.';

  @override
  String get proRestoreFailedIos =>
      'No se pudo contactar con el App Store. Inténtalo de nuevo en un momento.';

  @override
  String get panelToggleNoState => '(sin estado)';

  @override
  String get panelToggleError => 'err';

  @override
  String get diagResolveLocalNameIos =>
      'Tu teléfono no encontró este nombre. Revisa que esté bien escrito o escribe la dirección IP (Home Assistant la muestra en Ajustes › Sistema › Red).';

  @override
  String get reminderNoPermissionIos =>
      'Las notificaciones de ZigDash están desactivadas, así que no habrá recordatorio. Puedes activarlas en Ajustes › ZigDash › Notificaciones.';

  @override
  String get setupLocalNetworkIos =>
      'ZigDash necesita acceso a la red local para encontrar tu hub. Si dijiste que no, permítelo en Ajustes › Privacidad y seguridad › Red local.';

  @override
  String setupAddressNotResolvedHaIos(String host, String button) {
    return 'No se encuentra $host desde este teléfono. Toca $button arriba y usa la dirección con la que abres Home Assistant en el navegador, o escribe aquí su dirección IP. Home Assistant la muestra en Ajustes › Sistema › Red.';
  }

  @override
  String setupAddressNotResolvedIos(String host) {
    return 'No se pudo resolver $host. Revisa el nombre o prueba con la dirección IP. Home Assistant la muestra en Ajustes › Sistema › Red.';
  }

  @override
  String get tipNumberAddressBodyIos =>
      'Si el nombre no funciona, prueba la dirección numérica del hub, como 192.168.1.20.';

  @override
  String get wallFullscreenSubtitleIos =>
      'Oculta también la barra de estado; el indicador de inicio se atenúa.';

  @override
  String get kioskPinForgotBodyIos =>
      'Un PIN olvidado solo se puede restablecer eliminando y reinstalando ZigDash, lo que elimina esta casa salvo que tengas una copia de seguridad. Exporta una antes de definir un PIN.';

  @override
  String get kioskGuidedAccessTitle => 'Bloquear en ZigDash con Acceso Guiado';

  @override
  String get kioskGuidedAccess =>
      'iOS mantiene ZigDash en pantalla hasta que termines el Acceso Guiado: actívalo en Ajustes › Accesibilidad › Acceso Guiado y luego pulsa tres veces el botón lateral en ZigDash.';

  @override
  String get proFreeBodyIos =>
      'La configuración, los paneles, el control de cada dispositivo, tres automatizaciones por hogar y la tablet de pared siguen siendo gratis. Nada de lo que usas hoy se bloquea.';

  @override
  String get proOnceIos =>
      'Un solo pago, sin suscripción. ¿Lo compraste en otro iPhone o iPad con la misma cuenta de Apple? Se desbloquea solo, o toca Restaurar compra.';

  @override
  String get engineIntroTitle =>
      'Las automatizaciones se ejecutan en el hub, no en el teléfono';

  @override
  String get engineIntroBody =>
      'ZigDash coloca ZigDash Engine dentro de Zigbee2MQTT en tu hub. Vigila tus dispositivos y ejecuta tus reglas, así una luz se enciende al abrir la puerta aunque el teléfono esté apagado y no haya internet.';

  @override
  String get engineIntroNothingByHand =>
      'No hay que instalar nada a mano. ZigDash lo hace por la red de casa.';

  @override
  String engineIntroVersion(Object version) {
    return 'Tu Zigbee2MQTT es la versión $version.';
  }

  @override
  String get engineIntroRemove =>
      'Puedes quitarlo cuando quieras desde esta pantalla.';

  @override
  String get proPendingIos =>
      'Tu compra está pendiente de aprobación. Pro se desbloquea cuando se complete.';

  @override
  String get proPlayCantSellIos =>
      'El App Store no puede vender Pro en este dispositivo ahora mismo.';

  @override
  String get proPlayUnreachableIos => 'No se pudo conectar con el App Store.';

  @override
  String get plusTitle => 'ZigDash Plus';

  @override
  String get plusBadge => 'Plus';

  @override
  String get plusIntro =>
      'ZigDash es gratis y de código abierto, hecho por una sola persona. Plus mantiene en marcha la app y sus servidores.';

  @override
  String get plusGetRemote =>
      'Control remoto desde cualquier lugar, a través del relay de ZigDash';

  @override
  String get plusGetChat => 'Chat';

  @override
  String plusMonthPrice(String price) {
    return '$price al mes';
  }

  @override
  String plusYearPrice(String price) {
    return '$price al año';
  }

  @override
  String plusTrialThenMonth(int days, String price) {
    return '$days días gratis, después $price al mes';
  }

  @override
  String plusTrialThenYear(int days, String price) {
    return '$days días gratis, después $price al año';
  }

  @override
  String get plusRenews => 'Se renueva hasta que canceles.';

  @override
  String get plusManage => 'Gestionar en Google Play';

  @override
  String get plusAfterChange =>
      'Después de un cambio en Google Play, abre ZigDash una vez.';

  @override
  String get plusOwner => 'Lo tienes todo, para siempre.';

  @override
  String get plusOn => 'ZigDash Plus está activo.';

  @override
  String get plusAbout => 'Control remoto, historial más largo y más';

  @override
  String get plusPending =>
      'Tu pago está en espera en Google Play. Plus se activa cuando se complete.';

  @override
  String get plusCantSell =>
      'Google Play no puede vender Plus en este teléfono ahora mismo.';

  @override
  String get plusTrialKeep => 'Conservarlo con Plus';

  @override
  String plusEnded(String date) {
    return 'Tu plan ha terminado. Todo se conserva hasta el $date.';
  }

  @override
  String get plusEndedNoDate =>
      'Tu plan ha terminado. Por ahora todo se conserva.';

  @override
  String get plusGet => 'Obtener Plus';

  @override
  String get plusSee => 'Ver Plus';

  @override
  String get plusPaymentFailed => 'Tu pago no se ha completado.';

  @override
  String get plusFixInPlay => 'Solucionarlo en Google Play';

  @override
  String get peoplePlanEnded =>
      'El plan de esta casa ha terminado. Avisa al propietario.';

  @override
  String get plusHomeBack => 'Esta casa vuelve a estar activa.';

  @override
  String get plusHomeTaken => 'Tu Plus ya está en uso en otra casa.';

  @override
  String get plusHomeFailed =>
      'No se pudo reactivar esta casa. Inténtalo más tarde.';

  @override
  String get plusHistoryLocked =>
      'El historial más largo forma parte de ZigDash Plus.';

  @override
  String get plusWallNote =>
      'Las lecturas en el reloj, activar con movimiento, el horario nocturno y las alarmas forman parte de ZigDash Plus.';

  @override
  String get plusAutoCeilingBody =>
      'ZigDash es gratis y de código abierto, hecho por una sola persona. Plus ofrece automatizaciones ilimitadas, historial de 7 y 30 días y los extras de la tableta de pared. Tus automatizaciones siguen funcionando elijas lo que elijas.';

  @override
  String get plusRemoteNeeds => 'El control remoto forma parte de Plus.';

  @override
  String get plusChatRowNo => 'Parte de ZigDash Plus';

  @override
  String get plusStepNeeded => 'Por mes o por año';

  @override
  String get plusWayRelayBody =>
      'Por el relé cifrado de ZigDash. Sin VPN y sin abrir nada en el router. Parte de Plus.';

  @override
  String get plusRemoteSettingsSubtitle =>
      'Controla este hogar desde cualquier lugar, con Plus';

  @override
  String get plusSetUp => 'Configurar con Plus';

  @override
  String plusFounderEndsOn(String date) {
    return 'Tu pase de fundador termina el $date. Con ZigDash Plus conservas el control remoto y Chat, sin volver a configurar nada.';
  }

  @override
  String plusFounderEnded(String date) {
    return 'Tu pase de fundador terminó el $date. ZigDash Plus recupera el control remoto y Chat, sin volver a configurar nada.';
  }

  @override
  String get plusFounderEndedNoDate =>
      'Tu pase de fundador terminó. ZigDash Plus recupera el control remoto y Chat, sin volver a configurar nada.';

  @override
  String get plusUseTitle => '¿Usar tu compra de Plus para esta casa?';

  @override
  String get plusUseBody =>
      'El control remoto y Chat de esta casa pasan a tu compra de Plus: los mismos teléfonos y vínculos de Chat, sin volver a configurar nada. Una compra cubre una casa.';

  @override
  String get plusUse => 'Usar Plus para esta casa';

  @override
  String get plusTrialStartedTitle => 'Tu prueba está activa 14 días';

  @override
  String get plusTrialEndingTitle => 'Tu prueba termina en 2 días';

  @override
  String get plusTrialAfterEnd =>
      'Al terminar, todo lo que configuraste se queda; las vistas de semana y mes y las automatizaciones nuevas a partir de la cuarta necesitan Plus.';

  @override
  String get plusChatFailPurchase =>
      'Google Play no confirma una compra de ZigDash Plus para esta casa.';

  @override
  String get plusTerms => 'Términos de uso';

  @override
  String get alertKindCo => 'Monóxido de carbono';

  @override
  String get alertKindLimit => 'Límite de lectura';

  @override
  String alertCo(Object name) {
    return '⚠️ Monóxido de carbono — $name';
  }

  @override
  String alertCoValue(Object name, Object value) {
    return '⚠️ Monóxido de carbono — $name, $value ppm';
  }

  @override
  String alertCoCleared(Object name) {
    return '✅ Sin monóxido de carbono en $name';
  }

  @override
  String alertLimitAbove(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📈 $name — $reading $value (por encima de $limit)';
  }

  @override
  String alertLimitBelow(
    Object name,
    Object reading,
    Object value,
    Object limit,
  ) {
    return '📉 $name — $reading $value (por debajo de $limit)';
  }

  @override
  String alertLimitRuleAbove(Object reading, Object limit) {
    return '$reading por encima de $limit';
  }

  @override
  String alertLimitRuleBelow(Object reading, Object limit) {
    return '$reading por debajo de $limit';
  }

  @override
  String get alertsReading => 'Lectura';

  @override
  String get alertsLimitAbove => 'Por encima';

  @override
  String get alertsLimitBelow => 'Por debajo';

  @override
  String get alertsLimitValue => 'Límite';

  @override
  String get alertsNeedHome => 'Conéctate en casa para cambiar las alertas.';

  @override
  String get alertsHubNeedsUpdate =>
      'Actualiza ZigDash Engine en tu hub para usar alertas de monóxido de carbono y límites.';

  @override
  String get alertsUpdateHub => 'Actualizar hub';

  @override
  String get alertsNodeRedRunning =>
      'Las alertas siguen ejecutándose en Node-RED. Detén la pestaña ZigDash alerts en Node-RED para que ZigDash Engine tome el control.';

  @override
  String get alertsHubNotReady =>
      'Configura ZigDash Engine en tu hub para usar alertas de monóxido de carbono y límites.';

  @override
  String get deviceCoDetected => 'CO detectado';

  @override
  String get readingTemperature => 'Temperatura';

  @override
  String get readingHumidity => 'Humedad';

  @override
  String get readingFormaldehyde => 'Formaldehído';

  @override
  String get readingPower => 'Potencia';

  @override
  String get readingEnergy => 'Energía';

  @override
  String get readingPressure => 'Presión';

  @override
  String get readingLight => 'Luz';

  @override
  String get readingVoltage => 'Voltaje';

  @override
  String get readingCurrent => 'Corriente';

  @override
  String get readingSoilMoisture => 'Humedad del suelo';

  @override
  String get readingAirQuality => 'Calidad del aire';

  @override
  String get engineUpdateTitle => 'Actualizar ZigDash Engine';

  @override
  String get engineUpdateButton => 'Actualizar';

  @override
  String get remoteStepEngineUpdate => 'Actualizar el Engine';

  @override
  String get remoteNeedsBroker =>
      'Aquí el control remoto necesita tu broker MQTT';

  @override
  String get alertsNeedBroker => 'Las alertas necesitan tu broker MQTT';

  @override
  String get historyNeedsBroker => 'El historial necesita tu broker MQTT';

  @override
  String get remoteHubNotReached =>
      'No se pudo conectar con el hub. Toca Volver a conectar el hub.';

  @override
  String get remoteOnAtHome => 'Activa el control remoto en casa';

  @override
  String get remoteOffHubLater => 'El hub se detendrá solo';

  @override
  String get historyLoadFailed => 'No se pudo cargar el historial';

  @override
  String get historyHubNotReached =>
      'No se pudo conectar con el hub. Vuelve a intentarlo.';

  @override
  String get historyAway => 'El historial se muestra cuando estás en casa';

  @override
  String get weatherTitle => 'Tiempo';

  @override
  String get weatherSource => 'MET Norway';

  @override
  String weatherSourceTown(String town) {
    return '$town · MET Norway';
  }

  @override
  String get weatherTownWhy => 'Se envía a MET Norway para obtener el tiempo.';

  @override
  String get weatherClear => 'Despejado';

  @override
  String get weatherPartlyCloudy => 'Parcialmente nublado';

  @override
  String get weatherCloudy => 'Nublado';

  @override
  String get weatherFog => 'Niebla';

  @override
  String get weatherRain => 'Lluvia';

  @override
  String get weatherSnow => 'Nieve';

  @override
  String get weatherSleet => 'Aguanieve';

  @override
  String get weatherThunder => 'Tormenta';

  @override
  String weatherHumidity(String value) {
    return 'Humedad $value';
  }

  @override
  String weatherTomorrow(String value) {
    return 'Mañana $value';
  }

  @override
  String weatherA11yTown(String town) {
    return 'Tiempo en $town';
  }

  @override
  String weatherA11y(String town, String details) {
    return 'Tiempo en $town: $details';
  }

  @override
  String weatherA11yDegrees(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n grados',
      one: '1 grado',
    );
    return '$_temp0';
  }

  @override
  String weatherA11yHumidity(int n) {
    return 'humedad $n por ciento';
  }

  @override
  String weatherA11yTomorrow(int n) {
    return 'mañana $n';
  }
}
