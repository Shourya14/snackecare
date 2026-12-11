import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_guide_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/data/hospital_coordination_repository.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/domain/hospital_ranking_engine.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/domain/hospital_recommendation.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/medical_passport_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/quick_sos_screen.dart';

/// Nearby Hospitals Screen.
///
/// Implements the Stitch `ui/Near by Hospital` design:
///   - Top App Bar with back navigation, centered title, and distance filter pill.
///   - Interactive Stylized Hospital Map Card with user pin, hospital markers, SARPA centerpiece, and floating controls.
///   - Location context indicator bar.
///   - Hospital Cards List with ASV inventory badges, ICU chips, doctor-on-duty alert, and Navigate / Call action buttons.
///   - Free Government ASV Protocol reassurance banner.
///   - 4-slot Bottom Navigation Bar with "Hospitals" active.
class NearbyHospitalsScreen extends ConsumerStatefulWidget {
  const NearbyHospitalsScreen({
    required this.accessToken,
    super.key,
    this.session,
    this.initialMaxDistanceKm = 50.0,
    this.selectDestinationMode = false,
  });

  final String accessToken;
  final AuthSession? session;
  final double initialMaxDistanceKm;
  final bool selectDestinationMode;

  @override
  ConsumerState<NearbyHospitalsScreen> createState() =>
      _NearbyHospitalsScreenState();
}

class _NearbyHospitalsScreenState extends ConsumerState<NearbyHospitalsScreen> {
  late double _maxDistanceKm;
  final ScrollController _scrollController = ScrollController();
  String? _selectedHospitalId;
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _maxDistanceKm = widget.initialMaxDistanceKm;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Action Handlers
  // ---------------------------------------------------------------------------
  Future<void> _launchNavigation({
    required double latitude,
    required double longitude,
    required String name,
  }) async {
    final googleMapsUri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude&travelmode=driving',
    );
    final geoUri = Uri.parse('geo:$latitude,$longitude?q=$latitude,$longitude');

