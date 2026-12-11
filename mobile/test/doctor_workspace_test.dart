import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/data/doctor_workspace_repository.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/domain/doctor_workspace.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/presentation/doctor_workspace_screen.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/clinical_history_screen.dart';

class FakeDoctorWorkspaceRepository extends DoctorWorkspaceRepository {
  FakeDoctorWorkspaceRepository() : super(Dio());

  DoctorWorkspace value = DoctorWorkspace.fromJson(_workspaceJson);
  int acknowledgementCount = 0;
  int workspaceFetchCount = 0;

  @override
  Future<DoctorWorkspace> getWorkspace(String token) async {
    workspaceFetchCount++;
    return value;
  }

  @override
  Future<DoctorPreAlert> acknowledgePreAlert(String token, String preAlertId,
      {String? responseNote}) async {
    acknowledgementCount++;
    value = DoctorWorkspace(
      doctor: value.doctor,
      hospital: value.hospital,
      authorizedPatients: value.authorizedPatients,
      preAlerts: value.preAlerts.map((alert) => alert.id == preAlertId
          ? DoctorPreAlert(
              id: alert.id,
              emergencyId: alert.emergencyId,
              hospitalId: alert.hospitalId,
              status: 'acknowledged',
              notice: alert.notice,
              sharedPayload: alert.sharedPayload,
              expiresAt: alert.expiresAt,
              createdAt: alert.createdAt,
              respondedAt: DateTime.utc(2026, 12, 10),
              responseNote: responseNote,
            )
          : alert).toList(),
      disclaimer: value.disclaimer,
    );
    return value.preAlerts.first;
  }
}

const Map<String, dynamic> _workspaceJson = {
  'doctor': {
    'id': 'doctor-1',
    'display_name': 'Dr. Rao',
    'email': 'doctor@example.org',
    'role': 'doctor',
  },
  'hospital': {
    'id': 'hospital-1',
    'name': 'City General Hospital',
    'address': '12 MG Road',
    'city': 'Pune',
  },
  'authorized_patients': [
    {
      'grant_id': 'grant-1',
      'patient_user_id': 'patient-1',
      'health_id': 'HEALTH-123',
      'patient_name': 'Aarav Kulkarni',
      'blood_group': 'O+',
      'granted_at': '2026-12-10T15:00:00Z',
      'expires_at': '2026-12-11T15:00:00Z',
    },
  ],
  'pre_alerts': [
    {
      'id': 'alert-1',
      'emergency_id': 'emergency-1',
      'hospital_id': 'hospital-1',
      'status': 'pending',
      'notice': 'Incoming suspected snakebite pre-alert',
      'shared_payload': <String, dynamic>{},
      'expires_at': '2026-12-10T17:30:00Z',
      'created_at': '2026-12-10T16:15:00Z',
      'responded_at': null,
      'response_note': null,
    },
  ],
  'disclaimer': 'Patient-reported Medical Passport records only. Verify clinically before treatment.',
};

void main() {
  late FakeDoctorWorkspaceRepository repository;

  Future<void> showWorkspace(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [doctorWorkspaceRepositoryProvider.overrideWithValue(repository)],
      child: const MaterialApp(home: DoctorWorkspaceScreen(accessToken: 'test-token')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
  }

  setUp(() => repository = FakeDoctorWorkspaceRepository());

  testWidgets('shows hospital, authorized patients, pre-alert and disclaimer', (tester) async {
    await showWorkspace(tester);
    expect(find.text('City General Hospital'), findsOneWidget);
    expect(find.text('Aarav Kulkarni'), findsOneWidget);
    expect(find.text('Incoming suspected snakebite pre-alert'), findsOneWidget);
    expect(find.text('Acknowledge'), findsOneWidget);
    expect(find.textContaining('Verify clinically before treatment'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('acknowledges a pending pre-alert', (tester) async {
    await showWorkspace(tester);
    await tester.tap(find.text('Acknowledge'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(repository.acknowledgementCount, 1);
    expect(find.text('ACKNOWLEDGED'), findsOneWidget);
    expect(find.text('Acknowledge'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });


  testWidgets('refreshes workspace every five seconds', (tester) async {
    await showWorkspace(tester);
    expect(repository.workspaceFetchCount, 1);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(repository.workspaceFetchCount, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opens clinical history with the selected Health ID', (tester) async {
    await showWorkspace(tester);
    await tester.tap(find.text('Aarav Kulkarni'));
    await tester.pumpAndSettle();
    expect(find.byType(ClinicalHistoryScreen), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text, 'HEALTH-123');
    await tester.pumpWidget(const SizedBox());
  });
}
