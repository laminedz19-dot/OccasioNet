import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/occasionet_app.dart';
import 'core/config/app_config.dart';
import 'features/auth/presentation/password_recovery_page.dart';

StreamSubscription<AuthState>? _authStateSubscription;
bool _passwordRecoveryRouteOpen = false;

void _openPasswordRecovery() {
  if (_passwordRecoveryRouteOpen) return;
  _passwordRecoveryRouteOpen = true;

  void pushRecoveryRoute() {
    final navigator = OccasionetApp.navigatorKey.currentState;
    if (navigator == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => pushRecoveryRoute());
      return;
    }
    navigator
        .push(
          MaterialPageRoute<void>(
            builder: (_) => PasswordRecoveryPage(locale: OccasionetApp.currentLocale),
          ),
        )
        .whenComplete(() => _passwordRecoveryRouteOpen = false);
  }

  WidgetsBinding.instance.addPostFrameCallback((_) => pushRecoveryRoute());
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (AppConfig.hasSupabaseConfiguration) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );

    // Subscribe before runApp so recovery links received during app startup
    // are not missed while the navigator is being created.
    _authStateSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.passwordRecovery) {
          _openPasswordRecovery();
        }
      },
    );
  }

  runApp(const OccasionetApp());
}
