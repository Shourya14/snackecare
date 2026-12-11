import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:snakecare_mobile/src/core/localization/generated/app_localizations.dart';
import 'package:snakecare_mobile/src/core/localization/language_selector_sheet.dart';
import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/first_aid/domain/first_aid_models.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_flashcards_screen.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/widgets/first_aid_video_player.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/nearby_hospitals_screen.dart';
import 'package:snakecare_mobile/src/features/medical_passport/presentation/medical_passport_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/quick_sos_screen.dart';

/// First Aid Guide Screen.
///
/// Implements the Stitch `ui/Firstaid guide` design:
///   - Top App Bar with back navigation, centered title, and options action.
///   - Hero Illustration Banner Card with 3D guide, WHO Protocol Approved badge, and acute triage header.
///   - Emergency First Aid Video Player (Offline asset mp4 + YouTube streaming link).
///   - 5 Clinical Step Cards with high-visibility number badges, iconography, and distinct red alert styling for Step 4.
///   - Amber Important Clinical Advice Card.
///   - Fixed Emergency Call 112 Action Bar.
///   - 4-slot Bottom Navigation Bar with "First Aid" active.
class FirstAidGuideScreen extends ConsumerStatefulWidget {
  const FirstAidGuideScreen({
    required this.accessToken,
    super.key,
    this.session,
    this.steps = kDefaultFirstAidSteps,
  });

  final String accessToken;
  final AuthSession? session;
  final List<FirstAidStep> steps;

  @override
  ConsumerState<FirstAidGuideScreen> createState() =>
      _FirstAidGuideScreenState();
}

