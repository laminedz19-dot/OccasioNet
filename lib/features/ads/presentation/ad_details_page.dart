import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdDetailsPage extends StatefulWidget {
  const AdDetailsPage({required this.adId, required this.locale, super.key});
  final String adId;
  final Locale locale;
  @override
  State<AdDetailsPage> createState() => _AdDetailsPageState();
}

class _AdDetailsPageState extends State<AdDetailsPage> {
  late Future<Map<String, dynamic>?> _ad;
  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _ad = _loadAd();
  }

  Future<Map<String, dynamic>?> _loadAd() async {
    final row = await Supabase.instance.client.from('ads').select(
      'id,title,description,price_dzd,condition,created_at,'
      'categories(name_ar,name_fr),wilayas(name_ar,name_fr),'
      'communes(name_ar,name_fr),ad_images(storage_path,sort_order)',
    ).eq('id', widget.adId).eq('status', 'published').maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  String _nestedName(dynamic value, String key) =>
      value is Map ? (value[key] ?? '').toString() : '';

  String _conditionLabel(String? value) {
    const ar = {'new':'جديد','like_new':'شبه جديد','good':'حالة جيدة','fair':'مستعمل','for_parts':'للإصلاح'};
    const fr = {'new':'Neuf','like_new':'Comme neuf','good':'Bon état','fair':'État correct','for_parts':'Pour pièces'};
    return (isArabic ? ar : fr)[value] ?? (isArabic ? 'حالة غير محددة' : 'État non précisé');
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    return local.day.toString().padLeft(2, '0') + '/' +
        local.month.toString().padLeft(2, '0') + '/' + local.year.toString();
  }

  Widget _content(Map<String, dynamic> ad) {
    final theme = Theme.of(context);
    final rawImages = ad['ad_images'];
    final images = rawImages is List
        ? (rawImages.whereType<Map>().toList()
          ..sort((a, b) => (a['sort_order'] as num? ?? 0)
              .compareTo(b['sort_order'] as num? ?? 0)))
        : <Map>[];
    final storage = Supabase.instance.client.storage.from('ad-images');
    final imageUrls = images.map((image) =>
      storage.getPublicUrl(image['storage_path'].toString())).toList();
    final category = _nestedName(ad['categories'], isArabic ? 'name_ar' : 'name_fr');
    final wilaya = _nestedName(ad['wilayas'], isArabic ? 'name_ar' : 'name_fr');
    final commune = _nestedName(ad['communes'], isArabic ? 'name_ar' : 'name_fr');
    final price = (ad['price_dzd'] as num?)?.toStringAsFixed(0) ?? '0';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        if (imageUrls.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 290,
              child: PageView.builder(
                itemCount: imageUrls.length,
                itemBuilder: (context, index) => InteractiveViewer(
                  minScale: 1, maxScale: 4,
                  child: Image.network(imageUrls[index], fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Center(child: Icon(Icons.broken_image_outlined, size: 48)),
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          Container(
            height: 220,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.image_outlined, size: 54),
          ),
        if (imageUrls.length > 1) ...[
          const SizedBox(height: 8),
          Text(
            isArabic ? 'اسحب للتنقل بين الصور (' + imageUrls.length.toString() + ')' : 'Faites glisser pour parcourir les photos (' + imageUrls.length.toString() + ')',
            textAlign: TextAlign.center, style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 20),
        Text(ad['title']?.toString() ?? '',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text(price + ' دج',
          style: theme.textTheme.headlineMedium?.copyWith(
            color: theme.colorScheme.primary, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (category.isNotEmpty) Chip(label: Text(category)),
          Chip(label: Text(_conditionLabel(ad['condition']?.toString()))),
          if (_dateLabel(ad['created_at']).isNotEmpty)
            Chip(avatar: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(_dateLabel(ad['created_at']))),
        ]),
        const SizedBox(height: 20),
        Text(isArabic ? 'الوصف' : 'Description',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        SelectableText(ad['description']?.toString() ?? '',
          style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
        const SizedBox(height: 20),
        Text(isArabic ? 'الموقع' : 'Localisation',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Card(child: ListTile(
          leading: const Icon(Icons.location_on_outlined),
          title: Text([commune, wilaya].where((part) => part.isNotEmpty).join('، ')),
        )),
        const SizedBox(height: 12),
        Card(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.shield_outlined),
              const SizedBox(width: 10),
              Expanded(child: Text(isArabic
                ? 'تحقق من السلعة ومواصفاتها والتقِ بالبائع في مكان آمن قبل إتمام أي عملية دفع.'
                : 'Vérifiez le produit et ses caractéristiques. Rencontrez le vendeur dans un lieu sûr avant tout paiement.')),
            ]),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(title: Text(isArabic ? 'تفاصيل الإعلان' : 'Détails de l’annonce')),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _ad,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(isArabic
                ? 'تعذر تحميل الإعلان. تحقق من الاتصال وحاول مجدداً.'
                : 'Impossible de charger l’annonce. Vérifiez la connexion et réessayez.',
                textAlign: TextAlign.center),
            ));
          }
          final ad = snapshot.data;
          if (ad == null) return Center(child: Text(isArabic
            ? 'هذا الإعلان غير متاح أو لم يعد منشوراً.'
            : 'Cette annonce n’est plus disponible.'));
          return _content(ad);
        },
      ),
    ),
  );
}
