import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/ambulance_tracking/tracking_screen.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/first_aid/presentation/first_aid_guide_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/domain/hospital_ranking_engine.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/hospital_recommendation_screen.dart';
import 'package:snakecare_mobile/src/features/hospital_coordination/presentation/nearby_hospitals_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/quick_sos_repository.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/quick_sos_models.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/prepare_112_call_sheet.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/snakebite_emergency_report_screen.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/triage_calculator_screen.dart';

/// Quick SOS Screen with a cancellable trigger and explicit phone actions.
///
/// Implements the Stitch `ui/Quick SOS` design:
///   - Top status bar & App bar with "+ New" template creation.
///   - Dual-Band Offline Ready resilience indicator.
///   - High-urgency One-Tap Master SOS Trigger Zone with live GPS accuracy and animated transmission state.
///   - Emergency Circle settings for 112, a saved contact, and medical details.
///   - Pre-set and custom SOS message template cards with radio selection, edit, and delete.
///   - Clinical Golden Hour Directive banner.
///   - 4-slot Bottom Navigation Bar.
class QuickSosScreen extends ConsumerStatefulWidget {
  const QuickSosScreen({
    required this.accessToken,
    super.key,
    this.session,
  });

  final String accessToken;
  final AuthSession? session;

  @override
  ConsumerState<QuickSosScreen> createState() => _QuickSosScreenState();
}

