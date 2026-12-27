import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../auth/presentation/auth_page.dart';
import '../../ads/presentation/create_ad_page.dart';
import '../../profile/presentation/profile_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    required this.locale,
    required this.onToggleLocale,
    required this.onToggleTheme,
    super.key,
  });

  final Locale locale;
  final VoidCallback onToggleLocale;
  final VoidCallback onToggleTheme;

  bool get isArabic => locale.languageCode == 'ar';

  void _openAccount(BuildContext context) {
    final signedIn = AppConfig.hasSupabaseConfiguration &&
        Supabase.instance.client.auth.currentUser != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => signedIn
            ? ProfilePage(locale: locale)
            : const AuthPage(),
      ),
    );
  }

  void _openCreateAd(BuildContext context) {
    final signedIn = AppConfig.hasSupabaseConfiguration &&
        Supabase.instance.client.auth.currentUser != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => signedIn
            ? CreateAdPage(locale: locale)
            : const AuthPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = isArabic
        ? ['هواتف', 'إعلام آلي', 'أجهزة كهرومنزلية', 'أثاث', 'سيارات ودراجات', 'قطع غيار', 'ملابس', 'ألعاب', 'كتب', 'رياضة', 'أخرى']
        : ['Téléphones', 'Informatique', 'Électroménager', 'Meubles', 'Véhicules', 'Pièces détachées', 'Vêtements', 'Jeux', 'Livres', 'Sport', 'Autres'];
    const icons = <IconData>[
      Icons.phone_iphone, Icons.laptop_mac, Icons.kitchen_outlined,
      Icons.chair_alt_outlined, Icons.directions_car_outlined,
      Icons.build_outlined, Icons.checkroom_outlined,
      Icons.sports_esports_outlined, Icons.menu_book_outlined,
      Icons.sports_soccer_outlined, Icons.category_outlined,
    ];
    final signedIn = AppConfig.hasSupabaseConfiguration &&
        Supabase.instance.client.auth.currentUser != null;

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('OccasioNet', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: signedIn
                  ? (isArabic ? 'حسابي' : 'Mon compte')
                  : (isArabic ? 'تسجيل الدخول أو إنشاء حساب' : 'Connexion / Inscription'),
              onPressed: () => _openAccount(context),
              icon: Icon(signedIn ? Icons.account_circle_outlined : Icons.person_outline),
            ),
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
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [theme.colorScheme.primary, theme.colorScheme.tertiary],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isArabic ? 'بيع، اشترِ، وأعد الاستخدام' : 'Vendez, achetez, réutilisez',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white, fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isArabic
                                  ? 'كل ما تبحث عنه من الأشياء المستعملة في مكان واحد.'
                                  : 'Tout ce que vous cherchez en occasion, au même endroit.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: Colors.white.withValues(alpha: .9),
                              ),
                            ),
                            const SizedBox(height: 18),
                            TextField(
                              textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: isArabic ? 'ماذا تبحث عنه؟' : 'Que recherchez-vous ?',
                                prefixIcon: const Icon(Icons.search),
                                filled: true,
                                fillColor: Colors.white,
                                hintStyle: TextStyle(color: Colors.grey.shade600),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      Text(
                        isArabic ? 'تصفح حسب الفئة' : 'Explorer les catégories',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 14),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: categories.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3, crossAxisSpacing: 10,
                          mainAxisSpacing: 10, childAspectRatio: 1.05,
                        ),
                        itemBuilder: (context, index) => Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {},
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(icons[index], size: 28, color: theme.colorScheme.primary),
                                  const SizedBox(height: 9),
                                  Text(
                                    categories[index],
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                      Text(
                        isArabic ? 'الإعلانات الحديثة' : 'Annonces récentes',
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Icon(Icons.inventory_2_outlined, color: theme.colorScheme.primary, size: 30),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  isArabic
                                      ? 'ستظهر الإعلانات هنا بعد ربط قاعدة البيانات ونشر أول إعلان.'
                                      : 'Les annonces apparaîtront ici après la connexion à la base de données.',
                                  style: theme.textTheme.bodyMedium,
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
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: 0,
          onDestinationSelected: (index) {
            if (index == 2) _openCreateAd(context);
            if (index == 4) _openAccount(context);
          },
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), label: isArabic ? 'الرئيسية' : 'Accueil'),
            NavigationDestination(icon: const Icon(Icons.favorite_border), label: isArabic ? 'المفضلة' : 'Favoris'),
            NavigationDestination(icon: const Icon(Icons.add_circle_outline), label: isArabic ? 'أضف إعلاناً' : 'Publier'),
            NavigationDestination(icon: const Icon(Icons.chat_bubble_outline), label: isArabic ? 'الرسائل' : 'Messages'),
            NavigationDestination(icon: const Icon(Icons.person_outline), label: isArabic ? 'حسابي' : 'Compte'),
          ],
        ),
      ),
    );
  }
}
