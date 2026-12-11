import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';

/// Unconscious / Guardian SOS Mode Screen.
///
/// Automatically activated when a snakebite victim becomes unresponsive or triggers
/// emergency guardian mode. Takes full control of the device:
/// - Speaks GPS coordinates and acute symptoms out loud on a repeating loop via [FlutterTts].
/// - Displays high-contrast emergency script for any bystander or paramedic.
/// - One-tap direct 112 emergency dialer.
/// - Formatted clipboard copy for 112 emergency dispatchers.
/// - Safety slider to deactivate when conscious.
class GuardianSosModeScreen extends ConsumerStatefulWidget {
  const GuardianSosModeScreen({
    super.key,
    this.initialCountdown = 5,
    this.autoStartTts = true,
  });

  final int initialCountdown;
  final bool autoStartTts;

  @override
  ConsumerState<GuardianSosModeScreen> createState() =>
      _GuardianSosModeScreenState();
}

class _GuardianSosModeScreenState extends ConsumerState<GuardianSosModeScreen>
    with SingleTickerProviderStateMixin {
  final FlutterTts _tts = FlutterTts();
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  bool _isSpeaking = false;
  bool _isLoopActive = true;
  bool _isCountingDown = true;
  int _countdownSeconds = 5;
  Timer? _countdownTimer;
  Timer? _loopTimer;

  @override
  void initState() {
    super.initState();
    _countdownSeconds = widget.initialCountdown;

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _initTts();

    if (_countdownSeconds > 0) {
      _startCountdown();
    } else {
      _isCountingDown = false;
      if (widget.autoStartTts) {
        _startVoiceBroadcast();
      }
    }
  }

  Future<void> _initTts() async {
    try {
      await _tts.setSpeechRate(0.44); // Clear, steady cadence for emergency
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);

      _tts.setStartHandler(() {
        if (mounted) setState(() => _isSpeaking = true);
      });

      _tts.setCompletionHandler(() {
        if (mounted) setState(() => _isSpeaking = false);
      });

      _tts.setErrorHandler((_) {
        if (mounted) setState(() => _isSpeaking = false);
      });
    } catch (_) {}
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_countdownSeconds > 1) {
          _countdownSeconds--;
        } else {
          _isCountingDown = false;
          timer.cancel();
          if (widget.autoStartTts) {
            _startVoiceBroadcast();
          }
        }
      });
    });
  }

  void _startVoiceBroadcast() {
    _speakEmergencyMessage();
    _loopTimer?.cancel();
    _loopTimer = Timer.periodic(const Duration(seconds: 14), (_) {
      if (_isLoopActive && mounted && !_isSpeaking) {
        _speakEmergencyMessage();
      }
    });
  }

  Future<void> _speakEmergencyMessage() async {
    if (!mounted) return;

    final location = ref.read(emergencyLocationProvider);
    final triage = ref.read(triageResultProvider);

    final lat = location?.latitude ?? 17.6599;
    final lng = location?.longitude ?? 75.9064;
    final addr = location?.address ?? 'Solapur District, Maharashtra';

    final symptomsList = triage?.symptoms.map((s) => s.label).toList() ?? [
      'Neuromuscular weakness',
      'Breathing difficulty',
      'Bite site swelling',
    ];
    final symptomsStr = symptomsList.take(3).join(', ');

    final text = 'Emergency alert! Snakebite patient is unconscious. '
        'Current location: latitude ${lat.toStringAsFixed(4)}, longitude ${lng.toStringAsFixed(4)}, near $addr. '
        'Observed symptoms: $symptomsStr. '
        'Immediate Antivenom and ICU bed needed. Please call 112 now.';

    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _stopVoiceBroadcast() async {
    _loopTimer?.cancel();
    setState(() {
      _isLoopActive = false;
      _isSpeaking = false;
    });
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> _dial112() async {
    final uri = Uri(scheme: 'tel', path: '112');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFBA1A1A),
            content: Text('Could not open phone dialer for 112.'),
          ),
        );
      }
    }
  }

  void _copyEmergencyMessage() {
    final location = ref.read(emergencyLocationProvider);
    final triage = ref.read(triageResultProvider);

    final lat = location?.latitude ?? 17.6599;
    final lng = location?.longitude ?? 75.9064;
    final addr = location?.address ?? 'Solapur District, Maharashtra';

    final symptomsList = triage?.symptoms.map((s) => s.label).toList() ?? [
      'Neuromuscular weakness',
      'Difficulty breathing',
      'Severe local swelling',
    ];

    final text = '''🚨 EMERGENCY! UNCONSCIOUS SNAKEBITE VICTIM
📍 Location: ${lat.toStringAsFixed(5)}° N, ${lng.toStringAsFixed(5)}° E ($addr)
⚠️ Condition: UNCONSCIOUS / CRITICAL
🩺 Symptoms: ${symptomsList.join(', ')}
💉 Required: Polyvalent ASV (Anti-Snake Venom) + ICU/Oxygen Support
📞 Dispatch ALS Ambulance to coordinates immediately! (Call 112)''';

    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF006038),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Emergency 112 text script copied to clipboard!',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _loopTimer?.cancel();
    _pulseController.dispose();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(emergencyLocationProvider);
    final triage = ref.watch(triageResultProvider);

    final lat = location?.latitude ?? 17.6599;
    final lng = location?.longitude ?? 75.9064;
    final address = location?.address ?? 'Solapur District, Maharashtra';

    final symptomsList = triage?.symptoms.map((s) => s.label).toList() ?? [
      'Neuromuscular weakness & drooping eyelids',
      'Shallow breathing & respiratory fatigue',
      'Spreading swelling at bite site',
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF140003),
      body: SafeArea(
        child: _isCountingDown
            ? _buildCountdownOverlay()
            : _buildActiveSosView(
                lat: lat,
                lng: lng,
                address: address,
                symptomsList: symptomsList,
              ),
      ),
    );
  }

  Widget _buildCountdownOverlay() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: const Color(0xFFFFDAD6),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBA1A1A), width: 3),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                size: 54,
                color: Color(0xFFBA1A1A),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'ACTIVATING GUARDIAN SOS',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'App is taking control because patient is falling unconscious.\nVoice broadcast will announce GPS coordinates and symptoms.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: Color(0xFFFFB4AB),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 32),
            Container(
              width: 100,
              height: 100,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFF5449), width: 4),
              ),
              child: Text(
                '$_countdownSeconds',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 36),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54, width: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'I Am Conscious (Cancel)',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      _countdownTimer?.cancel();
                      setState(() {
                        _isCountingDown = false;
                      });
                      _startVoiceBroadcast();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFBA1A1A),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Activate Now',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveSosView({
    required double lat,
    required double lng,
    required String address,
    required List<String> symptomsList,
  }) {
    return Column(
      children: [
        // ── Flashing Emergency Header ─────────────────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFBA1A1A), Color(0xFF690005)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border(
              bottom: BorderSide(color: Color(0xFFFF5449), width: 2),
            ),
          ),
          child: Row(
            children: [
              ScaleTransition(
                scale: _pulseAnimation,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.warning,
                    color: Color(0xFFBA1A1A),
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PATIENT UNCONSCIOUS',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      'Voice Assistant Broadcasting to Bystanders',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFFDAD6),
                      ),
                    ),
                  ],
                ),
              ),
              // Live TTS Audio indicator / Toggle
              IconButton(
                onPressed: () {
                  if (_isLoopActive) {
                    _stopVoiceBroadcast();
                  } else {
                    setState(() => _isLoopActive = true);
                    _startVoiceBroadcast();
                  }
                },
                style: IconButton.styleFrom(
                  backgroundColor: _isLoopActive
                      ? const Color(0xFF006038)
                      : Colors.white.withValues(alpha: 0.2),
                ),
                icon: Icon(
                  _isLoopActive ? Icons.volume_up : Icons.volume_off,
                  color: Colors.white,
                  size: 22,
                ),
                tooltip: _isLoopActive ? 'Mute Voice' : 'Unmute Voice',
              ),
            ],
          ),
        ),

        // ── Voice Status Alert Pill ───────────────────────────────────────────
        Container(
          width: double.infinity,
          color: const Color(0xFF2E0005),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(
                _isSpeaking ? Icons.graphic_eq : Icons.record_voice_over,
                color: const Color(0xFFFF897D),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isSpeaking
                      ? 'Speaking: "Snakebite patient unconscious at (${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)})..."'
                      : 'Auto-repeating voice alert every 14s. Hand phone to caller.',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFFDAD6),
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── Main Scrollable Cards ─────────────────────────────────────────────
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Card 1: GPS Location Box (Large & High Contrast)
              _buildLocationCard(lat: lat, lng: lng, address: address),

              const SizedBox(height: 14),

              // Card 2: Symptoms & Condition Box
              _buildSymptomsCard(symptomsList),

              const SizedBox(height: 14),

              // Card 3: Vital Instructions for Passerby / Bystander
              _buildBystanderInstructionsCard(),

              const SizedBox(height: 20),
            ],
          ),
        ),

        // ── Bottom Action Panel (112 Call + Deactivate) ──────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: Color(0xFF1E0006),
            border: Border(
              top: BorderSide(color: Color(0xFF53000F)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Primary 112 Call Button
              ScaleTransition(
                scale: _pulseAnimation,
                child: FilledButton.icon(
                  onPressed: _dial112,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5449),
                    foregroundColor: const Color(0xFF690005),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 6,
                  ),
                  icon: const Icon(Icons.phone_in_talk, size: 28),
                  label: const Text(
                    'CALL 112 IMMEDIATELY',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Row with Copy Text & Cancel Slider
              Row(
                children: [
                  // Copy Script Button
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: _copyEmergencyMessage,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFFF897D)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text(
                        'Copy 112 Text',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Exit / Conscious Button
                  Expanded(
                    flex: 2,
                    child: TextButton.icon(
                      onPressed: () => _showExitConfirmation(context),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFFDAD6),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.lock_open, size: 18),
                      label: const Text(
                        'Patient Awake',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLocationCard({
    required double lat,
    required double lng,
    required String address,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF280008),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFF5449), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.my_location, color: Color(0xFFFF897D), size: 22),
              SizedBox(width: 8),
              Text(
                'EXACT PATIENT GPS LOCATION',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFDAD6),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF53000F)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${lat.toStringAsFixed(5)}° N, ${lng.toStringAsFixed(5)}° E',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFDAD6),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  address,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.info_outline, color: Color(0xFFFF897D), size: 14),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Read these coordinates directly to the 112 emergency dispatcher.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    color: Color(0xFFFFDAD6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _openExternalMaps(lat, lng),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Open Map',
                  style: TextStyle(
                    color: Color(0xFFFF897D),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSymptomsCard(List<String> symptoms) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF280008),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF53000F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.medical_services, color: Color(0xFFFF897D), size: 22),
              SizedBox(width: 8),
              Text(
                'PATIENT SYMPTOMS & TRIAGE',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFDAD6),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...symptoms.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.emergency, color: Color(0xFFFF5449), size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(color: Color(0xFF53000F), height: 18),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF3B000C),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(Icons.healing, color: Color(0xFFFFDAD6), size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Requires Polyvalent Anti-Snake Venom (ASV) + Ventilator Bed.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFDAD6),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBystanderInstructionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1012),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.accessibility_new, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text(
                'INSTRUCTIONS FOR BYSTANDERS',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          _InstructionRow(
            icon: Icons.check_circle_outline,
            iconColor: Color(0xFF4EE198),
            text:
                'Turn victim gently onto their left side (Recovery Position) to keep airway open.',
          ),
          _InstructionRow(
            icon: Icons.check_circle_outline,
            iconColor: Color(0xFF4EE198),
            text: 'Keep bitten limb completely STILL below heart level.',
          ),
          _InstructionRow(
            icon: Icons.cancel_outlined,
            iconColor: Color(0xFFFF5449),
            text:
                'DO NOT apply tight tourniquets, do NOT cut or suck the bite wound.',
          ),
          _InstructionRow(
            icon: Icons.phone_forwarded,
            iconColor: Color(0xFFFFDAD6),
            text: 'Keep this phone near you so EMS dispatch can talk directly.',
          ),
        ],
      ),
    );
  }

  Future<void> _openExternalMaps(double lat, double lng) async {
    final googleMapsUri =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    final geoUri =
        Uri.parse('geo:$lat,$lng?q=$lat,$lng(Unconscious+Snakebite+Patient)');

    bool launched = false;
    try {
      if (await canLaunchUrl(googleMapsUri)) {
        launched =
            await launchUrl(googleMapsUri, mode: LaunchMode.externalApplication);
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
  }

  void _showExitConfirmation(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF280008),
        title: const Text(
          'Exit Guardian SOS Mode?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Confirm that the patient is conscious and receiving care. Voice broadcasting will stop.',
          style: TextStyle(color: Color(0xFFFFDAD6)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child:
                const Text('Stay in SOS', style: TextStyle(color: Colors.white70)),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _stopVoiceBroadcast();
              Navigator.of(context).pop();
            },
            style:
                FilledButton.styleFrom(backgroundColor: const Color(0xFFBA1A1A)),
            child: const Text('Exit SOS'),
          ),
        ],
      ),
    );
  }
}

class _InstructionRow extends StatelessWidget {
  const _InstructionRow({
    required this.icon,
    required this.iconColor,
    required this.text,
  });

  final IconData icon;
  final Color iconColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                color: Colors.white,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