class _FirstAidGuideScreenState extends ConsumerState<FirstAidGuideScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _callEmergency112() async {
    final uri = Uri(scheme: 'tel', path: '112');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Could not trigger phone call to 112'),
          ),
        );
      }
    }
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

  void _navigateToHospitals() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NearbyHospitalsScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  void _navigateToFlashcards() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FirstAidFlashcardsScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const double maxWidth = 480;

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

                    // Main Body Content
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          const SizedBox(height: 8),

                          // Friendly Hero Illustration Banner Card
                          _buildHeroBannerCard(),

                          const SizedBox(height: 16),

                          // Emergency First Aid Video Player (Upper side of offline first aid)
                          const FirstAidVideoPlayerWidget(),

                          const SizedBox(height: 16),

                          // Step Cards (1 to 5)
                          ...widget.steps.map((step) => _buildStepCard(step)),

                          const SizedBox(height: 8),

                          // Amber Reassuring Clinical Advice Card
                          _buildClinicalAdviceCard(),

                          const SizedBox(height: 148), // Clearance for 112 bar + bottom nav
                        ]),
                      ),
                    ),
                  ],
                ),

                // ── Fixed Emergency Bottom Bar + Navigation ──────────────────
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildFixedBottomBar(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Top App Bar
  // ---------------------------------------------------------------------------
  Widget _buildTopAppBar() {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest.withValues(alpha: 0.95),
        border: Border(
          bottom: BorderSide(
            color: AppTheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            onPressed: () {
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              } else {
                _navigateToHome();
              }
            },
            icon: const Icon(Icons.arrow_back, color: AppTheme.primary, size: 24),
            tooltip: 'Go Back',
            splashRadius: 22,
          ),
          Flexible(
            child: Text(
              l10n?.offlineFirstAid ?? 'First Aid Guide',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
                letterSpacing: -0.4,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LanguageSwitcherButton(compact: true),
              const SizedBox(width: 4),
              InkWell(
                onTap: _navigateToFlashcards,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.primaryContainer.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.style, size: 15, color: AppTheme.primary),
                      SizedBox(width: 4),
                      Text(
                        'Cards',
                        style: TextStyle(
                          fontFamily: 'Inter',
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
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Hero Banner Card
  // ---------------------------------------------------------------------------
  Widget _buildHeroBannerCard() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner Image Holder with Badges
          Stack(
            children: [
              Container(
                height: 175,
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  child: Image.network(
                    'https://lh3.googleusercontent.com/aida-public/AB6AXuCRrHTvQVHHxN0M9_R7FV9O2Ler_QOqJrmLPbo8-uWFpO7I5wew57Fl8zy1ioDlFhpvZNVZjsCL9dSib6Tu3F6U_0skpBIjmxKVkTJlSsdPwgvZzd7DsP9MguqUXLv12tkmg6LcgTX3ehGnZjczInk9QoIakgODmPl16m2ZYAJ0Ui_Cw5tcxLWgm_9nXsZuNIfqxDHvtJOYlrfKZnvXA4mmA1rh1jQWDs2GxSTkNy-vfej8XUZUQBg5_g',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: const Color(0xFFE5F3EA),
                      child: const Center(
                        child: Icon(Icons.healing, size: 48, color: AppTheme.primary),
                      ),
                    ),
                  ),
                ),
              ),

              // Gradient Shade Overlay
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              // WHO Approved Badge (Top-Right)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLowest.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.outlineVariant),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified, size: 14, color: AppTheme.primary),
                      SizedBox(width: 4),
                      Text(
                        'WHO Protocol Approved',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Friendly Safety Meter (Bottom-Left)
              Positioned(
                bottom: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4)],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.health_and_safety, size: 14, color: Colors.white),
                      SizedBox(width: 5),
                      Text(
                        'Standard Pressure Immobilization',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Content Box
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.medical_services, size: 16, color: AppTheme.primary),
                    SizedBox(width: 6),
                    Text(
                      'ACUTE TRIAGE FLOW',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: AppTheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Snakebite First Aid',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Follow these simple steps while waiting for medical help.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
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
  // Step Cards (1 to 5)
  // ---------------------------------------------------------------------------
  Widget _buildStepCard(FirstAidStep step) {
    final isProhibited = step.isProhibited;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isProhibited
            ? AppTheme.secondaryFixed.withValues(alpha: 0.3)
            : AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isProhibited
              ? AppTheme.secondaryFixedDim
              : AppTheme.outlineVariant,
        ),
        boxShadow: [
          BoxShadow(
            color: isProhibited
                ? AppTheme.secondaryContainer.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isProhibited
                    ? AppTheme.secondaryContainer
                    : AppTheme.primaryContainer,
                width: 4,
              ),
            ),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Step Number Badge
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isProhibited
                      ? AppTheme.secondaryContainer
                      : AppTheme.primaryContainer,
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 4),
                  ],
                ),
                child: Center(
                  child: Text(
                    '${step.stepNumber}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Title and Description
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            step.title,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isProhibited
                                  ? AppTheme.secondary
                                  : AppTheme.onSurface,
                            ),
                          ),
                        ),
                        Icon(
                          step.icon,
                          size: 22,
                          color: isProhibited
                              ? AppTheme.secondary
                              : AppTheme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      step.description,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        height: 1.4,
                        color: isProhibited
                            ? AppTheme.onSecondaryFixedVariant
                            : AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Amber Clinical Advice Card
  // ---------------------------------------------------------------------------
  Widget _buildClinicalAdviceCard() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lightbulb,
            color: Color(0xFFB45309),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Important Clinical Advice',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF78350F),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  kFirstAidClinicalAdvice,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    height: 1.35,
                    color: Color(0xFF92400E),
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
  // Fixed Emergency Bottom Bar + Navigation
  // ---------------------------------------------------------------------------
  Widget _buildFixedBottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Emergency Call 112 Button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _callEmergency112,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.secondaryContainer,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 4,
                  shadowColor: AppTheme.secondaryContainer.withValues(alpha: 0.4),
                ),
                icon: const Icon(Icons.call, size: 22),
                label: const Text(
                  'Call Emergency 112',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),

          // Bottom Navigation Bar
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: AppTheme.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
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
                  icon: Icons.medical_services,
                  label: 'First Aid',
                  isActive: true,
                  onTap: () {},
                ),
                _buildNavItem(
                  icon: Icons.local_hospital_outlined,
                  label: 'Hospitals',
                  isActive: false,
                  onTap: _navigateToHospitals,
                ),
              ],
            ),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
