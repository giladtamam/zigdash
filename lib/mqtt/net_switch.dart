/// Which network the phone is on, as far as reconnecting cares
/// (docs: the fast Wi-Fi ⇄ mobile switch). Any VPN, and several kinds
/// at once that don't reduce to one, are [unknown].
enum NetworkKind { wifiOrEthernet, mobile, none, unknown }

/// Test builds only (--dart-define=ZIGDASH_NETSWITCH_OLD=true): reconnect as
/// before the switch fix (no network signal, candidates one after another,
/// taps refuse while reconnecting, shortcuts without the relay), so before
/// and after are timed from the same log lines.
const netSwitchOld = bool.fromEnvironment('ZIGDASH_NETSWITCH_OLD');

/// Where the network-switch timings go: debugPrint in the app and the
/// shortcut engine, nothing in tests. Kept free of Flutter so the manager
/// still runs in the bin/ harnesses.
void Function(String line)? netLog;
