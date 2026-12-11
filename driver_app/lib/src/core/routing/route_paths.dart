/// Central route names/paths; feature screens are wired in the app shell.
class DriverRoutePaths {
  DriverRoutePaths._();
  static const login = '/login';
  static const home = '/home';
  static const registration = '/registration';
  static const activeTrip = '/trip';
}

/// Prevents protected driver screens from being opened without a backend JWT.
String? driverRouteRedirect({required bool hasBackendSession, required String location}) {
  final isLogin = location == DriverRoutePaths.login;
  if (!hasBackendSession && !isLogin) return DriverRoutePaths.login;
  if (hasBackendSession && isLogin) return DriverRoutePaths.home;
  return null;
}
