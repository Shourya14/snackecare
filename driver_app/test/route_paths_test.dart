import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_driver/src/core/routing/route_paths.dart';

void main() {
  test('redirects unauthenticated users to login', () {
    expect(
      driverRouteRedirect(hasBackendSession: false, location: DriverRoutePaths.home),
      DriverRoutePaths.login,
    );
  });

  test('redirects authenticated users away from login', () {
    expect(
      driverRouteRedirect(hasBackendSession: true, location: DriverRoutePaths.login),
      DriverRoutePaths.home,
    );
  });

  test('allows authenticated protected route', () {
    expect(
      driverRouteRedirect(hasBackendSession: true, location: DriverRoutePaths.home),
      isNull,
    );
  });
}
