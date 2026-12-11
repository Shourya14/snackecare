import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/core/localization/app_localizations.dart';
import 'package:snakecare_mobile/src/core/localization/generated/app_localizations.dart'
    as gen_l10n;
import 'package:snakecare_mobile/src/core/localization/language_selector_sheet.dart';
import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/patient_booking_screen.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/tracking_screen.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/auth_controller.dart';
import 'package:snakecare_mobile/src/features/auth/presentation/user_management_screen.dart';
import 'package:snakecare_mobile/src/features/doctor_workspace/presentation/doctor_workspace_screen.dart';
import 'package:snakecare_mobile/src/features/emergency_handoff/presentation/emergency_handoff_screen.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_guide_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/hospital_coordination_landing_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/nearby_hospitals_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_dashboard/presentation/hospital_dashboard_screen.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/medical_passport_screen.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/scanned_patient_passport_screen.dart';
import 'package:snakecare_mobile/src/features/medical_reports/presentation/medical_reports_screen.dart';
import 'package:snakecare_mobile/src/features/offline_resilience/presentation/offline_resilience_screen.dart';
import 'package:snakecare_mobile/src/features/qr_scanner/presentation/medical_passport_qr_scanner_modal.dart';
import 'package:snakecare_mobile/src/features/regional_identifier/presentation/regional_identifier_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/quick_sos_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/snakebite_emergency_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/triage_calculator_screen.dart';
import 'package:snakecare_mobile/src/features/species_identification/presentation/photo_species_identification_screen.dart';
import 'package:snakecare_mobile/src/features/system_status/presentation/system_status_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class _ShellDestination {
  const _ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

class RoleShellScaffold extends ConsumerStatefulWidget {
  const RoleShellScaffold({
    required this.session,
    this.initialIndex = 0,
    this.initialQrToken,
    super.key,
  });

  final AuthSession session;
  final int initialIndex;
  final String? initialQrToken;

  @override
  ConsumerState<RoleShellScaffold> createState() => _RoleShellScaffoldState();
}

class _RoleShellScaffoldState extends ConsumerState<RoleShellScaffold> {
  late int _selectedIndex = widget.initialIndex;
  final Map<int, Widget> _cachedTabs = <int, Widget>{};

