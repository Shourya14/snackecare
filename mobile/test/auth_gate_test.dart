import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/auth_gate.dart';

Dio _offlineTestDio() {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ),
        );
      },
    ),
  );
  return dio;
}

ProviderScope _scoped(Widget child) => ProviderScope(
      overrides: [dioProvider.overrideWithValue(_offlineTestDio())],
      child: child,
    );

void main() {
  for (final role in UserRole.values) {
    testWidgets('home isolates ${role.name} tools', (tester) async {
      final session = AuthSession(
        accessToken: 'test',
        refreshToken: 'test',
        user: AuthUser(id: 'test', role: role),
      );
      await tester.pumpWidget(
        _scoped(MaterialApp(home: RoleHomeScreen(session: session))),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Suspected snakebite?'),
        role == UserRole.patient ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Records'),
        role == UserRole.patient ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Duty & Offers'),
        role == UserRole.ambulanceCrew ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Dispatch Queue'),
        role == UserRole.ambulanceDispatcher ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('ambulance crew home has no patient or authority tools',
      (tester) async {
    const session = AuthSession(
      accessToken: 'test',
      refreshToken: 'test',
      user: AuthUser(id: 'driver', role: UserRole.ambulanceCrew),
    );
    await tester.pumpWidget(
      _scoped(const MaterialApp(home: RoleHomeScreen(session: session))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Duty & Offers'), findsOneWidget);
    expect(find.text('Active Trip'), findsOneWidget);
    expect(find.text('Suspected snakebite?'), findsNothing);
    expect(find.text('User Governance'), findsNothing);
  });

  testWidgets('shows safe Firebase setup state and 6 roles', (tester) async {
    await tester.pumpWidget(_scoped(const MaterialApp(home: AuthGate())));
    await tester.pumpAndSettle();

    expect(find.text('Choose your interface'), findsOneWidget);
    expect(find.text('Patient'), findsOneWidget);
    expect(find.text('Doctor'), findsOneWidget);
    expect(find.text('Hospital Admin'), findsOneWidget);
    expect(find.text('Dispatcher'), findsOneWidget);
    expect(find.text('Ambulance Crew'), findsOneWidget);
    expect(find.text('Govt Admin'), findsOneWidget);
    expect(
      find.textContaining('Authentication setup is required'),
      findsOneWidget,
    );
    expect(find.text('Open SOS'), findsOneWidget);
  });

  testWidgets('hides hospital operations from patients even via module preview',
      (tester) async {
    const session = AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      user: AuthUser(
        id: 'patient-1',
        role: UserRole.patient,
        email: 'patient@example.com',
      ),
    );

    await tester.pumpWidget(
      _scoped(
        const MaterialApp(
          home: RoleHomeScreen(session: session, modulePreview: '7'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hospital Operations (restricted)'), findsNothing);
    expect(find.text('Suspected snakebite?'), findsOneWidget);
  });

  testWidgets('doctor sees pre-alerts and active patients destinations',
      (tester) async {
    const session = AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      user: AuthUser(
        id: 'doctor-1',
        role: UserRole.doctor,
        email: 'doctor@example.com',
      ),
    );
    await tester.pumpWidget(
      _scoped(const MaterialApp(home: RoleHomeScreen(session: session))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pre-Alerts'), findsOneWidget);
    expect(find.text('Active Patients'), findsOneWidget);
    expect(find.text('System Health'), findsOneWidget);
  });

  testWidgets('does not grant an authority interface from portal selection',
      (tester) async {
    const session = AuthSession(
      accessToken: 'test-access-token',
      refreshToken: 'test-refresh-token',
      user: AuthUser(
        id: 'patient-1',
        role: UserRole.patient,
        email: 'patient@example.com',
      ),
    );

    await tester.pumpWidget(
      _scoped(
        MaterialApp(
          home: RoleAccessMismatchScreen(
            session: session,
            requestedRole: UserRole.hospitalAdmin,
            onUseAssignedRole: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Hospital Admin access is not assigned'),
      findsOneWidget,
    );
    expect(find.text('Open Patient interface'), findsOneWidget);
  });

  testWidgets('shows staff management to government administrators',
      (tester) async {
    const session = AuthSession(
      accessToken: 'government-access-token',
      refreshToken: 'government-refresh-token',
      user: AuthUser(
        id: 'government-admin-1',
        role: UserRole.governmentAdmin,
        email: 'admin@example.gov',
      ),
    );

    await tester.pumpWidget(
      _scoped(const MaterialApp(home: RoleHomeScreen(session: session))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Facility Claims'), findsOneWidget);
    expect(find.text('User Governance'), findsOneWidget);
    expect(find.text('Regional Health'), findsOneWidget);
  });

  testWidgets('shows server configuration button and opens server dialog',
      (tester) async {
    await tester.pumpWidget(_scoped(const MaterialApp(home: AuthGate())));
    await tester.pumpAndSettle();

    final serverFinder = find.textContaining('Server:');
    expect(serverFinder, findsOneWidget);
    await tester.ensureVisible(serverFinder);
    await tester.tap(serverFinder);
    await tester.pumpAndSettle();

    expect(find.text('Backend server connection'), findsOneWidget);
    expect(find.text('Test connection'), findsOneWidget);
  });
}
