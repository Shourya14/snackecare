import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_driver/src/core/network/session_repository.dart';

void main() {
  group('BackendSession', () {
    test('accepts ambulance crew account', () {
      final session = BackendSession.fromJson({
        'access_token': 'access',
        'refresh_token': 'refresh',
        'user': {'role': 'ambulance_crew'},
      });
      expect(session.canUseDriverApp, isTrue);
      expect(session.isRegistrationFallback, isFalse);
    });

    test('accepts patient as hospital-managed registration fallback', () {
      final session = BackendSession.fromJson({
        'access_token': 'access',
        'refresh_token': 'refresh',
        'user': {'role': 'patient'},
      });
      expect(session.canUseDriverApp, isTrue);
      expect(session.isRegistrationFallback, isTrue);
    });

    test('rejects missing user role', () {
      expect(
        () => BackendSession.fromJson({
          'access_token': 'access',
          'refresh_token': 'refresh',
        }),
        throwsFormatException,
      );
    });
  });
}
