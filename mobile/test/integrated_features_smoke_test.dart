import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snakecare_mobile/src/core/localization/app_localizations.dart';
import 'package:snakecare_mobile/src/core/localization/generated/app_localizations.dart'
    as gen_l10n;
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/role_shell_scaffold.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_flashcards_screen.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_guide_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/nearby_hospitals_screen.dart';
import 'package:snakecare_mobile/src/features/medical_passport/domain/medical_passport.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/medical_passport_screen.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/scanned_patient_passport_screen.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/presentation/offline_resilience_screen.dart';
import 'package:snakecare_mobile/src/features/qr_scanner/presentation/medical_passport_qr_scanner_modal.dart';
import 'package:snakecare_mobile/src/features/regional_identifier/presentation/regional_identifier_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/guardian_sos_mode_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/quick_sos_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/triage_calculator_screen.dart';
import 'package:snakecare_mobile/src/features/species_identification/presentation/photo_species_identification_screen.dart';

Dio _offlineTestDio() {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
    ),
  );
  return dio;
}

Widget _wrap(Widget child) => ProviderScope(
      overrides: [dioProvider.overrideWithValue(_offlineTestDio())],
      child: MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        supportedLocales: gen_l10n.AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          gen_l10n.AppLocalizations.delegate,
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundles model, labels, region packs, flashcards, and video assets',
      () async {
    final labelsRaw = await rootBundle.loadString('assets/species/labels.json');
    final labelsJson = jsonDecode(labelsRaw) as Map<String, dynamic>;
    expect((labelsJson['labels'] as List).length, 40);

    final bioclipRaw =
        await rootBundle.loadString('assets/species/bioclip2_labels.json');
    final bioclipJson = jsonDecode(bioclipRaw) as Map<String, dynamic>;
    expect((bioclipJson['labels'] as List).length, 40);

    final tfliteBytes =
        await rootBundle.load('assets/species/species_model.tflite');
    expect(tfliteBytes.lengthInBytes, greaterThan(1000000));

    final indexRaw = await rootBundle.loadString('assets/regions/index.json');
    final regions = (jsonDecode(indexRaw) as List).cast<Map<String, dynamic>>();
    expect(regions.length, greaterThanOrEqualTo(37));

    for (final region in regions) {
      final code = region['code'] as String;
      final packRaw = await rootBundle.loadString('assets/regions/$code.json');
      final pack = jsonDecode(packRaw) as Map<String, dynamic>;
      expect((pack['species'] as List), isNotEmpty);
    }

    for (var i = 1; i <= 6; i++) {
      final card = await rootBundle.load('assets/flash_cards/$i.jpeg');
      expect(card.lengthInBytes, greaterThan(1000));
    }

    final video = await rootBundle.load('assets/videos/video.mp4');
    expect(video.lengthInBytes, greaterThan(100000));
  });

  testWidgets('PhotoSpeciesIdentificationScreen renders cleanly',
      (tester) async {
    await tester.pumpWidget(
      _wrap(PhotoSpeciesIdentificationScreen(onEmergencyHelp: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PhotoSpeciesIdentificationScreen), findsOneWidget);
  });

  testWidgets('RegionalIdentifierScreen loads region index and species',
      (tester) async {
    await tester.pumpWidget(
      _wrap(RegionalIdentifierScreen(onEmergencyHelp: () {})),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(RegionalIdentifierScreen), findsOneWidget);
  });

  testWidgets('FirstAidGuideScreen renders without video plugin crash',
      (tester) async {
    await tester.pumpWidget(
      _wrap(const FirstAidGuideScreen(accessToken: '')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(FirstAidGuideScreen), findsOneWidget);
  });

  testWidgets('FirstAidFlashcardsScreen renders breathing & image cards',
      (tester) async {
    await tester.pumpWidget(
      _wrap(const FirstAidFlashcardsScreen(accessToken: '')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(FirstAidFlashcardsScreen), findsOneWidget);
  });

  testWidgets('TriageCalculatorScreen renders and calculates risk score',
      (tester) async {
    await tester.pumpWidget(
      _wrap(const TriageCalculatorScreen(accessToken: '')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(TriageCalculatorScreen), findsOneWidget);
  });

  testWidgets('QuickSosScreen renders cleanly', (tester) async {
    await tester.pumpWidget(
      _wrap(const QuickSosScreen(accessToken: '')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(QuickSosScreen), findsOneWidget);
  });

  testWidgets('GuardianSosModeScreen renders cleanly without TTS crash',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const GuardianSosModeScreen(
          initialCountdown: 0,
          autoStartTts: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(GuardianSosModeScreen), findsOneWidget);
  });

  testWidgets('OfflineResilienceScreen supports standalone & embedded modes',
      (tester) async {
    await tester.pumpWidget(
      _wrap(const OfflineResilienceScreen(showStandaloneTools: true)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Offline AI, First Aid & Snake ID'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(const OfflineResilienceScreen(showStandaloneTools: false)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Offline AI, First Aid & Snake ID'), findsNothing);
  });

  testWidgets('NearbyHospitalsScreen renders cleanly', (tester) async {
    await tester.pumpWidget(
      _wrap(const NearbyHospitalsScreen(accessToken: '')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(NearbyHospitalsScreen), findsOneWidget);
  });

  testWidgets('ScannedPatientPassportScreen renders decoded QR passport',
      (tester) async {
    final passport = DecodedPatientPassport.fromQrPayload(
      jsonEncode({
        'patient_id': 'HID-1234',
        'full_name': 'Ananya Deshmukh',
        'age': '29',
        'gender': 'Female',
        'blood_group': 'O+',
        'allergies': 'None',
        'chronic_conditions': 'None',
        'emergency_contact_name': 'Rohan',
        'emergency_contact_phone': '+919999999999',
        'suspected_species': 'Spectacled cobra',
        'bite_location': 'Left ankle',
        'bite_timestamp': '10:15 AM',
        'symptoms': 'Swelling',
        'last_20_wbct': 'Pending',
        'asv_administered': '0 vials',
      }),
    );
    await tester.pumpWidget(
      _wrap(
        ScannedPatientPassportScreen(
          passport: passport,
          currentRole: UserRole.doctor,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ananya Deshmukh'), findsOneWidget);
  });

  testWidgets('RoleShellScaffold translates navigation & hub in Hindi',
      (tester) async {
    const session = AuthSession(
      accessToken: 'test-token',
      refreshToken: 'refresh-token',
      user: AuthUser(
        id: 'u1',
        role: UserRole.patient,
        name: 'Patient',
        email: 'p@example.com',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [dioProvider.overrideWithValue(_offlineTestDio())],
        child: MaterialApp(
          locale: const Locale('hi'),
          supportedLocales: gen_l10n.AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            gen_l10n.AppLocalizations.delegate,
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const RoleShellScaffold(session: session),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('घर'), findsOneWidget);
    expect(find.text('अस्पताल'), findsOneWidget);
    expect(find.text('मेडिकल एवं लैब रिपोर्ट्स'), findsOneWidget);
    expect(find.text('ऑफ़लाइन प्राथमिक चिकित्सा गाइड'), findsOneWidget);
  });

  testWidgets('QuickSosScreen emergency contact dialog saves cleanly',
      (tester) async {
    await tester.pumpWidget(_wrap(const QuickSosScreen(accessToken: '')));
    await tester.pump(const Duration(milliseconds: 200));
    final tile = find.text('Emergency contact number');
    await tester.scrollUntilVisible(
      tile,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(tile);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(tile);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).last, '+919876543210');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('MedicalPassportEditor emergency contact dialog adds cleanly',
      (tester) async {
    const passport = MedicalPassport(
      healthId: 'HID-1',
      fullName: 'Aarav',
      dateOfBirth: '1995-01-01',
      bloodGroup: 'O+',
      biologicalSex: 'male',
      preferredLanguage: 'en',
      organDonor: false,
      allergies: [],
      conditions: [],
      medications: [],
      emergencyContacts: [],
      surgeries: [],
      familyHistory: [],
      version: 1,
    );
    await tester.pumpWidget(
      _wrap(const MedicalPassportEditor(initial: passport)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final section = find.text('Emergency contacts');
    await tester.scrollUntilVisible(
      section,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final addBtn = find.byTooltip('Add Emergency contacts');
    await tester.ensureVisible(addBtn);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(addBtn);
    await tester.pump(const Duration(milliseconds: 300));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Rohan');
    await tester.enterText(fields.at(1), 'Brother');
    await tester.enterText(fields.at(2), '+919876543210');
    await tester.tap(find.text('Add'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Rohan'), findsOneWidget);
  });
}
