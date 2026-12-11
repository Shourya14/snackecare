import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_driver/core/api_client.dart';
import 'package:snakecare_driver/domain/models.dart';
import 'package:snakecare_driver/features/home/home_screen.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = switch (options.path) {
      '/api/v1/ambulance-tracking/driver/me' => {
          'id': 'driver-1',
          'user_id': 'user-1',
          'hospital_id': 'hospital-1',
          'hospital_name': 'City Hospital',
          'driver_name': 'Asha',
          'status': 'approved',
          'availability': 'offline',
        },
      '/api/v1/ambulance-tracking/driver/offers' => <dynamic>[],
      '/api/v1/ambulance-tracking/driver/active-trip' => null,
      _ => <String, dynamic>{},
    };
    return ResponseBody.fromString(jsonEncode(data), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('shows driver status, no offers and no active trip', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
      ..httpClientAdapter = _OfflineAdapter();
    addTearDown(() => dio.close(force: true));

    final profile = DriverProfile(
      id: 'driver-1',
      userId: 'user-1',
      hospitalId: 'hospital-1',
      hospitalName: 'City Hospital',
      driverName: 'Asha',
      status: DriverRegistrationStatus.approved,
      availability: DriverAvailability.offline,
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: MaterialApp(
        home: DriverHomeScreen(
          profile: profile,
          accessToken: 'test-token',
          onSignOut: () async {},
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('SnakeCare Driver'), findsOneWidget);
    expect(find.text('Hello, Asha'), findsOneWidget);
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(find.text('No pending offers right now.'), findsOneWidget);
    expect(find.text('No active trip assigned.'), findsOneWidget);
  });
}
