import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/core/config/app_config.dart';
import 'package:snakecare_mobile/src/core/localization/generated/app_localizations.dart'
    as gen_l10n;
import 'package:snakecare_mobile/src/core/localization/language_selector_sheet.dart';
import 'package:snakecare_mobile/src/core/network/api_client.dart';
import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/data/auth_repository.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/auth_controller.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/role_shell_scaffold.dart';
import 'package:snakecare_mobile/src/features/emergency_handoff/presentation/emergency_handoff_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/hospital_coordination_landing_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_dashboard/presentation/hospital_dashboard_screen.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/data/offline_resilience_store.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/presentation/offline_resilience_screen.dart';

String _friendlyAuthMessage(Object error, {String? apiBaseUrl}) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' =>
        'The email address or password is incorrect.',
      'email-already-in-use' =>
        'An account already exists for this email. Sign in or reset the password.',
      'weak-password' => 'Use a stronger password with at least 6 characters.',
      'invalid-email' => 'Enter a valid email address.',
      'too-many-requests' =>
        'Too many attempts were made. Wait a few minutes, then try again.',
      'network-request-failed' =>
        'Authentication could not reach Firebase. Check your internet connection and try again.',
      'invalid-verification-code' =>
        'That verification code is incorrect. Check the SMS and try again.',
      'session-expired' => 'The verification code expired. Request a new code.',
      'quota-exceeded' =>
        'The SMS verification limit has been reached. Try again later or use email sign-in.',
      'user-disabled' =>
        'This account has been disabled. Contact a SnakeCare administrator.',
      _ => error.message ?? 'Authentication failed. Please try again.',
    };
  }
  final target = apiBaseUrl ?? AppConfig.apiBaseUrl;
  if (error is DioException) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    if (data is Map) {
      final detail = data['detail'] ?? data['title'] ?? data['message'];
      if (detail is String && detail.trim().isNotEmpty) {
        return status == null ? detail : 'Server error ($status): $detail';
      }
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'The SnakeCare API at $target timed out. The server may be offline or still starting up. '
          'Tap "Server" below to test or change the API URL. Emergency tools remain available offline.';
    }
    if (error.type == DioExceptionType.connectionError) {
      return 'Could not connect to the SnakeCare API at $target. Check your network connection or tap "Server" below to verify the server URL.';
    }
    if (status != null) {
      return switch (status) {
        401 => 'Your identity token was rejected by the server (HTTP 401). Please sign in again.',
        403 => 'This account is disabled or not permitted to access this service (HTTP 403).',
        404 => 'The authentication endpoint was not found at $target (HTTP 404). Check the API URL.',
        503 => 'The SnakeCare database or backend service is temporarily unavailable (HTTP 503).',
        _ => 'The SnakeCare service returned HTTP $status. Please try again.',
      };
    }
    return 'Network error contacting $target. Emergency tools remain available offline.';
  }
  final message = error.toString();
  if (message.contains('canceled') || message.contains('cancelled')) {
    return 'Google sign-in was cancelled.';
  }
  if (message.contains('XMLHttpRequest') || message.contains('CORS')) {
    return 'The SnakeCare API at $target blocked or could not answer the browser request.';
  }
  return message
      .replaceFirst('Bad state: ', '')
      .replaceFirst('StateError: ', '')
      .replaceFirst('Exception: ', '');
}

class AuthGate extends ConsumerStatefulWidget {
  const AuthGate({super.key, this.modulePreview, this.antivenomToken});

  final String? modulePreview;
  final String? antivenomToken;

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  UserRole? _requestedRole =
      AppConfig.staffWebOnly ? UserRole.hospitalAdmin : UserRole.patient;

