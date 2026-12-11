import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:snakecare_mobile/src/core/theme/app_theme.dart';
import 'package:snakecare_mobile/src/features/auth/domain/auth_session.dart';
import 'package:snakecare_mobile/src/features/first_aid/domain/flashcard_models.dart';

/// First Aid Flashcards Screen.
///
/// Implements Stitch `ui/Firstaid FlashCard`:
///   - Top App Bar with back navigation, title, Kid Mode badge, and Read Aloud TTS action.
///   - Dr. Snek Friendly Reassurance Mascot Header.
///   - Step Counter & Segmented Progress Bar.
///   - Card 1: Interactive 4-4-4 Heart Calmer Breathing Exercise (Breathe In 4s, Hold 4s, Breathe Out 4s) with expanding/contracting animation and countdown timer.
///   - Cards 2+: Bundled image flashcards loaded in order from `flash card` / `assets/flash_cards`.
///   - Swipe navigation (horizontal `PageView`) moving sequentially through all cards.
///   - Emergency Call 112 trigger and navigation controls.
class FirstAidFlashcardsScreen extends ConsumerStatefulWidget {
  const FirstAidFlashcardsScreen({
    required this.accessToken,
    super.key,
    this.session,
    this.cards,
  });

  final String accessToken;
  final AuthSession? session;
  final List<FlashCardItem>? cards;

  @override
  ConsumerState<FirstAidFlashcardsScreen> createState() =>
      _FirstAidFlashcardsScreenState();
}

