import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/analytics/analytics_events.dart';
import 'package:zigdash/core/router/routes.dart';

void main() {
  test('Remote control\'s address says how it was reached; Settings by default', () {
    expect(Routes.homeRemote('c1'), '/settings/home/c1/remote');
    expect(Routes.homeRemote('c1', from: RemoteFrom.door), '/settings/home/c1/remote?from=door');
    expect(Routes.homeRemote('c1', from: RemoteFrom.people), '/settings/home/c1/remote?from=people');
  });
}