  @override
  Widget build(BuildContext context) {
    final requestedModule =
        widget.modulePreview ?? Uri.base.queryParameters['module'];
    final requestedAntivenomToken =
        widget.antivenomToken ?? Uri.base.queryParameters['antivenom_token'];
    final auth = ref.watch(authControllerProvider);
    final apiBaseUrl = ref.watch(apiBaseUrlProvider);
    return auth.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => LoginScreen(
        message: _friendlyAuthMessage(error, apiBaseUrl: apiBaseUrl),
        selectedRole: _requestedRole,
        onRoleSelected: _selectRole,
      ),
      data: (session) {
        if (session == null) {
          return LoginScreen(
            selectedRole: _requestedRole,
            onRoleSelected: _selectRole,
          );
        }
        if (_requestedRole case final requested?
            when requested != session.user.role) {
          return RoleAccessMismatchScreen(
            session: session,
            requestedRole: requested,
            onUseAssignedRole: () => setState(
              () => _requestedRole = session.user.role,
            ),
          );
        }
        if (AppConfig.staffWebOnly &&
            session.user.role != UserRole.hospitalAdmin &&
            session.user.role != UserRole.governmentAdmin) {
          return StaffWebAccessScreen(session: session);
        }
        return RoleHomeScreen(
          session: session,
          modulePreview: requestedModule,
          antivenomToken: requestedAntivenomToken,
        );
      },
    );
  }

  void _selectRole(UserRole role) => setState(() => _requestedRole = role);
}

class _RoleTileMeta {
  const _RoleTileMeta({
    required this.role,
    required this.title,
    required this.icon,
    required this.hint,
    required this.suggestedEmail,
  });

  final UserRole role;
  final String title;
  final IconData icon;
  final String hint;
  final String suggestedEmail;
}