class _FirstAidFlashcardsScreenState
    extends ConsumerState<FirstAidFlashcardsScreen>
    with TickerProviderStateMixin {
  late final List<FlashCardItem> _flashCards;
  late final PageController _pageController;
  int _currentIndex = 0;

  // Breathing Exercise State
  late AnimationController _breathingAnimationController;
  Timer? _breathingTimer;
  BreathingPhase _currentPhase = BreathingPhase.breatheIn;
  int _secondsRemaining = 4;
  bool _isBreathingPaused = false;

  // Read Aloud TTS State
  final FlutterTts _flutterTts = FlutterTts();
  bool _isPlayingAudio = false;

  @override
  void initState() {
    super.initState();
    _flashCards = widget.cards ?? kDefaultFlashCardSequence;
    _pageController = PageController();

    // Breathing Animation Controller: 4 seconds for full expand/contract
    _breathingAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    _initBreathingCycle();
    _initTts();
  }

  void _initBreathingCycle() {
    _currentPhase = BreathingPhase.breatheIn;
    _secondsRemaining = 4;
    _breathingAnimationController.forward(from: 0.0);

    _breathingTimer?.cancel();
    _breathingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _isBreathingPaused) return;

      setState(() {
        if (_secondsRemaining > 1) {
          _secondsRemaining--;
        } else {
          // Transition to next breathing phase
          switch (_currentPhase) {
            case BreathingPhase.breatheIn:
              _currentPhase = BreathingPhase.hold;
              _secondsRemaining = 4;
              // Hold steady at full expansion
              _breathingAnimationController.value = 1.0;
              break;
            case BreathingPhase.hold:
              _currentPhase = BreathingPhase.breatheOut;
              _secondsRemaining = 4;
              _breathingAnimationController.reverse(from: 1.0);
              break;
            case BreathingPhase.breatheOut:
              _currentPhase = BreathingPhase.breatheIn;
              _secondsRemaining = 4;
              _breathingAnimationController.forward(from: 0.0);
              break;
          }
        }
      });
    });
  }

  void _toggleBreathingPause() {
    setState(() {
      _isBreathingPaused = !_isBreathingPaused;
      if (_isBreathingPaused) {
        _breathingAnimationController.stop();
      } else {
        if (_currentPhase == BreathingPhase.breatheIn) {
          _breathingAnimationController.forward();
        } else if (_currentPhase == BreathingPhase.breatheOut) {
          _breathingAnimationController.reverse();
        }
      }
    });
  }

  void _initTts() {
    _flutterTts.setStartHandler(() {
      if (mounted) setState(() => _isPlayingAudio = true);
    });
    _flutterTts.setCompletionHandler(() {
      if (mounted) setState(() => _isPlayingAudio = false);
    });
    _flutterTts.setCancelHandler(() {
      if (mounted) setState(() => _isPlayingAudio = false);
    });
  }

  Future<void> _readAloudCurrentCard() async {
    if (_isPlayingAudio) {
      await _flutterTts.stop();
      setState(() => _isPlayingAudio = false);
      return;
    }

    final card = _flashCards[_currentIndex];
    String speechText = '${card.title}. ${card.subtitle}';
    if (card is ImageFlashCardItem && card.keyTakeaway != null) {
      speechText += '. Remember: ${card.keyTakeaway}';
    }

    try {
      await _flutterTts.speak(speechText);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Audio synthesis unavailable on this platform.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
    if (_isPlayingAudio) {
      _flutterTts.stop();
    }
  }

  void _goToPreviousCard() {
    if (_currentIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _goToNextCard() {
    if (_currentIndex < _flashCards.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _callEmergency() async {
    final uri = Uri.parse('tel:112');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  void dispose() {
    _breathingTimer?.cancel();
    _breathingAnimationController.dispose();
    _pageController.dispose();
    _flutterTts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F6F3),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Stack(
              children: [
                Column(
                  children: [
                    _buildTopBar(),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 130),
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Dr. Snek Friendly Reassurance Banner
                            _buildMascotHeader(),
                            const SizedBox(height: 12),

                            // 2. Segmented Progress Dots & Counter
                            _buildProgressSection(),
                            const SizedBox(height: 12),

                            // 3. Swipeable Flashcards Deck (PageView)
                            _buildFlashcardDeck(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                // Fixed Bottom Navigation & Emergency Bar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildBottomActionBar(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Top App Bar
  // ---------------------------------------------------------------------------
  Widget _buildTopBar() {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.95),
        border: Border(
          bottom: BorderSide(
            color: AppTheme.outlineVariant.withValues(alpha: 0.4),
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
                  icon: const Icon(Icons.arrow_back, color: AppTheme.primary),
                  onPressed: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                  },
                  tooltip: 'Go Back',
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'First Aid Flash Cards',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.onSurface,
                              ),
                            ),
                          ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryFixed,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'Kid Mode',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.onPrimaryFixed,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Swipe cards in sequence',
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

          // Read Aloud / TTS Button
          FilledButton.tonalIcon(
            onPressed: _readAloudCurrentCard,
            icon: Icon(
              _isPlayingAudio ? Icons.volume_off : Icons.volume_up,
              size: 16,
              color: AppTheme.primary,
            ),
            label: Text(
              _isPlayingAudio ? 'Stop' : 'Read',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryContainer.withValues(alpha: 0.12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Mascot Header
  // ---------------------------------------------------------------------------
  Widget _buildMascotHeader() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFECFDF5), // Emerald 50
            const Color(0xFFF0FDFA), // Teal 50
            AppTheme.surfaceContainerLow,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.primaryContainer.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // 3D Mascot Avatar Badge
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 6,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(
                  Icons.sentiment_very_satisfied,
                  size: 38,
                  color: AppTheme.primary,
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.9),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Dr. Snek',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Speech & Reassurance Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.verified,
                      size: 14,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'WHO Emergency Protocol',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  '"Stay calm, little explorer! We\'re here to help you."',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurface,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'Follow ${_flashCards.length} quick flashcards. You are safe!',
                  style: const TextStyle(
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
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Progress Section & Counter
  // ---------------------------------------------------------------------------
  Widget _buildProgressSection() {
    final total = _flashCards.length;
    final currentNumber = _currentIndex + 1;
    final currentCard = _flashCards[_currentIndex];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 6,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Step $currentNumber of $total: ${currentCard.title}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_currentIndex == total - 1)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryFixed,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    '✓ Complete',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.onPrimaryFixed,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Segmented Progress Bars
          Row(
            children: List.generate(total, (i) {
              final isPassed = i < _currentIndex;
              final isCurrent = i == _currentIndex;

              return Expanded(
                child: InkWell(
                  onTap: () {
                    _pageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    );
                  },
                  child: Container(
                    height: 6,
                    margin: EdgeInsets.only(right: i == total - 1 ? 0 : 4),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? AppTheme.primary
                          : isPassed
                              ? AppTheme.primaryContainer.withValues(alpha: 0.6)
                              : AppTheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Swipeable Flashcards Deck
  // ---------------------------------------------------------------------------
  Widget _buildFlashcardDeck() {
    return SizedBox(
      height: 480,
      child: PageView.builder(
        controller: _pageController,
        onPageChanged: _onPageChanged,
        itemCount: _flashCards.length,
        itemBuilder: (context, index) {
          final card = _flashCards[index];
          if (card is BreathingFlashCardItem) {
            return _buildBreathingCard(card);
          } else if (card is ImageFlashCardItem) {
            return _buildImageCard(card);
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Card 1: Interactive 4-4-4 Breathing Exercise Card
  // ---------------------------------------------------------------------------
  Widget _buildBreathingCard(BreathingFlashCardItem card) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppTheme.primaryContainer.withValues(alpha: 0.35),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF006038).withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Card Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: AppTheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          '1',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CARD 1 / ${_flashCards.length}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        card.title,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Icon(
                Icons.self_improvement,
                color: AppTheme.primary,
                size: 28,
              ),
            ],
          ),
          const SizedBox(height: 8),

          Text(
            card.subtitle,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              color: AppTheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),

          // Interactive Animated Breathing Widget Box
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFECFDF5),
                    Color(0xFFF0FDFA),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppTheme.primaryContainer.withValues(alpha: 0.2),
                ),
              ),
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  // Widget Label
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.air, size: 16, color: AppTheme.primary),
                      const SizedBox(width: 4),
                      Text(
                        'HEART CALMER: 4-4-4 RHYTHM',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Animated Expanding / Contracting Circle
                  AnimatedBuilder(
                    animation: _breathingAnimationController,
                    builder: (context, child) {
                      // Scale between 0.85 and 1.2
                      final scale = 0.85 + (_breathingAnimationController.value * 0.35);

                      return SizedBox(
                        width: 140,
                        height: 140,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Outer Pulsing Ring
                            Transform.scale(
                              scale: scale,
                              child: Container(
                                width: 130,
                                height: 130,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppTheme.primary.withValues(
                                    alpha: 0.12 +
                                        (_breathingAnimationController.value *
                                            0.15),
                                  ),
                                  border: Border.all(
                                    color: AppTheme.primary.withValues(alpha: 0.4),
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),

                            // Inner Core Circle with Timer & Phase
                            Container(
                              width: 90,
                              height: 90,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _currentPhase == BreathingPhase.hold
                                    ? const Color(0xFF0284C7)
                                    : AppTheme.primary,
                                boxShadow: [
                                  BoxShadow(
                                    color: (_currentPhase == BreathingPhase.hold
                                            ? const Color(0xFF0284C7)
                                            : AppTheme.primary)
                                        .withValues(alpha: 0.35),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    _currentPhase.label,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    '${_secondsRemaining}s',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),

                  // Phase Instruction Text
                  Text(
                    _currentPhase.instruction,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Pause / Resume Control
                  InkWell(
                    onTap: _toggleBreathingPause,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryContainer.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isBreathingPaused
                                ? Icons.play_arrow
                                : Icons.pause,
                            size: 14,
                            color: AppTheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _isBreathingPaused
                                ? 'Resume Rhythm'
                                : 'Pause Rhythm',
                            style: const TextStyle(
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
                ],
              ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Clinical Rule Reminder Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle, color: AppTheme.primary, size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Rule: Keep lying down flat. Do not let victim walk or run.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF065F46),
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

  // ---------------------------------------------------------------------------
  // Cards 2–7: Bundled Image Flashcards
  // ---------------------------------------------------------------------------
  Widget _buildImageCard(ImageFlashCardItem card) {
    final isWarning = card.isWarning;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isWarning
              ? const Color(0xFFF87171) // Red 400
              : AppTheme.primaryContainer.withValues(alpha: 0.35),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isWarning ? AppTheme.secondary : AppTheme.primary)
                .withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Card Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isWarning ? AppTheme.secondary : AppTheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${card.stepNumber}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isWarning
                            ? 'CRITICAL WARNING ${card.stepNumber} / ${_flashCards.length}'
                            : 'CARD ${card.stepNumber} / ${_flashCards.length}',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: isWarning ? AppTheme.secondary : AppTheme.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      SizedBox(
                        width: 240,
                        child: Text(
                          card.title,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: isWarning ? AppTheme.secondary : AppTheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Icon(
                isWarning ? Icons.dangerous : Icons.medical_services,
                color: isWarning ? AppTheme.secondary : AppTheme.primary,
                size: 26,
              ),
            ],
          ),
          const SizedBox(height: 8),

          Text(
            card.subtitle,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              color: isWarning ? const Color(0xFF7F1D1D) : AppTheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),

          // Medical Illustration Image Viewport
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                color: isWarning ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                child: Image.asset(
                  card.assetPath,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isWarning ? Icons.warning_amber : Icons.image_outlined,
                            size: 48,
                            color: isWarning ? AppTheme.secondary : AppTheme.outline,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Visual Card #${card.stepNumber}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.outline,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Key Takeaway / Safety Banner
          if (card.keyTakeaway != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isWarning
                    ? const Color(0xFFFEE2E2)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isWarning
                      ? const Color(0xFFFCA5A5)
                      : const Color(0xFFA7F3D0),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isWarning ? Icons.error_outline : Icons.check_circle,
                    color: isWarning ? AppTheme.secondary : AppTheme.primary,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      card.keyTakeaway!,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isWarning
                            ? const Color(0xFF991B1B)
                            : const Color(0xFF065F46),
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

  // ---------------------------------------------------------------------------
  // 5. Fixed Bottom Navigation & Emergency Call Action
  // ---------------------------------------------------------------------------
  Widget _buildBottomActionBar() {
    final isFirst = _currentIndex == 0;
    final isLast = _currentIndex == _flashCards.length - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: AppTheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Previous / Next Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isFirst ? null : _goToPreviousCard,
                  icon: const Icon(Icons.chevron_left, size: 20),
                  label: const Text('Previous'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primary,
                    side: BorderSide(
                      color: isFirst
                          ? AppTheme.outlineVariant
                          : AppTheme.primary,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: isLast ? _callEmergency : _goToNextCard,
                  icon: Icon(
                    isLast ? Icons.call : Icons.chevron_right,
                    size: 20,
                  ),
                  label: Text(
                    isLast ? 'Done • Call EMS 112' : 'Next Card',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isLast
                        ? AppTheme.secondary
                        : AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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
}
