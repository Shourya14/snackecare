import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/data/triage_state.dart';
import 'package:snakecare_mobile/src/features/snakebite_emergency/domain/triage_engine.dart';

/// Modal bottom sheet that prepares and displays the emergency 112 caller script
/// and reads it aloud via on-device [FlutterTts].
///
/// Can be invoked from any Emergency SOS flow via:
/// ```dart
/// showPrepare112CallSheet(context);
/// ```
Future<void> showPrepare112CallSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const Prepare112CallSheet(),
  );
}

class Prepare112CallSheet extends ConsumerStatefulWidget {
  const Prepare112CallSheet({super.key});

  @override
  ConsumerState<Prepare112CallSheet> createState() => _Prepare112CallSheetState();
}

class _Prepare112CallSheetState extends ConsumerState<Prepare112CallSheet> {
  final FlutterTts _tts = FlutterTts();
  bool _isPlaying = false;
  bool _ttsInitialized = false;
  bool _isSlowSpeech = false;

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setSpeechRate(0.46);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);

      _tts.setStartHandler(() {
        if (mounted) setState(() => _isPlaying = true);
      });

      _tts.setCompletionHandler(() {
        if (mounted) setState(() => _isPlaying = false);
      });

      _tts.setCancelHandler(() {
        if (mounted) setState(() => _isPlaying = false);
      });

      _tts.setErrorHandler((msg) {
        if (mounted) setState(() => _isPlaying = false);
      });

      setState(() => _ttsInitialized = true);
    } catch (_) {
      // Fallback if platform does not support speech synthesis
    }
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _toggleTts(String script) async {
    if (_isPlaying) {
      await _tts.stop();
      if (mounted) setState(() => _isPlaying = false);
    } else {
      try {
        await _tts.setSpeechRate(_isSlowSpeech ? 0.36 : 0.46);
        await _tts.speak(script);
        if (mounted) setState(() => _isPlaying = true);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Audio speech synthesis is not available on this device.'),
              backgroundColor: AppTheme.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _dial112() async {
    final uri = Uri(scheme: 'tel', path: '112');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.error,
            content: Text('Could not open phone dialer for 112.'),
          ),
        );
      }
    }
  }

  void _copyToClipboard(Emergency112Summary summary) {
    final fullText = StringBuffer();
    fullText.writeln('=== SNAKECARE 112 EMERGENCY SUMMARY ===');
    fullText.writeln('URGENCY: ${summary.urgencyText}');
    fullText.writeln('LOCATION: ${summary.locationText}');
    fullText.writeln('SYMPTOMS: ${summary.symptomsText}');
    if (summary.callerNotes.isNotEmpty) {
      fullText.writeln('CALLER NOTES: ${summary.callerNotes}');
    }
    fullText.writeln('REQUEST: ${summary.actionNeeded}');
    fullText.writeln('=======================================');

    Clipboard.setData(ClipboardData(text: fullText.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Emergency summary copied to clipboard'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(emergency112SummaryProvider);
    final triage = ref.watch(triageResultProvider);
    final risk = triage?.risk;

    final Color riskColor;
    final Color riskBg;
    switch (risk) {
      case TriageRisk.critical:
        riskColor = AppTheme.error;
        riskBg = AppTheme.errorContainer.withValues(alpha: 0.2);
        break;
      case TriageRisk.high:
        riskColor = const Color(0xFFD97706);
        riskBg = const Color(0xFFFEF3C7);
        break;
      case TriageRisk.moderate:
        riskColor = const Color(0xFFB45309);
        riskBg = const Color(0xFFFFFBEB);
        break;
      case TriageRisk.low:
      default:
        riskColor = AppTheme.primaryContainer;
        riskBg = AppTheme.primaryContainer.withValues(alpha: 0.1);
        break;
    }

    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              decoration: BoxDecoration(
                color: AppTheme.outlineVariant.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.errorContainer.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.phone_in_talk_rounded,
                    color: AppTheme.error,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Prepare for 112 Call',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.onSurface,
                        ),
                      ),
                      Text(
                        'Read aloud or read to dispatcher during 112 call',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppTheme.onSurfaceVariant),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Scrollable Content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // TTS Audio Playback Bar
                  _buildTtsPlayerCard(summary.spokenScript),

                  const SizedBox(height: 16),

                  // Header alert banner
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.secondaryContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.secondary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.record_voice_over_outlined,
                          size: 20,
                          color: AppTheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Read the highlighted lines to the 112 operator. Spoken playback comes from this phone speaker; it is not connected to the call audio. If the patient is unresponsive, call 112 now and do not wait for this script.',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.onSecondaryContainer,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Script Card 1: Urgency & Risk Level
                  _buildScriptCard(
                    title: '1. TRIAGE URGENCY & SEVERITY',
                    icon: Icons.warning_amber_rounded,
                    iconColor: riskColor,
                    bgColor: riskBg,
                    content: summary.urgencyText,
                    badge: risk != null ? risk.label : 'PENDING',
                    badgeColor: riskColor,
                  ),

                  const SizedBox(height: 14),

                  // Script Card 2: GPS Location
                  _buildScriptCard(
                    title: '2. VICTIM LOCATION (COORDINATES)',
                    icon: Icons.my_location_rounded,
                    iconColor: AppTheme.primaryContainer,
                    bgColor: AppTheme.primaryContainer.withValues(alpha: 0.08),
                    content: summary.locationText,
                    trailingAction: IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      tooltip: 'Copy location',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: summary.locationText));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Coordinates copied to clipboard'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Script Card 3: Observed Symptoms
                  _buildScriptCard(
                    title: '3. OBSERVED SYMPTOMS',
                    icon: Icons.health_and_safety_outlined,
                    iconColor: const Color(0xFF0284C7),
                    bgColor: const Color(0xFFF0F9FF),
                    content: summary.symptomsText,
                  ),

                  if (summary.callerNotes.isNotEmpty &&
                      summary.callerNotes != 'No additional voice transcript recorded.') ...[
                    const SizedBox(height: 14),
                    // Script Card 4: Voice Transcript / Caller Notes
                    _buildScriptCard(
                      title: '4. CALLER VOICE NOTES',
                      icon: Icons.mic_none_rounded,
                      iconColor: const Color(0xFF7C3AED),
                      bgColor: const Color(0xFFF5F3FF),
                      content: summary.callerNotes,
                    ),
                  ],

                  const SizedBox(height: 14),

                  // Script Card 5: Immediate Request
                  _buildScriptCard(
                    title: '5. IMMEDIATE DISPATCH REQUEST',
                    icon: Icons.local_hospital_outlined,
                    iconColor: AppTheme.error,
                    bgColor: AppTheme.errorContainer.withValues(alpha: 0.15),
                    content: summary.actionNeeded,
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Bottom Action Bar (Call 112 + Copy)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLowest,
              border: Border(
                top: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.3)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  // Copy full text button
                  OutlinedButton.icon(
                    onPressed: () => _copyToClipboard(summary),
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('Copy Script'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      side: BorderSide(color: AppTheme.outlineVariant),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  // Urgent Call 112 button (kept intact alongside)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _dial112,
                      icon: const Icon(Icons.phone_rounded, color: Colors.white, size: 20),
                      label: const Text(
                        'Call 112 Now',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.error,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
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

  Widget _buildTtsPlayerCard(String script) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isPlaying
              ? AppTheme.primaryContainer.withValues(alpha: 0.6)
              : AppTheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Play/Pause Action Button
              Material(
                color: _isPlaying ? AppTheme.error : AppTheme.primaryContainer,
                shape: const CircleBorder(),
                elevation: 2,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _toggleTts(script),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      _isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isPlaying ? 'Reading Aloud via TTS...' : 'Read Aloud Summary',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isPlaying
                          ? 'Audio is playing. Tap stop to pause.'
                          : 'Listen to the synthesized summary before dialing.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              // Slow speed toggle
              TextButton(
                onPressed: () {
                  setState(() => _isSlowSpeech = !_isSlowSpeech);
                  if (_isPlaying) {
                    _toggleTts(script);
                  }
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _isSlowSpeech ? 'Slow Speed' : 'Normal Speed',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _isSlowSpeech ? AppTheme.primaryContainer : AppTheme.outline,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScriptCard({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String content,
    String? badge,
    Color? badgeColor,
    Widget? trailingAction,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: iconColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: iconColor,
                  ),
                ),
              ),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: (badgeColor ?? iconColor).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: (badgeColor ?? iconColor).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: badgeColor ?? iconColor,
                    ),
                  ),
                ),
              if (trailingAction != null) trailingAction,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: AppTheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
