import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_driver/core/api_client.dart';
import 'package:snakecare_driver/src/core/security/token_store.dart';
import 'package:snakecare_driver/domain/models.dart';
import 'package:snakecare_driver/src/core/config/app_config.dart';
import 'package:snakecare_driver/src/core/theme/app_theme.dart';
import 'package:snakecare_driver/features/auth/login_screen.dart';
import 'package:snakecare_driver/features/home/home_screen.dart';
import 'package:dio/dio.dart';

import 'package:snakecare_driver/firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.firebaseEnabled) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  runApp(const ProviderScope(child: SnakeCareDriverApp()));
}

class SnakeCareDriverApp extends StatelessWidget {
  const SnakeCareDriverApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SnakeCare Driver',
        debugShowCheckedModeBanner: false,
        theme: DriverAppTheme.light,
        home: AppConfig.firebaseEnabled
            ? const DriverAppGate()
            : const _FirebaseConfigurationRequired(),
      );
}

class _FirebaseConfigurationRequired extends StatelessWidget {
  const _FirebaseConfigurationRequired();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Firebase is not enabled for this build. Configure Firebase and '
              'run with --dart-define=FIREBASE_ENABLED=true.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}

class DriverAppGate extends ConsumerStatefulWidget {
  const DriverAppGate({super.key});

  @override
  ConsumerState<DriverAppGate> createState() => _DriverAppGateState();
}

class _DriverAppGateState extends ConsumerState<DriverAppGate> {
  late final Future<void> _restoreFuture;

  @override
  void initState() {
    super.initState();
    _restoreFuture = _restoreSession();
  }

  Future<void> _restoreSession() async {
    final storage = ref.read(secureStorageProvider);
    final token = await storage.read(key: accessTokenStorageKey);
    if (token == null || token.isEmpty) return;
    try {
      final response = await ref.read(dioProvider).get<Map<String, dynamic>>(
        '/api/v1/ambulance-tracking/driver/me',
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final profile = DriverProfile.fromJson(response.data!);
      if (profile.status == DriverRegistrationStatus.approved) {
        ref.read(driverAuthStateProvider.notifier).state =
            DriverAuthState.ready(profile, token);
      } else {
        ref.read(driverAuthStateProvider.notifier).state =
            const DriverAuthState.blocked(
          'Your driver registration is awaiting hospital approval.',
        );
      }
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) {
        ref.read(driverAuthStateProvider.notifier).state =
            const DriverAuthState.blocked(
          'No driver registration was found. Please contact your hospital administrator.',
        );
      } else if (error.response?.statusCode == 401) {
        await storage.delete(key: accessTokenStorageKey);
        await storage.delete(key: refreshTokenStorageKey);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(driverAuthStateProvider);
    return FutureBuilder<void>(
      future: _restoreFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (state.profile != null && state.accessToken != null) {
          return DriverHomeScreen(
            profile: state.profile!,
            accessToken: state.accessToken!,
            onSignOut: () async {
              await FirebaseAuth.instance.signOut();
              await ref.read(tokenStoreProvider).clear();
              ref.read(driverAuthStateProvider.notifier).state =
                  const DriverAuthState.signedOut();
            },
          );
        }
        return const DriverLoginScreen();
      },
    );
  }
}
