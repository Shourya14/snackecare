import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/keyword_mapper.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/presentation/prepare_112_call_sheet.dart';

/// Triage Calculator Screen — offline, on-device snakebite risk assessment.
///
/// Flow:
///   1. User optionally speaks what happened — mic button starts on-device STT.
///   2. Transcript fills the "What happened" field; keywords auto-check chips.
///   3. User reviews/adjusts symptom chips manually.
///   4. Taps "Calculate Local Risk" → [calculateTriageRisk] runs (pure Dart).
///   5. Risk level (LOW / MODERATE / HIGH / CRITICAL) + score + guidance shown.
///   6. Result is written to [triageResultProvider] — globally readable.
class TriageCalculatorScreen extends ConsumerStatefulWidget {
  const TriageCalculatorScreen({
    required this.accessToken,
    super.key,
    this.session,
  });

  final String accessToken;
  final AuthSession? session;

  @override
  ConsumerState<TriageCalculatorScreen> createState() =>
      _TriageCalculatorScreenState();
}

class _TriageCalculatorScreenState
    extends ConsumerState<TriageCalculatorScreen>
    with SingleTickerProviderStateMixin {
  final Set<TriageSymptom> _selected = {};
  bool _calculated = false;

  // ── Animation ─────────────────────────────────────────────────────────────
  late final AnimationController _revealCtrl;
  late final Animation<double> _revealAnimation;

  // ── Voice / STT ───────────────────────────────────────────────────────────
  final SpeechToText _speech = SpeechToText();
  bool _speechAvailable = false;
  bool _listening = false;
  String _transcript = '';
  // Chips auto-detected from the latest transcript (shown with a badge)
  Set<TriageSymptom> _autoDetected = {};
  final TextEditingController _transcriptCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();

    _revealCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _revealAnimation = CurvedAnimation(
      parent: _revealCtrl,
      curve: Curves.easeOutCubic,
    );

    // Pre-populate from any existing global state (re-entry after navigation)
    final existing = ref.read(triageResultProvider);
    if (existing != null) {
      _selected.addAll(existing.symptoms);
      _calculated = true;
      _revealCtrl.value = 1.0;
    }

    _initSpeech();
  }

  Future<void> _initSpeech() async {
    final available = await _speech.initialize(
      onStatus: _onSpeechStatus,
      onError: (err) {
        if (mounted) setState(() => _listening = false);
      },
      // on-device only — do not send audio to cloud
      options: [SpeechToText.androidIntentLookup],
    );
    if (mounted) setState(() => _speechAvailable = available);
  }

  void _onSpeechStatus(String status) {
    // 'done' or 'notListening' means the session ended
    if (status == 'done' || status == 'notListening') {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }

    if (!_speechAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'On-device speech recognition is not available on this device.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _listening = true;
      _transcript = '';
    });

    await _speech.listen(
      onResult: _onSpeechResult,
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 5),
      partialResults: true,
      // Use on-device locale — no cloud call
      localeId: 'en_US',
      listenMode: ListenMode.dictation,
      cancelOnError: true,
    );
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    final newTranscript = result.recognizedWords;
    final detected = parseTranscript(newTranscript); // keyword_mapper.dart

    ref.read(emergencyTranscriptProvider.notifier).update(newTranscript);

    setState(() {
      _transcript = newTranscript;
      _transcriptCtrl.text = newTranscript;
      _transcriptCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: newTranscript.length),
      );
      _autoDetected = detected;
      // Auto-add matched symptoms to the chip set
      for (final s in detected) {
        _selected.add(s);
      }
      // Invalidate result if chips changed after calculation
      if (_calculated) {
        _calculated = false;
        _revealCtrl.reverse();
      }
    });
  }

  @override
  void dispose() {
    _revealCtrl.dispose();
    _transcriptCtrl.dispose();
    _speech.cancel();
    super.dispose();
  }

  // ── Chip logic ─────────────────────────────────────────────────────────────
  void _toggleSymptom(TriageSymptom s) {
    setState(() {
      if (_selected.contains(s)) {
        _selected.remove(s);
        _autoDetected.remove(s);
      } else {
        _selected.add(s);
      }
      if (_calculated) {
        _calculated = false;
        _revealCtrl.reverse();
      }
    });
  }

  void _calculate() {
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one observed symptom first.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    ref.read(triageResultProvider.notifier).calculate(Set.from(_selected));
    setState(() => _calculated = true);
    _revealCtrl.forward(from: 0);
  }

  void _reset() {
    ref.read(triageResultProvider.notifier).reset();
    setState(() {
      _selected.clear();
      _autoDetected.clear();
      _calculated = false;
      _transcript = '';
      _transcriptCtrl.clear();
    });
    _revealCtrl.reverse();
  }

  // ── Color helpers ──────────────────────────────────────────────────────────
  Color _riskColor(TriageRisk r) => switch (r) {
        TriageRisk.low => const Color(0xFF00875A),
        TriageRisk.moderate => const Color(0xFFD48F00),
        TriageRisk.high => const Color(0xFFCF4B00),
        TriageRisk.critical => AppTheme.error,
      };

  Color _riskBgColor(TriageRisk r) => switch (r) {
        TriageRisk.low => const Color(0xFFE6F9F0),
        TriageRisk.moderate => const Color(0xFFFFF8E1),
        TriageRisk.high => const Color(0xFFFFF0E8),
        TriageRisk.critical => const Color(0xFFFFEDED),
      };

  IconData _riskIcon(TriageRisk r) => switch (r) {
        TriageRisk.low => Icons.check_circle_outline,
        TriageRisk.moderate => Icons.warning_amber_rounded,
        TriageRisk.high => Icons.local_fire_department_outlined,
        TriageRisk.critical => Icons.emergency_rounded,
      };

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final result = ref.watch(triageResultProvider);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      const SizedBox(height: 12),

                      // ── Intro banner ──
                      _buildIntroBanner(),

                      // ── Voice Input ──
                      const SizedBox(height: 20),
                      _buildVoiceInputSection(),

                      // ── Symptom chips ──
                      const SizedBox(height: 20),
                      _buildSectionHeader(
                        'Observed Symptoms',
                        Icons.checklist_rounded,
                      ),
                      const SizedBox(height: 10),
                      _buildSymptomChips(),

                      // ── Calculate button ──
                      const SizedBox(height: 20),
                      _buildCalculateButton(),

                      // ── Result panel (animated) ──
                      if (_calculated && result != null) ...[
                        const SizedBox(height: 20),
                        FadeTransition(
                          opacity: _revealAnimation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.08),
                              end: Offset.zero,
                            ).animate(_revealAnimation),
                            child: _buildResultPanel(result),
                          ),
                        ),
                      ],

                      const SizedBox(height: 48),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Top bar ────────────────────────────────────────────────────────────────
  Widget _buildTopBar() => Container(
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
          children: [
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, color: AppTheme.primary, size: 24),
              splashRadius: 22,
            ),
            const SizedBox(width: 4),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Triage Calculator',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    '100% offline • on-device risk assessment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.outline,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
            if (_calculated)
              TextButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text(
                  'Reset',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(foregroundColor: AppTheme.outline),
              ),
          ],
        ),
      );

  // ── Intro banner ──────────────────────────────────────────────────────────
  Widget _buildIntroBanner() => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.tertiaryFixed.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppTheme.tertiaryFixedDim.withValues(alpha: 0.6),
          ),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, color: AppTheme.tertiary, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Speak what happened or select observed symptoms. '
                'The calculator scores them locally and suggests first-aid actions. '
                'This does NOT replace professional medical advice.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: AppTheme.tertiary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );

  // ── Voice input section ────────────────────────────────────────────────────
  Widget _buildVoiceInputSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row with mic status
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: _listening
                      ? AppTheme.error.withValues(alpha: 0.15)
                      : AppTheme.primaryFixed,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _listening ? Icons.mic : Icons.mic_none_outlined,
                  color: _listening ? AppTheme.error : AppTheme.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Describe what happened',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    if (_listening)
                      const Text(
                        'Listening… speak clearly',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: AppTheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else if (!_speechAvailable)
                      const Text(
                        'On-device STT not available — type below',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: AppTheme.outline,
                        ),
                      )
                    else
                      const Text(
                        'Tap mic to speak • keywords auto-detect symptoms',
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

          const SizedBox(height: 10),

          // Text field + mic button
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _transcriptCtrl,
                  maxLines: 4,
                  minLines: 2,
                  onChanged: (text) {
                    // Allow manual edits to also trigger chip detection
                    final detected = parseTranscript(text);
                    ref.read(emergencyTranscriptProvider.notifier).update(text);
                    setState(() {
                      _autoDetected = detected;
                      for (final s in detected) {
                        _selected.add(s);
                      }
                      if (_calculated) {
                        _calculated = false;
                        _revealCtrl.reverse();
                      }
                    });
                  },
                  decoration: InputDecoration(
                    hintText:
                        'e.g. "I was bitten on my leg, can\'t breathe properly, '
                        'arm swelling fast, I didn\'t see the snake"',
                    hintStyle: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: AppTheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: AppTheme.outlineVariant),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: _listening ? AppTheme.error : AppTheme.primary,
                        width: 2,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: _listening
                            ? AppTheme.error.withValues(alpha: 0.6)
                            : AppTheme.outlineVariant,
                        width: _listening ? 2 : 1,
                      ),
                    ),
                    filled: true,
                    fillColor: _listening
                        ? AppTheme.errorContainer.withValues(alpha: 0.08)
                        : AppTheme.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Pulsing mic button
              _buildMicButton(),
            ],
          ),

          // Auto-detected badge
          if (_autoDetected.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildAutoDetectedBadge(),
          ],
        ],
      );

  Widget _buildMicButton() => GestureDetector(
        onTap: _toggleListening,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _listening ? AppTheme.error : AppTheme.primary,
            boxShadow: [
              BoxShadow(
                color: (_listening ? AppTheme.error : AppTheme.primary)
                    .withValues(alpha: _listening ? 0.45 : 0.3),
                blurRadius: _listening ? 20 : 8,
                spreadRadius: _listening ? 4 : 0,
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Pulse ring when listening
              if (_listening)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.8, end: 1.3),
                  duration: const Duration(milliseconds: 700),
                  builder: (ctx, scale, _) => Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppTheme.error.withValues(alpha: 0.35),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                  onEnd: () => setState(() {}), // retrigger for continuous pulse
                ),
              Icon(
                _listening ? Icons.stop_rounded : Icons.mic,
                color: Colors.white,
                size: 26,
              ),
            ],
          ),
        ),
      );

  Widget _buildAutoDetectedBadge() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppTheme.primaryFixed.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.auto_awesome, color: AppTheme.primary, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  const Text(
                    'Auto-detected: ',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  ..._autoDetected.map(
                    (s) => Text(
                      '${s.emoji} ${s.label}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: AppTheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  // ── Section header ─────────────────────────────────────────────────────────
  Widget _buildSectionHeader(String title, IconData icon) => Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTheme.primaryFixed,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppTheme.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurface,
            ),
          ),
          const Spacer(),
          if (_selected.isNotEmpty)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.primaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_selected.length} selected',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      );

  // ── Symptom chips ──────────────────────────────────────────────────────────
  Widget _buildSymptomChips() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: TriageSymptom.values.map(_buildChip).toList(),
      );

  Widget _buildChip(TriageSymptom symptom) {
    final isSelected = _selected.contains(symptom);
    final isAutoDetected = _autoDetected.contains(symptom);
    final isCritical = symptom.weight >= 30;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      child: FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(symptom.emoji, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text(
              symptom.label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? (isCritical ? AppTheme.error : AppTheme.primary)
                    : AppTheme.onSurfaceVariant,
              ),
            ),
            // Auto-detect star badge
            if (isAutoDetected) ...[
              const SizedBox(width: 4),
              const Icon(Icons.auto_awesome, size: 12, color: AppTheme.primary),
            ],
          ],
        ),
        selected: isSelected,
        onSelected: (_) => _toggleSymptom(symptom),
        backgroundColor: AppTheme.surfaceContainerLowest,
        selectedColor: isSelected && isCritical
            ? AppTheme.errorContainer
            : AppTheme.primaryFixed,
        checkmarkColor:
            isCritical && isSelected ? AppTheme.error : AppTheme.primary,
        side: BorderSide(
          color: isSelected
              ? (isCritical ? AppTheme.error : AppTheme.primary)
              : isAutoDetected
                  ? AppTheme.primary.withValues(alpha: 0.5)
                  : AppTheme.outlineVariant.withValues(alpha: 0.7),
          width: isSelected ? 1.5 : 1.0,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        showCheckmark: true,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
    );
  }

  // ── Calculate button ───────────────────────────────────────────────────────
  Widget _buildCalculateButton() => FilledButton.icon(
        onPressed: _calculate,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.primary,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(Icons.calculate_outlined, size: 22),
        label: const Text(
          'Calculate Local Risk',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      );

  // ── Result panel ───────────────────────────────────────────────────────────
  Widget _buildResultPanel(TriageResult result) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildRiskBadge(result),
          const SizedBox(height: 16),
          _buildPrepare112CallBanner(result),
          const SizedBox(height: 16),
          _buildGuidanceCard(
            title: "DO's — Immediate Actions",
            icon: Icons.check_circle_outline,
            iconColor: const Color(0xFF00875A),
            bgColor: const Color(0xFFE6F9F0),
            items: result.dos,
          ),
          const SizedBox(height: 12),
          _buildGuidanceCard(
            title: "DON'Ts — Avoid These",
            icon: Icons.cancel_outlined,
            iconColor: AppTheme.error,
            bgColor: AppTheme.errorContainer.withValues(alpha: 0.3),
            items: result.donts,
          ),
          const SizedBox(height: 12),
          _buildScoreBreakdown(result),
        ],
      );

  Widget _buildPrepare112CallBanner(TriageResult result) {
    final color = _riskColor(result.risk);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorContainer.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.phone_in_talk_rounded,
                  color: AppTheme.error,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ready to Call 112?',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Read-aloud TTS summary & large on-screen script ready',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => showPrepare112CallSheet(context),
            icon: const Icon(Icons.record_voice_over_rounded, size: 20, color: Colors.white),
            label: const Text(
              'Prepare for 112 Call',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.error,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiskBadge(TriageResult result) {
    final color = _riskColor(result.risk);
    final bg = _riskBgColor(result.risk);
    final icon = _riskIcon(result.risk);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RISK LEVEL',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color.withValues(alpha: 0.7),
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    result.risk.label,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: color,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Score',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: color.withValues(alpha: 0.7),
                    ),
                  ),
                  Text(
                    '${result.score}',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    'pts',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: color.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              result.risk.description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildRiskProgressBar(result),
        ],
      ),
    );
  }

  Widget _buildRiskProgressBar(TriageResult result) {
    final double maxDisplay = 100.0;
    final double fill = (result.score / maxDisplay).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('LOW',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 9,
                  color: _riskColor(TriageRisk.low),
                  fontWeight: FontWeight.w600,
                )),
            Text('MODERATE',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 9,
                  color: _riskColor(TriageRisk.moderate),
                  fontWeight: FontWeight.w600,
                )),
            Text('HIGH',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 9,
                  color: _riskColor(TriageRisk.high),
                  fontWeight: FontWeight.w600,
                )),
            Text('CRITICAL',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 9,
                  color: _riskColor(TriageRisk.critical),
                  fontWeight: FontWeight.w600,
                )),
          ],
        ),
        const SizedBox(height: 4),
        Stack(
          children: [
            Container(
              height: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                gradient: LinearGradient(
                  colors: [
                    _riskColor(TriageRisk.low),
                    _riskColor(TriageRisk.moderate),
                    _riskColor(TriageRisk.high),
                    _riskColor(TriageRisk.critical),
                  ],
                ),
              ),
            ),
            Positioned(
              left: null,
              child: Transform.translate(
                offset: Offset(
                  (MediaQuery.of(context).size.width.clamp(0, 480) - 32 - 64) *
                          fill -
                      6,
                  -2,
                ),
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _riskColor(result.risk),
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: _riskColor(result.risk).withValues(alpha: 0.4),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGuidanceCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required List<String> items,
  }) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: iconColor.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor, size: 18),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: iconColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...items.map(
              (step) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  step,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: AppTheme.onSurface,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildScoreBreakdown(TriageResult result) => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text(
          'Score breakdown',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
        leading: const Icon(
          Icons.bar_chart_rounded,
          color: AppTheme.outline,
          size: 20,
        ),
        iconColor: AppTheme.outline,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      flex: 3,
                      child: Text(
                        'Symptom',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.outline,
                        ),
                      ),
                    ),
                    const Text(
                      'Weight',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.outline,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 12),
                ...TriageSymptom.values.map((s) {
                  final active = result.symptoms.contains(s);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${s.emoji} ${s.label}',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: active
                                  ? AppTheme.onSurface
                                  : AppTheme.outline.withValues(alpha: 0.5),
                              fontWeight: active
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        Text(
                          active
                              ? '+${s.weight}'
                              : s.weight.toString(),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? _riskColor(result.risk)
                                : AppTheme.outline.withValues(alpha: 0.35),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total score',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    Text(
                      '${result.score} pts',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _riskColor(result.risk),
                      ),
                    ),
                  ],
                ),
                if (result.symptoms
                        .where({
                          TriageSymptom.unconsciousness,
                          TriageSymptom.difficultyBreathing,
                          TriageSymptom.droopingEyelids,
                        }.contains)
                        .length >=
                    2) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.errorContainer.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.bolt, color: AppTheme.error, size: 14),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Neural override: ≥2 neurotoxic symptoms → forced CRITICAL',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              color: AppTheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Calculated at ${_formatTime(result.calculatedAt)}',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10,
              color: AppTheme.outline,
            ),
          ),
          const SizedBox(height: 8),
        ],
      );

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
