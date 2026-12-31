import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../welcome/presentation/welcome_page.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({
    required this.locale,
    required this.onToggleLocale,
    required this.onToggleTheme,
    super.key,
  });

  final Locale locale;
  final VoidCallback onToggleLocale;
  final VoidCallback onToggleTheme;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), _openWelcome);
  }

  void _openWelcome() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => WelcomePage(
          locale: widget.locale,
          onToggleLocale: widget.onToggleLocale,
          onToggleTheme: widget.onToggleTheme,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF063B9A),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Image.asset(
                    'assets/images/occasionet_logo.jpg',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.storefront_rounded,
                      color: Colors.white,
                      size: 120,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'برمجة راهم محمد لمين',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '2026@2027',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
