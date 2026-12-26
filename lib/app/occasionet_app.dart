import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/theme/app_theme.dart';
import '../features/home/presentation/home_page.dart';

class OccasionetApp extends StatefulWidget {
  const OccasionetApp({super.key});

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
      });

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'OccasioNet',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: _themeMode,
        locale: _locale,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar'), Locale('fr')],
        home: HomePage(
          locale: _locale,
          onToggleLocale: _toggleLocale,
          onToggleTheme: _toggleTheme,
        ),
      );
}