  List<_ShellDestination> _destinationsForRole(UserRole role) {
    final token = widget.session.accessToken;
    final l10n = gen_l10n.AppLocalizations.of(context);
    return switch (role) {
      UserRole.patient => [
          _ShellDestination(
            label: l10n?.homeTab ?? 'Emergency',
            icon: Icons.emergency_outlined,
            selectedIcon: Icons.emergency,
            builder: (_) => PatientEmergencyHub(
              session: widget.session,
            ),
          ),
          _ShellDestination(
            label: l10n?.hospitalsTab ?? 'Hospitals',
            icon: Icons.local_hospital_outlined,
            selectedIcon: Icons.local_hospital,
            builder: (_) => HospitalsHubTab(session: widget.session),
          ),
          _ShellDestination(
            label: l10n?.bookAmbulance ?? 'Ambulance',
            icon: Icons.local_shipping_outlined,
            selectedIcon: Icons.local_shipping,
            builder: (_) => PatientBookingScreen(accessToken: token),
          ),
          _ShellDestination(
            label: l10n?.medicalReports ?? 'Records',
            icon: Icons.badge_outlined,
            selectedIcon: Icons.badge,
            builder: (_) => RecordsHubTab(accessToken: token),
          ),
        ],
      UserRole.ambulanceCrew => [
          _ShellDestination(
            label: 'Duty & Offers',
            icon: Icons.notifications_active_outlined,
            selectedIcon: Icons.notifications_active,
            builder: (_) => TrackingScreen(
              accessToken: token,
              portal: TrackingPortal.driver,
            ),
          ),
          _ShellDestination(
            label: 'Active Trip',
            icon: Icons.route_outlined,
            selectedIcon: Icons.route,
            builder: (_) => TrackingScreen(
              accessToken: token,
              portal: TrackingPortal.driver,
            ),
          ),
          _ShellDestination(
            label: 'Profile',
            icon: Icons.badge_outlined,
            selectedIcon: Icons.badge,
            builder: (_) => _CrewProfileTab(session: widget.session),
          ),
        ],
      UserRole.doctor => [
          _ShellDestination(
            label: 'Pre-Alerts',
            icon: Icons.notifications_outlined,
            selectedIcon: Icons.notifications,
            builder: (_) => DoctorWorkspaceScreen(accessToken: token),
          ),
          _ShellDestination(
            label: 'Active Patients',
            icon: Icons.medical_information_outlined,
            selectedIcon: Icons.medical_information,
            builder: (_) => DoctorWorkspaceScreen(accessToken: token),
          ),
          _ShellDestination(
            label: 'System Health',
            icon: Icons.monitor_heart_outlined,
            selectedIcon: Icons.monitor_heart,
            builder: (_) => const SystemStatusScreen(),
          ),
        ],
      UserRole.hospitalAdmin => [
          _ShellDestination(
            label: 'Capacity',
            icon: Icons.bed_outlined,
            selectedIcon: Icons.bed,
            builder: (_) => HospitalDashboardScreen(
              accessToken: token,
              role: UserRole.hospitalAdmin,
              initialQrToken: widget.initialQrToken,
            ),
          ),
          _ShellDestination(
            label: 'Antivenom & QR',
            icon: Icons.qr_code_scanner_outlined,
            selectedIcon: Icons.qr_code_scanner,
            builder: (_) => HospitalDashboardScreen(
              accessToken: token,
              role: UserRole.hospitalAdmin,
              initialQrToken: widget.initialQrToken,
            ),
          ),
          _ShellDestination(
            label: 'Fleet & Drivers',
            icon: Icons.local_shipping_outlined,
            selectedIcon: Icons.local_shipping,
            builder: (_) => TrackingScreen(
              accessToken: token,
              portal: TrackingPortal.hospital,
            ),
          ),
          _ShellDestination(
            label: 'System Health',
            icon: Icons.monitor_heart_outlined,
            selectedIcon: Icons.monitor_heart,
            builder: (_) => const SystemStatusScreen(),
          ),
        ],
      UserRole.ambulanceDispatcher => [
          _ShellDestination(
            label: 'Dispatch Queue',
            icon: Icons.hub_outlined,
            selectedIcon: Icons.hub,
            builder: (_) => TrackingScreen(
              accessToken: token,
              portal: TrackingPortal.hospital,
            ),
          ),
          _ShellDestination(
            label: 'Active Drivers',
            icon: Icons.local_shipping_outlined,
            selectedIcon: Icons.local_shipping,
            builder: (_) => TrackingScreen(
              accessToken: token,
              portal: TrackingPortal.hospital,
            ),
          ),
          _ShellDestination(
            label: 'System Health',
            icon: Icons.monitor_heart_outlined,
            selectedIcon: Icons.monitor_heart,
            builder: (_) => const SystemStatusScreen(),
          ),
        ],
      UserRole.governmentAdmin => [
          _ShellDestination(
            label: 'Facility Claims',
            icon: Icons.verified_user_outlined,
            selectedIcon: Icons.verified_user,
            builder: (_) => HospitalDashboardScreen(
              accessToken: token,
              role: UserRole.governmentAdmin,
              initialQrToken: widget.initialQrToken,
            ),
          ),
          _ShellDestination(
            label: 'User Governance',
            icon: Icons.manage_accounts_outlined,
            selectedIcon: Icons.manage_accounts,
            builder: (_) => UserManagementScreen(
              accessToken: token,
              currentUserId: widget.session.user.id,
            ),
          ),
          _ShellDestination(
            label: 'Regional Health',
            icon: Icons.monitor_heart_outlined,
            selectedIcon: Icons.monitor_heart,
            builder: (_) => const SystemStatusScreen(),
          ),
        ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final destinations = _destinationsForRole(widget.session.user.role);
    final safeIndex = _selectedIndex.clamp(0, destinations.length - 1);
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 840;

    final activeChild = _cachedTabs.putIfAbsent(
      safeIndex,
      () => destinations[safeIndex].builder(context),
    );

    final user = widget.session.user;
    final displayName = user.name ?? user.email ?? 'SnakeCare User';

    final appBar = AppBar(
      titleSpacing: 16,
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: user.role == UserRole.ambulanceCrew
                  ? colors.secondary
                  : colors.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              user.role == UserRole.ambulanceCrew
                  ? Icons.local_shipping
                  : Icons.health_and_safety,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  user.hospitalEmployeeId != null
                      ? '${user.hospitalEmployeeId} · ${user.role.label}'
                      : user.role.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (user.role == UserRole.doctor || user.role == UserRole.hospitalAdmin)
          IconButton(
            onPressed: () async {
              final decoded = await showModalBottomSheet<DecodedPatientPassport>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const MedicalPassportQrScannerModal(),
              );
              if (decoded != null && context.mounted) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ScannedPatientPassportScreen(
                      passport: decoded,
                      currentRole: user.role,
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan Patient Passport QR',
          ),
        if (user.role == UserRole.patient)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              avatar: Icon(
                Icons.offline_pin,
                size: 16,
                color: colors.onSecondaryContainer,
              ),
              label: const Text(
                'Offline ready',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              backgroundColor: colors.secondaryContainer,
              side: BorderSide.none,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const OfflineResilienceScreen(
                    showStandaloneTools: false,
                  ),
                ),
              ),
            ),
          ),
        const LanguageSwitcherButton(compact: true),
        IconButton(
          onPressed: ref.read(authControllerProvider.notifier).logout,
          icon: const Icon(Icons.logout),
          tooltip: context.tr('sign_out'),
        ),
      ],
    );

