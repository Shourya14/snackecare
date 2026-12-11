import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:snakecare_driver/data/driver_repository.dart';
import 'package:snakecare_driver/domain/models.dart';

class MockHttpClientAdapter extends Mock implements HttpClientAdapter {}

class FakeRequestOptions extends Fake implements RequestOptions {}

void main() {
  late Dio dio;
  late MockHttpClientAdapter adapter;
  late DriverRepository repository;
  final requests = <RequestOptions>[];

  setUpAll(() {
    registerFallbackValue(FakeRequestOptions());
  });

  setUp(() {
    requests.clear();
    adapter = MockHttpClientAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'));
    dio.httpClientAdapter = adapter;
    repository = DriverRepository(dio, 'test-token');
    when(() => adapter.close(force: any(named: 'force'))).thenReturn(null);
  });

  tearDown(() => dio.close(force: true));

  void respond(int status, Object? data) {
    when(() => adapter.fetch(any(), any(), any())).thenAnswer((invocation) async {
      final options = invocation.positionalArguments[0] as RequestOptions;
      requests.add(options);
      return ResponseBody.fromString(
        jsonEncode(data),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });
  }

  Map<String, dynamic> profileJson() => {
        'id': 'driver-1',
        'user_id': 'user-1',
        'hospital_id': 'hospital-1',
        'status': 'approved',
        'availability': 'available',
      };

  test('GET profile sends bearer token and parses response', () async {
    respond(200, profileJson());
    final profile = await repository.getProfile();

    expect(profile.id, 'driver-1');
    expect(requests.single.method, 'GET');
    expect(requests.single.path, '/api/v1/ambulance-tracking/driver/me');
    expect(requests.single.headers['Authorization'], 'Bearer test-token');
  });

  test('availability PATCH sends expected JSON field', () async {
    respond(200, profileJson());
    await repository.setAvailability(DriverAvailability.available);

    expect(requests.single.method, 'PATCH');
    final rawBody = requests.single.data;
    final body = rawBody is String
        ? jsonDecode(rawBody) as Map<String, dynamic>
        : rawBody as Map<String, dynamic>;
    expect(body, {'availability': 'available'});
  });

  test('busy availability is rejected locally', () {
    expect(
      () => repository.setAvailability(DriverAvailability.busy),
      throwsArgumentError,
    );
  });

  test('location POST sends coordinates and UTC captured_at', () async {
    respond(200, profileJson());
    await repository.pushLocation(
      latitude: 18.52,
      longitude: 73.85,
      accuracyM: 7,
      capturedAt: DateTime.utc(2026, 12, 10, 10),
    );

    expect(requests.single.path, '/api/v1/ambulance-tracking/driver/location');
    final rawBody = requests.single.data;
    final body = rawBody is String
        ? jsonDecode(rawBody) as Map<String, dynamic>
        : rawBody as Map<String, dynamic>;
    expect(body['latitude'], 18.52);
    expect(body['longitude'], 73.85);
    expect(body['accuracy_m'], 7);
    expect(body['captured_at'], '2026-12-10T10:00:00.000Z');
  });


  test('hospital picker loads active hospitals from backend', () async {
    respond(200, [
      {'id': 'hospital-1', 'name': 'City Hospital', 'address': 'Pune'},
    ]);
    final hospitals = await repository.getHospitals(search: 'City');

    expect(hospitals.single.id, 'hospital-1');
    expect(hospitals.single.name, 'City Hospital');
    expect(requests.single.path, '/api/v1/ambulance-tracking/hospitals');
    expect(requests.single.queryParameters['search'], 'City');
    expect(requests.single.headers['Authorization'], 'Bearer test-token');
  });

  test('registration submits selected hospital and driver details', () async {
    respond(201, {
      'id': 'registration-1',
      'hospital_id': 'hospital-1',
      'driver_name': 'Asha Patil',
      'vehicle_number': 'MH12AB1234',
      'status': 'pending',
      'verification_reference': 'EMP-123',
    });
    await repository.register(
      hospitalId: 'hospital-1',
      driverName: ' Asha Patil ',
      vehicleNumber: ' MH12AB1234 ',
      verificationReference: ' EMP-123 ',
    );

    expect(requests.single.method, 'POST');
    expect(requests.single.path, '/api/v1/ambulance-tracking/drivers');
    final rawBody = requests.single.data;
    final body = rawBody is String
        ? jsonDecode(rawBody) as Map<String, dynamic>
        : rawBody as Map<String, dynamic>;
    expect(body, {
      'hospital_id': 'hospital-1',
      'driver_name': 'Asha Patil',
      'vehicle_number': 'MH12AB1234',
      'verification_reference': 'EMP-123',
    });
  });

  test('active trip endpoint returns null when no trip exists', () async {
    respond(200, null);
    expect(await repository.getActiveTrip(), isNull);
  });
}
