import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/favorites_repository.dart';
import '../../ads/presentation/ad_details_page.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  late Future<List<Map<String, dynamic>>> _favorites;

  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _favorites = FavoritesRepository(Supabase.instance.client).getFavorites();
  }

  Future<void> _refresh() async {
    setState(_reload);
    try {
      await _favorites;
    } catch (_) {
      // The FutureBuilder displays the localized error state.
    }
  }

  Future<void> _remove(String listingId) async {
    try {
      await FavoritesRepository(Supabase.instance.client)
          .removeFavorite(listingId);
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isArabic
              ? 'تمت إزالة الإعلان من المفضلة.'
              : 'Annonce retirée des favoris.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isArabic
              ? 'تعذرت إزالة الإعلان. حاول مجدداً.'
              : 'Impossible de retirer cette annonce. Réessayez.'),
        ),
      );
    }
  }

  Widget _card(Map<String, dynamic> favorite) {
    final ad = Map<String, dynamic>.from(favorite['listings'] as Map);
    final theme = Theme.of(context);
    final rawImages = ad['image_urls'];
    final imageUrl = rawImages is List && rawImages.isNotEmpty
        ? rawImages.first?.toString()
        : null;
    final priceValue =
        (ad['price_dzd'] as num?) ?? (ad['price'] as num?) ?? 0;
    final price = priceValue.toStringAsFixed(0);
    final category = ad['categories'];
    final categoryName = category is Map
        ? (isArabic
            ? (category['name_ar'] ?? '').toString()
            : (category['name_fr'] ?? category['name_ar'] ?? '').toString())
        : '';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdDetailsPage(
              adId: ad['id'].toString(),
              locale: widget.locale,
            ),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 112,
              height: 116,
              child: imageUrl == null
                  ? ColoredBox(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Icon(Icons.image_outlined, size: 34),
                    )
                  : Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ad['title']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$price دج',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (categoryName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        categoryName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: isArabic ? 'إزالة من المفضلة' : 'Retirer des favoris',
              onPressed: () => _remove(ad['id'].toString()),
              icon: const Icon(Icons.favorite, color: Colors.red),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: Text(isArabic ? 'إعلاناتي المفضلة' : 'Mes favoris'),
          ),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _favorites,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 260),
                      const Center(child: CircularProgressIndicator()),
                    ],
                  );
                }
                if (snapshot.hasError) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 100),
                      Icon(Icons.cloud_off_outlined,
                          size: 42, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 12),
                      Text(
                        isArabic
                            ? 'تعذر تحميل المفضلة. تحقق من الاتصال وحاول مجدداً.'
                            : 'Impossible de charger les favoris. Vérifiez la connexion et réessayez.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }
                final items = snapshot.data ?? const [];
                if (items.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 110),
                      const Icon(Icons.favorite_border, size: 54),
                      const SizedBox(height: 14),
                      Text(
                        isArabic
                            ? 'قائمة المفضلة فارغة حالياً.'
                            : 'Votre liste de favoris est vide.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isArabic
                            ? 'احفظ الإعلانات التي تهمك لتجدها هنا لاحقاً.'
                            : 'Enregistrez les annonces qui vous intéressent pour les retrouver ici.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _card(items[index]),
                );
              },
            ),
          ),
        ),
      );
}
