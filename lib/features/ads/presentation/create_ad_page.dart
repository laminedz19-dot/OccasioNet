import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../categories/data/category_repository.dart';
import '../../categories/domain/category.dart';
import '../../locations/data/location_repository.dart';
import '../../locations/domain/wilaya.dart';
import '../../payments/presentation/payment_requests_page.dart';

class CreateAdPage extends StatefulWidget {
  const CreateAdPage({required this.locale, this.draftId, super.key});

  final Locale locale;
  final String? draftId;

  @override
  State<CreateAdPage> createState() => _CreateAdPageState();
}

class _CreateAdPageState extends State<CreateAdPage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();

  List<MarketplaceCategory> _categories = [];
  List<Wilaya> _wilayas = [];
  List<Commune> _communes = [];
  final List<_SelectedAdImage> _selectedImages = [];
  List<String> _existingImageUrls = [];
  String? _draftAdId;
  String? _categoryId;
  String? _wilayaCode;
  String? _communeId;
  List<Map<String, dynamic>> _approvedPaymentRequests = [];
  String? _selectedPaymentRequestId;
  bool _paymentRequestLocked = false;
  bool _paymentRequestsLoaded = false;
  String _condition = 'good';
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  bool get isArabic => widget.locale.languageCode == 'ar';
  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _draftAdId = widget.draftId;
    _loadOptions();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    if (!AppConfig.hasSupabaseConfiguration) {
      setState(() {
        _loading = false;
        _loadError = isArabic
            ? 'الخدمة غير مهيأة حالياً. حاول لاحقاً.'
            : 'Le service n’est pas encore configuré.';
      });
      return;
    }
    try {
      final results = await Future.wait([
        CategoryRepository(_client).getActiveCategories(),
        LocationRepository(_client).getWilayas(),
      ]);
      if (!mounted) return;
      setState(() {
        _categories = results[0] as List<MarketplaceCategory>;
        _wilayas = results[1] as List<Wilaya>;
      });
      await _loadAvailablePaymentRequests();
      if (_draftAdId != null) {
        await _loadDraft();
      } else if (mounted) {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = isArabic
            ? 'تعذر تحميل الفئات والولايات. تحقق من الاتصال وإعداد قاعدة البيانات.'
            : 'Impossible de charger les catégories et les wilayas.';
      });
    }
  }

  Future<void> _loadAvailablePaymentRequests() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    try {
      final rows = await _client
          .from('payment_requests')
          .select('id,amount_dzd,payment_method,status,consumed_listing_id')
          .eq('user_id', user.id)
          .inFilter('status', ['approved', 'consumed'])
          .order('created_at', ascending: false)
          .limit(100);
      final available = rows
          .map((row) => Map<String, dynamic>.from(row))
          .where((row) {
            final status = row['status']?.toString();
            final consumedListingId = row['consumed_listing_id']?.toString();
            return (status == 'approved' && consumedListingId == null) ||
                (status == 'consumed' && _draftAdId != null && consumedListingId == _draftAdId);
          })
          .toList();
      final selectedId = _selectedPaymentRequestId;
      final selectedMatches = available
          .where((payment) => payment['id']?.toString() == selectedId)
          .toList();
      if (!mounted) return;
      setState(() {
        _approvedPaymentRequests = available;
        _paymentRequestsLoaded = true;
        if (selectedId != null) {
          if (selectedMatches.isEmpty) {
            _selectedPaymentRequestId = null;
            _paymentRequestLocked = false;
          } else {
            _paymentRequestLocked = selectedMatches.first['status'] == 'consumed';
          }
        }
      });
    } catch (_) {
      // Payment selection is optional; keep draft creation available.
    }
  }

  void _openPaymentRequests() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaymentRequestsPage(locale: widget.locale),
      ),
    ).then((_) => _loadAvailablePaymentRequests());
  }

  Future<void> _loadDraft() async {
    final user = _client.auth.currentUser;
    if (user == null || _draftAdId == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = isArabic
              ? 'سجّل الدخول لفتح المسودة.'
              : 'Connectez-vous pour ouvrir ce brouillon.';
        });
      }
      return;
    }
    try {
      final row = await _client
          .from('listings')
          .select('id,title,description,price_dzd,price,condition,category_id,wilaya_code,commune_id,image_urls,status,payment_request_id')
          .eq('id', _draftAdId!)
          .eq('seller_id', user.id)
          .eq('status', 'draft')
          .maybeSingle();
      if (row == null) {
        if (mounted) {
          setState(() {
            _loading = false;
            _loadError = isArabic
                ? 'المسودة غير موجودة أو لم تعد قابلة للتعديل.'
                : 'Brouillon introuvable ou non modifiable.';
          });
        }
        return;
      }
      final wilayaCode = row['wilaya_code']?.toString();
      List<Commune> communes = [];
      if (wilayaCode != null) {
        communes = await LocationRepository(_client).getCommunes(wilayaCode);
      }
      final rawImages = row['image_urls'];
      final images = rawImages is List
          ? rawImages.map((value) => value.toString()).where((value) => value.isNotEmpty).toList()
          : <String>[];
      final paymentRequestId = row['payment_request_id']?.toString();
      final selectedPayments = _approvedPaymentRequests
          .where((payment) => payment['id']?.toString() == paymentRequestId)
          .toList();
      final selectedPayment = selectedPayments.isEmpty ? null : selectedPayments.first;
      final keepPaymentSelection = paymentRequestId != null &&
          (!_paymentRequestsLoaded || selectedPayment != null);
      if (!mounted) return;
      setState(() {
        _title.text = row['title']?.toString() ?? '';
        _description.text = row['description']?.toString() ?? '';
        _price.text = ((row['price_dzd'] as num?) ?? (row['price'] as num?) ?? 0).toStringAsFixed(0);
        _condition = row['condition']?.toString() ?? 'good';
        _categoryId = row['category_id']?.toString();
        _wilayaCode = wilayaCode;
        _communes = communes;
        _communeId = row['commune_id']?.toString();
        _existingImageUrls = images;
        _selectedPaymentRequestId = keepPaymentSelection ? paymentRequestId : null;
        _paymentRequestLocked = keepPaymentSelection &&
            (!_paymentRequestsLoaded || selectedPayment?['status'] == 'consumed');
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = isArabic
              ? 'تعذر تحميل المسودة. تحقق من الاتصال ثم أعد المحاولة.'
              : 'Impossible de charger le brouillon. Vérifiez la connexion.';
        });
      }
    }
  }

  Future<void> _onWilayaChanged(String? code) async {
    setState(() {
      _wilayaCode = code;
      _communeId = null;
      _communes = [];
    });
    if (code == null) return;
    try {
      final rows = await LocationRepository(_client).getCommunes(code);
      if (!mounted || _wilayaCode != code) return;
      setState(() => _communes = rows);
    } catch (_) {
      if (!mounted) return;
      _showMessage(isArabic
          ? 'تعذر تحميل البلديات لهذه الولاية.'
          : 'Impossible de charger les communes.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _pickImages() async {
    final remainingSlots = 10 - _existingImageUrls.length - _selectedImages.length;
    if (remainingSlots <= 0) {
      _showMessage(isArabic ? 'يمكن إضافة 10 صور كحد أقصى.' : 'Vous pouvez ajouter 10 photos maximum.');
      return;
    }
    try {
      final files = await ImagePicker().pickMultiImage(
        limit: remainingSlots,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (files.isEmpty || !mounted) return;
      final additions = <_SelectedAdImage>[];
      for (final file in files) {
        final name = file.name.toLowerCase();
        final extension = name.contains('.') ? name.split('.').last : '';
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => null,
        };
        if (contentType == null) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) continue;
        additions.add(_SelectedAdImage(
          bytes: bytes,
          extension: extension == 'jpeg' ? 'jpg' : extension,
          contentType: contentType,
        ));
      }
      if (!mounted) return;
      setState(() {
        _selectedImages.addAll(additions.take(remainingSlots));
      });
      if (additions.isEmpty) {
        _showMessage(isArabic
            ? 'لم تُضف أي صورة. الصيغ المقبولة JPG وPNG وWEBP، وحجم الصورة 5 ميغابايت كحد أقصى.'
            : 'Aucune image ajoutée. Formats JPG, PNG ou WEBP, 5 Mo maximum par image.');
      } else if (additions.length < files.length) {
        _showMessage(isArabic
            ? 'تم تجاهل بعض الصور غير المدعومة أو التي تتجاوز 5 ميغابايت.'
            : 'Certaines images non prises en charge ou dépassant 5 Mo ont été ignorées.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage(isArabic ? 'تعذر اختيار الصور.' : 'Impossible de sélectionner les images.');
      }
    }
  }

  void _removeImage(int index) {
    setState(() => _selectedImages.removeAt(index));
  }

  Future<void> _removeExistingImage(int index) async {
    if (_saving || _draftAdId == null || index < 0 || index >= _existingImageUrls.length) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isArabic ? 'حذف الصورة' : 'Supprimer la photo'),
        content: Text(isArabic
            ? 'هل تريد حذف هذه الصورة من المسودة؟'
            : 'Voulez-vous supprimer cette photo du brouillon ?'),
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

    final user = _client.auth.currentUser;
    if (user == null) {
      _showMessage(isArabic ? 'انتهت جلسة الدخول. سجّل الدخول مجدداً.' : 'Session expirée. Reconnectez-vous.');
      return;
    }

    final imageUrl = _existingImageUrls[index];
    final nextImages = List<String>.from(_existingImageUrls)..removeAt(index);
    setState(() => _saving = true);
    try {
      final updated = await _client
          .from('listings')
          .update({'image_urls': nextImages})
          .eq('id', _draftAdId!)
          .eq('seller_id', user.id)
          .eq('status', 'draft')
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw StateError('Draft is no longer editable.');
      }
      if (!mounted) return;
      setState(() => _existingImageUrls = nextImages);

      // Remove the storage object only when the URL resolves to this user's
      // exact listing folder. The database reference is removed first so a
      // storage cleanup failure cannot leave a broken image in the listing.
      var storageCleanupFailed = false;
      final uri = Uri.tryParse(imageUrl);
      final segments = uri?.pathSegments ?? const <String>[];
      final bucketIndex = segments.indexOf('ad-images');
      if (bucketIndex >= 0 && bucketIndex + 1 < segments.length) {
        final storagePath = segments.skip(bucketIndex + 1).join('/');
        if (storagePath.startsWith('${user.id}/$_draftAdId/')) {
          try {
            await _client.storage.from('ad-images').remove([storagePath]);
          } catch (_) {
            storageCleanupFailed = true;
          }
        }
      }
      if (!mounted) return;
      _showMessage(storageCleanupFailed
          ? (isArabic
              ? 'حُذفت الصورة من الإعلان، لكن تعذر تنظيف الملف من التخزين.'
              : 'Photo retirée de l’annonce, mais le fichier n’a pas pu être nettoyé du stockage.')
          : (isArabic ? 'تم حذف الصورة.' : 'Photo supprimée.'));
    } on PostgrestException catch (error) {
      if (mounted) {
        _showMessage(isArabic
            ? 'تعذر حذف الصورة: ${error.message}'
            : 'Suppression impossible : ${error.message}');
      }
    } catch (_) {
      if (mounted) {
        _showMessage(isArabic
            ? 'تعذر حذف الصورة. قد تكون المسودة تغيرت أو لم تعد قابلة للتعديل.'
            : 'Impossible de supprimer la photo. Le brouillon a peut-être changé.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<List<String>> _uploadSelectedImages({
    required String listingId,
    required String userId,
  }) async {
    if (_selectedImages.isEmpty) return const [];
    final storage = _client.storage.from('ad-images');
    final uploadedPaths = <String>[];
    final publicUrls = <String>[];
    try {
      for (var i = 0; i < _selectedImages.length; i++) {
        final image = _selectedImages[i];
        final path = '$userId/$listingId/${DateTime.now().microsecondsSinceEpoch}_$i.${image.extension}';
        await storage.uploadBinary(
          path,
          image.bytes,
          fileOptions: FileOptions(
            contentType: image.contentType,
            cacheControl: '3600',
            upsert: false,
          ),
        );
        uploadedPaths.add(path);
        publicUrls.add(storage.getPublicUrl(path));
      }
      return publicUrls;
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try {
          await storage.remove(uploadedPaths);
        } catch (_) {
          // Preserve the original upload error.
        }
      }
      rethrow;
    }
  }

  Future<void> _cleanupUploadedImageUrls({
    required List<String> imageUrls,
    required String userId,
    required String listingId,
  }) async {
    final paths = <String>[];
    for (final imageUrl in imageUrls) {
      final uri = Uri.tryParse(imageUrl);
      final segments = uri?.pathSegments ?? const <String>[];
      final bucketIndex = segments.indexOf('ad-images');
      if (bucketIndex < 0 || bucketIndex + 1 >= segments.length) continue;
      final path = segments.skip(bucketIndex + 1).join('/');
      if (path.startsWith('$userId/$listingId/')) {
        paths.add(path);
      }
    }
    if (paths.isEmpty) return;
    try {
      await _client.storage.from('ad-images').remove(paths);
    } catch (_) {
      // Preserve the original database error; cleanup can be retried separately.
    }
  }

  Future<void> _saveDraft() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedImages.isEmpty && _draftAdId == null) {
      _showMessage(isArabic ? 'أضف صورة واحدة على الأقل للإعلان.' : 'Ajoutez au moins une photo à l’annonce.');
      return;
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      _showMessage(isArabic
          ? 'سجّل الدخول أولاً لإضافة إعلان.'
          : 'Connectez-vous pour publier une annonce.');
      return;
    }
    if (_categoryId == null || _wilayaCode == null || _communeId == null) {
      _showMessage(isArabic
          ? 'يرجى اختيار الفئة والولاية والبلدية.'
          : 'Choisissez une catégorie, une wilaya et une commune.');
      return;
    }

    setState(() => _saving = true);
    try {
      final price = int.parse(_price.text.trim());
      final listingData = <String, dynamic>{
        'seller_id': user.id,
        'category_id': int.parse(_categoryId!),
        'wilaya_code': int.parse(_wilayaCode!),
        'commune_id': int.parse(_communeId!),
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'price': price,
        'price_dzd': price,
        'condition': _condition,
        'status': 'draft',
        'payment_request_id': _selectedPaymentRequestId,
      };
      if (_draftAdId == null) {
        final row = await _client
            .from('listings')
            .insert(listingData)
            .select('id')
            .single();
        _draftAdId = row['id'] as String;
      } else {
        listingData.remove('seller_id');
        final updated = await _client
            .from('listings')
            .update(listingData)
            .eq('id', _draftAdId!)
            .eq('seller_id', user.id)
            .eq('status', 'draft')
            .select('id')
            .maybeSingle();
        if (updated == null) {
          throw StateError('Draft is no longer editable by this account.');
        }
      }

      if (_selectedImages.isNotEmpty) {
        final imageUrls = await _uploadSelectedImages(
          listingId: _draftAdId!,
          userId: user.id,
        );
        try {
          final updatedImages = await _client
              .from('listings')
              .update({'image_urls': [..._existingImageUrls, ...imageUrls]})
              .eq('id', _draftAdId!)
              .eq('seller_id', user.id)
              .eq('status', 'draft')
              .select('id')
              .maybeSingle();
          if (updatedImages == null) {
            throw StateError('Draft image update was not accepted.');
          }
        } catch (_) {
          await _cleanupUploadedImageUrls(
            imageUrls: imageUrls,
            userId: user.id,
            listingId: _draftAdId!,
          );
          rethrow;
        }
      }

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline),
          title: Text(isArabic ? 'تم حفظ المسودة' : 'Brouillon enregistré'),
          content: Text(isArabic
              ? 'حُفظ إعلانك وصوره كمسودة في حسابك. لن يظهر للناس قبل استكمال إجراءات الدفع ومراجعة الإدارة.'
              : 'Votre annonce et ses photos sont enregistrées en brouillon. Elles ne seront publiées qu’après association d’un paiement approuvé et validation administrative.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(isArabic ? 'حسناً' : 'OK'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } on FormatException {
      _showMessage(isArabic ? 'أدخل سعراً صحيحاً بالدينار الجزائري.' : 'Saisissez un prix entier valide en DZD.');
    } on PostgrestException catch (error) {
      _showMessage(isArabic
          ? 'تعذر حفظ الإعلان: ${error.message}'
          : 'Enregistrement impossible : ${error.message}');
    } catch (_) {
      _showMessage(isArabic
          ? 'تعذر حفظ الإعلان أو رفع صوره. بقيت المسودة محفوظة إن تم إنشاؤها؛ أعد المحاولة.'
          : 'Impossible d’enregistrer l’annonce ou ses photos. Le brouillon reste conservé s’il a été créé ; réessayez.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _categoryName(MarketplaceCategory item) =>
      isArabic ? item.nameAr : (item.nameFr ?? item.nameAr);
  String _wilayaName(Wilaya item) =>
      isArabic ? item.nameAr : (item.nameFr ?? item.nameAr);
  String _communeName(Commune item) =>
      isArabic ? item.nameAr : (item.nameFr ?? item.nameAr);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_draftAdId == null
              ? (isArabic ? 'إضافة إعلان' : 'Nouvelle annonce')
              : (isArabic ? 'تعديل المسودة' : 'Modifier le brouillon')),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cloud_off_outlined, size: 42),
                          const SizedBox(height: 12),
                          Text(_loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () {
                              setState(() {
                                _loading = true;
                                _loadError = null;
                              });
                              _loadOptions();
                            },
                            child: Text(isArabic ? 'إعادة المحاولة' : 'Réessayer'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _categories.isEmpty || _wilayas.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            isArabic
                                ? 'لا توجد فئات أو ولايات متاحة حالياً. يجب تهيئة بيانات التطبيق أولاً.'
                                : 'Aucune catégorie ou wilaya disponible. Les données doivent être initialisées.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : Form(
                        key: _formKey,
                        child: ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            Text(
                              isArabic ? 'معلومات الإعلان' : 'Détails de l’annonce',
                              style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _title,
                              maxLength: 100,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'عنوان الإعلان' : 'Titre',
                                hintText: isArabic ? 'مثال: هاتف بحالة جيدة' : 'Ex. : téléphone en bon état',
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(Icons.title),
                              ),
                              validator: (value) {
                                final v = value?.trim() ?? '';
                                if (v.length < 5) return isArabic ? 'العنوان قصير جداً.' : 'Titre trop court.';
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _description,
                              minLines: 4,
                              maxLines: 7,
                              maxLength: 4000,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'وصف السلعة' : 'Description',
                                alignLabelWithHint: true,
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if ((value?.trim().length ?? 0) < 10) {
                                  return isArabic ? 'أضف وصفاً أوضح (10 أحرف على الأقل).' : 'Ajoutez une description (10 caractères minimum).';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _categoryId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'الفئة' : 'Catégorie',
                                border: const OutlineInputBorder(),
                              ),
                              items: _categories.map((item) => DropdownMenuItem<String>(
                                value: item.id,
                                child: Text(_categoryName(item), overflow: TextOverflow.ellipsis),
                              )).toList(),
                              onChanged: (value) => setState(() => _categoryId = value),
                              validator: (value) => value == null
                                  ? (isArabic ? 'اختر الفئة.' : 'Choisissez une catégorie.')
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _price,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'السعر بالدينار الجزائري' : 'Prix en DZD',
                                suffixText: 'DA',
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final number = int.tryParse((value ?? '').trim());
                                if (number == null || number < 0) {
                                  return isArabic ? 'أدخل سعراً صحيحاً.' : 'Prix invalide.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _condition,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'حالة السلعة' : 'État',
                                border: const OutlineInputBorder(),
                              ),
                              items: [
                                DropdownMenuItem(value: 'new', child: Text(isArabic ? 'جديد' : 'Neuf')),
                                DropdownMenuItem(value: 'like_new', child: Text(isArabic ? 'شبه جديد' : 'Comme neuf')),
                                DropdownMenuItem(value: 'good', child: Text(isArabic ? 'جيد' : 'Bon état')),
                                DropdownMenuItem(value: 'fair', child: Text(isArabic ? 'مقبول' : 'État correct')),
                              ],
                              onChanged: (value) => setState(() => _condition = value ?? 'good'),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              isArabic ? 'صور الإعلان' : 'Photos de l’annonce',
                              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isArabic
                                  ? 'أضف من 1 إلى 10 صور واضحة (JPG أو PNG أو WEBP، 5 ميغابايت للصورة كحد أقصى).'
                                  : 'Ajoutez 1 à 10 photos (JPG, PNG ou WEBP, 5 Mo maximum par photo).',
                              style: t.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _saving || _existingImageUrls.length + _selectedImages.length >= 10 ? null : _pickImages,
                              icon: const Icon(Icons.add_photo_alternate_outlined),
                              label: Text(isArabic ? 'اختيار الصور' : 'Choisir des photos'),
                            ),
                            if (_existingImageUrls.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                isArabic
                                    ? 'الصور المحفوظة (${_existingImageUrls.length})'
                                    : 'Photos enregistrées (${_existingImageUrls.length})',
                                style: t.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _existingImageUrls.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                                itemBuilder: (context, index) => ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.network(
                                        _existingImageUrls[index],
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          color: t.colorScheme.surfaceContainerHighest,
                                          child: const Icon(Icons.broken_image_outlined),
                                        ),
                                      ),
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Material(
                                          color: Colors.black54,
                                          shape: const CircleBorder(),
                                          child: IconButton(
                                            visualDensity: VisualDensity.compact,
                                            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                            padding: EdgeInsets.zero,
                                            onPressed: _saving ? null : () => _removeExistingImage(index),
                                            icon: const Icon(Icons.delete_outline, color: Colors.white, size: 18),
                                            tooltip: isArabic ? 'حذف الصورة' : 'Supprimer la photo',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (_selectedImages.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _selectedImages.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                                itemBuilder: (context, index) => ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.memory(_selectedImages[index].bytes, fit: BoxFit.cover),
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Material(
                                          color: Colors.black54,
                                          shape: const CircleBorder(),
                                          child: IconButton(
                                            visualDensity: VisualDensity.compact,
                                            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                            padding: EdgeInsets.zero,
                                            onPressed: _saving ? null : () => _removeImage(index),
                                            icon: const Icon(Icons.close, color: Colors.white, size: 18),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 22),
                            Text(
                              isArabic ? 'الموقع' : 'Localisation',
                              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _wilayaCode,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'الولاية' : 'Wilaya',
                                border: const OutlineInputBorder(),
                              ),
                              items: _wilayas.map((item) => DropdownMenuItem<String>(
                                value: item.code,
                                child: Text('${item.code} - ${_wilayaName(item)}', overflow: TextOverflow.ellipsis),
                              )).toList(),
                              onChanged: _onWilayaChanged,
                              validator: (value) => value == null
                                  ? (isArabic ? 'اختر الولاية.' : 'Choisissez une wilaya.')
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _communeId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: isArabic ? 'البلدية' : 'Commune',
                                border: const OutlineInputBorder(),
                              ),
                              items: _communes.map((item) => DropdownMenuItem<String>(
                                value: item.id,
                                child: Text(_communeName(item), overflow: TextOverflow.ellipsis),
                              )).toList(),
                              onChanged: _wilayaCode == null || _communes.isEmpty
                                  ? null
                                  : (value) => setState(() => _communeId = value),
                              validator: (value) => value == null
                                  ? (isArabic ? 'اختر البلدية.' : 'Choisissez une commune.')
                                  : null,
                            ),
                            const SizedBox(height: 22),
                            Text(
                              isArabic ? 'طلب الدفع (مطلوب للنشر)' : 'Paiement approuvé (requis pour publication)',
                              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String?>(
                              initialValue: _selectedPaymentRequestId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: isArabic
                                    ? 'اختيار طلب دفع مقبول لهذا الإعلان'
                                    : 'Choisir un paiement approuvé pour cette annonce',
                                border: const OutlineInputBorder(),
                              ),
                              items: [
                                DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(isArabic ? 'بدون طلب دفع' : 'Aucun paiement'),
                                ),
                                ..._approvedPaymentRequests.map((payment) {
                                  final id = payment['id']?.toString();
                                  final amount = payment['amount_dzd']?.toString();
                                  final method = payment['payment_method']?.toString() ?? '';
                                  final consumed = payment['status'] == 'consumed';
                                  final label = amount == null
                                      ? (isArabic ? 'طلب دفع مرتبط بهذا الإعلان' : 'Paiement déjà lié à cette annonce')
                                      : '$amount دج · $method${consumed ? (isArabic ? ' · مستعمل' : ' · Utilisé') : ''}';
                                  return DropdownMenuItem<String?>(
                                    value: id,
                                    child: Text(label, overflow: TextOverflow.ellipsis),
                                  );
                                }),
                              ],
                              onChanged: _saving || _paymentRequestLocked
                                  ? null
                                  : (value) => setState(() => _selectedPaymentRequestId = value),
                            ),
                            if (_paymentRequestLocked)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  isArabic
                                      ? 'طلب الدفع هذا مستهلك ومرتبط بهذا الإعلان، ولا يمكن تغييره.'
                                      : 'Ce paiement est déjà consommé par cette annonce et ne peut plus être modifié.',
                                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                                ),
                              ),
                            if (_approvedPaymentRequests.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  isArabic
                                      ? 'لا يوجد طلب دفع مقبول حالياً. يمكنك إرسال إثبات الدفع من هنا.'
                                      : 'Aucun paiement approuvé pour le moment. Vous pouvez envoyer un justificatif ici.',
                                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                                ),
                              ),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                onPressed: _saving ? null : _openPaymentRequests,
                                icon: const Icon(Icons.receipt_long_outlined),
                                label: Text(isArabic ? 'إدارة طلبات الدفع' : 'Gérer les paiements'),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Card(
                              color: t.colorScheme.surfaceContainerHighest,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.info_outline),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(isArabic
                                          ? 'سيُحفظ الإعلان كمسودة أولاً. لن يظهر للناس حتى تربط به طلب دفع مقبولاً وتوافق الإدارة على نشره.'
                                          : 'L’annonce sera d’abord enregistrée en brouillon. Elle ne sera visible qu’après association d’un paiement approuvé et validation administrative.'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _saving ? null : _saveDraft,
                              icon: _saving
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.save_outlined),
                              label: Text(_draftAdId == null
                                  ? (isArabic ? 'حفظ كمسودة' : 'Enregistrer le brouillon')
                                  : (isArabic ? 'حفظ التعديلات' : 'Enregistrer les modifications')),
                            ),
                          ],
                        ),
                      ),
      ),
    );
  }
}

class _SelectedAdImage {
  const _SelectedAdImage({
    required this.bytes,
    required this.extension,
    required this.contentType,
  });

  final Uint8List bytes;
  final String extension;
  final String contentType;
}
