import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PaymentRequestsPage extends StatefulWidget {
  const PaymentRequestsPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<PaymentRequestsPage> createState() => _PaymentRequestsPageState();
}

class _PaymentRequestsPageState extends State<PaymentRequestsPage> {
  final _referenceController = TextEditingController();
  final _noteController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _requests;
  XFile? _proof;
  String _method = 'ccp';
  bool _submitting = false;

  bool get isArabic => widget.locale.languageCode == 'ar';
  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _requests = _loadRequests();
  }

  @override
  void dispose() {
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadRequests() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];
    final rows = await _client
        .from('payment_requests')
        .select('id,amount_dzd,payment_method,transaction_reference,status,rejection_reason,created_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _refresh() async {
    final next = _loadRequests();
    setState(() => _requests = next);
    try {
      await next;
    } catch (_) {
      // FutureBuilder displays a retry state.
    }
  }

  Future<void> _pickProof() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'حجم الصورة يتجاوز 5 ميغابايت. اختر صورة أصغر.'
            : 'L’image dépasse 5 Mo. Choisissez une image plus légère.')),
      );
      return;
    }
    setState(() => _proof = picked);
  }

  String _mimeType(String path) {
    final extension = path.split('.').last.toLowerCase();
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final user = _client.auth.currentUser;
    if (user == null || _proof == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'اختر صورة واضحة لإثبات الدفع أولاً.'
            : 'Choisissez d’abord une image claire du reçu.')),
      );
      return;
    }

    setState(() => _submitting = true);
    String? uploadedPath;
    try {
      final Uint8List bytes = await _proof!.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw StateError('Invalid proof size.');
      }
      final mime = _mimeType(_proof!.name);
      final extension = mime == 'image/png'
          ? 'png'
          : mime == 'image/webp'
              ? 'webp'
              : 'jpg';
      uploadedPath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';

      await _client.storage.from('payment-proofs').uploadBinary(
        uploadedPath,
        bytes,
        fileOptions: FileOptions(contentType: mime, upsert: false),
      );

      try {
        await _client.from('payment_requests').insert({
          'user_id': user.id,
          'amount_dzd': 500,
          'payment_method': _method,
          'receipt_storage_path': uploadedPath,
          'receipt_mime_type': mime,
          'receipt_size_bytes': bytes.length,
          'transaction_reference': _referenceController.text.trim(),
          'user_note': _noteController.text.trim(),
          'status': 'pending',
        });
      } catch (_) {
        try {
          await _client.storage.from('payment-proofs').remove([uploadedPath]);
        } catch (_) {
          // A failed cleanup must not hide the original insert error.
        }
        rethrow;
      }

      if (!mounted) return;
      _referenceController.clear();
      _noteController.clear();
      setState(() => _proof = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تم إرسال إثبات الدفع للمراجعة.'
            : 'Le justificatif a été envoyé pour vérification.')),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر تسجيل طلب الدفع: ${error.message}'
            : 'Impossible d’enregistrer le paiement : ${error.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر إرسال الإثبات. تحقق من الاتصال وحاول مجدداً.'
            : 'Impossible d’envoyer le justificatif. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _statusLabel(String status) {
    const ar = {
      'pending': 'قيد المراجعة',
      'approved': 'مقبول',
      'rejected': 'مرفوض',
      'consumed': 'مستعمل',
    };
    const fr = {
      'pending': 'En attente',
      'approved': 'Approuvé',
      'rejected': 'Refusé',
      'consumed': 'Utilisé',
    };
    return (isArabic ? ar : fr)[status] ?? status;
  }

  Color _statusColor(String status, ColorScheme scheme) {
    switch (status) {
      case 'approved':
      case 'consumed':
        return scheme.tertiary;
      case 'rejected':
        return scheme.error;
      default:
        return scheme.secondary;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: Text(isArabic ? 'طلبات الدفع' : 'Paiements'),
            actions: [
              IconButton(
                tooltip: isArabic ? 'تحديث' : 'Actualiser',
                onPressed: _submitting ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        isArabic ? 'إرسال إثبات الدفع' : 'Envoyer un justificatif',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(isArabic
                          ? 'المبلغ المطلوب: 500 دج. ادفع عبر CCP أو BaridiMob ثم أرفق صورة الإيصال. تتم مراجعة الطلب من الإدارة.'
                          : 'Montant : 500 DA. Payez par CCP ou BaridiMob, puis joignez une photo du reçu. La demande sera vérifiée par l’administration.'),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: _method,
                        decoration: InputDecoration(
                          labelText: isArabic ? 'طريقة الدفع' : 'Mode de paiement',
                        ),
                        items: [
                          const DropdownMenuItem(value: 'ccp', child: Text('CCP')),
                          const DropdownMenuItem(value: 'baridimob', child: Text('BaridiMob')),
                        ],
                        onChanged: _submitting ? null : (value) {
                          if (value != null) setState(() => _method = value);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _referenceController,
                        decoration: InputDecoration(
                          labelText: isArabic ? 'رقم العملية (اختياري)' : 'Référence (facultatif)',
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _noteController,
                        maxLines: 2,
                        maxLength: 300,
                        decoration: InputDecoration(
                          labelText: isArabic ? 'ملاحظة (اختياري)' : 'Note (facultatif)',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _submitting ? null : _pickProof,
                        icon: const Icon(Icons.attach_file),
                        label: Text(_proof == null
                            ? (isArabic ? 'اختيار صورة الإيصال' : 'Choisir le reçu')
                            : (isArabic ? 'تم اختيار صورة الإيصال' : 'Reçu sélectionné')),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.send_outlined),
                        label: Text(isArabic ? 'إرسال للمراجعة' : 'Envoyer pour vérification'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                isArabic ? 'سجل طلباتك' : 'Historique des demandes',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _requests,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      children: [
                        Text(isArabic ? 'تعذر تحميل سجل الدفع.' : 'Impossible de charger l’historique.'),
                        TextButton(onPressed: _refresh, child: Text(isArabic ? 'إعادة المحاولة' : 'Réessayer')),
                      ],
                    );
                  }
                  final rows = snapshot.data ?? const [];
                  if (rows.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        isArabic ? 'لم ترسل أي طلب دفع بعد.' : 'Aucune demande pour le moment.',
                        textAlign: TextAlign.center,
                      ),
                    );
                  }
                  return Column(
                    children: rows.map((row) {
                      final status = row['status']?.toString() ?? 'pending';
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            Icons.receipt_long_outlined,
                            color: _statusColor(status, Theme.of(context).colorScheme),
                          ),
                          title: Text('${row['amount_dzd']} دج · ${row['payment_method']}'),
                          subtitle: Text(
                            '${_statusLabel(status)}${(row['rejection_reason']?.toString() ?? '').isEmpty ? '' : '\n${row['rejection_reason']}'}',
                          ),
                          isThreeLine: (row['rejection_reason']?.toString() ?? '').isNotEmpty,
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      );
}