    if (useRail) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: safeIndex,
              extended: width >= 1100,
              onDestinationSelected: (index) =>
                  setState(() => _selectedIndex = index),
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: colors.outlineVariant.withValues(alpha: 0.4),
            ),
            Expanded(child: activeChild),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: activeChild,
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

class PatientEmergencyHub extends StatelessWidget {
  const PatientEmergencyHub({required this.session, super.key});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.error,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Suspected snakebite?',
                          style: TextStyle(
                            color: colors.onError,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Call India\'s national emergency service 112 immediately. Keep the limb still.',
                          style: TextStyle(
                            color: colors.onError.withValues(alpha: 0.92),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(Icons.emergency, color: colors.onError, size: 32),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  final opened = await launchUrl(Uri(scheme: 'tel', path: '112'));
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('No dialer found. Call 112 using your phone.'),
                      ),
                    );
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: colors.error,
                ),
                icon: const Icon(Icons.call),
                label: Text(context.tr('call_112')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Emergency actions',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.healing_outlined,
          iconBg: colors.secondaryContainer,
          iconColor: colors.onSecondaryContainer,
          title: gen_l10n.AppLocalizations.of(context)?.offlineFirstAid ??
              'First aid guide & 4-4-4 flashcards',
          subtitle: 'WHO steps, offline video & calming breathing cards',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => FirstAidGuideScreen(
                accessToken: session.accessToken,
                session: session,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.calculate_outlined,
          iconBg: colors.errorContainer,
          iconColor: colors.onErrorContainer,
          title: gen_l10n.AppLocalizations.of(context)?.triageAssessment ??
              'Offline triage calculator',
          subtitle: 'Voice & symptom risk score with 112 call sheet',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TriageCalculatorScreen(
                accessToken: session.accessToken,
                session: session,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.camera_alt_outlined,
          iconBg: colors.tertiaryContainer,
          iconColor: colors.onTertiaryContainer,
          title: gen_l10n.AppLocalizations.of(context)
                  ?.advisoryPhotoIdentification ??
              'Photo snake identification',
          subtitle: 'On-device AI species matcher (advisory)',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PhotoSpeciesIdentificationScreen(
                onEmergencyHelp: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        SnakebiteEmergencyScreen(accessToken: session.accessToken),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.map_outlined,
          iconBg: colors.tertiaryContainer,
          iconColor: colors.onTertiaryContainer,
          title: gen_l10n.AppLocalizations.of(context)?.snakesInRegion ??
              'Regional snake guide',
          subtitle: '37 Indian state/UT packs with reference photos',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RegionalIdentifierScreen(
                onEmergencyHelp: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        SnakebiteEmergencyScreen(accessToken: session.accessToken),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.sos_outlined,
          iconBg: colors.errorContainer,
          iconColor: colors.onErrorContainer,
          title: 'Quick SOS alerts',
          subtitle: 'Saved SMS templates, GPS beacon & 112 brief',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => QuickSosScreen(
                accessToken: session.accessToken,
                session: session,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.medical_information_outlined,
          iconBg: colors.errorContainer,
          iconColor: colors.onErrorContainer,
          title: 'Clinical snakebite assessment',
          subtitle: 'Sync symptoms, bite photo & vitals with hospital',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  SnakebiteEmergencyScreen(accessToken: session.accessToken),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.record_voice_over_outlined,
          iconBg: colors.tertiaryContainer,
          iconColor: colors.onTertiaryContainer,
          title: gen_l10n.AppLocalizations.of(context)?.prepare112Call ??
              '112 Handoff rehearsal',
          subtitle: 'Practice voice brief only — does not dispatch',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  EmergencyHandoffScreen(accessToken: session.accessToken),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _EmergencyActionTile(
          icon: Icons.wifi_off_outlined,
          iconBg: colors.secondaryContainer,
          iconColor: colors.onSecondaryContainer,
          title: 'Offline & low-signal kit',
          subtitle: 'BLE SOS beacon, SMS gateway, cached hospitals & outbox',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const OfflineResilienceScreen(
                showStandaloneTools: false,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmergencyActionTile extends StatelessWidget {
  const _EmergencyActionTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class RecordsHubTab extends StatelessWidget {
  const RecordsHubTab({required this.accessToken, super.key});

  final String accessToken;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Text(
          'Health records',
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  gen_l10n.AppLocalizations.of(context)?.medicalPassport ??
                      'Medical Passport',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Emergency profile, allergies, blood group & doctor access grants.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MedicalPassportScreen(accessToken: accessToken),
                    ),
                  ),
                  icon: const Icon(Icons.badge_outlined),
                  label: Text(context.tr('open_passport')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  gen_l10n.AppLocalizations.of(context)?.medicalReports ??
                      'Medical reports',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Private lab reports, clinical documents & OCR timeline.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MedicalReportsScreen(accessToken: accessToken),
                    ),
                  ),
                  icon: const Icon(Icons.folder_copy_outlined),
                  label: Text(context.tr('medical_reports')),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class HospitalsHubTab extends StatelessWidget {
  const HospitalsHubTab({required this.session, super.key});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Text(
          'Hospital discovery & coordination',
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Nearby Ranked Hospitals',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Find mapped OpenStreetMap facilities by distance with offline cache fallback and provenance notices.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NearbyHospitalsScreen(
                        accessToken: session.accessToken,
                        session: session,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.near_me_outlined),
                  label: const Text('Find nearby hospitals'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Hospital Directory & Pre-Alerts',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'View reviewed facilities, ASV readiness, and send consented arrival pre-alerts.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => HospitalCoordinationLandingScreen(
                        accessToken: session.accessToken,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.local_hospital_outlined),
                  label: const Text('Open hospital coordination'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CrewProfileTab extends StatelessWidget {
  const _CrewProfileTab({required this.session});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ambulance crew profile',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text('Name: ${session.user.name ?? session.user.email ?? 'Crew'}'),
                const SizedBox(height: 4),
                Text('Role: ${session.user.role.label}'),
                if (session.user.hospitalEmployeeId != null) ...[
                  const SizedBox(height: 4),
                  Text('Employee ID: ${session.user.hospitalEmployeeId}'),
                ],
                const SizedBox(height: 12),
                Text(
                  'Register with your hospital and wait for approval before going online. Location is shared only while online or on an active trip.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
