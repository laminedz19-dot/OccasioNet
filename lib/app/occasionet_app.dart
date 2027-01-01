import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/splash/presentation/splash_page.dart';

class OccasionetApp extends StatefulWidget {
  const OccasionetApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static Locale currentLocale = const Locale('ar');

  @override
  State<OccasionetApp> createState() => _OccasionetAppState();
}

class _OccasionetAppState extends State<OccasionetApp> {
  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale = const Locale('ar');

  void _toggleTheme() => setState(() {
        _themeMode = _themeMode == ThemeMode.dark
            ? ThemeMode.light
            : ThemeMode.dark;
      });

  void _toggleLocale() => setState(() {
        _locale = _locale.languageCode == 'ar'
            ? const Locale('fr')
            : const Locale('ar');
        OccasionetApp.currentLocale = _locale;
      });

  @override
  Widget build(BuildContext context) => MaterialApp(
        navigatorKey: OccasionetApp.navigatorKey,
        title: 'OccasioNet',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: _themeMode,
        locale: _locale,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar'), Locale('fr')],
        home: SplashPage(
          locale: _locale,
          onToggleLocale: _toggleLocale,
          onToggleTheme: _toggleTheme,
        ),
      );
}