    bool launched = false;
    try {
      if (await canLaunchUrl(googleMapsUri)) {
        launched = await launchUrl(googleMapsUri,
            mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    if (!launched) {
      try {
        if (await canLaunchUrl(geoUri)) {
          launched =
              await launchUrl(geoUri, mode: LaunchMode.externalApplication);
        }
      } catch (_) {}
    }

    if (!launched) {
      try {
        launched =
            await launchUrl(googleMapsUri, mode: LaunchMode.platformDefault);
      } catch (_) {}
    }

    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.error,
          content: Text(
              'Could not open navigation for $name ($latitude, $longitude)'),
        ),
      );
    }
  }

  Future<void> _callHospital(String? phoneNumber) async {
    if (phoneNumber == null || phoneNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No emergency phone listed for this hospital')),
      );
      return;
    }
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'\s+'), '');
    final uri = Uri(scheme: 'tel', path: cleanPhone);
    bool launched = false;
    try {
      if (await canLaunchUrl(uri)) {
        launched = await launchUrl(uri);
      }
    } catch (_) {}

    if (!launched) {
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }

    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.error,
          content: Text('Could not open phone dialer for $phoneNumber'),
        ),
      );
    }
  }

  Future<void> _openHospitalMapSearch(EmergencyGpsLocation? location) async {
    final center = location == null
        ? ''
        : '/@${location.latitude},${location.longitude},13z';
    final uri =
        Uri.parse('https://www.google.com/maps/search/hospitals$center');
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      if (await launchUrl(uri, mode: LaunchMode.platformDefault)) return;
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Could not open the map search. Call 112 if this is urgent.')),
      );
    }
  }

  Future<void> _updateCurrentLocation() async {
    final shareLocation = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Find hospitals near you'),
        content: const Text(
          'An approximate search area, not your exact GPS point, will go to the SnakeCare API and then OpenStreetMap to find mapped hospitals. The API holds the coarse area briefly in memory for rate limiting and does not write coordinates to logs or the database. Map listings may be incomplete; services and antivenom stock are not verified.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Search nearby'),
          ),
        ],
      ),
    );
    if (shareLocation != true || !mounted) return;
    ref.read(hospitalNearbySearchEnabledProvider.notifier).state = true;
    setState(() => _isLocating = true);
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 6),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null) {
        throw Exception('Location unavailable');
      }
      if (mounted) {
        ref.read(emergencyLocationProvider.notifier).update(
              EmergencyGpsLocation(
                latitude: pos.latitude,
                longitude: pos.longitude,
                accuracy: pos.accuracy,
                address: 'Current location',
              ),
            );
        ref.invalidate(nearbyHospitalsProvider(_maxDistanceKm));
      }
    } catch (_) {
      if (mounted) {
        ref.read(emergencyLocationProvider.notifier).update(
              const EmergencyGpsLocation(
                latitude: 18.4636,
                longitude: 73.8682,
                accuracy: 100,
                address: 'VIT Bibwewadi, Pune (default area)',
              ),
            );
        ref.invalidate(nearbyHospitalsProvider(_maxDistanceKm));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'GPS unavailable — showing hospitals around VIT Bibwewadi, Pune.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _showDistanceFilterMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppTheme.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const Text(
              'Search Radius Filter',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              title: const Text('Within 10 km (Fastest Reach)'),
              trailing: _maxDistanceKm == 10.0
                  ? const Icon(Icons.check, color: AppTheme.primary)
                  : null,
              onTap: () {
                setState(() => _maxDistanceKm = 10.0);
                Navigator.of(ctx).pop();
              },
            ),
            ListTile(
              title: const Text('Within 25 km (Recommended Radius)'),
              trailing: _maxDistanceKm == 25.0
                  ? const Icon(Icons.check, color: AppTheme.primary)
                  : null,
              onTap: () {
                setState(() => _maxDistanceKm = 25.0);
                Navigator.of(ctx).pop();
              },
            ),
            ListTile(
              title: const Text('Within 50 km (All Regional Centers)'),
              trailing: _maxDistanceKm == 50.0
                  ? const Icon(Icons.check, color: AppTheme.primary)
                  : null,
              onTap: () {
                setState(() => _maxDistanceKm = 50.0);
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToHome() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _navigateToTriage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuickSosScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  void _navigateToPassport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MedicalPassportScreen(
          accessToken: widget.accessToken,
        ),
      ),
    );
  }

  void _navigateToFirstAid() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FirstAidGuideScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  void _showFirstAidSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppTheme.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const Text(
              'Offline First Aid Reminder',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '• Immobilize the bitten limb below heart level.\n• DO NOT cut, suck, or apply tight tourniquets.\n• Transport calmly to nearest antivenom hospital.',
              style: TextStyle(
                  fontSize: 14, height: 1.5, color: AppTheme.onSurface),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Understood'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopAppBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: AppTheme.onSurface),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 4),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nearby Hospitals',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.onSurface,
                    ),
                  ),
                  Text(
                    'Antivenom & ICU Readiness',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          InkWell(
            onTap: _showDistanceFilterMenu,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Row(
                children: [
                  const Icon(Icons.tune, size: 14, color: AppTheme.primary),
                  const SizedBox(width: 4),
                  Text(
                    '${_maxDistanceKm.toInt()}km',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build Tree
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    const double maxWidth = 480;
    final rankedHospitals =
        ref.watch(dynamicallyRankedHospitalsProvider(_maxDistanceKm));
    final hospitalSearch = ref.watch(nearbyHospitalsProvider(_maxDistanceKm));
    final triage = ref.watch(triageResultProvider);
    final userLocation = ref.watch(emergencyLocationProvider);
    final topHospital =
        rankedHospitals.isNotEmpty ? rankedHospitals.first : null;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: Stack(
              children: [
                // ── Main Scrollable Content ─────────────────────────────────
                CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    // Top App Bar
                    SliverToBoxAdapter(
                      child: _buildTopAppBar(),
                    ),

                    // Main Content Body
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          const SizedBox(height: 12),

                          // ── 1. Dynamic "Recommended Hospital" Callout Banner ──
                          if (topHospital != null)
                            _buildDynamicRecommendedHeroBanner(
                                topHospital, triage),

                          const SizedBox(height: 14),

                          // ── 2. Interactive Stylized Hospital Map Card ────────
                          _buildInteractiveMapCard(
                              rankedHospitals, userLocation, hospitalSearch),

                          const SizedBox(height: 16),

                          // ── 3. Ranked Medical Centers Header ────────────────
                          _buildRankedSectionHeader(
                              triage, rankedHospitals.length),

                          const SizedBox(height: 10),

                          // ── 4. Ranked Hospitals Cards List ───────────────────
                          ..._buildRankedHospitalCardsList(
                            rankedHospitals,
                            hospitalSearch,
                            userLocation,
                          ),

                          const SizedBox(height: 16),

                          // ── 5. Free Government ASV Protocol Banner ───────────
                          _buildProtocolReassuranceBanner(),

                          const SizedBox(
                              height: 96), // Clearance for bottom nav
                        ]),
                      ),
                    ),
                  ],
                ),

                // ── Fixed Bottom Navigation Bar ──────────────────────────────
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildBottomNavBar(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Dynamic "Recommended Hospital" Hero Callout Banner
  // ---------------------------------------------------------------------------
  Widget _buildDynamicRecommendedHeroBanner(
    RankedHospitalFacility hospital,
    TriageResult? triage,
  ) {
    final risk = triage?.risk;
    final isCritical = risk == TriageRisk.critical;
    final isHigh = risk == TriageRisk.high;

    final Color primaryColor = isCritical
        ? AppTheme.error
        : isHigh
            ? const Color(0xFFD97706)
            : AppTheme.primary;

    final Color bgColor = isCritical
        ? const Color(0xFFFEF2F2)
        : isHigh
            ? const Color(0xFFFFFBEB)
            : AppTheme.surfaceContainerLow;

    final Color borderColor = isCritical
        ? const Color(0xFFFCA5A5)
        : isHigh
            ? const Color(0xFFFCD34D)
            : AppTheme.primaryFixedDim;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Dynamic Title + Triage Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryColor.withValues(alpha: 0.15),
                    ),
                    child: Icon(
                      isCritical ? Icons.emergency : Icons.verified_rounded,
                      size: 16,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'RECOMMENDED DESTINATION',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: primaryColor,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.flash_on, size: 11, color: Colors.white),
                    const SizedBox(width: 2),
                    Text(
                      triage != null
                          ? '${triage.risk.label} (${triage.score} pts)'
                          : 'Live GPS Ranked',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Hospital Name + Top Pick Tag
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hospital.name,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onSurface,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hospital.address,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '#1 TOP PICK',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Metrics Pills (Distance, ETA, ASV stock)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildCalloutMetricPill(
                icon: Icons.straighten,
                text:
                    '${hospital.distanceKm} km (~${hospital.estimatedEtaMinutes} min)',
                isAccent: false,
              ),
              _buildCalloutMetricPill(
                icon: Icons.medication,
                text: !hospital.availabilityKnown
                    ? 'ASV status unverified'
                    : hospital.antivenomVials > 0
                        ? '${hospital.antivenomVials} Vials ASV'
                        : 'No ASV reported',
                isAccent: hospital.antivenomVials >= 10,
                customColor: hospital.antivenomVials >= 10
                    ? AppTheme.primary
                    : (hospital.antivenomVials > 0
                        ? const Color(0xFFD97706)
                        : AppTheme.error),
              ),
              if (hospital.isIcuAvailable)
                _buildCalloutMetricPill(
                  icon: Icons.local_hotel,
                  text: 'ICU & Ventilators',
                  isAccent: false,
                ),
              if (hospital.isToxicologistOnDuty)
                _buildCalloutMetricPill(
                  icon: Icons.person_search,
                  text: 'Toxicologist 24/7',
                  isAccent: false,
                ),
            ],
          ),

          const SizedBox(height: 10),

          // Explainable Recommendation Reason
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor.withValues(alpha: 0.6)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.psychology_outlined,
                  size: 16,
                  color: primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hospital.recommendationReason,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurface,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Dual Action Buttons: Navigate Now & Call
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _launchNavigation(
                    latitude: hospital.latitude,
                    longitude: hospital.longitude,
                    name: hospital.name,
                  ),
                  icon: const Icon(Icons.navigation, size: 16),
                  label: const Text(
                    'Navigate Now',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _callHospital(hospital.emergencyPhone),
                  icon: const Icon(Icons.call, size: 16),
                  label: const Text(
                    'Call Hospital',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: BorderSide(color: primaryColor, width: 1.5),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCalloutMetricPill({
    required IconData icon,
    required String text,
    required bool isAccent,
    Color? customColor,
  }) {
    final color = customColor ??
        (isAccent ? AppTheme.primary : AppTheme.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Ranked Section Header with Live Status Tag
  // ---------------------------------------------------------------------------
  Widget _buildRankedSectionHeader(TriageResult? triage, int count) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Flexible(
                child: Text(
                  'All Ranked Centers',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurface,
                  ),
                ),
              ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sync, size: 12, color: AppTheme.primary),
              const SizedBox(width: 4),
              Text(
                triage != null
                    ? 'Re-ranked for ${triage.risk.label}'
                    : 'Distance & ASV Ranked',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Interactive Hospital Map Widget
  // ---------------------------------------------------------------------------
  Widget _buildInteractiveMapCard(
    List<RankedHospitalFacility> hospitals,
    EmergencyGpsLocation? userLocation,
    AsyncValue<List<HospitalFacility>> search,
  ) {
    final hasLocation = userLocation != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(
            hasLocation ? Icons.location_on_outlined : Icons.map_outlined,
            size: 36,
            color: AppTheme.primary,
          ),
          const SizedBox(height: 8),
          Text(
            search.isLoading
                ? 'Searching mapped hospitals…'
                : search.hasError
                    ? 'Hospital map search needs a retry'
                    : hasLocation
                        ? '${hospitals.length} OpenStreetMap hospital listings nearby'
                        : 'Find hospitals in your current area',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'OpenStreetMap coverage may be incomplete. Emergency services and antivenom stock are not verified; call to confirm.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppTheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          const Text(
            'Map data © OpenStreetMap contributors · ODbL',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: AppTheme.outline),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: _updateCurrentLocation,
            icon: const Icon(Icons.my_location),
            label: Text(hasLocation
                ? 'Refresh nearby search'
                : 'Search nearby hospitals'),
          ),
          TextButton.icon(
            onPressed: () => _callHospital('112'),
            icon: const Icon(Icons.call),
            label: const Text('Call emergency services: 112'),
          ),
          TextButton.icon(
            onPressed: () => _openHospitalMapSearch(userLocation),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open hospital search in Maps'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRankedHospitalCardsList(
    List<RankedHospitalFacility> hospitals,
    AsyncValue<List<HospitalFacility>> search,
    EmergencyGpsLocation? userLocation,
  ) {
    if (hospitals.isEmpty) {
      final needsLocation = userLocation == null;
      final isSearching = search.isLoading;
      final isBusy = _isLocating || isSearching;
      final canRetrySearch = !needsLocation && search.hasError;
      final title = _isLocating
          ? 'Getting your location…'
          : isSearching
              ? 'Searching for nearby hospitals…'
              : needsLocation
                  ? 'Share your location to search'
                  : search.hasError
                      ? 'Hospital search could not connect.'
                      : 'No hospitals found within ${_maxDistanceKm.toInt()} km.';
      final detail = _isLocating
          ? 'Waiting for your browser to provide a location.'
          : isSearching
              ? 'Checking nearby map listings. The search will stop if the API or map service does not respond.'
              : needsLocation
                  ? 'Choose Search nearby hospitals to request a location and check mapped listings.'
                  : search.hasError
                      ? 'The SnakeCare API or map service is unavailable. Check the API connection, then retry or open a map search; call 112 if this is urgent.'
                      : 'Map coverage may be incomplete. Try another location or call emergency services.';
      return [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Column(
            children: [
              if (isBusy)
                const SizedBox(
                  width: 36,
                  height: 36,
                  child: CircularProgressIndicator(strokeWidth: 3),
                )
              else
                Icon(search.hasError ? Icons.cloud_off : Icons.location_off,
                    size: 40, color: AppTheme.outline),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: isBusy
                    ? null
                    : canRetrySearch
                        ? () => ref
                            .invalidate(nearbyHospitalsProvider(_maxDistanceKm))
                        : _updateCurrentLocation,
                icon: _isLocating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.location_searching),
                label: Text(
                  _isLocating
                      ? 'Getting location…'
                      : isSearching
                          ? 'Searching nearby…'
                          : canRetrySearch
                              ? 'Retry hospital search'
                              : 'Search nearby hospitals',
                ),
              ),
            ],
          ),
        ),
      ];
    }

    return hospitals.map((h) => _buildRankedHospitalCard(h)).toList();
  }

  Widget _buildRankedHospitalCard(RankedHospitalFacility hospital) {
    final isTop = hospital.isTopRecommendation;
    final isSelected = _selectedHospitalId == hospital.id;
    final vials = hospital.antivenomVials;
    final hasIcu = hospital.isIcuAvailable;
    final hasToxicologist = hospital.isToxicologistOnDuty;
    final etaMins = hospital.estimatedEtaMinutes;
    final distKm = hospital.distanceKm;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelected
              ? AppTheme.primary
              : isTop
                  ? AppTheme.primary.withValues(alpha: 0.6)
                  : AppTheme.outlineVariant,
          width: isTop || isSelected ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isTop
                ? AppTheme.primary.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row (Rank Badge + Hospital Name + Urgency Match Tag)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Rank Badge (#1, #2, etc.)
                    Container(
                      width: 28,
                      height: 28,
                      margin: const EdgeInsets.only(right: 10, top: 1),
                      decoration: BoxDecoration(
                        color: isTop
                            ? AppTheme.primary
                            : AppTheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '#${hospital.rank}',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: isTop ? Colors.white : AppTheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hospital.name,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(Icons.straighten,
                                  size: 14, color: AppTheme.outline),
                              const SizedBox(width: 4),
                              Text(
                                'ETA: ',
                                style: const TextStyle(
                                    fontSize: 13, color: AppTheme.outline),
                              ),
                              Text(
                                '$etaMins min ($distKm km)',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Urgency Match Tag
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hospital.badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: hospital.badgeColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  hospital.urgencyMatchLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: hospital.badgeColor,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Clinical Availability Chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              // ASV Stock Badge
              if (!hospital.availabilityKnown)
                _buildStatusChip(
                  icon: Icons.help_outline,
                  label: 'ASV / services not verified',
                  bgColor: const Color(0xFFF3F4F6),
                  textColor: const Color(0xFF6B7280),
                  borderColor: const Color(0xFFE5E7EB),
                )
              else if (vials == 0)
                _buildStatusChip(
                  icon: Icons.cancel_outlined,
                  label: 'No ASV reported',
                  bgColor: const Color(0xFFF3F4F6),
                  textColor: const Color(0xFF6B7280),
                  borderColor: const Color(0xFFE5E7EB),
                )
              else if (vials < 10)
                _buildStatusChip(
                  icon: Icons.warning,
                  label: 'Antivenom Limited ($vials vials)',
                  bgColor: const Color(0xFFFFEDD5),
                  textColor: const Color(0xFFC2410C),
                  borderColor: const Color(0xFFFED7AA),
                )
              else
                _buildStatusChip(
                  icon: Icons.medication,
                  label: 'Antivenom Available ($vials vials)',
                  bgColor: AppTheme.surfaceContainerLow,
                  textColor: AppTheme.primary,
                  borderColor: AppTheme.primaryFixed,
                ),

              // ICU Available Chip
              if (hasIcu)
                _buildStatusChip(
                  icon: Icons.local_hotel,
                  label: 'ICU Available',
                  bgColor: AppTheme.tertiaryFixed.withValues(alpha: 0.6),
                  textColor: AppTheme.tertiary,
                  borderColor: AppTheme.tertiaryFixed,
                ),

              // Ventilator Chip
              if (hospital.isVentilatorAvailable)
                _buildStatusChip(
                  icon: Icons.air,
                  label: 'Ventilators',
                  bgColor: AppTheme.surfaceContainerHigh,
                  textColor: AppTheme.onSurface,
                  borderColor: AppTheme.outlineVariant,
                ),
            ],
          ),

          // Explainable reason callout
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline,
                    size: 13, color: AppTheme.outline),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hospital.recommendationReason,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Doctor On-Duty Alert
          if (hasToxicologist) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.assignment_ind,
                          size: 14, color: AppTheme.primary),
                      SizedBox(width: 6),
                      Text(
                        'Toxicologist on duty',
                        style: TextStyle(fontSize: 11, color: AppTheme.outline),
                      ),
                    ],
                  ),
                  Text(
                    'Ready for Inflow',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // In ambulance handoff mode, return a real mapped facility to the
          // caller so it can be included in the 112 handoff details.
          if (widget.selectDestinationMode)
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(hospital.facility),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Select as destination'),
              ),
            )
          else
            // Action Buttons Dual Cluster
            Row(
              children: [
                // Navigate Button
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: () => _launchNavigation(
                        latitude: hospital.latitude,
                        longitude: hospital.longitude,
                        name: hospital.name,
                      ),
                      icon: const Icon(Icons.navigation, size: 16),
                      label: const Text(
                        'Navigate',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: isTop
                            ? AppTheme.primary
                            : AppTheme.primaryContainer,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Call Button
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () => _callHospital(hospital.emergencyPhone),
                      icon: const Icon(Icons.call, size: 16),
                      label: const Text(
                        'Call',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isTop
                            ? AppTheme.primary
                            : AppTheme.primaryContainer,
                        side: BorderSide(
                          color: isTop
                              ? AppTheme.primary
                              : AppTheme.primaryContainer,
                          width: isTop ? 2 : 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStatusChip({
    required IconData icon,
    required String label,
    required Color bgColor,
    required Color textColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Reassurance Banner
  // ---------------------------------------------------------------------------
  Widget _buildProtocolReassuranceBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.primaryFixed,
            ),
            child: Icon(Icons.health_and_safety,
                color: AppTheme.primary, size: 22),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Verify hospital services before travel',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurface,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Map listings may be incomplete. Call 112 or the hospital to confirm emergency care and antivenom availability. Do not delay medical care.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom Navigation Bar
  // ---------------------------------------------------------------------------
  Widget _buildBottomNavBar() {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: AppTheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            icon: Icons.shield_outlined,
            label: 'Home',
            isActive: false,
            onTap: _navigateToHome,
          ),
          _buildNavItem(
            icon: Icons.crisis_alert,
            label: 'Triage',
            isActive: false,
            onTap: _navigateToTriage,
          ),
          _buildNavItem(
            icon: Icons.medical_services_outlined,
            label: 'First Aid',
            isActive: false,
            onTap: _navigateToFirstAid,
          ),
          _buildNavItem(
            icon: Icons.local_hospital,
            label: 'Hospitals',
            isActive: true,
            onTap: () {},
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final color = isActive ? AppTheme.primary : AppTheme.outline;
    return InkWell(
      onTap: onTap,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Stylized Road Grid Custom Painter
// -----------------------------------------------------------------------------
class _MapRoadGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;

    final secondaryRoadPaint = Paint()
      ..color = const Color(0xFFCFE8DC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    final areaPaint = Paint()
      ..color = const Color(0xFFCBEBD8).withValues(alpha: 0.6)
      ..style = PaintingStyle.fill;

    // Green clusters
    canvas.drawCircle(
        Offset(size.width * 0.35, size.height * 0.45), 26, areaPaint);
    canvas.drawCircle(
        Offset(size.width * 0.75, size.height * 0.55), 32, areaPaint);

    // Primary Roads
    final path1 = Path()
      ..moveTo(-20, size.height * 0.3)
      ..quadraticBezierTo(size.width * 0.25, size.height * 0.2,
          size.width * 0.5, size.height * 0.5)
      ..quadraticBezierTo(size.width * 0.8, size.height * 0.4, size.width + 20,
          size.height * 0.65);
    canvas.drawPath(path1, roadPaint);

    final path2 = Path()
      ..moveTo(size.width * 0.2, -10)
      ..cubicTo(size.width * 0.25, size.height * 0.4, size.width * 0.35,
          size.height * 0.6, size.width * 0.4, size.height + 10);
    canvas.drawPath(path2, roadPaint);

    final path3 = Path()
      ..moveTo(size.width * 0.7, -10)
      ..cubicTo(size.width * 0.65, size.height * 0.35, size.width * 0.8,
          size.height * 0.7, size.width * 0.85, size.height + 10);
    canvas.drawPath(path3, roadPaint);

    // Secondary connector
    final path4 = Path()
      ..moveTo(-10, size.height * 0.7)
      ..cubicTo(size.width * 0.3, size.height * 0.75, size.width * 0.6,
          size.height * 0.55, size.width + 10, size.height * 0.8);
    canvas.drawPath(path4, secondaryRoadPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
