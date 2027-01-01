import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PublicSellerPage extends StatefulWidget {
  const PublicSellerPage({
    required this.sellerId,
    required this.locale,
    required this.onAdTap,
    super.key,
  });

  final String sellerId;
  final Locale locale;
  final ValueChanged<String> onAdTap;

  @override
  State<PublicSellerPage> createState() => _PublicSellerPageState();
}

class _PublicSellerPageState extends State<PublicSellerPage> {
  late Future<_SellerData> _data;
  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_SellerData> _load() async {
    final client = Supabase.instance.client;
    final response = await client.rpc(
      'get_public_seller_profile',
      params: {'p_seller_id': widget.sellerId},
    );
    final rows = response is List ? response : const [];
    if (rows.isEmpty) throw StateError('Seller profile unavailable.');
    final profile = Map<String, dynamic>.from(rows.first as Map);
    final listingRows = await client
        .from('listings')
        .select('id,title,price_dzd,price,image_urls,created_at,condition')
        .eq('seller_id', widget.sellerId)
        .eq('status', 'published')
        .order('created_at', ascending: false)
        .limit(60);
    final reviewRows = await client
        .from('listing_reviews')
        .select('rating,comment,created_at')
        .eq('seller_id', widget.sellerId)
        .order('created_at', ascending: false)
        .limit(100);
    return _SellerData(
      profile: profile,
      listings: listingRows.map((row) => Map<String, dynamic>.from(row)).toList(),
      reviews: reviewRows.map((row) => Map<String, dynamic>.from(row)).toList(),
    );
  }

  String _memberSince(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    return '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(isArabic ? 'ملف البائع' : 'Profil du vendeur')),
        body: FutureBuilder<_SellerData>(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    isArabic ? 'تعذر تحميل ملف البائع. حاول مجدداً.' : 'Impossible de charger le profil du vendeur.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            final data = snapshot.data!;
            final name = (data.profile['display_name'] as String?)?.trim();
            final count = data.profile['published_listings_count'] ?? data.listings.length;
            final memberSince = _memberSince(data.profile['member_since']);
            final reviews = data.reviews;
            final averageRating = reviews.isEmpty
                ? 0.0
                : reviews.fold<double>(
                    0,
                    (sum, review) => sum + ((review['rating'] as num?)?.toDouble() ?? 0),
                  ) / reviews.length;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 34,
                          child: Text(
                            name == null || name.isEmpty ? 'O' : name.substring(0, 1).toUpperCase(),
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          name == null || name.isEmpty
                              ? (isArabic ? 'بائع في OccasioNet' : 'Vendeur OccasioNet')
                              : name,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isArabic
                              ? '$count إعلان منشور'
                              : '$count annonce(s) publiée(s)',
                        ),
                        if (memberSince.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            isArabic ? 'عضو منذ $memberSince' : 'Membre depuis $memberSince',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (reviews.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isArabic ? 'تقييمات المشترين' : 'Avis des acheteurs',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(Icons.star_rounded, color: Theme.of(context).colorScheme.secondary),
                              const SizedBox(width: 4),
                              Text(
                                averageRating.toStringAsFixed(1),
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(width: 8),
                              Text(isArabic
                                  ? 'من ${reviews.length} تقييم'
                                  : 'sur ${reviews.length} avis'),
                            ],
                          ),
                          const Divider(height: 20),
                          ...reviews.take(8).map((review) {
                            final rating = (review['rating'] as num?)?.toInt() ?? 0;
                            final comment = review['comment']?.toString() ?? '';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      ...List.generate(5, (index) => Icon(
                                        index < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                                        size: 16,
                                        color: Theme.of(context).colorScheme.secondary,
                                      )),
                                      const Spacer(),
                                      Text(
                                        _memberSince(review['created_at']),
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                  if (comment.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(comment),
                                  ],
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  isArabic ? 'إعلانات البائع' : 'Annonces du vendeur',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (data.listings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      isArabic ? 'لا توجد إعلانات منشورة حالياً.' : 'Aucune annonce publiée pour le moment.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  ...data.listings.map((listing) {
                    final images = listing['image_urls'];
                    final urls = images is List ? images.whereType<String>().toList() : <String>[];
                    final price = (listing['price_dzd'] as num?) ?? (listing['price'] as num?) ?? 0;
                    return Card(
                      child: ListTile(
                        leading: urls.isEmpty
                            ? const SizedBox(width: 58, height: 58, child: Icon(Icons.image_outlined))
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  urls.first,
                                  width: 58,
                                  height: 58,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const SizedBox(
                                    width: 58,
                                    height: 58,
                                    child: Icon(Icons.broken_image_outlined),
                                  ),
                                ),
                              ),
                        title: Text(listing['title']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${price.toStringAsFixed(0)} دج'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => widget.onAdTap(listing['id'].toString()),
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SellerData {
  const _SellerData({
    required this.profile,
    required this.listings,
    required this.reviews,
  });
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> listings;
  final List<Map<String, dynamic>> reviews;
}
