import 'package:flutter/foundation.dart';

import '../../mqtt/connection_failure.dart';
import '../connections/diagnostics/connect_diagnostics.dart';
import '../onboarding/setup/setup_error_guidance.dart';

export '../../mqtt/connection_failure.dart';

/// The shape of a broker address, so a support request shows what kind of
/// address was used without showing the address (docs/design/support.md §4).
enum AddressShape {
  private192,
  private10,
  private172,
  publicAddress,
  hostName,
  dotLocal,
}

AddressShape addressShape(String host) {
  final h = host.trim().toLowerCase();
  final parts = h.split('.');
  final isIpv4 =
      parts.length == 4 && parts.every((p) => int.tryParse(p) != null);
  if (!isIpv4) {
    return h.endsWith('.local') ? AddressShape.dotLocal : AddressShape.hostName;
  }
  final a = int.parse(parts[0]), b = int.parse(parts[1]);
  if (a == 192 && b == 168) return AddressShape.private192;
  if (a == 10) return AddressShape.private10;
  if (a == 172 && b >= 16 && b <= 31) return AddressShape.private172;
  return AddressShape.publicAddress;
}

String addressShapeLabel(AddressShape shape) => switch (shape) {
  AddressShape.private192 => 'private address in 192.168.x',
  AddressShape.private10 => 'private address in 10.x',
  AddressShape.private172 => 'private address in 172.16–31.x',
  AddressShape.publicAddress => 'public address',
  AddressShape.hostName => 'host name',
  AddressShape.dotLocal => '.local name',
};

FailureKind failureKindFromSetup(SetupErrorKind kind) => switch (kind) {
  SetupErrorKind.hostUnreachable => FailureKind.unreachable,
  SetupErrorKind.portClosed => FailureKind.refused,
  SetupErrorKind.authRequired => FailureKind.loginRequired,
  SetupErrorKind.authRejected => FailureKind.loginRejected,
  SetupErrorKind.loginNoAnswer => FailureKind.timedOut,
  SetupErrorKind.tlsUntrusted => FailureKind.tlsUntrusted,
  SetupErrorKind.tlsFailed => FailureKind.tlsFailed,
  SetupErrorKind.notZigbee2Mqtt => FailureKind.noZigbee2mqtt,
  SetupErrorKind.noDevices ||
  SetupErrorKind.devicesListMissing => FailureKind.noDevices,
  SetupErrorKind.z2mStopped ||
  SetupErrorKind.haNoZigbee2Mqtt ||
  SetupErrorKind.pageNoAnswer => FailureKind.noZigbee2mqtt,
  SetupErrorKind.scanFailed => FailureKind.noLocalNetwork,
  SetupErrorKind.saveFailed => FailureKind.saveFailed,
  SetupErrorKind.unknown => FailureKind.unknown,
};

/// The kind of a failed guided-connect check, from its first failed step.
FailureKind failureKindFromLadder(DiagnosticsReport report) {
  for (final s in report.steps) {
    if (s.status != StepStatus.fail) continue;
    return switch (s.detailKey) {
      'diagResolveFail' ||
      'diagResolveTimeout' ||
      'diagResolveLocalName' => FailureKind.hostNotFound,
      'diagTcpTimeout' => FailureKind.timedOut,
      'diagTcpFail' ||
      'diagTcpHaNoBroker' ||
      'diagTcpSmlightClosed' ||
      'diagTcpZ2mNoBroker' ||
      'diagTcpZ2mBrokerElsewhere' => FailureKind.refused,
      'diagConnackFail' => FailureKind.notMqtt,
      'diagLoginNoAnswer' => FailureKind.timedOut,
      'diagTlsUntrusted' => FailureKind.tlsUntrusted,
      'diagTlsFailed' => FailureKind.tlsFailed,
      'diagAuthRejected' ||
      'diagAuthRejectedHa' ||
      'diagAuthRefused' => FailureKind.loginRejected,
      _ => FailureKind.unknown,
    };
  }
  return FailureKind.unknown;
}

/// The kind of network an interface is on; never its name.
String? networkOfInterface(String? name) {
  if (name == null) return null;
  if (name.startsWith('wlan')) return 'Wi-Fi';
  // On iPhones and iPads `en0` is Wi-Fi (build 97: they all said Ethernet).
  if (name.startsWith('en') && defaultTargetPlatform == TargetPlatform.iOS) {
    return 'Wi-Fi';
  }
  if (name.startsWith('eth') || name.startsWith('en')) return 'Ethernet';
  return 'other';
}

/// What the last broker scan tried.
class ScanSummary {
  const ScanSummary({
    required this.widened,
    required this.hostsTried,
    required this.brokersFound,
    this.network,
  });

