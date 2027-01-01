import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../ads/presentation/ad_details_page.dart';
import '../../ads/presentation/create_ad_page.dart';
import '../../payments/presentation/payment_requests_page.dart';

class MyListingsPage extends StatefulWidget {
  const MyListingsPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<MyListingsPage> createState() => _MyListingsPageState();
}

class _MyListingsPageState extends State<MyListingsPage> {
  late Future<List<Map<String, dynamic>>> _listings;
  bool _deleting = false;
  String _selectedStatus = 'all';

  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _listings = _loadListings();
  }

  Future<List<Map<String, dynamic>>> _loadListings() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return const [];
    final rows = await client
        .from('listings')
        .select('id,title,price_dzd,price,status,created_at,image_urls')
        .eq('seller_id', user.id)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _refresh() async {
    final next = _loadListings();
    setState(() => _listings = next);
    try {
      await next;
    } catch (_) {
      // The FutureBuilder displays the retry state.
    }
  }

  String _statusLabel(String status) {
    const ar = {
      'draft': 'مسودة',
      'published': 'منشور',
      'rejected': 'مرفوض',
      'sold': 'مباع',
      'paused': 'متوقف',
      'hidden_by_admin': 'مخفي من الإدارة',
    };
    const fr = {
      'draft': 'Brouillon',
      'published': 'Publié',
      'rejected': 'Refusé',
      'sold': 'Vendu',
      'paused': 'En pause',
      'hidden_by_admin': 'Masqué par admin',
    };
    return (isArabic ? ar : fr)[status] ??
        (isArabic ? 'حالة: $status' : 'Statut : $status');
  }

  Color _statusColor(String status, ColorScheme colors) {
    switch (status) {
      case 'published':
        return colors.primary;
      case 'rejected':
      case 'hidden_by_admin':
        return colors.error;
      case 'sold':
        return colors.tertiary;
      default:
        return colors.secondary;
    }
  }

  String _dateLabel(dynamic raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }

  Future<void> _changeListingStatus(
    Map<String, dynamic> listing,
    String nextStatus,
  ) async {
    if (_deleting) return;
    final labels = {
      'paused': isArabic ? 'إيقاف الإعلان مؤقتاً' : 'Mettre en pause',
      'published': isArabic ? 'إعادة نشر الإعلان' : 'Reprendre l’annonce',
      'sold': isArabic ? 'تحديد الإعلان كمباع' : 'Marquer comme vendu',
      'draft': isArabic ? 'إعادة الإعلان إلى المسودات للتعديل' : 'Rouvrir en brouillon pour modification',
    };
    final actionLabel = labels[nextStatus] ?? nextStatus;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(actionLabel),
        content: Text(isArabic
            ? 'هل تريد تأكيد تغيير حالة هذا الإعلان؟'
            : 'Confirmez-vous le changement de statut de cette annonce ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isArabic ? 'إلغاء' : 'Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isArabic ? 'تأكيد' : 'Confirmer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      final updated = await Supabase.instance.client
          .from('listings')
          .update({'status': nextStatus})
          .eq('id', listing['id'].toString())
          .eq('seller_id', user.id)
          .eq('status', listing['status'].toString())
          .select('id')
          .maybeSingle();
      if (!mounted) return;
      if (updated == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isArabic
              ? 'لم تتغير حالة الإعلان. حدّث القائمة وحاول مجدداً.'
              : 'Statut inchangé. Actualisez la liste et réessayez.')),
        );
        await _refresh();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تم تحديث حالة الإعلان.'
            : 'Statut de l’annonce mis à jour.')),
      );
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر تحديث الإعلان. حاول مجدداً.'
            : 'Impossible de mettre à jour l’annonce. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<bool> _removeDraftStorageImages({
    required dynamic rawImages,
    required String userId,
    required String listingId,
  }) async {
    if (rawImages is! List) return true;
    final paths = <String>[];
    for (final value in rawImages) {
      final uri = Uri.tryParse(value?.toString() ?? '');
      final segments = uri?.pathSegments ?? const <String>[];
      final bucketIndex = segments.indexOf('ad-images');
      if (bucketIndex < 0 || bucketIndex + 1 >= segments.length) continue;
      final path = segments.skip(bucketIndex + 1).join('/');
      if (path.startsWith('$userId/$listingId/')) {
        paths.add(path);
      }
    }
    if (paths.isEmpty) return true;
    try {
      await Supabase.instance.client.storage.from('ad-images').remove(paths);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _deleteDraft(Map<String, dynamic> listing) async {
    if (_deleting || listing['status'] != 'draft') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isArabic ? 'حذف المسودة؟' : 'Supprimer le brouillon ?'),
        content: Text(isArabic
            ? 'سيُحذف هذا الإعلان نهائياً. لا يمكن التراجع عن العملية.'
            : 'Cette annonce sera supprimée définitivement. Cette action est irréversible.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isArabic ? 'إلغاء' : 'Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isArabic ? 'حذف' : 'Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      final deleted = await Supabase.instance.client
          .from('listings')
          .delete()
          .eq('id', listing['id'].toString())
          .eq('seller_id', user.id)
          .eq('status', 'draft')
          .select('id')
          .maybeSingle();
      if (!mounted) return;
      if (deleted == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isArabic
                ? 'لم تُحذف المسودة؛ ربما تغيّرت حالتها أو لم تعد تملك صلاحية حذفها.'
                : 'Brouillon non supprimé : son état a peut-être changé ou vous n’avez plus le droit de le supprimer.'),
          ),
        );
        await _refresh();
        return;
      }
      final storageCleaned = await _removeDraftStorageImages(
        rawImages: listing['image_urls'],
        userId: user.id,
        listingId: listing['id'].toString(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(storageCleaned
              ? (isArabic ? 'حُذفت المسودة وصورها.' : 'Brouillon et photos supprimés.')
              : (isArabic
                  ? 'حُذفت المسودة، لكن تعذر تنظيف بعض الصور من التخزين.'
                  : 'Brouillon supprimé, mais certaines photos n’ont pas pu être nettoyées du stockage.')),
        ),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر الحذف: ${error.message}'
            : 'Suppression impossible : ${error.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر حذف المسودة. حاول مجدداً.'
            : 'Impossible de supprimer le brouillon. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Widget _listingCard(Map<String, dynamic> listing) {
    final theme = Theme.of(context);
    final status = listing['status']?.toString() ?? 'unknown';
    final rawImages = listing['image_urls'];
    final imageUrl = rawImages is List && rawImages.isNotEmpty
        ? rawImages.first?.toString()
        : null;
    final price = (listing['price_dzd'] as num?) ??
        (listing['price'] as num?) ??
        0;
    final id = listing['id']?.toString() ?? '';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 84,
                height: 84,
                child: imageUrl == null || imageUrl.isEmpty
                    ? Container(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.image_outlined, size: 32),
                      )
                    : Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing['title']?.toString() ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${price.toStringAsFixed(0)} دج',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Chip(
                        label: Text(_statusLabel(status)),
                        visualDensity: VisualDensity.compact,
                        labelStyle: TextStyle(
                          color: _statusColor(status, theme.colorScheme),
                          fontWeight: FontWeight.w700,
                        ),
                        side: BorderSide(
                          color: _statusColor(status, theme.colorScheme).withValues(alpha: .45),
                        ),
                      ),
                      Text(
                        _dateLabel(listing['created_at']),
                        style: theme.textTheme.bodySmall,
                      ),
                      if (rawImages is List && rawImages.isNotEmpty)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.photo_library_outlined,
                              size: 14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              rawImages.length.toString(),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (status == 'published')
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: id.isEmpty
                            ? null
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AdDetailsPage(
                                      adId: id,
                                      locale: widget.locale,
                                    ),
                                  ),
                                ),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: Text(isArabic ? 'عرض الإعلان' : 'Voir l’annonce'),
                      ),
                    ),
                  if (status == 'published' || status == 'paused')
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton.icon(
                          onPressed: _deleting ? null : () => _changeListingStatus(listing, 'draft'),
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(isArabic ? 'تعديل الإعلان' : 'Modifier'),
                        ),
                        TextButton.icon(
                          onPressed: _deleting ? null : () => _changeListingStatus(
                            listing,
                            status == 'published' ? 'paused' : 'published',
                          ),
                          icon: Icon(status == 'published'
                              ? Icons.pause_circle_outline
                              : Icons.play_circle_outline),
                          label: Text(status == 'published'
                              ? (isArabic ? 'إيقاف مؤقت' : 'Pause')
                              : (isArabic ? 'إعادة النشر' : 'Reprendre')),
                        ),
                        TextButton.icon(
                          onPressed: _deleting ? null : () => _changeListingStatus(listing, 'sold'),
                          icon: const Icon(Icons.sell_outlined),
                          label: Text(isArabic ? 'تم البيع' : 'Vendu'),
                        ),
                      ],
                    ),
                  if (status == 'rejected')
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _deleting ? null : () => _changeListingStatus(listing, 'draft'),
                        icon: const Icon(Icons.edit_note_outlined),
                        label: Text(isArabic ? 'تعديل وإعادة التقديم' : 'Modifier et soumettre à nouveau'),
                      ),
                    ),
                  if (status == 'draft')
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton.icon(
                          onPressed: _deleting
                              ? null
                              : () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => CreateAdPage(
                                        locale: widget.locale,
                                        draftId: id,
                                      ),
                                    ),
                                  ).then((_) => _refresh()),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(isArabic ? 'تعديل المسودة' : 'Modifier'),
                        ),
                        TextButton.icon(
                          onPressed: _deleting ? null : () => _deleteDraft(listing),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: Text(isArabic ? 'حذف' : 'Supprimer'),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isArabic ? 'إعلاناتي' : 'Mes annonces'),
          actions: [
            IconButton(
              tooltip: isArabic ? 'طلبات الدفع' : 'Paiements',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PaymentRequestsPage(locale: widget.locale),
                ),
              ),
              icon: const Icon(Icons.receipt_long_outlined),
            ),
            IconButton(
              tooltip: isArabic ? 'تحديث' : 'Actualiser',
              onPressed: _deleting ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _listings,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 42),
                      const SizedBox(height: 12),
                      Text(
                        isArabic
                            ? 'تعذر تحميل إعلاناتك. تحقق من الاتصال ثم أعد المحاولة.'
                            : 'Impossible de charger vos annonces. Vérifiez la connexion.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: Text(isArabic ? 'إعادة المحاولة' : 'Réessayer'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final listings = snapshot.data ?? const [];
            if (listings.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.inventory_2_outlined, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        isArabic ? 'لم تنشر أو تحفظ أي إعلان بعد.' : 'Vous n’avez pas encore d’annonce.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CreateAdPage(locale: widget.locale),
                          ),
                        ).then((_) => _refresh()),
                        icon: const Icon(Icons.add),
                        label: Text(isArabic ? 'إضافة إعلان' : 'Ajouter une annonce'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final filteredListings = _selectedStatus == 'all'
                ? listings
                : listings
                    .where((item) =>
                        item['status']?.toString() == _selectedStatus)
                    .toList();
            final filters = <String, String>{
              'all': isArabic ? 'الكل' : 'Toutes',
              'draft': isArabic ? 'مسودات' : 'Brouillons',
              'published': isArabic ? 'منشورة' : 'Publiées',
              'rejected': isArabic ? 'مرفوضة' : 'Refusées',
              'sold': isArabic ? 'مباعة' : 'Vendues',
              'paused': isArabic ? 'متوقفة' : 'En pause',
              'hidden_by_admin': isArabic ? 'مخفية إدارياً' : 'Masquées',
            };
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    isArabic
                        ? 'إجمالي إعلاناتك: ${listings.length}'
                        : 'Total : ${listings.length} annonces',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: filters.entries.map((entry) {
                        final count = entry.key == 'all'
                            ? listings.length
                            : listings
                                .where((item) =>
                                    item['status']?.toString() == entry.key)
                                .length;
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: FilterChip(
                            label: Text('${entry.value} ($count)'),
                            selected: _selectedStatus == entry.key,
                            onSelected: (_) =>
                                setState(() => _selectedStatus = entry.key),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (filteredListings.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Text(
                          isArabic
                              ? 'لا توجد إعلانات بهذه الحالة.'
                              : 'Aucune annonce dans cette catégorie.',
                        ),
                      ),
                    )
                  else
                    ...filteredListings.map(_listingCard),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
