import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/tracking_screen.dart';

void main() {
  for (final state in ['requested', 'en_route']) {
    testWidgets('patient tracking route uses booking UI for $state',
        (tester) async {
      final dio = Dio();
      dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
        final data = request.path.endsWith('/trips')
            ? <dynamic>[
                <String, dynamic>{
                  'id': 'test-trip',
                  'status': state,
                  'hospital_id': 'test-hospital',
                  'hospital_name': 'Test Hospital',
                  'needs_dispatcher': false,
                  'is_patient': true,
                },
              ]
            : <dynamic>[];
        handler.resolve(Response<dynamic>(
          requestOptions: request,
          statusCode: 200,
          data: data,
        ));
      }));
      await tester.pumpWidget(ProviderScope(
        overrides: [dioProvider.overrideWithValue(dio)],
        child: const MaterialApp(
          home: TrackingScreen(accessToken: 'test-token'),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Call 112'), findsOneWidget);
      expect(find.text('Request hospital ambulance'), findsOneWidget);
      expect(find.text('Driver registration'), findsNothing);
      expect(find.text('Hospital driver approvals'), findsNothing);
      if (state == 'requested') {
        expect(find.text('Searching for a driver'), findsOneWidget);
        expect(find.textContaining('No ambulance is confirmed'), findsOneWidget);
      } else {
        expect(find.text('On the way'), findsOneWidget);
        expect(find.textContaining('Awaiting driver GPS'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      dio.close();
    });
  }
}
