import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:snakecare_mobile/src/core/localization/app_localizations.dart';
import 'package:snakecare_mobile/src/core/localization/generated/app_localizations.dart'
    as gen_l10n;
import 'package:snakecare_mobile/src/core/localization/locale_provider.dart';
import 'package:snakecare_mobile/src/core/routing/app_router.dart';
import 'package:snakecare_mobile/src/core/theme/app_theme.dart';

class SnakeCareApp extends ConsumerWidget {
  const SnakeCareApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arbLocale = ref.watch(localeProvider);
    final legacyLocale = ref.watch(appLocaleProvider);
    final effectiveLocale =
        arbLocale.languageCode != 'en' ? arbLocale : legacyLocale;

    return MaterialApp.router(
      title: 'SnakeCare AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,
      locale: effectiveLocale,
      supportedLocales: gen_l10n.AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        gen_l10n.AppLocalizations.delegate,
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Stack(
        children: [
          child ?? const SizedBox.shrink(),
          const Positioned(
            right: 14,
            bottom: 14,
            child: SafeArea(child: GlobalLanguageButton()),
          ),
        ],
      ),
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