const List<_RoleTileMeta> _allRoleTiles = [
  _RoleTileMeta(
    role: UserRole.patient,
    title: 'Patient',
    icon: Icons.person_outline,
    hint:
        'Patient accounts can sign in or register directly for Medical Passport & emergency tools.',
    suggestedEmail: 'patient.demo@snakecare.in',
  ),
  _RoleTileMeta(
    role: UserRole.doctor,
    title: 'Doctor',
    icon: Icons.medical_services_outlined,
    hint:
        'Verified clinical staff: view hospital pre-alerts and active Medical Passport grants.',
    suggestedEmail: 'doctor.demo@snakecare.in',
  ),
  _RoleTileMeta(
    role: UserRole.hospitalAdmin,
    title: 'Hospital Admin',
    icon: Icons.local_hospital_outlined,
    hint:
        'Verified facility authority: manage beds, ASV stock QR, and driver approvals.',
    suggestedEmail: 'hospital.demo@snakecare.in',
  ),
  _RoleTileMeta(
    role: UserRole.ambulanceDispatcher,
    title: 'Dispatcher',
    icon: Icons.hub_outlined,
    hint:
        'Dispatch is managed by Hospital Admin or Govt Admin in the Hospital/Admin dashboard.',
    suggestedEmail: 'hospital.demo@snakecare.in',
  ),
  _RoleTileMeta(
    role: UserRole.ambulanceCrew,
    title: 'Ambulance Crew',
    icon: Icons.local_shipping_outlined,
    hint:
        'Drivers sign in via the Driver App and are approved by Hospital Admin or Govt Admin.',
    suggestedEmail: 'driver.demo@snakecare.in',
  ),
  _RoleTileMeta(
    role: UserRole.governmentAdmin,
    title: 'Govt Admin',
    icon: Icons.account_balance_outlined,
    hint:
        'Government authority: review hospital claims and manage 6-role RBAC users.',
    suggestedEmail: 'shouryavichare@gmail.com',
  ),
];

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    required this.selectedRole,
    required this.onRoleSelected,
    super.key,
    this.message,
  });

  final String? message;
  final UserRole? selectedRole;
  final ValueChanged<UserRole> onRoleSelected;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final busy = ref.watch(authSigningInProvider);
    final roleTiles = AppConfig.staffWebOnly
        ? _allRoleTiles
            .where(
              (r) =>
                  r.role == UserRole.hospitalAdmin ||
                  r.role == UserRole.governmentAdmin,
            )
            .toList()
        : _allRoleTiles;
    final activeRole = widget.selectedRole;
    final activeMeta = activeRole == null
        ? null
        : roleTiles.cast<_RoleTileMeta?>().firstWhere(
              (t) => t?.role == activeRole,
              orElse: () => null,
            );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Brand Header
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.health_and_safety,
                          color: colors.onPrimary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SnakeCare AI',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Emergency & clinical coordination',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.secondaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${roleTiles.length} roles',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.onSecondaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const LanguageSwitcherButton(compact: true),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Urgent Offline Bypass
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.sos, color: colors.onErrorContainer, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Suspected snakebite?',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: colors.onErrorContainer,
                                ),
                              ),
                              Text(
                                '112 dialer, first aid & offline triage',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onErrorContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const OfflineResilienceScreen(),
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.error,
                            foregroundColor: colors.onError,
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: Text(
                            gen_l10n.AppLocalizations.of(context)?.dial112 ??
                                'Open SOS',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 6-Role Interface Selector + Sign-In Card
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _register
                                ? 'Create patient account'
                                : 'Choose your interface',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your verified backend role determines workspace access.',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 2-column role grid
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: roleTiles.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              childAspectRatio: 3.1,
                            ),
                            itemBuilder: (context, index) {
                              final tile = roleTiles[index];
                              final selected = activeRole == tile.role;
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  if (tile.role != UserRole.patient &&
                                      _register) {
                                    setState(() => _register = false);
                                  }
                                  widget.onRoleSelected(tile.role);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 100),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? colors.primary
                                        : AppTheme.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        tile.icon,
                                        size: 18,
                                        color: selected
                                            ? colors.onPrimary
                                            : colors.onSurface,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          tile.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: selected
                                                ? colors.onPrimary
                                                : colors.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Role Hint Box
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              activeMeta?.hint ??
                                  'Select an interface before signing in.',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),

                          if (!AppConfig.firebaseEnabled) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.warningContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Authentication setup is required. Add Firebase configuration to enable sign-in.',
                                style: TextStyle(
                                  color: AppTheme.onWarningContainer,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],

                          if (widget.message != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.warningContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.info_outline,
                                    size: 18,
                                    color: AppTheme.warningAmber,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.message!,
                                      style: const TextStyle(
                                        color: AppTheme.onWarningContainer,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          if (activeMeta != null) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: ActionChip(
                                avatar: const Icon(
                                  Icons.alternate_email,
                                  size: 16,
                                ),
                                label: Text(
                                  'Demo email: ${activeMeta.suggestedEmail}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onPressed: () => setState(
                                  () => _email.text = activeMeta.suggestedEmail,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 12),
                          TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: gen_l10n.AppLocalizations.of(context)
                                      ?.emailAddress ??
                                  'Email address',
                              prefixIcon: const Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _password,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: gen_l10n.AppLocalizations.of(context)
                                      ?.password ??
                                  'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: !busy &&
                                    AppConfig.firebaseEnabled &&
                                    activeRole != null
                                ? () => ref
                                    .read(authControllerProvider.notifier)
                                    .email(
                                      _email.text,
                                      _password.text,
                                      register: _register,
                                    )
                                : null,
                            child: busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _register
                                        ? (gen_l10n.AppLocalizations.of(context)
                                                ?.createAccount ??
                                            'Create patient account')
                                        : activeRole == null
                                            ? 'Select an interface'
                                            : '${gen_l10n.AppLocalizations.of(context)?.signIn ?? 'Sign in'} • ${activeRole.label}',
                                  ),
                          ),
                          if (activeRole == UserRole.patient)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () =>
                                      setState(() => _register = !_register),
                              child: Text(
                                _register
                                    ? (gen_l10n.AppLocalizations.of(context)
                                            ?.alreadyRegistered ??
                                        'Already registered? Sign in')
                                    : (gen_l10n.AppLocalizations.of(context)
                                            ?.newPatient ??
                                        'New patient? Create an account'),
                              ),
                            ),
                          if (!_register)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: !busy && AppConfig.firebaseEnabled
                                    ? _sendPasswordReset
                                    : null,
                                child: const Text('Forgot password?'),
                              ),
                            ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: !busy &&
                                          AppConfig.firebaseEnabled &&
                                          activeRole != null
                                      ? ref
                                          .read(authControllerProvider.notifier)
                                          .google
                                      : null,
                                  icon: const Icon(Icons.g_mobiledata),
                                  label: Text(
                                    gen_l10n.AppLocalizations.of(context)
                                            ?.continueWithGoogle ??
                                        'Google',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: !busy &&
                                          AppConfig.firebaseEnabled &&
                                          activeRole != null
                                      ? _showPhoneDialog
                                      : null,
                                  icon: const Icon(Icons.phone_outlined),
                                  label: Text(
                                    gen_l10n.AppLocalizations.of(context)
                                            ?.continueWithPhone ??
                                        'Phone OTP',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Selecting an interface does not grant authority. New accounts begin as Patient; Government administrators approve staff roles.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      onPressed: _showServerSettingsDialog,
                      icon: const Icon(Icons.dns_outlined, size: 16),
                      label: Text(
                        'Server: ${Uri.tryParse(ref.watch(apiBaseUrlProvider))?.host ?? ref.watch(apiBaseUrlProvider)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPhoneDialog() async {
    final phone = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Phone sign-in'),
        content: TextField(
          controller: phone,
          decoration: const InputDecoration(hintText: '+91...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, phone.text),
            child: const Text('Send code'),
          ),
        ],
      ),
    );
    phone.dispose();
    if (value == null || !mounted) return;
    late final PhoneSignInChallenge challenge;
    try {
      challenge =
          await ref.read(authControllerProvider.notifier).sendPhoneCode(value);
    } catch (error) {
      if (mounted) _showMessage(_friendlyAuthMessage(error));
      return;
    }
    if (challenge.isCompleted || !mounted) return;
    final verificationId = challenge.verificationId!;
    if (!mounted) return;
    final code = TextEditingController();
    final otp = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Enter verification code'),
        content:
            TextField(controller: code, keyboardType: TextInputType.number),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context, code.text),
            child: const Text('Verify'),
          ),
        ],
      ),
    );
    code.dispose();
    if (otp != null) {
      await ref
          .read(authControllerProvider.notifier)
          .confirmPhone(verificationId, otp);
    }
  }

  Future<void> _sendPasswordReset() async {
    try {
      await ref
          .read(authControllerProvider.notifier)
          .sendPasswordReset(_email.text);
      if (mounted) {
        _showMessage('Password reset email sent. Check your inbox.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          _friendlyAuthMessage(
            error,
            apiBaseUrl: ref.read(apiBaseUrlProvider),
          ),
        );
      }
    }
  }

  Future<void> _showServerSettingsDialog() async {
    final currentUrl = ref.read(apiBaseUrlProvider);
    final controller = TextEditingController(text: currentUrl);
    String? probeStatus;
    bool probing = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> runProbe() async {
            final target = normalizeApiBaseUrl(controller.text);
            setDialogState(() {
              probing = true;
              probeStatus = 'Testing $target/api/v1/health ...';
            });
            final probeDio = Dio(
              BaseOptions(
                baseUrl: target,
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 8),
                headers: const {'Accept': 'application/json'},
              ),
            );
            try {
              final health =
                  await probeDio.get<Map<String, dynamic>>('/api/v1/health');
              final status = health.data?['status'] ?? 'ok';
              try {
                final ready =
                    await probeDio.get<Map<String, dynamic>>('/api/v1/ready');
                final readyStatus = ready.data?['status'] ?? 'ready';
                setDialogState(() {
                  probeStatus =
                      'Connected (${health.statusCode}): API $status · DB $readyStatus';
                });
              } on DioException catch (readyErr) {
                setDialogState(() {
                  probeStatus =
                      'API reachable (${health.statusCode}: $status), but /ready returned ${readyErr.response?.statusCode ?? readyErr.type.name}';
                });
              }
            } on DioException catch (err) {
              setDialogState(() {
                probeStatus = _friendlyAuthMessage(err, apiBaseUrl: target);
              });
            } finally {
              probeDio.close();
              setDialogState(() => probing = false);
            }
          }

          return AlertDialog(
            title: const Text('Backend server connection'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Enter the HTTPS (or local HTTP in debug) SnakeCare API base URL.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'API Base URL',
                      hintText: 'https://snakecare-api-0yhu.onrender.com',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: probing ? null : runProbe,
                    icon: probing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_check),
                    label: const Text('Test connection'),
                  ),
                  if (probeStatus != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        probeStatus!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await OfflineResilienceStore.setApiBaseUrlOverride(null);
                  ref.read(apiBaseUrlProvider.notifier).state =
                      normalizeApiBaseUrl(AppConfig.apiBaseUrl);
                  ref.read(authControllerProvider.notifier).clearError();
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const Text('Reset default'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final next = normalizeApiBaseUrl(controller.text);
                  await OfflineResilienceStore.setApiBaseUrlOverride(next);
                  ref.read(apiBaseUrlProvider.notifier).state = next;
                  ref.read(authControllerProvider.notifier).clearError();
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class RoleAccessMismatchScreen extends ConsumerWidget {
  const RoleAccessMismatchScreen({
    required this.session,
    required this.requestedRole,
    required this.onUseAssignedRole,
    super.key,
  });

  final AuthSession session;
  final UserRole requestedRole;
  final VoidCallback onUseAssignedRole;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Interface access check')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.admin_panel_settings_outlined,
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${requestedRole.label} access is not assigned',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'This verified account is assigned to the ${session.user.role.label} interface. '
                          'A Government Admin must approve Hospital Admin and staff roles.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: onUseAssignedRole,
                          icon: const Icon(Icons.arrow_forward),
                          label: Text(
                            'Open ${session.user.role.label} interface',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed:
                              ref.read(authControllerProvider.notifier).logout,
                          icon: const Icon(Icons.logout),
                          label: const Text('Sign in with another account'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class StaffWebAccessScreen extends ConsumerWidget {
  const StaffWebAccessScreen({required this.session, super.key});

  final AuthSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('SnakeCare Authority Portal')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined, size: 54),
                    const SizedBox(height: 16),
                    Text(
                      'This website is for verified hospital and government authorities.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'The signed-in ${session.user.role.label} account can use the SnakeCare mobile app instead.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed:
                          ref.read(authControllerProvider.notifier).logout,
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign in with an authority account'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class RoleHomeScreen extends StatelessWidget {
  const RoleHomeScreen({
    required this.session,
    super.key,
    this.modulePreview,
    this.antivenomToken,
  });

  final AuthSession session;
  final String? modulePreview;
  final String? antivenomToken;

  @override
  Widget build(BuildContext context) {
    if (modulePreview == '6' && session.user.role == UserRole.patient) {
      return HospitalCoordinationLandingScreen(
        accessToken: session.accessToken,
      );
    }
    if (modulePreview == '7' &&
        (session.user.role == UserRole.hospitalAdmin ||
            session.user.role == UserRole.governmentAdmin)) {
      return HospitalDashboardScreen(
        accessToken: session.accessToken,
        role: session.user.role,
        initialQrToken: antivenomToken,
      );
    }
    if (modulePreview == '8' && session.user.role == UserRole.patient) {
      return EmergencyHandoffScreen(accessToken: session.accessToken);
    }
    return RoleShellScaffold(
      session: session,
      initialQrToken: antivenomToken,
    );
  }
}
