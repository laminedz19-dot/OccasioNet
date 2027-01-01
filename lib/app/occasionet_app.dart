import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/presentation/password_recovery_page.dart';
import '../features/splash/presentation/splash_page.dart';

class OccasionetApp extends StatefulWidget {
  const OccasionetApp({super.key});

  @override
  State<OccasionetApp> createState() => _OccasionetAppState();
}

class _OccasionetAppState extends State<OccasionetApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _authSubscription;
  bool _recoveryRouteOpen = false;
  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale = const Locale('ar');

  @override
  void initState() {
    super.initState();
    if (AppConfig.hasSupabaseConfiguration) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
        (state) {
          if (state.event == AuthChangeEvent.passwordRecovery) {
            _openPasswordRecovery();
          }
        },
      );
    }
  }

  void _openPasswordRecovery() {
    if (_recoveryRouteOpen) return;
    _recoveryRouteOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigatorKey.currentState;
      if (navigator == null) {
        _recoveryRouteOpen = false;
        return;
      }
      navigator
          .push(
            MaterialPageRoute<void>(
              builder: (_) => PasswordRecoveryPage(locale: _locale),
            ),
          )
          .whenComplete(() => _recoveryRouteOpen = false);
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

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
        navigatorKey: _navigatorKey,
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