  /// True when the scan went on from the /24 to the surrounding /22.
  final bool widened;
  final int hostsTried;
  final int brokersFound;

  /// "Wi-Fi", "Ethernet" or "other".
  final String? network;

  Map<String, Object?> toJson() => {
    'widened': widened,
    'hostsTried': hostsTried,
    'brokersFound': brokersFound,
    'network': network,
  };

  factory ScanSummary.fromJson(Map<String, Object?> j) => ScanSummary(
    widened: j['widened'] == true,
    hostsTried: (j['hostsTried'] as num?)?.toInt() ?? 0,
    brokersFound: (j['brokersFound'] as num?)?.toInt() ?? 0,
    network: j['network'] as String?,
  );

  String get label => [
    widened ? '/24 then /22' : '/24',
    '${_thousands(hostsTried)} hosts tried',
    '$brokersFound ${brokersFound == 1 ? 'broker' : 'brokers'}',
    if (network != null) network!,
  ].join(' · ');

  @override
  bool operator ==(Object other) =>
      other is ScanSummary &&
      other.widened == widened &&
      other.hostsTried == hostsTried &&
      other.brokersFound == brokersFound &&
      other.network == network;

  @override
  int get hashCode => Object.hash(widened, hostsTried, brokersFound, network);
}

class ConnectionFacts {
  const ConnectionFacts({
    required this.remote,
    required this.protocol,
    required this.port,
    required this.shape,
    this.relay = false,
    this.relayConfigured = false,
  });

  final bool remote;

  /// Connected through the ZigDash relay right now.
  final bool relay;

  /// The home has the relay set up (Remote control), connected or not.
  final bool relayConfigured;
  final String protocol;
  final int port;
  final AddressShape shape;
}

class Z2mFacts {
  const Z2mFacts({this.version, this.online, this.devices});

  final String? version;
  final bool? online;
  final int? devices;
}

/// The snapshot added to a support request (CONTEXT.md: Support details).
/// Always English; holds no addresses, usernames or names by construction.
class SupportDetails {
  const SupportDetails({
    required this.appVersion,
    required this.build,
    required this.openedFrom,
    this.os,
    this.phone,
    this.connection,
    this.z2m,
    this.lastFailure,
    this.lastScan,
    this.attention,
  });

  final String appVersion;
  final String build;
  final String openedFrom;

  /// `Android 15`, `iOS 18.2`.
  final String? os;
  final String? phone;
  final ConnectionFacts? connection;
  final Z2mFacts? z2m;
  final FailureKind? lastFailure;
  final ScanSummary? lastScan;

  /// The home bubble (3.5.0): how many devices the Devices tab lists under
  /// Needs attention, and how many of those did not answer a state request.
  /// Counts only, never names.
  final DeviceAttention? attention;

  SupportDetails withAttention(DeviceAttention? a) => SupportDetails(
    appVersion: appVersion,
    build: build,
    openedFrom: openedFrom,
    os: os,
    phone: phone,
    connection: connection,
    z2m: z2m,
    lastFailure: lastFailure,
    lastScan: lastScan,
    attention: a,
  );

  String format() {
    final c = connection;
    final z = z2m;
    return [
      [
        'ZigDash $appVersion ($build)',
        if (os != null) os!,
        if (phone != null) phone!,
      ].join(' · '),
      'Opened from: $openedFrom',
      'Connection: ${_connectionLabel(c)}',
      'Zigbee2MQTT: ${z == null || (z.version == null && z.online == null && z.devices == null) ? 'not found' : [if (z.version != null) z.version!, if (z.online != null) z.online! ? 'bridge online' : 'bridge offline', if (z.devices != null) '${z.devices} devices'].join(' · ')}',
      'Last error: ${lastFailure == null ? 'none' : failureKindLabel(lastFailure!)}',
      'Last scan: ${lastScan?.label ?? 'none'}',
      if (attention != null)
        'Devices needing attention: ${attention!.total} (${attention!.notResponding} not responding)',
    ].join('\n');
  }
}

/// `none`; `relay` alone while connected through it (no local address
/// shape); otherwise local or remote with protocol, port and shape, plus
/// `relay configured` when the home has one.
String _connectionLabel(ConnectionFacts? c) {
  if (c == null) return 'none';
  if (c.relay) return 'relay';
  return [
    c.remote ? 'remote' : 'local',
    c.protocol,
    'port ${c.port}',
    addressShapeLabel(c.shape),
    if (c.relayConfigured) 'relay configured',
  ].join(' · ');
}

class DeviceAttention {
  const DeviceAttention({required this.total, required this.notResponding});
  final int total;
  final int notResponding;
}

String _thousands(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