class _QuickSosScreenState extends ConsumerState<QuickSosScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  final ScrollController _scrollController = ScrollController();

  // Location telemetry is populated only after device permission succeeds.
  double? _latitude;
  double? _longitude;
  double? _accuracy;
  bool _isFetchingGps = false;

  // Transmission state
  Timer? _countdownTimer;
  int _countdownSeconds = 3;
  bool _isCountdownActive = false;
  final SpeechToText _speech = SpeechToText();
  bool _voiceHelpListening = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.025).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _fetchLocation();
  }

  Future<void> _fetchLocation() async {
    try {
      setState(() => _isFetchingGps = true);
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        final requested = await Geolocator.requestPermission();
        if (requested == LocationPermission.denied ||
            requested == LocationPermission.deniedForever) {
          if (mounted) setState(() => _isFetchingGps = false);
          return;
        }
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) {
        setState(() {
          _latitude = pos.latitude;
          _longitude = pos.longitude;
          _accuracy = pos.accuracy;
          _isFetchingGps = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isFetchingGps = false);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _scrollController.dispose();
    _countdownTimer?.cancel();
    _speech.stop();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Action Handlers
  // ---------------------------------------------------------------------------
  void _triggerOneTapSos(SosTemplate activeTemplate, EmergencyCircleSettings settings) {
    if (_isCountdownActive) {
      // Abort
      _abortTransmission();
      return;
    }

    setState(() {
      _isCountdownActive = true;
      _countdownSeconds = 3;
    });
    ref.read(quickSosControllerProvider.notifier).setTransmitting(true);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdownSeconds > 1) {
        setState(() => _countdownSeconds--);
      } else {
        timer.cancel();
        _executeBroadcast(activeTemplate, settings);
      }
    });
  }

  void _abortTransmission() {
    _countdownTimer?.cancel();
    setState(() {
      _isCountdownActive = false;
      _countdownSeconds = 3;
    });
    ref.read(quickSosControllerProvider.notifier).setTransmitting(false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppTheme.onSurfaceVariant,
        behavior: SnackBarBehavior.floating,
        content: Text('⚠️ SOS broadcast aborted by user.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _listenForHelpPhrase(
    SosTemplate activeTemplate,
    EmergencyCircleSettings settings,
  ) async {
    if (_voiceHelpListening) {
      await _speech.stop();
      if (mounted) setState(() => _voiceHelpListening = false);
      return;
    }
    final available = await _speech.initialize(
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && mounted) {
          setState(() => _voiceHelpListening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _voiceHelpListening = false);
      },
    );
    if (!available) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voice recognition is unavailable. Use the SOS button or call 112.')),
        );
      }
      return;
    }
    if (mounted) setState(() => _voiceHelpListening = true);
    await _speech.listen(
      listenFor: const Duration(seconds: 30),
      onResult: (result) {
        final words = result.recognizedWords
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z ]'), ' ');
        if (RegExp(r'\bhelp\b').allMatches(words).length < 3) return;
        _speech.stop();
        if (mounted) setState(() => _voiceHelpListening = false);
        final location = _latitude != null && _longitude != null
            ? 'https://maps.google.com/?q=$_latitude,$_longitude'
            : 'Location unavailable; state your nearest landmark';
        final message = '${activeTemplate.messageText}\nLocation: $location';
        _showRepeatedHelpActions(settings, message, voiceTriggered: true);
      },
    );
  }

  Future<void> _executeBroadcast(
    SosTemplate activeTemplate,
    EmergencyCircleSettings settings,
  ) async {
    setState(() => _isCountdownActive = false);
    final notifier = ref.read(quickSosControllerProvider.notifier);
    notifier.setTransmitting(false);
    notifier.recordSosActivation();

    // Prepare a message for the user's SMS app; the app does not claim it was sent.
    final String medicalInfo = settings.includeMedicalPassport
        ? '\n[Medical Passport: ${settings.patientName}, ${settings.bloodGroup}, ${settings.ageGender}, ${settings.allergies}]'
        : '';
    final mapsLink = _latitude != null && _longitude != null
        ? 'https://maps.google.com/?q=$_latitude,$_longitude'
        : 'Location unavailable; please state your nearest landmark';
    final accuracyNote = _accuracy == null
        ? ''
        : ' (GPS accuracy: ±${_accuracy!.toStringAsFixed(0)}m)';
    final String fullMessage =
        '${activeTemplate.messageText}\nLocation: $mapsLink$accuracyNote$medicalInfo';

    await _showRepeatedHelpActions(settings, fullMessage);
  }

  Future<void> _showRepeatedHelpActions(
    EmergencyCircleSettings settings,
    String message, {
    bool voiceTriggered = false,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(voiceTriggered ? 'Help phrase recognized' : 'Emergency help needed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              voiceTriggered
                  ? 'You said “help” three times. Call India emergency number 112 now.'
                  : 'SOS requested. Call India emergency number 112 now.',
            ),
            SizedBox(height: 12),
            Text('Say: “I may have a snakebite emergency. I need medical help. My location is attached to this message.”'),
            SizedBox(height: 12),
            Text(
              'Your phone will ask you to place the call or send the prepared SMS. This app cannot silently place calls or send SMS.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              showPrepare112CallSheet(context);
            },
            icon: const Icon(Icons.record_voice_over_outlined),
            label: const Text('Prepare spoken call script'),
          ),
          if (settings.notifyFamily &&
              settings.emergencyContactPhone.trim().isNotEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                final smsUri = Uri(
                  scheme: 'sms',
                  path: settings.emergencyContactPhone.trim(),
                  queryParameters: {'body': message},
                );
                if (await canLaunchUrl(smsUri)) {
                  await launchUrl(smsUri);
                }
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              },
              icon: const Icon(Icons.sms_outlined),
              label: const Text('Text contact'),
            ),
          FilledButton.icon(
            onPressed: () async {
              final callUri = Uri(scheme: 'tel', path: '112');
              if (await canLaunchUrl(callUri)) {
                await launchUrl(callUri);
              }
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            },
            icon: const Icon(Icons.call),
            label: const Text('Call 112'),
          ),
        ],
      ),
    );
  }

  void _navigateToAmbulanceTracking() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrackingScreen(
          accessToken: widget.accessToken,
          portal: TrackingPortal.patient,
        ),
      ),
    );
  }

  void _showCreateTemplateSheet() {
    final titleController = TextEditingController();
    final messageController = TextEditingController(
      text: '“🚨 Snakebite emergency! Need immediate medical assistance at my current location.”',
    );
    String selectedTag = 'Custom Alert';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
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
                'Create New SOS Template',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Save pre-composed statements for rapid 1-tap emergency dispatch.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Template Title / Label',
                  hintText: 'e.g. Remote Forest Trek / Night Shift',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: messageController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Emergency Message Body',
                  hintText: 'Type your message...',
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Category Tag:',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Custom Alert', 'Wilderness Trek', 'Farm Worker', 'Night Shift']
                    .map(
                      (tag) => ChoiceChip(
                        label: Text(tag),
                        selected: selectedTag == tag,
                        onSelected: (selected) {
                          if (selected) {
                            (ctx as Element).markNeedsBuild();
                            selectedTag = tag;
                          }
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  final title = titleController.text.trim().isEmpty
                      ? 'Custom SOS'
                      : titleController.text.trim();
                  final message = messageController.text.trim();
                  if (message.isNotEmpty) {
                    ref.read(quickSosControllerProvider.notifier).addCustomTemplate(
                          title: title,
                          messageText: message,
                          categoryTag: selectedTag,
                        );
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Saved "$title" and activated!'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text(
                  'Save & Set as Active',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditTemplateSheet(SosTemplate template) {
    final titleController = TextEditingController(text: template.title);
    final messageController = TextEditingController(text: template.messageText);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Edit "${template.title}"',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurface,
                    ),
                  ),
                  if (template.isCustom)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: AppTheme.error),
                      onPressed: () {
                        ref
                            .read(quickSosControllerProvider.notifier)
                            .deleteTemplate(template.id);
                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Deleted "${template.title}"')),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Template Title'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: messageController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Message Body'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  final updated = template.copyWith(
                    title: titleController.text.trim(),
                    messageText: messageController.text.trim(),
                  );
                  ref.read(quickSosControllerProvider.notifier).editTemplate(updated);
                  Navigator.of(ctx).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToHome() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // Duplicate _navigateToTriage removed — correct version retained below at line 519.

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

  void _showFirstAidSheet() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FirstAidGuideScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  void _navigateToReport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SnakebiteEmergencyReportScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  void _navigateToTriage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TriageCalculatorScreen(
          accessToken: widget.accessToken,
          session: widget.session,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build Tree
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    const double maxWidth = 480;
    final state = ref.watch(quickSosControllerProvider);
    final notifier = ref.read(quickSosControllerProvider.notifier);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: Stack(
              children: [
                // ── Main Scrollable Canvas ─────────────────────────────────
                CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    // Top Navigation Bar
                    SliverToBoxAdapter(
                      child: _buildTopAppBar(context),
                    ),

                    // Main Content Canvas
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          const SizedBox(height: 12),

                          // Signal / Offline Resilience Pill Banner
                          _buildOfflineResilienceBanner(),

                          const SizedBox(height: 16),

                          // Primary 1-Tap Trigger Zone
                          _buildMasterTriggerZone(state.activeTemplate, state.circleSettings),

                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () => _listenForHelpPhrase(
                              state.activeTemplate,
                              state.circleSettings,
                            ),
                            icon: Icon(_voiceHelpListening ? Icons.mic : Icons.mic_none),
                            label: Text(_voiceHelpListening
                                ? 'Listening for “help” three times… Tap to stop'
                                : 'Voice help trigger (foreground only)'),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              'Tap to enable microphone listening for up to 30 seconds. Saying “help” three times opens the 112 and emergency-contact actions. The phone asks you to confirm each call or text; this feature does not run in the background.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11),
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Emergency Circle / Recipient Routing Toggles
                          _buildEmergencyCircleSection(state.circleSettings, notifier),

                          const SizedBox(height: 20),

                          // Pre-set SOS Message Cards Selector
                          _buildTemplateCardsSection(state, notifier),

                          const SizedBox(height: 16),

                          // Emergency Report Card
                          _buildFileReportCard(),

                          const SizedBox(height: 10),

                          // Triage Calculator Card
                          _buildTriageCard(),

                          const SizedBox(height: 10),

                          // Prepare for 112 Call Card
                          _buildPrepare112CallCard(),

                          const SizedBox(height: 10),

                          // Dynamic Recommended Hospital Card
                          _buildRecommendedHospitalCalloutCard(),

                          const SizedBox(height: 16),

                          // Clinical Golden Hour Reminder
                          _buildClinicalDirectiveBanner(),

                          const SizedBox(height: 96), // Clearance for bottom nav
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
  // Sub-Widgets
  // ---------------------------------------------------------------------------
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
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
          Expanded(
            child: Row(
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
                  splashRadius: 22,
                ),
                const SizedBox(width: 4),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Quick SOS',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    'Pre-configured 1-Tap Broadcasts',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.outline,
                    ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

          // New Template Action Button
          OutlinedButton.icon(
            onPressed: _showCreateTemplateSheet,
            style: OutlinedButton.styleFrom(
              backgroundColor: AppTheme.surfaceContainerLow,
              foregroundColor: AppTheme.primary,
              side: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              minimumSize: Size.zero,
            ),
            icon: const Icon(Icons.add, size: 16),
            label: const Text(
              'New',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineResilienceBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTheme.tertiaryFixed,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.satellite_alt,
              color: AppTheme.tertiary,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Dual-Band Offline Ready',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.onSurface,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: AppTheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Active',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  'Works via direct SMS & BLE Mesh if cellular internet is unavailable.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    color: AppTheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterTriggerZone(
    SosTemplate activeTemplate,
    EmergencyCircleSettings settings,
  ) {
    return ScaleTransition(
      scale: _pulseAnimation,
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFD93637), Color(0xFFB51A22)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE23D3D).withValues(alpha: 0.35),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              // Ambient glow decoration
              Positioned(
                right: -20,
                bottom: -20,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Status Badge Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.warning, color: Color(0xFFFFDAD6), size: 14),
                                SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'EMERGENCY PRIORITY',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            const Icon(Icons.location_on, color: Colors.white70, size: 14),
                            const SizedBox(width: 3),
                            Text(
                              _isFetchingGps
                                  ? 'GPS Acquiring...'
                                  : _accuracy == null
                                      ? 'Location unavailable'
                                      : 'GPS accuracy ±${_accuracy!.toStringAsFixed(0)}m',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Headline & Description
                    const Text(
                      'ONE-TAP EMERGENCY ACTIONS',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Prepares your message and offers the phone call and SMS actions after a short cancel countdown.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: Colors.white70,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Master Trigger Button
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _triggerOneTapSos(activeTemplate, settings),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(minHeight: 56),
                          decoration: BoxDecoration(
                            color: _isCountdownActive
                                ? AppTheme.secondaryFixed
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (_isCountdownActive) ...[
                                  const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: AppTheme.secondary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'TRANSMITTING IN $_countdownSeconds SECONDS...',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.secondary,
                                    ),
                                  ),
                                ] else ...[
                                  const Icon(
                                    Icons.notifications_active,
                                    color: AppTheme.secondary,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'TAP TO SEND SOS NOW',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.secondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Abort instruction
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isCountdownActive ? Icons.cancel : Icons.touch_app,
                          size: 14,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _isCountdownActive
                                ? 'Tap button again to ABORT transmission'
                                : 'Tap and hold for 1s to abort if triggered accidentally',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              color: Colors.white70,
                            ),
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
      ),
    );
  }

  Widget _buildEmergencyCircleSection(
    EmergencyCircleSettings settings,
    QuickSosNotifier notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Flexible(
              child: Text(
                'Emergency Circle',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${settings.linkedNodesCount} Linked Nodes',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              // India-wide emergency service
              _buildCircleToggleRow(
                icon: Icons.local_hospital,
                iconBg: AppTheme.secondaryFixed,
                iconFg: AppTheme.secondary,
                title: 'India Emergency Service (112)',
                subtitle: 'Call 112 for police, fire, or medical emergencies',
                value: settings.notifyEms,
                onChanged: (val) => notifier.toggleEms(val ?? true),
              ),
              Divider(height: 1, color: AppTheme.outlineVariant.withValues(alpha: 0.3)),

              // Emergency contact
              _buildCircleToggleRow(
                icon: Icons.group,
                iconBg: AppTheme.surfaceContainer,
                iconFg: AppTheme.primary,
                title: settings.emergencyContactPhone.isEmpty
                    ? 'Emergency contact (not set)'
                    : 'Emergency contact (1 saved)',
                subtitle: settings.emergencyContactPhone.isEmpty
                    ? 'Add a number for the SMS prompt after 3 SOS actions'
                    : 'SMS draft opens after 3 completed SOS actions',
                value: settings.notifyFamily,
                onChanged: (val) => notifier.toggleFamily(val ?? true),
              ),
              ListTile(
                leading: const Icon(Icons.contact_phone_outlined),
                title: const Text('Emergency contact number'),
                subtitle: Text(settings.emergencyContactPhone.isEmpty
                    ? 'No number saved'
                    : settings.emergencyContactPhone),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editEmergencyContact(settings, notifier),
              ),
              Divider(height: 1, color: AppTheme.outlineVariant.withValues(alpha: 0.3)),

              // Row 3: Include Medical Passport
              _buildCircleToggleRow(
                icon: Icons.badge,
                iconBg: AppTheme.tertiaryFixed,
                iconFg: AppTheme.tertiary,
                title: 'Include Medical Passport',
                badgeText: settings.bloodGroup,
                subtitle: '${settings.patientName} (${settings.ageGender}) • ${settings.allergies}',
                value: settings.includeMedicalPassport,
                onChanged: (val) => notifier.toggleMedicalPassport(val ?? true),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _editEmergencyContact(
    EmergencyCircleSettings settings,
    QuickSosNotifier notifier,
  ) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _EditEmergencyContactDialog(
        initialPhone: settings.emergencyContactPhone,
      ),
    );
    if (value != null) {
      await notifier.saveEmergencyContactPhone(value);
    }
  }

  Widget _buildCircleToggleRow({
    required IconData icon,
    required Color iconBg,
    required Color iconFg,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool?> onChanged,
    String? badgeText,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconFg, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.onSurface,
                          ),
                        ),
                      ),
                      if (badgeText != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.errorContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '$badgeText Blood',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: AppTheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            Checkbox(
              value: value,
              activeColor: AppTheme.primaryContainer,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTemplateCardsSection(
    QuickSosState state,
    QuickSosNotifier notifier,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Active Template',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurface,
                    ),
                  ),
                  Text(
                    'Pre-written statements for panic-free dispatch',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 8),
            Text(
              'Tap to activate',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                color: AppTheme.outline,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Template List
        ...state.templates.map((template) {
          final isActive = template.id == state.activeTemplateId;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildTemplateCard(
              template: template,
              isActive: isActive,
              onTap: () => notifier.selectActiveTemplate(template.id),
              onEdit: () => _showEditTemplateSheet(template),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTemplateCard({
    required SosTemplate template,
    required bool isActive,
    required VoidCallback onTap,
    required VoidCallback onEdit,
  }) {
    IconData getCategoryIcon(String iconName) {
      switch (iconName) {
        case 'agriculture':
          return Icons.agriculture;
        case 'support_agent':
          return Icons.support_agent;
        case 'check_circle':
          return Icons.check_circle;
        default:
          return Icons.emergency;
      }
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isActive ? AppTheme.primary : AppTheme.outlineVariant.withValues(alpha: 0.6),
              width: isActive ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isActive ? 0.05 : 0.02),
                blurRadius: isActive ? 8 : 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isActive ? AppTheme.primaryFixed : AppTheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          getCategoryIcon(template.iconName),
                          size: 13,
                          color: isActive
                              ? AppTheme.onPrimaryFixedVariant
                              : AppTheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          template.categoryTag ?? template.title,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isActive
                                ? AppTheme.onPrimaryFixedVariant
                                : AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.outline),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Edit Template',
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isActive ? AppTheme.primary : Colors.transparent,
                          border: Border.all(
                            color: isActive ? AppTheme.primary : AppTheme.outlineVariant,
                            width: 2,
                          ),
                        ),
                        child: isActive
                            ? const Icon(Icons.check, size: 13, color: Colors.white)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Message Body
              Text(
                template.messageText,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: isActive ? 14 : 13,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                  color: AppTheme.onSurface,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),

              // Footer Note
              Container(
                padding: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.3)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(Icons.phone_android, size: 14, color: AppTheme.outline),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              template.footerNote,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                color: AppTheme.outline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isActive)
                      const Text(
                        'Auto-selects on SOS',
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClinicalDirectiveBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.primaryFixed,
            ),
            child: const Icon(Icons.healing, color: AppTheme.primary, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Clinical Directive: Keep the patient still. Do not walk, run, or tourniquet while waiting for responders.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                color: AppTheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
  // ---------------------------------------------------------------------------
  // Emergency Report Card
  // ---------------------------------------------------------------------------
  Widget _buildFileReportCard() {
    return InkWell(
      onTap: _navigateToReport,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF7B0019), Color(0xFFB51A22)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppTheme.secondary.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.assignment_outlined,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'File Emergency Report',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Document bite location, vitals, GPS & photo — saved offline',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: Colors.white70,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white70,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
  // ---------------------------------------------------------------------------
  // Triage Card (lives next to the Emergency Report card in the SliverList)
  // ---------------------------------------------------------------------------
  Widget _buildTriageCard() {
    final result = ref.watch(triageResultProvider);
    final hasResult = result != null;

    final Color cardColor = hasResult
        ? switch (result.risk) {
            TriageRisk.low => const Color(0xFF00875A),
            TriageRisk.moderate => const Color(0xFFD48F00),
            TriageRisk.high => const Color(0xFFCF4B00),
            TriageRisk.critical => AppTheme.error,
          }
        : AppTheme.tertiary;

    return InkWell(
      onTap: _navigateToTriage,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              cardColor.withValues(alpha: 0.82),
              cardColor,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: cardColor.withValues(alpha: 0.28),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                hasResult ? Icons.bar_chart_rounded : Icons.calculate_outlined,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Triage Calculator',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasResult
                        ? 'Last result: ${result.risk.label} (${result.score} pts) — tap to update'
                        : 'On-device symptom scoring • fully offline',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: Colors.white70,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (hasResult)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  result.risk.label,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              )
            else
              const Icon(
                Icons.arrow_forward_ios,
                color: Colors.white70,
                size: 16,
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Prepare for 112 Call Card (TTS Audio & Large On-Screen Dispatch Script)
  // ---------------------------------------------------------------------------
  Widget _buildPrepare112CallCard() {
    return InkWell(
      onTap: () => showPrepare112CallSheet(context),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              Color(0xFF1E293B),
              Color(0xFF0F172A),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                ),
              ),
              child: const Icon(
                Icons.record_voice_over_rounded,
                color: Color(0xFF38BDF8),
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Prepare for 112 Call',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Read-aloud TTS audio & large on-screen dispatcher script',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: Colors.white70,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'TTS Ready',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF38BDF8),
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Dynamic Recommended Hospital Callout Card
  // ---------------------------------------------------------------------------
  Widget _buildRecommendedHospitalCalloutCard() {
    final topHospital = ref.watch(topRecommendedHospitalProvider);
    final triageResult = ref.watch(triageResultProvider);

    // Determine accent colour for border/badge from triage risk
    Color accentColor;
    String urgencyBadge;
    if (triageResult == null) {
      accentColor = const Color(0xFF22C55E); // green: unassessed
      urgencyBadge = 'Nearest';
    } else {
      switch (triageResult.risk) {
        case TriageRisk.critical:
          accentColor = const Color(0xFFEF4444);
          urgencyBadge = 'CRITICAL';
        case TriageRisk.high:
          accentColor = const Color(0xFFF97316);
          urgencyBadge = 'HIGH';
        case TriageRisk.moderate:
          accentColor = const Color(0xFFEAB308);
          urgencyBadge = 'MODERATE';
        case TriageRisk.low:
          accentColor = const Color(0xFF22C55E);
          urgencyBadge = 'LOW';
      }
    }

    return InkWell(
      onTap: _navigateToHospitals,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF0F2027),
              const Color(0xFF203A43),
              accentColor.withValues(alpha: 0.15),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.45),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: 0.20),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: topHospital == null
            ? _buildNoHospitalState(accentColor)
            : _buildHospitalCalloutContent(topHospital, accentColor, urgencyBadge),
      ),
    );
  }

  Widget _buildNoHospitalState(Color accentColor) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accentColor.withValues(alpha: 0.4)),
          ),
          child: Icon(Icons.local_hospital_outlined, color: accentColor, size: 26),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Recommended Hospital',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Run Triage to get a dynamic antivenom-aware recommendation',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: Colors.white60,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.arrow_forward_ios, color: Colors.white38, size: 16),
      ],
    );
  }

  Widget _buildHospitalCalloutContent(
    RankedHospitalFacility hospital,
    Color accentColor,
    String urgencyBadge,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header row
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accentColor.withValues(alpha: 0.4)),
              ),
              child: Icon(Icons.local_hospital_rounded, color: accentColor, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Recommended Hospital',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white54,
                      letterSpacing: 0.6,
                    ),
                  ),
                  Text(
                    hospital.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Urgency badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: accentColor.withValues(alpha: 0.5), width: 1),
              ),
              child: Text(
                urgencyBadge,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),
        // Divider
        Divider(
          color: Colors.white.withValues(alpha: 0.12),
          height: 1,
        ),
        const SizedBox(height: 10),

        // Stats row: distance / ETA / antivenom
        Row(
          children: [
            _buildStatChip(
              icon: Icons.directions_car_outlined,
              label: '${hospital.distanceKm} km',
              color: Colors.white70,
            ),
            const SizedBox(width: 8),
            _buildStatChip(
              icon: Icons.timer_outlined,
              label: '~${hospital.estimatedEtaMinutes} min ETA',
              color: Colors.white70,
            ),
            const SizedBox(width: 8),
            if (hospital.hasAntivenom)
              _buildStatChip(
                icon: Icons.vaccines_outlined,
                label: 'ASV: ${hospital.antivenomVials} vials',
                color: accentColor,
              ),
          ],
        ),

        const SizedBox(height: 8),
        // Recommendation reason
        Text(
          hospital.recommendationReason,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            color: Colors.white54,
            height: 1.4,
          ),
        ),

        const SizedBox(height: 8),
        // "View all hospitals" link
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'View all hospitals',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: accentColor,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_forward_ios, size: 11, color: accentColor),
          ],
        ),
      ],
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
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
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: AppTheme.outlineVariant.withValues(alpha: 0.3),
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
          // Tab 1: Home
          _buildNavTab(
            icon: Icons.shield_outlined,
            label: 'Home',
            isActive: false,
            onTap: _navigateToHome,
          ),

          // Tab 2: Triage (Active)
          _buildNavTab(
            icon: Icons.monitor_heart,
            label: 'Triage',
            isActive: true,
            onTap: () {
              if (_scrollController.hasClients) {
                _scrollController.animateTo(
                  0,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              }
            },
          ),

          // Tab 3: First Aid
          _buildNavTab(
            icon: Icons.medical_services_outlined,
            label: 'First Aid',
            isActive: false,
            onTap: _showFirstAidSheet,
          ),

          // Tab 4: Hospitals
          _buildNavTab(
            icon: Icons.local_hospital_outlined,
            label: 'Hospitals',
            isActive: false,
            onTap: _navigateToHospitals,
          ),
        ],
      ),
    );
  }

  Widget _buildNavTab({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final color = isActive ? AppTheme.primaryContainer : AppTheme.outline;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 24),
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
      ),
    );
  }
}

class _EditEmergencyContactDialog extends StatefulWidget {
  const _EditEmergencyContactDialog({required this.initialPhone});
  final String initialPhone;

  @override
  State<_EditEmergencyContactDialog> createState() =>
      _EditEmergencyContactDialogState();
}

class _EditEmergencyContactDialogState
    extends State<_EditEmergencyContactDialog> {
  late final TextEditingController controller;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Emergency contact'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          maxLength: 32,
          decoration: const InputDecoration(
            labelText: 'Phone number',
            hintText: '+91 98765 43210',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(''),
            child: const Text('Remove'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      );
}
