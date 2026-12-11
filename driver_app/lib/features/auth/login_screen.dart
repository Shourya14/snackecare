import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_driver/core/api_client.dart';
import 'package:snakecare_driver/domain/models.dart';
import 'package:snakecare_driver/features/auth/driver_registration_screen.dart';
import 'package:snakecare_driver/features/home/home_screen.dart';
import 'package:snakecare_driver/src/core/network/session_repository.dart';
import 'package:snakecare_driver/src/core/security/token_store.dart';

final driverAuthStateProvider = StateProvider<DriverAuthState>((ref) =>
    const DriverAuthState.signedOut());

class DriverAuthState {
  const DriverAuthState.signedOut()
      : profile = null,
        message = null,
        accessToken = null;

  const DriverAuthState.ready(this.profile, this.accessToken)
      : message = null;

  const DriverAuthState.blocked(this.message)
      : profile = null,
        accessToken = null;

  final DriverProfile? profile;
  final String? message;
  final String? accessToken;
}

class DriverLoginScreen extends ConsumerStatefulWidget {
  const DriverLoginScreen({super.key});

  @override
  ConsumerState<DriverLoginScreen> createState() => _DriverLoginScreenState();
}

class _DriverLoginScreenState extends ConsumerState<DriverLoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _registrationToken;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      final firebaseUser = credential.user;
      if (firebaseUser == null) throw StateError('Firebase sign-in failed.');
      await firebaseUser.reload();
      final refreshedUser = FirebaseAuth.instance.currentUser;
      if (refreshedUser == null) throw StateError('Firebase sign-in failed.');
      if (!refreshedUser.emailVerified) {
        await refreshedUser.sendEmailVerification();
        await FirebaseAuth.instance.signOut();
        throw StateError(
          'Verify your email using the link we sent, then sign in again.',
        );
      }
      final idToken = await refreshedUser.getIdToken(true);
      if (idToken == null) throw StateError('Firebase did not issue an ID token.');

      final dio = ref.read(dioProvider);
      final session = await SessionRepository(
        dio,
        ref.read(tokenStoreProvider),
      ).createSession(idToken);
      final accessToken = session.accessToken;
      if (!session.canUseDriverApp) {
        await ref.read(tokenStoreProvider).clear();
        await FirebaseAuth.instance.signOut();
        throw StateError('This account role cannot use the driver application.');
      }

      final profileResponse = await dio.get<Map<String, dynamic>>(
        '/api/v1/ambulance-tracking/driver/me',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      final profile = DriverProfile.fromJson(profileResponse.data!);
      if (profile.status != DriverRegistrationStatus.approved) {
        ref.read(driverAuthStateProvider.notifier).state =
            const DriverAuthState.blocked(
          'Your driver registration is awaiting hospital approval. '
          'You cannot go online until the hospital approves your registration.',
        );
      } else {
        ref.read(driverAuthStateProvider.notifier).state =
            DriverAuthState.ready(profile, accessToken);
      }
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) {
        // SessionRepository saved the backend access token in secure storage.
        final savedToken = await ref.read(tokenStoreProvider).readAccessToken();
        if (savedToken == null || savedToken.isEmpty) {
          setState(() => _error = 'Your session could not be restored. Please sign in again.');
        } else {
          _registrationToken = savedToken;
        }
      } else {
        setState(() => _error = _dioMessage(error));
      }
    } on FirebaseAuthException catch (error) {
      setState(() => _error = error.message ?? 'Firebase sign-in failed.');
    } catch (error) {
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic> && data['detail'] is String) {
      return data['detail'] as String;
    }
    return error.message ?? 'Could not connect to SnakeCare. Try again.';
  }

  Future<void> _signOut() async {
    if (mounted) setState(() => _registrationToken = null);
    await FirebaseAuth.instance.signOut();
    await ref.read(tokenStoreProvider).clear();
    ref.read(driverAuthStateProvider.notifier).state =
        const DriverAuthState.signedOut();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(driverAuthStateProvider);
    if (authState.profile != null && authState.accessToken != null) {
      return DriverHomeScreen(profile: authState.profile!, accessToken: authState.accessToken!, onSignOut: _signOut);
    }
    if (_registrationToken != null) {
      return DriverRegistrationScreen(
        dio: ref.read(dioProvider),
        accessToken: _registrationToken!,
        onSubmitted: () {
          setState(() => _registrationToken = null);
          ref.read(driverAuthStateProvider.notifier).state =
              const DriverAuthState.blocked(
            'Registration submitted successfully. Your selected hospital must review and approve it before you can go online. Sign in again after approval.',
          );
        },
        onSignOut: _signOut,
      );
    }
    if (authState.message != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Driver registration')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.hourglass_top, size: 56),
              const SizedBox(height: 16),
              Text(authState.message!, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              const Text(
                'Registration details must be submitted and approved by your hospital. '
                'This app will show your driver workspace after approval.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _signOut, child: const Text('Sign out')),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('SnakeCare Driver')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.local_hospital, size: 64),
                  const SizedBox(height: 16),
                  Text('Driver sign in', style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                    onSubmitted: (_) => _busy ? null : _signIn(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _signIn,
                    child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator())
                        : const Text('Sign in'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Access is limited to hospital-approved ambulance drivers. '
                    'SnakeCare is a hospital fleet coordination tool and is not connected to 108/112 dispatch.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
