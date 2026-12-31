import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../categories/data/category_repository.dart';
import '../../categories/domain/category.dart';
import '../../locations/data/location_repository.dart';
import '../../locations/domain/wilaya.dart';

class CreateAdPage extends StatefulWidget {
  const CreateAdPage({required this.locale, super.key});

  final Locale locale;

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
  String? _draftAdId;
  String? _categoryId;
  String? _wilayaCode;
  String? _communeId;
  String _condition = 'good';
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  bool get isArabic => widget.locale.languageCode == 'ar';
  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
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
        _loading = false;
      });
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
    if (_selectedImages.length >= 10) {
      _showMessage(isArabic ? 'يمكن إضافة 10 صور كحد أقصى.' : 'Vous pouvez ajouter 10 photos maximum.');
      return;
    }
    try {
      final files = await ImagePicker().pickMultiImage(
        limit: 10 - _selectedImages.length,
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
        _selectedImages.addAll(additions.take(10 - _selectedImages.length));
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

  Future<void> _uploadSelectedImages({
    required String adId,
    required String userId,
  }) async {
    if (_selectedImages.isEmpty) return;
    final storage = _client.storage.from('ad-images');
    final uploadedPaths = <String>[];
    final metadata = <Map<String, dynamic>>[];
    try {
      for (var i = 0; i < _selectedImages.length; i++) {
        final image = _selectedImages[i];
        final path = '$userId/$adId/${DateTime.now().microsecondsSinceEpoch}_$i.${image.extension}';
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
        metadata.add({
          'ad_id': adId,
          'owner_id': userId,
          'storage_path': path,
          'sort_order': i,
        });
      }
      await _client.from('ad_images').insert(metadata);
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try {
          await storage.remove(uploadedPaths);
        } catch (_) {
          // Keep the original upload/database error for the user.
        }
      }
      rethrow;
    }
  }

  Future<void> _saveDraft() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedImages.isEmpty) {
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
      final price = double.parse(_price.text.trim().replaceAll(',', '.'));
      if (_draftAdId == null) {
        _draftAdId = (await _client.from('ads').insert({
          'owner_id': user.id,
          'category_id': _categoryId,
          'wilaya_code': _wilayaCode,
          'commune_id': _communeId,
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'price_dzd': price,
          'condition': _condition,
          'status': 'draft',
        }).select('id').single())['id'] as String;
      } else {
        await _client.from('ads').update({
          'category_id': _categoryId,
          'wilaya_code': _wilayaCode,
          'commune_id': _communeId,
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'price_dzd': price,
          'condition': _condition,
        }).eq('id', _draftAdId!).eq('owner_id', user.id);
      }
      await _uploadSelectedImages(adId: _draftAdId!, userId: user.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline),
          title: Text(isArabic ? 'تم حفظ المسودة' : 'Brouillon enregistré'),
          content: Text(isArabic
              ? 'حُفظ إعلانك كمسودة مع الصور. لم يُنشر بعد؛ يمكنك متابعة إجراءات الدفع بعد ذلك.'
              : 'Votre annonce et ses photos sont enregistrées comme brouillon. Elle n’est pas publiée ; vous pourrez ensuite soumettre le paiement CCP ou BaridiMob.'),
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
      _showMessage(isArabic ? 'أدخل سعراً صحيحاً.' : 'Saisissez un prix valide.');
    } on PostgrestException catch (error) {
      _showMessage(_draftAdId == null
          ? (isArabic
              ? 'تعذر حفظ الإعلان: ${error.message}'
              : 'Enregistrement impossible : ${error.message}')
          : (isArabic
              ? 'الإعلان محفوظ كمسودة، لكن تعذر تسجيل الصور: ${error.message}. أعد المحاولة.'
              : 'Le brouillon est conservé, mais les photos n’ont pas été enregistrées : ${error.message}. Réessayez.'));
    } catch (_) {
      _showMessage(isArabic
          ? 'تعذر رفع الصور. بقي الإعلان محفوظاً كمسودة؛ أعد المحاولة لإكمال رفع الصور.'
          : 'Échec du téléversement des photos. Le brouillon est conservé ; réessayez pour terminer l’envoi.');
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
          title: Text(isArabic ? 'إضافة إعلان' : 'Nouvelle annonce'),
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
                              maxLength: 5000,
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
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(
                                labelText: isArabic ? 'السعر بالدينار الجزائري' : 'Prix en DZD',
                                suffixText: 'DA',
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final number = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
                                if (number == null || !number.isFinite || number < 0) {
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
                                DropdownMenuItem(value: 'for_parts', child: Text(isArabic ? 'للإصلاح / قطع غيار' : 'À réparer / pièces')),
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
                              onPressed: _saving || _selectedImages.length >= 10 ? null : _pickImages,
                              icon: const Icon(Icons.add_photo_alternate_outlined),
                              label: Text(isArabic ? 'اختيار الصور' : 'Choisir des photos'),
                            ),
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
                                          ? 'سيُحفظ الإعلان كمسودة أولاً. لن يظهر للناس حتى ترفع الصور ووصل الدفع وتتم مراجعة الإدارة والموافقة.'
                                          : 'L’annonce sera d’abord enregistrée en brouillon. Elle ne sera visible qu’après ajout des photos, vérification du paiement et validation administrative.'),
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
                              label: Text(isArabic ? 'حفظ كمسودة' : 'Enregistrer le brouillon'),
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
