import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/presentation/auth_page.dart';
import '../../favorites/data/favorites_repository.dart';
import '../../messaging/data/messaging_repository.dart';
import '../../messaging/presentation/chat_page.dart';
import '../../profile/presentation/public_seller_page.dart';

class AdDetailsPage extends StatefulWidget {
  const AdDetailsPage({
    required this.adId,
    required this.locale,
    this.ownerView = false,
    super.key,
  });
  final String adId;
  final Locale locale;
  final bool ownerView;
  @override
  State<AdDetailsPage> createState() => _AdDetailsPageState();
}

class _AdDetailsPageState extends State<AdDetailsPage> {
  int _currentImageIndex = 0;
  late Future<Map<String, dynamic>?> _ad;
  bool _isFavorite = false;
  bool _favoriteLoading = false;
  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _ad = _loadAd();
    if (!widget.ownerView) _loadFavoriteState();
  }

  Future<Map<String, dynamic>?> _loadAd() async {
    final row = await Supabase.instance.client.from('listings').select(
      'id,title,description,price_dzd,price,condition,status,created_at,image_urls,seller_id,category_id,'
      'categories(name_ar,name_fr),wilayas(name_ar,name_latin),'
      'communes(name_ar,name_latin)',
    ).eq('id', widget.adId).maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> _messageSeller(Map<String, dynamic> ad) async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AuthPage()),
      );
      if (!mounted || client.auth.currentUser == null) return;
    }
    final sellerId = ad['seller_id']?.toString();
    if (sellerId == null || sellerId.isEmpty) return;
    if (sellerId == client.auth.currentUser?.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'هذا إعلانك؛ لا يمكنك مراسلة نفسك.'
            : 'Vous ne pouvez pas vous envoyer un message.')),
      );
      return;
    }
    try {
      final conversationId = await MessagingRepository(client).getOrCreateConversation(
        listingId: widget.adId,
        sellerId: sellerId,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(
            conversationId: conversationId,
            listingTitle: ad['title']?.toString() ?? (isArabic ? 'إعلان' : 'Annonce'),
            locale: widget.locale,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر فتح المحادثة. قد يكون الإعلان غير متاح.'
            : 'Impossible d’ouvrir la conversation. L’annonce est peut-être indisponible.')),
      );
    }
  }

  Future<void> _loadFavoriteState() async {
    if (Supabase.instance.client.auth.currentUser == null) return;
    try {
      final saved = await FavoritesRepository(Supabase.instance.client)
          .isFavorite(widget.adId);
      if (mounted) setState(() => _isFavorite = saved);
    } catch (_) {
      // Favorites are optional; the listing details remain available.
    }
  }

  Future<void> _toggleFavorite() async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AuthPage()),
      );
      await _loadFavoriteState();
      return;
    }
    if (_favoriteLoading) return;
    setState(() => _favoriteLoading = true);
    try {
      final repository = FavoritesRepository(client);
      if (_isFavorite) {
        await repository.removeFavorite(widget.adId);
      } else {
        await repository.addFavorite(widget.adId);
      }
      if (!mounted) return;
      setState(() => _isFavorite = !_isFavorite);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isArabic
              ? (_isFavorite ? 'أُضيف الإعلان إلى المفضلة.' : 'أُزيل الإعلان من المفضلة.')
              : (_isFavorite ? 'Annonce ajoutée aux favoris.' : 'Annonce retirée des favoris.')),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isArabic
              ? 'تعذر تحديث المفضلة. حاول مجدداً.'
              : 'Impossible de mettre à jour les favoris. Réessayez.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _favoriteLoading = false);
    }
  }

  Future<void> _reportListing() async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AuthPage(initialSignUp: false)),
      );
      if (!mounted || client.auth.currentUser == null) return;
    }

    final reasons = <String, String>{
      'fraud': isArabic ? 'احتيال أو طلب دفع مشبوه' : 'Fraude ou demande de paiement suspecte',
      'prohibited': isArabic ? 'سلعة ممنوعة أو مخالفة' : 'Produit interdit ou non conforme',
      'misleading': isArabic ? 'معلومات أو صور مضللة' : 'Informations ou photos trompeuses',
      'duplicate': isArabic ? 'إعلان مكرر' : 'Annonce en double',
      'other': isArabic ? 'سبب آخر' : 'Autre motif',
    };
    var selectedReason = 'fraud';
    final detailsController = TextEditingController();
    final report = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isArabic ? 'الإبلاغ عن الإعلان' : 'Signaler l’annonce'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedReason,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: isArabic ? 'سبب البلاغ' : 'Motif',
                ),
                items: reasons.entries.map((entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value),
                )).toList(),
                onChanged: (value) {
                  if (value != null) setDialogState(() => selectedReason = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsController,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: isArabic ? 'تفاصيل إضافية (اختياري)' : 'Détails (facultatif)',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(isArabic ? 'إلغاء' : 'Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop({
                'reason': selectedReason,
                'details': detailsController.text.trim(),
              }),
              child: Text(isArabic ? 'إرسال البلاغ' : 'Envoyer'),
            ),
          ],
        ),
      ),
    );
    detailsController.dispose();
    if (report == null || !mounted) return;

    try {
      await client.from('listing_reports').insert({
        'listing_id': widget.adId,
        'reporter_id': client.auth.currentUser!.id,
        'reason': report['reason'],
        'details': (report['details'] ?? '').isEmpty ? null : report['details'],
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'وصل بلاغك. شكراً لمساعدتنا في حماية المستخدمين.'
            : 'Votre signalement a été envoyé. Merci de protéger la communauté.')),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final duplicate = error.code == '23505';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(duplicate
            ? (isArabic ? 'سبق أن أبلغت عن هذا الإعلان.' : 'Vous avez déjà signalé cette annonce.')
            : (isArabic ? 'تعذر إرسال البلاغ. حاول لاحقاً.' : 'Impossible d’envoyer le signalement. Réessayez.'))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر إرسال البلاغ. تحقق من الاتصال وحاول مجدداً.'
            : 'Impossible d’envoyer le signalement. Vérifiez la connexion.')),
      );
    }
  }

  String _nestedName(dynamic value, String key) =>
      value is Map ? (value[key] ?? '').toString() : '';

  String _conditionLabel(String? value) {
    const ar = {'new':'جديد','like_new':'شبه جديد','good':'حالة جيدة','fair':'مستعمل'};
    const fr = {'new':'Neuf','like_new':'Comme neuf','good':'Bon état','fair':'État correct'};
    return (isArabic ? ar : fr)[value] ?? (isArabic ? 'حالة غير محددة' : 'État non précisé');
  }

  String _listingStatusLabel(String? value) {
    const ar = {
      'draft': 'مسودة',
      'rejected': 'مرفوض',
      'hidden_by_admin': 'مخفي من الإدارة',
      'sold': 'مباع',
      'paused': 'متوقف مؤقتاً',
    };
    const fr = {
      'draft': 'Brouillon',
      'rejected': 'Refusée',
      'hidden_by_admin': 'Masquée par admin',
      'sold': 'Vendu',
      'paused': 'En pause',
    };
    return (isArabic ? ar : fr)[value] ?? (isArabic ? 'غير منشور' : 'Non publiée');
  }


  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  Widget _content(Map<String, dynamic> ad) {
    final theme = Theme.of(context);
    final rawImages = ad['image_urls'];
    final imageUrls = rawImages is List
        ? rawImages.whereType<String>().toList()
        : <String>[];
    final category = _nestedName(ad['categories'], isArabic ? 'name_ar' : 'name_fr');
    final wilaya = _nestedName(ad['wilayas'], isArabic ? 'name_ar' : 'name_latin');
    final commune = _nestedName(ad['communes'], isArabic ? 'name_ar' : 'name_latin');
    final priceValue = (ad['price_dzd'] as num?) ?? (ad['price'] as num?) ?? 0;
    final price = priceValue.toStringAsFixed(0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        if (imageUrls.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 290,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    itemCount: imageUrls.length,
                    onPageChanged: (index) {
                      if (mounted) setState(() => _currentImageIndex = index);
                    },
                    itemBuilder: (context, index) => InteractiveViewer(
                      minScale: 1, maxScale: 4,
                      child: Image.network(imageUrls[index], fit: BoxFit.contain,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          final total = progress.expectedTotalBytes;
                          return Center(
                            child: CircularProgressIndicator(
                              value: total == null ? null : progress.cumulativeBytesLoaded / total,
                            ),
                          );
                        },
                        errorBuilder: (_, __, ___) => ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Center(child: Icon(Icons.broken_image_outlined, size: 48)),
                        ),
                      ),
                    ),
                  ),
                  if (imageUrls.length > 1)
                    Positioned(
                      bottom: 12,
                      right: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Text(
                            '${_currentImageIndex + 1} / ${imageUrls.length}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                ],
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
            isArabic ? 'اسحب للتنقل بين الصور (${imageUrls.length})' : 'Faites glisser pour parcourir les photos (${imageUrls.length})',
            textAlign: TextAlign.center, style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 20),
        Text(ad['title']?.toString() ?? '',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text('$price دج',
          style: theme.textTheme.headlineMedium?.copyWith(
            color: theme.colorScheme.primary, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (category.isNotEmpty) Chip(label: Text(category)),
          if (ad['seller_id']?.toString() == Supabase.instance.client.auth.currentUser?.id &&
              ad['status']?.toString() != 'published')
            Chip(
              avatar: const Icon(Icons.info_outline, size: 16),
              label: Text(_listingStatusLabel(ad['status']?.toString())),
            ),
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
        OutlinedButton.icon(
          onPressed: () {
            final sellerId = ad['seller_id']?.toString();
            if (sellerId == null || sellerId.isEmpty) return;
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PublicSellerPage(
                  sellerId: sellerId,
                  locale: widget.locale,
                  onAdTap: (listingId) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdDetailsPage(adId: listingId, locale: widget.locale),
                    ),
                  ),
                ),
              ),
            );
          },
          icon: const Icon(Icons.storefront_outlined),
          label: Text(isArabic ? 'عرض ملف البائع وإعلاناته' : 'Voir le vendeur et ses annonces'),
        ),
        const SizedBox(height: 8),
        if (ad['seller_id']?.toString() != Supabase.instance.client.auth.currentUser?.id)
          FilledButton.icon(
            onPressed: () => _messageSeller(ad),
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(isArabic ? 'مراسلة البائع' : 'Contacter le vendeur'),
          ),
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
      appBar: AppBar(
        title: Text(isArabic ? 'تفاصيل الإعلان' : 'Détails de l’annonce'),
        actions: widget.ownerView
            ? const []
            : [
                IconButton(
                  tooltip: isArabic
                      ? (_isFavorite ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة')
                      : (_isFavorite ? 'Retirer des favoris' : 'Ajouter aux favoris'),
                  onPressed: _favoriteLoading ? null : _toggleFavorite,
                  icon: _favoriteLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(_isFavorite ? Icons.favorite : Icons.favorite_border),
                ),
                PopupMenuButton<String>(
                  tooltip: isArabic ? 'خيارات الإعلان' : 'Options de l’annonce',
                  onSelected: (value) {
                    if (value == 'report') _reportListing();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'report',
                      child: Row(
                        children: [
                          const Icon(Icons.flag_outlined),
                          const SizedBox(width: 10),
                          Text(isArabic ? 'الإبلاغ عن الإعلان' : 'Signaler l’annonce'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
      ),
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
          if (ad == null) {
            return Center(child: Text(isArabic
              ? 'هذا الإعلان غير متاح أو لم يعد منشوراً.'
              : 'Cette annonce n’est plus disponible.'));
          }
          return _content(ad);
        },
      ),
    ),
  );
}
