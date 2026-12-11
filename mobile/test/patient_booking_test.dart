import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/patient_booking_screen.dart';

Widget _app(Dio dio) => ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: const MaterialApp(
        home: PatientBookingScreen(accessToken: 'test-token'),
      ),
    );

Dio _dio({List<dynamic> trips = const <dynamic>[],
  List<dynamic> hospitals = const <dynamic>[]}) {
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
    final data = request.path.endsWith('/trips') ? trips : hospitals;
    handler.resolve(Response<dynamic>(
      requestOptions: request,
      statusCode: 200,
      data: data,
    ));
  }));
  return dio;
}

Map<String, dynamic> _trip(String status) => <String, dynamic>{
      'id': 'trip-1',
      'hospital_id': 'hospital-1',
      'hospital_name': 'City General Hospital',
      'status': status,
      'needs_dispatcher': status == 'no_driver',
      'safety_notice':
          'SnakeCare registered hospital fleet only — not connected to 108/112 dispatch.',
    };

void main() {
  testWidgets('shows hospital selector and disables request until selected',
      (tester) async {
    final dio = _dio(hospitals: <dynamic>[
      <String, dynamic>{'id': 'hospital-1', 'name': 'City General Hospital'},
    ]);
    await tester.pumpWidget(_app(dio));
    await tester.pumpAndSettle();
    expect(find.text('Choose a hospital'), findsOneWidget);
    expect(find.text('Request ambulance'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Request ambulance'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Call 112'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dio.close();
  });

  testWidgets('offered status is not presented as confirmed', (tester) async {
    final dio = _dio(trips: <dynamic>[_trip('offered')]);
    await tester.pumpWidget(_app(dio));
    await tester.pumpAndSettle();
    expect(find.text('Driver offered'), findsOneWidget);
    expect(find.textContaining('not yet confirmed'), findsOneWidget);
    expect(find.textContaining('booked'), findsNothing);
    expect(find.text('Call 112'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dio.close();
  });

  testWidgets('no-driver state tells patient to call 112', (tester) async {
    final dio = _dio(trips: <dynamic>[_trip('no_driver')]);
    await tester.pumpWidget(_app(dio));
    await tester.pumpAndSettle();
    expect(find.text('No driver available — call 112'), findsOneWidget);
    expect(find.textContaining('No hospital-fleet driver is available'), findsOneWidget);
    expect(find.text('Call 112'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dio.close();
  });

  testWidgets('assigned status may display driver and rough ETA disclaimer',
      (tester) async {
    final trip = _trip('assigned')
      ..['driver_name'] = 'Ramesh Patil'
      ..['vehicle_number'] = 'MH12AB1234'
      ..['eta'] = <String, dynamic>{
        'distance_km': 4.2,
        'estimated_minutes': 9,
        'formula': 'straight_line_30kmh',
        'disclaimer': 'rough estimate, not a routing result',
      };
    final dio = _dio(trips: <dynamic>[trip]);
    await tester.pumpWidget(_app(dio));
    await tester.pumpAndSettle();
    expect(find.text('Driver assigned'), findsOneWidget);
    expect(find.textContaining('Ramesh Patil'), findsOneWidget);
    expect(find.textContaining('Rough ETA: 9 min'), findsOneWidget);
    expect(find.text('rough estimate, not a routing result'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dio.close();
  });
  testWidgets('active request and history are separate tabs', (tester) async {
    final active = _trip('en_route')..['created_at'] = '2026-12-10T10:00:00Z';
    final old = _trip('completed')
      ..['id'] = 'trip-old'
      ..['hospital_name'] = 'Old City Hospital'
      ..['created_at'] = '2026-12-09T10:00:00Z';
    final dio = _dio(trips: <dynamic>[active, old]);
    await tester.pumpWidget(_app(dio));
    await tester.pumpAndSettle();
    expect(find.text('On the way'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Trip completed'), findsOneWidget);
    expect(find.textContaining('Old City Hospital'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dio.close();
  });

  testWidgets('history tab shows empty state when there are no older trips',
      (tester) async {
    final dio = _dio(trips: <dynamic>[_trip('offered')]);
    await tester.pumpWidget(_app(dio));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('No previous ambulance requests.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    dio.close();
  });

}
