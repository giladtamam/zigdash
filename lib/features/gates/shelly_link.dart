// A Shelly over HTTP on the local network: `dart:io` platforms, a stub
// that never answers on web.
export 'shelly_link_stub.dart' if (dart.library.io) 'shelly_link_io.dart';
export 'shelly_link_api.dart';
