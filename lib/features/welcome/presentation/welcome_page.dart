import 'package:material_ui/material_ui.dart';

import '../../auth/presentation/auth_page.dart';
import '../../home/presentation/home_page.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({
    required this.locale,
    required this.onToggleLocale,
    required this.onToggleTheme,
    super.key,
  });

  final Locale locale;
  final VoidCallback onToggleLocale;
  final VoidCallback onToggleTheme;

  bool get isArabic => locale.languageCode == 'ar';

  void _openHome(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => HomePage(
          locale: locale,
          onToggleLocale: onToggleLocale,
          onToggleTheme: onToggleTheme,
        ),
      ),
    );
  }

  void _openAuth(BuildContext context, {required bool signUp}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AuthPage(
          initialSignUp: signUp,
          onAuthenticated: () {
            Navigator.of(context).pop();
            _openHome(context);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('OccasioNet', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: isArabic ? 'تغيير اللغة' : 'Changer la langue',
              onPressed: onToggleLocale,
              icon: const Icon(Icons.translate),
            ),
            IconButton(
              tooltip: isArabic ? 'تغيير المظهر' : 'Changer le thème',
              onPressed: onToggleTheme,
              icon: const Icon(Icons.contrast_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [theme.colorScheme.primary, theme.colorScheme.tertiary],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.storefront_rounded, color: Colors.white, size: 66),
                          const SizedBox(height: 18),
                          Text(
                            isArabic ? 'مرحباً بك في OccasioNet' : 'Bienvenue sur OccasioNet',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            isArabic
                                ? 'سوقك لبيع وشراء الأشياء المستعملة بالقرب منك.'
                                : 'Votre marché pour acheter et vendre près de chez vous.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: Colors.white.withValues(alpha: .94),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      onPressed: () => _openAuth(context, signUp: true),
                      icon: const Icon(Icons.person_add_alt_1),
                      label: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        child: Text(isArabic ? 'إنشاء حساب جديد' : 'Créer un compte'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => _openAuth(context, signUp: false),
                      icon: const Icon(Icons.login),
                      label: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        child: Text(isArabic ? 'تسجيل الدخول' : 'Se connecter'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () => _openHome(context),
                      icon: const Icon(Icons.explore_outlined),
                      label: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          isArabic ? 'تصفح دون تسجيل' : 'Explorer sans inscription',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isArabic
                          ? 'يمكنك تصفح الإعلانات دون حساب. يلزم تسجيل الدخول لإضافة إعلان أو استعمال المفضلة والرسائل.'
                          : 'Consultez les annonces sans compte. Connectez-vous pour publier, enregistrer des favoris ou envoyer des messages.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
