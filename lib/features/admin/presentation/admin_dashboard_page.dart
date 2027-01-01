import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late Future<List<Map<String, dynamic>>> _listings;
  late Future<List<Map<String, dynamic>>> _reports;
  late Future<List<Map<String, dynamic>>> _payments;
  late Future<List<Map<String, dynamic>>> _users;
  bool _working = false;

  bool get isArabic => widget.locale.languageCode == 'ar';
  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _listings = _loadListings();
    _reports = _client
        .from('listing_reports')
        .select('id,listing_id,reporter_id,reason,details,status,created_at,listings(title,status)')
        .eq('status', 'open')
        .order('created_at', ascending: false)
        .limit(100)
        .then((rows) => rows.map((row) => Map<String, dynamic>.from(row)).toList());
    _payments = _loadPayments();
    _users = _client
        .from('profiles')
        .select('id,email,full_name,phone,is_banned,ban_reason,created_at')
        .order('created_at', ascending: false)
        .limit(200)
        .then((rows) => rows.map((row) => Map<String, dynamic>.from(row)).toList());
  }

  Future<List<Map<String, dynamic>>> _loadListings() async {
    final rows = await _client
        .from('listings')
        .select('id,title,status,price_dzd,price,created_at,seller_id,payment_request_id')
        .inFilter('status', ['draft', 'rejected', 'hidden_by_admin'])
        .order('created_at', ascending: false)
        .limit(100);
    final items = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    final paymentIds = items
        .map((row) => row['payment_request_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (paymentIds.isEmpty) {
      return items.map((row) => {...row, 'payment_request': null}).toList();
    }

    final payments = await _client
        .from('payment_requests')
        .select('id,user_id,status,amount_dzd,consumed_listing_id')
        .inFilter('id', paymentIds);
    final paymentById = {
      for (final payment in payments)
        payment['id'].toString(): Map<String, dynamic>.from(payment),
    };
    return items.map((row) {
      return {
        ...row,
        'payment_request': paymentById[row['payment_request_id']?.toString()],
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> _loadPayments() async {
    final rows = await _client
        .from('payment_requests')
        .select('id,user_id,amount_dzd,payment_method,transaction_reference,user_note,receipt_storage_path,status,created_at')
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(100);
    final items = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    final userIds = items
        .map((row) => row['user_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (userIds.isEmpty) return items;

    final profiles = await _client
        .from('profiles')
        .select('id,full_name,email')
        .inFilter('id', userIds);
    final profileById = {
      for (final profile in profiles)
        profile['id'].toString(): Map<String, dynamic>.from(profile),
    };
    final enriched = await Future.wait(items.map((row) async {
      String? receiptUrl;
      final path = row['receipt_storage_path']?.toString() ?? '';
      if (path.isNotEmpty) {
        try {
          receiptUrl = await _client.storage
              .from('payment-proofs')
              .createSignedUrl(path, 300);
        } catch (_) {
          receiptUrl = null;
        }
      }
      return {
        ...row,
        'profile': profileById[row['user_id']?.toString()],
        'receipt_url': receiptUrl,
      };
    }));
    return enriched;
  }

  Future<void> _refresh() async {
    setState(_reload);
    try {
      await Future.wait([_listings, _reports, _payments, _users]);
    } catch (_) {
      // Each tab displays its own retry state.
    }
  }

  Future<void> _confirmAndRun({
    required String title,
    required String message,
    required String actionLabel,
    required Future<void> Function() action,
  }) async {
    if (_working) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isArabic ? 'إلغاء' : 'Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _working = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic ? 'تم تنفيذ العملية.' : 'Action effectuée.')),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذرت العملية: ${error.message}'
            : 'Action impossible : ${error.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic ? 'تعذرت العملية. حاول مجدداً.' : 'Action impossible. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String _date(dynamic raw) {
    final value = DateTime.tryParse(raw?.toString() ?? '');
    if (value == null) return '';
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  Widget _loadingOrError<T>(AsyncSnapshot<T> snapshot, VoidCallback retry) {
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
              Text(isArabic ? 'تعذر تحميل البيانات.' : 'Impossible de charger les données.'),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: retry,
                icon: const Icon(Icons.refresh),
                label: Text(isArabic ? 'إعادة المحاولة' : 'Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _empty(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center),
        ),
      );

  Widget _listingsTab() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _listings,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || snapshot.hasError) {
            return _loadingOrError(snapshot, _refresh);
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) return _empty(isArabic ? 'لا توجد إعلانات تنتظر المراجعة.' : 'Aucune annonce à modérer.');
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              final status = row['status']?.toString() ?? '';
              final payment = row['payment_request'] is Map
                  ? Map<String, dynamic>.from(row['payment_request'] as Map)
                  : null;
              final paymentBelongsToSeller = payment?['user_id']?.toString() ==
                  row['seller_id']?.toString();
              final paymentApproved = payment?['status'] == 'approved' &&
                  paymentBelongsToSeller &&
                  payment?['consumed_listing_id'] == null;
              final paymentConsumedHere = payment?['status'] == 'consumed' &&
                  paymentBelongsToSeller &&
                  payment?['consumed_listing_id']?.toString() == row['id']?.toString();
              final legacyRestore = status == 'hidden_by_admin' &&
                  row['payment_request_id'] == null;
              final canPublish = paymentApproved || paymentConsumedHere || legacyRestore;
              final requiresPayment = status == 'draft' || status == 'rejected' ||
                  (status == 'hidden_by_admin' && row['payment_request_id'] != null);
              final price = (row['price_dzd'] as num?) ?? (row['price'] as num?) ?? 0;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row['title']?.toString() ?? '',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text(
                        '${price.toStringAsFixed(0)} دج · $status · ${_date(row['created_at'])}'
                        '${requiresPayment && !canPublish ? (isArabic ? '\\nيتطلب طلب دفع مقبولاً قبل النشر' : '\\nAn approved payment request is required') : ''}',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _working || !canPublish ? null : () => _confirmAndRun(
                              title: isArabic ? 'نشر الإعلان؟' : 'Publier l’annonce ?',
                              message: isArabic ? 'سيصبح الإعلان ظاهراً لجميع المستخدمين.' : 'L’annonce sera visible par tous.',
                              actionLabel: row['status'] == 'hidden_by_admin'
                                  ? (isArabic ? 'إعادة النشر' : 'Restaurer')
                                  : (isArabic ? 'نشر' : 'Publier'),
                              action: () async {
                                await _client.from('listings').update({'status': 'published'}).eq('id', row['id'].toString());
                              },
                            ),
                            icon: const Icon(Icons.check),
                            label: Text(row['status'] == 'hidden_by_admin'
                                  ? (isArabic ? 'إعادة النشر' : 'Restaurer')
                                  : (isArabic ? 'قبول ونشر' : 'Approuver')),
                          ),
                          OutlinedButton.icon(
                            onPressed: _working ? null : () => _confirmAndRun(
                              title: isArabic ? 'رفض الإعلان؟' : 'Refuser l’annonce ?',
                              message: isArabic ? 'سيبقى الإعلان غير منشور.' : 'L’annonce restera non publiée.',
                              actionLabel: isArabic ? 'رفض' : 'Refuser',
                              action: () async {
                                await _client.from('listings').update({'status': 'rejected'}).eq('id', row['id'].toString());
                              },
                            ),
                            icon: const Icon(Icons.close),
                            label: Text(isArabic ? 'رفض' : 'Refuser'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );

  Widget _reportsTab() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _reports,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || snapshot.hasError) {
            return _loadingOrError(snapshot, _refresh);
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) return _empty(isArabic ? 'لا توجد بلاغات مفتوحة.' : 'Aucun signalement ouvert.');
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              final listing = row['listings'];
              final listingTitle = listing is Map ? listing['title']?.toString() : '';
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(listingTitle ?? (isArabic ? 'إعلان محذوف' : 'Annonce indisponible'),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text('${row['reason']} · ${_date(row['created_at'])}'),
                      if ((row['details']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(row['details'].toString()),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: _working ? null : () => _confirmAndRun(
                              title: isArabic ? 'إغلاق البلاغ؟' : 'Clôturer le signalement ?',
                              message: isArabic ? 'سيتم تسجيل البلاغ كمراجع.' : 'Le signalement sera marqué comme examiné.',
                              actionLabel: isArabic ? 'تمت المراجعة' : 'Examiner',
                              action: () async {
                                await _client.from('listing_reports').update({
                                  'status': 'reviewed',
                                  'reviewed_by': _client.auth.currentUser!.id,
                                  'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                                }).eq('id', row['id'].toString());
                              },
                            ),
                            child: Text(isArabic ? 'تمت المراجعة' : 'Examiner'),
                          ),
                          OutlinedButton(
                            onPressed: _working ? null : () => _confirmAndRun(
                              title: isArabic ? 'رفض البلاغ؟' : 'Rejeter le signalement ?',
                              message: isArabic ? 'سيتم إغلاق البلاغ دون إجراء.' : 'Le signalement sera clôturé sans action.',
                              actionLabel: isArabic ? 'إغلاق' : 'Clôturer',
                              action: () async {
                                await _client.from('listing_reports').update({
                                  'status': 'dismissed',
                                  'reviewed_by': _client.auth.currentUser!.id,
                                  'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                                }).eq('id', row['id'].toString());
                              },
                            ),
                            child: Text(isArabic ? 'إغلاق دون إجراء' : 'Clôturer sans action'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _working ? null : () => _confirmAndRun(
                              title: isArabic ? 'إخفاء الإعلان؟' : 'Masquer l’annonce ?',
                              message: isArabic ? 'سيتم إخفاء الإعلان عن التصفح العام وإغلاق البلاغ.' : 'L’annonce sera masquée et le signalement clôturé.',
                              actionLabel: isArabic ? 'إخفاء' : 'Masquer',
                              action: () async {
                                await _client.from('listings').update({
                                  'status': 'hidden_by_admin',
                                }).eq('id', row['listing_id'].toString());
                                await _client.from('listing_reports').update({
                                  'status': 'reviewed',
                                  'reviewed_by': _client.auth.currentUser!.id,
                                  'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                                }).eq('id', row['id'].toString());
                              },
                            ),
                            icon: const Icon(Icons.visibility_off_outlined),
                            label: Text(isArabic ? 'إخفاء الإعلان' : 'Masquer l’annonce'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );

  Widget _paymentsTab() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _payments,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || snapshot.hasError) {
            return _loadingOrError(snapshot, _refresh);
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) return _empty(isArabic ? 'لا توجد طلبات دفع معلقة.' : 'Aucun paiement en attente.');
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              final profile = row['profile'];
              final name = profile is Map ? profile['full_name']?.toString() : null;
              final reference = row['transaction_reference']?.toString() ?? '';
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name?.isNotEmpty == true ? name! : (isArabic ? 'مستخدم' : 'Utilisateur'),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text('${row['amount_dzd']} دج · ${row['payment_method']} · ${_date(row['created_at'])}'),
                      if (reference.isNotEmpty) Text('${isArabic ? 'مرجع العملية' : 'Référence'}: $reference'),
                      if ((row['user_note']?.toString() ?? '').isNotEmpty) Text(row['user_note'].toString()),
                      if ((row['receipt_url']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          isArabic ? 'صورة إثبات الدفع' : 'Justificatif de paiement',
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            row['receipt_url'].toString(),
                            height: 180,
                            width: double.infinity,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(isArabic
                                  ? 'تعذر تحميل صورة الإيصال.'
                                  : 'Impossible de charger le reçu.'),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: _working ? null : () => _confirmAndRun(
                              title: isArabic ? 'قبول الدفع؟' : 'Approuver le paiement ?',
                              message: isArabic ? 'تأكدت من وصول المبلغ ومطابقة الإثبات.' : 'Confirmez que le paiement a bien été reçu.',
                              actionLabel: isArabic ? 'قبول' : 'Approuver',
                              action: () async {
                                await _client.from('payment_requests').update({
                                  'status': 'approved',
                                  'reviewed_by': _client.auth.currentUser!.id,
                                  'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                                  'rejection_reason': null,
                                }).eq('id', row['id'].toString());
                              },
                            ),
                            child: Text(isArabic ? 'قبول' : 'Approuver'),
                          ),
                          OutlinedButton(
                            onPressed: _working ? null : () => _confirmAndRun(
                              title: isArabic ? 'رفض الدفع؟' : 'Refuser le paiement ?',
                              message: isArabic ? 'سيُرفض طلب الدفع.' : 'La demande sera refusée.',
                              actionLabel: isArabic ? 'رفض' : 'Refuser',
                              action: () async {
                                await _client.from('payment_requests').update({
                                  'status': 'rejected',
                                  'rejection_reason': isArabic ? 'تعذر التحقق من إثبات الدفع.' : 'Preuve de paiement non validée.',
                                  'reviewed_by': _client.auth.currentUser!.id,
                                  'reviewed_at': DateTime.now().toUtc().toIso8601String(),
                                }).eq('id', row['id'].toString());
                              },
                            ),
                            child: Text(isArabic ? 'رفض' : 'Refuser'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );

  Widget _usersTab() => FutureBuilder<List<Map<String, dynamic>>>(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || snapshot.hasError) {
            return _loadingOrError(snapshot, _refresh);
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) return _empty(isArabic ? 'لا يوجد مستخدمون.' : 'Aucun utilisateur.');
          final currentUserId = _client.auth.currentUser?.id;
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              final userId = row['id']?.toString() ?? '';
              final banned = row['is_banned'] == true;
              final name = row['full_name']?.toString().trim() ?? '';
              final email = row['email']?.toString() ?? '';
              final phone = row['phone']?.toString() ?? '';
              final reason = row['ban_reason']?.toString() ?? '';
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Icon(banned ? Icons.person_off_outlined : Icons.person_outline),
                  ),
                  title: Text(name.isEmpty
                      ? (isArabic ? 'مستخدم دون اسم' : 'Utilisateur sans nom')
                      : name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (email.isNotEmpty) Text(email),
                      if (phone.isNotEmpty) Text(phone),
                      Text(banned
                          ? (isArabic ? 'الحساب موقوف' : 'Compte suspendu')
                          : (isArabic ? 'الحساب نشط' : 'Compte actif')),
                      if (banned && reason.isNotEmpty) Text(reason),
                    ],
                  ),
                  isThreeLine: true,
                  trailing: userId == currentUserId
                      ? null
                      : IconButton(
                          tooltip: banned
                              ? (isArabic ? 'إلغاء الإيقاف' : 'Réactiver')
                              : (isArabic ? 'إيقاف الحساب' : 'Suspendre'),
                          onPressed: _working ? null : () => _confirmAndRun(
                            title: banned
                                ? (isArabic ? 'إعادة تفعيل الحساب؟' : 'Réactiver le compte ?')
                                : (isArabic ? 'إيقاف الحساب؟' : 'Suspendre le compte ?'),
                            message: banned
                                ? (isArabic ? 'سيتمكن المستخدم من استعمال ميزات المنصة مجدداً.' : 'L’utilisateur pourra à nouveau utiliser les fonctions de la plateforme.')
                                : (isArabic ? 'لن يتمكن المستخدم من نشر الإعلانات أو المراسلة أو إرسال طلبات الدفع.' : 'L’utilisateur ne pourra plus publier, envoyer des messages ou soumettre des paiements.'),
                            actionLabel: banned
                                ? (isArabic ? 'إعادة التفعيل' : 'Réactiver')
                                : (isArabic ? 'إيقاف' : 'Suspendre'),
                            action: () async {
                              await _client.from('profiles').update({
                                'is_banned': !banned,
                                'ban_reason': banned
                                    ? null
                                    : (isArabic ? 'مخالفة شروط استخدام المنصة' : 'Violation des conditions d’utilisation'),
                              }).eq('id', userId);
                            },
                          ),
                          icon: Icon(
                            banned ? Icons.person_add_alt_1 : Icons.block,
                            color: banned
                                ? Theme.of(context).colorScheme.tertiary
                                : Theme.of(context).colorScheme.error,
                          ),
                        ),
                ),
              );
            },
          );
        },
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              title: Text(isArabic ? 'لوحة الإدارة' : 'Administration'),
              actions: [
                IconButton(
                  tooltip: isArabic ? 'تحديث' : 'Actualiser',
                  onPressed: _working ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: isArabic ? 'الإعلانات' : 'Annonces'),
                  Tab(text: isArabic ? 'البلاغات' : 'Signalements'),
                  Tab(text: isArabic ? 'المدفوعات' : 'Paiements'),
                  Tab(text: isArabic ? 'المستخدمون' : 'Utilisateurs'),
                ],
              ),
            ),
            body: TabBarView(
              children: [_listingsTab(), _reportsTab(), _paymentsTab(), _usersTab()],
            ),
          ),
        ),
      );
}
