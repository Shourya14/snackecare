import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:snakecare_mobile/src/core/localization/app_localizations.dart'
    show appLocaleProvider;
import 'package:snakecare_mobile/src/core/localization/generated/app_localizations.dart';
import 'package:snakecare_mobile/src/core/localization/locale_provider.dart';

/// Design tokens matching SnakeCare design system
class _L10nTokens {
  static const Color primary = Color(0xFF006038);
  static const Color primaryContainer = Color(0xFF1F7A4D);
  static const Color primaryFixed = Color(0xFF9EF5BE);
  static const Color surface = Color(0xFFF9F9FF);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainer = Color(0xFFE7EEFF);
  static const Color onSurface = Color(0xFF111C2D);
  static const Color onSurfaceVariant = Color(0xFF3F4941);
  static const Color outlineVariant = Color(0xFFBEC9BF);
}

/// Reusable Language Switcher Action Button for AppBars or Toolbars
class LanguageSwitcherButton extends ConsumerWidget {
  const LanguageSwitcherButton({super.key, this.compact = false, this.color});

  final bool compact;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLang = ref.watch(currentLanguageProvider);
    final l10n = AppLocalizations.of(context);

    if (compact) {
      return IconButton(
        icon: const Icon(Icons.translate),
        tooltip: l10n?.changeLanguage ?? 'Change Language',
        color: color ?? _L10nTokens.onSurfaceVariant,
        onPressed: () => showLanguageSelectorModal(context),
      );
    }

    return InkWell(
      onTap: () => showLanguageSelectorModal(context),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _L10nTokens.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _L10nTokens.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(currentLang.flag, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
            Text(
              currentLang.nativeName,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _L10nTokens.primary,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.arrow_drop_down,
              size: 18,
              color: _L10nTokens.primary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Show modal bottom sheet for selecting language
Future<void> showLanguageSelectorModal(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: _L10nTokens.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const _LanguageSelectorSheetContent(),
  );
}

class _LanguageSelectorSheetContent extends ConsumerWidget {
  const _LanguageSelectorSheetContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeLocale = ref.watch(localeProvider);
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: _L10nTokens.outlineVariant,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _L10nTokens.primaryFixed,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.translate,
                    color: _L10nTokens.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n?.selectLanguage ?? 'Select Language',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: _L10nTokens.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n?.choosePreferredLanguage ??
                            'Choose your preferred regional language for audio & text',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: _L10nTokens.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Language grid / list
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                itemCount: kSupportedLanguages.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final lang = kSupportedLanguages[index];
                  final isSelected = lang.code == activeLocale.languageCode;

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () async {
                        await ref
                            .read(localeProvider.notifier)
                            .setLocale(lang.locale);
                        await ref
                            .read(appLocaleProvider.notifier)
                            .setLanguage(lang.code);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? _L10nTokens.primaryFixed.withValues(alpha: 0.35)
                              : _L10nTokens.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? _L10nTokens.primaryContainer
                                : _L10nTokens.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              lang.flag,
                              style: const TextStyle(fontSize: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    lang.nativeName,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? _L10nTokens.primary
                                          : _L10nTokens.onSurface,
                                    ),
                                  ),
                                  Text(
                                    lang.name,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      color: _L10nTokens.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check_circle,
                                color: _L10nTokens.primary,
                                size: 22,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
