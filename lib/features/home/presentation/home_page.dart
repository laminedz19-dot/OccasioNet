import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../auth/presentation/auth_page.dart';
import '../../ads/presentation/create_ad_page.dart';
import '../../ads/presentation/ad_details_page.dart';
import '../../favorites/presentation/favorites_page.dart';
import '../../messaging/presentation/messaging_page.dart';
import '../../categories/data/category_repository.dart';
import '../../categories/domain/category.dart';
import '../../profile/presentation/profile_page.dart';
import '../../locations/data/location_repository.dart';
import '../../locations/domain/wilaya.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    required this.locale,
    required this.onToggleLocale,
    required this.onToggleTheme,
    super.key,
  });

  final Locale locale;
  final VoidCallback onToggleLocale;
  final VoidCallback onToggleTheme;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<MarketplaceCategory>> _categories;
  late Future<List<Map<String, dynamic>>> _ads;
  late Future<List<Wilaya>> _wilayas;
  String? _selectedWilayaCode;
  String? _selectedCommuneId;
  List<Commune> _communes = const [];
  bool _loadingCommunes = false;
  final TextEditingController _searchController = TextEditingController();
  String? _selectedCategoryId;
  String? _selectedCondition;
  String _sortOrder = 'newest';
  bool _hasMoreAds = true;
  bool _loadingMoreAds = false;
  int _adsGeneration = 0;

  bool get isArabic => widget.locale.languageCode == 'ar';
  bool get _configured => AppConfig.hasSupabaseConfiguration;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    _adsGeneration++;
    _loadingMoreAds = false;
    _hasMoreAds = true;
    if (!_configured) {
      _categories = Future.value(const []);
      _ads = Future.value(const []);
      _wilayas = Future.value(const []);
      return;
    }
    final client = Supabase.instance.client;
    _categories = CategoryRepository(client).getActiveCategories();
    _wilayas = LocationRepository(client).getWilayas();
    _ads = _loadAds(client);
  }

  Future<List<Map<String, dynamic>>> _loadAds(SupabaseClient client) async {
    final rows = await client
        .from('listings')
        .select(
          'id,category_id,wilaya_code,commune_id,title,description,price_dzd,price,condition,created_at,'
          'image_urls,categories(name_ar,name_fr)',
        )
        .eq('status', 'published')
        .order('created_at', ascending: false)
        .limit(60);
    _hasMoreAds = rows.length == 60;
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _loadMoreAds() async {
    if (_loadingMoreAds || !_hasMoreAds || !_configured) return;
    final generation = _adsGeneration;
    final adsFuture = _ads;
    setState(() => _loadingMoreAds = true);
    try {
      final current = await adsFuture;
      if (!mounted || generation != _adsGeneration) return;
      final client = Supabase.instance.client;
      final start = current.length;
      final rows = await client
          .from('listings')
          .select(
            'id,category_id,wilaya_code,commune_id,title,description,price_dzd,price,condition,created_at,'
            'image_urls,categories(name_ar,name_fr)',
          )
          .eq('status', 'published')
          .order('created_at', ascending: false)
          .range(start, start + 59);
      final next = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      if (!mounted || generation != _adsGeneration) return;
      setState(() {
        _ads = Future.value([...current, ...next]);
        _hasMoreAds = next.length == 60;
      });
    } catch (_) {
      if (!mounted || generation != _adsGeneration) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر تحميل المزيد من الإعلانات. حاول مجدداً.'
            : 'Impossible de charger plus d’annonces. Réessayez.')),
      );
    } finally {
      if (mounted && generation == _adsGeneration) {
        setState(() => _loadingMoreAds = false);
      }
    }
  }

  Future<void> _refresh() async {
    setState(_reload);
    try {
      await Future.wait([_categories, _ads, _wilayas]);
    } catch (_) {
      // The FutureBuilders below render a localized retry state.
    }
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _selectedCategoryId = null;
      _selectedCondition = null;
      _selectedWilayaCode = null;
      _selectedCommuneId = null;
      _communes = const [];
      _loadingCommunes = false;
      _sortOrder = 'newest';
    });
  }

  void _openAccount(BuildContext context) {
    final signedIn = _configured &&
        Supabase.instance.client.auth.currentUser != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => signedIn
            ? ProfilePage(locale: widget.locale)
            : const AuthPage(),
      ),
    );
  }

  void _openCreateAd(BuildContext context) {
    final signedIn = _configured &&
        Supabase.instance.client.auth.currentUser != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => signedIn
            ? CreateAdPage(locale: widget.locale)
            : const AuthPage(),
      ),
    );
  }

  void _openMessages(BuildContext context) {
    final signedIn = _configured &&
        Supabase.instance.client.auth.currentUser != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => signedIn
            ? MessagingPage(locale: widget.locale)
            : const AuthPage(),
      ),
    );
  }

  void _openFavorites(BuildContext context) {
    final signedIn = _configured &&
        Supabase.instance.client.auth.currentUser != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => signedIn
            ? FavoritesPage(locale: widget.locale)
            : const AuthPage(),
      ),
    );
  }

  Future<void> _onWilayaChanged(String? code) async {
    setState(() {
      _selectedWilayaCode = code;
      _selectedCommuneId = null;
      _communes = const [];
      _loadingCommunes = code != null;
    });
    if (code == null || !_configured) return;
    try {
      final rows = await LocationRepository(Supabase.instance.client).getCommunes(code);
      if (!mounted || _selectedWilayaCode != code) return;
      setState(() {
        _communes = rows;
        _loadingCommunes = false;
      });
    } catch (_) {
      if (!mounted || _selectedWilayaCode != code) return;
      setState(() => _loadingCommunes = false);
    }
  }

  List<Map<String, dynamic>> _visibleAds(
    List<Map<String, dynamic>> ads,
  ) {
    final query = _searchController.text.trim().toLowerCase();
    final visible = ads.where((ad) {
      final categoryMatches = _selectedCategoryId == null ||
          (ad['category_id']?.toString() == _selectedCategoryId);
      final conditionMatches = _selectedCondition == null ||
          ad['condition']?.toString() == _selectedCondition;
      final wilayaMatches = _selectedWilayaCode == null ||
          ad['wilaya_code']?.toString().padLeft(2, '0') == _selectedWilayaCode;
      final communeMatches = _selectedCommuneId == null ||
          ad['commune_id']?.toString() == _selectedCommuneId;
      final title = (ad['title'] ?? '').toString().toLowerCase();
      final description = (ad['description'] ?? '').toString().toLowerCase();
      final category = _adCategoryName(ad).toLowerCase();
      final searchMatches = query.isEmpty ||
          title.contains(query) ||
          description.contains(query) ||
          category.contains(query);
      return categoryMatches && conditionMatches && wilayaMatches && communeMatches && searchMatches;
    }).toList();

    num priceOf(Map<String, dynamic> ad) =>
        (ad['price_dzd'] as num?) ?? (ad['price'] as num?) ?? 0;
    switch (_sortOrder) {
      case 'price_asc':
        visible.sort((a, b) => priceOf(a).compareTo(priceOf(b)));
        break;
      case 'price_desc':
        visible.sort((a, b) => priceOf(b).compareTo(priceOf(a)));
        break;
      default:
        visible.sort((a, b) => (b['created_at'] ?? '')
            .toString()
            .compareTo((a['created_at'] ?? '').toString()));
        break;
    }
    return visible;
  }

  String _categoryName(MarketplaceCategory category) =>
      isArabic ? category.nameAr : (category.nameFr ?? category.nameAr);

  String _adCategoryName(Map<String, dynamic> ad) {
    final category = ad['categories'];
    if (category is! Map) return '';
    return isArabic
        ? (category['name_ar'] ?? '').toString()
        : (category['name_fr'] ?? category['name_ar'] ?? '').toString();
  }

  String _conditionLabel(String? condition) {
    const ar = {
      'new': 'جديد',
      'like_new': 'شبه جديد',
      'good': 'حالة جيدة',
      'fair': 'مستعمل',
      'for_parts': 'للإصلاح',
    };
    const fr = {
      'new': 'Neuf',
      'like_new': 'Comme neuf',
      'good': 'Bon état',
      'fair': 'État correct',
      'for_parts': 'Pour pièces',
    };
    return (isArabic ? ar : fr)[condition] ??
        (isArabic ? 'حالة غير محددة' : 'État non précisé');
  }

  Widget _buildAdCard(BuildContext context, Map<String, dynamic> ad) {
    final theme = Theme.of(context);
    final rawImages = ad['image_urls'];
    final imageUrl = rawImages is List && rawImages.isNotEmpty
        ? rawImages.first?.toString()
        : null;
    final priceValue = (ad['price_dzd'] as num?) ?? (ad['price'] as num?) ?? 0;
    final price = priceValue.toStringAsFixed(0);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => AdDetailsPage(adId: ad['id'].toString(), locale: widget.locale),
        )),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.25,
            child: imageUrl == null
                ? Container(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Icon(
                      Icons.image_outlined,
                      size: 42,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                : Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Icon(Icons.broken_image_outlined, size: 38),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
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
                const SizedBox(height: 4),
                Text(
                  _adCategoryName(ad),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 5),
                Text(
                  _conditionLabel(ad['condition']?.toString()),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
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
    final theme = Theme.of(context);
    final signedIn = _configured &&
        Supabase.instance.client.auth.currentUser != null;

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'OccasioNet',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: signedIn
                  ? (isArabic ? 'حسابي' : 'Mon compte')
                  : (isArabic ? 'تسجيل الدخول أو إنشاء حساب' : 'Connexion / Inscription'),
              onPressed: () => _openAccount(context),
              icon: Icon(
                signedIn ? Icons.account_circle_outlined : Icons.person_outline,
              ),
            ),
            IconButton(
              tooltip: isArabic ? 'تغيير اللغة' : 'Changer la langue',
              onPressed: widget.onToggleLocale,
              icon: const Icon(Icons.translate),
            ),
            IconButton(
              tooltip: isArabic ? 'تغيير المظهر' : 'Changer le thème',
              onPressed: widget.onToggleTheme,
              icon: const Icon(Icons.contrast_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              theme.colorScheme.primary,
                              theme.colorScheme.tertiary,
                            ],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isArabic
                                  ? 'بيع، اشترِ، وأعد الاستخدام'
                                  : 'Vendez, achetez, réutilisez',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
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
                              controller: _searchController,
                              onChanged: (_) => setState(() {}),
                              textDirection:
                                  isArabic ? TextDirection.rtl : TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: isArabic
                                    ? 'ابحث عن منتج أو إعلان...'
                                    : 'Rechercher un produit ou une annonce...',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _searchController.text.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: isArabic ? 'مسح البحث' : 'Effacer',
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() {});
                                        },
                                        icon: const Icon(Icons.close),
                                      ),
                                filled: true,
                                fillColor: Colors.white,
                                hintStyle: TextStyle(color: Colors.grey.shade600),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        isArabic ? 'تصفح حسب الفئة' : 'Explorer les catégories',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 44,
                        child: FutureBuilder<List<MarketplaceCategory>>(
                          future: _categories,
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return Center(
                                child: Text(
                                  isArabic
                                      ? 'تعذر تحميل الفئات. اسحب للتحديث.'
                                      : 'Catégories indisponibles. Tirez pour actualiser.',
                                ),
                              );
                            }
                            if (!snapshot.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }
                            final categories = snapshot.data!;
                            return ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(end: 8),
                                  child: ChoiceChip(
                                    label: Text(isArabic ? 'الكل' : 'Tout'),
                                    selected: _selectedCategoryId == null,
                                    onSelected: (_) => setState(
                                      () => _selectedCategoryId = null,
                                    ),
                                  ),
                                ),
                                ...categories.map(
                                  (category) => Padding(
                                    padding: const EdgeInsetsDirectional.only(end: 8),
                                    child: ChoiceChip(
                                      label: Text(_categoryName(category)),
                                      selected: _selectedCategoryId == category.id,
                                      onSelected: (_) => setState(
                                        () => _selectedCategoryId =
                                            _selectedCategoryId == category.id
                                                ? null
                                                : category.id,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      FutureBuilder<List<Wilaya>>(
                        future: _wilayas,
                        builder: (context, snapshot) {
                          if (!snapshot.hasData || snapshot.hasError) {
                            return const SizedBox.shrink();
                          }
                          final wilayas = snapshot.data!;
                          return DropdownButtonFormField<String>(
                            initialValue: _selectedWilayaCode,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: isArabic ? 'تصفية حسب الولاية' : 'Filtrer par wilaya',
                              prefixIcon: const Icon(Icons.location_on_outlined),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              DropdownMenuItem<String>(
                                value: null,
                                child: Text(isArabic ? 'كل الولايات' : 'Toutes les wilayas'),
                              ),
                              ...wilayas.map((wilaya) => DropdownMenuItem<String>(
                                value: wilaya.code,
                                child: Text(
                                  '${wilaya.code} - ${isArabic ? wilaya.nameAr : (wilaya.nameFr ?? wilaya.nameAr)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )),
                            ],
                            onChanged: _onWilayaChanged,
                          );
                        },
                      ),
                      if (_selectedWilayaCode != null) ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedCommuneId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: isArabic ? 'تصفية حسب البلدية' : 'Filtrer par commune',
                            prefixIcon: const Icon(Icons.location_city_outlined),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            DropdownMenuItem<String>(
                              value: null,
                              child: Text(isArabic ? 'كل بلديات الولاية' : 'Toutes les communes'),
                            ),
                            ..._communes.map((commune) => DropdownMenuItem<String>(
                              value: commune.id,
                              child: Text(
                                isArabic ? commune.nameAr : (commune.nameFr ?? commune.nameAr),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                          ],
                          onChanged: _loadingCommunes ? null : (value) => setState(() => _selectedCommuneId = value),
                        ),
                        if (_loadingCommunes)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: LinearProgressIndicator(),
                          ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        isArabic ? 'تصفية حسب الحالة' : 'Filtrer par état',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _conditionChip(null, isArabic ? 'الكل' : 'Tous'),
                          _conditionChip('new', isArabic ? 'جديد' : 'Neuf'),
                          _conditionChip('like_new', isArabic ? 'شبه جديد' : 'Comme neuf'),
                          _conditionChip('good', isArabic ? 'جيد' : 'Bon état'),
                          _conditionChip('fair', isArabic ? 'مستعمل' : 'État correct'),
                          _conditionChip('for_parts', isArabic ? 'للإصلاح' : 'Pour pièces'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _sortOrder,
                        decoration: InputDecoration(
                          labelText: isArabic ? 'ترتيب الإعلانات' : 'Trier les annonces',
                          prefixIcon: const Icon(Icons.sort),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'newest',
                            child: Text(isArabic ? 'الأحدث أولاً' : 'Plus récentes'),
                          ),
                          DropdownMenuItem(
                            value: 'price_asc',
                            child: Text(isArabic ? 'السعر: من الأقل إلى الأعلى' : 'Prix croissant'),
                          ),
                          DropdownMenuItem(
                            value: 'price_desc',
                            child: Text(isArabic ? 'السعر: من الأعلى إلى الأقل' : 'Prix décroissant'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _sortOrder = value);
                        },
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isArabic ? 'الإعلانات الحديثة' : 'Annonces récentes',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: isArabic ? 'تحديث' : 'Actualiser',
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _ads,
                  builder: (context, snapshot) {
                    if (!_configured) {
                      return SliverToBoxAdapter(
                        child: _emptyState(
                          context,
                          isArabic
                              ? 'اربط OccasioNet بقاعدة البيانات لعرض الإعلانات.'
                              : 'Connectez OccasioNet à la base de données pour afficher les annonces.',
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return SliverToBoxAdapter(
                        child: _emptyState(
                          context,
                          isArabic
                              ? 'تعذر تحميل الإعلانات. اسحب للأسفل لإعادة المحاولة.'
                              : 'Impossible de charger les annonces. Tirez pour réessayer.',
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      );
                    }
                    final ads = _visibleAds(snapshot.data!);
                    if (ads.isEmpty) {
                      return SliverToBoxAdapter(
                        child: _emptyState(
                          context,
                          isArabic
                              ? 'لا توجد إعلانات مطابقة حالياً.'
                              : 'Aucune annonce correspondante pour le moment.',
                          onReset: _resetFilters,
                        ),
                      );
                    }
                    return SliverGrid(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _buildAdCard(context, ads[index]),
                        childCount: ads.length,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: .68,
                      ),
                    );
                  },
                ),
              ),
              if (_hasMoreAds)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Center(
                      child: OutlinedButton.icon(
                        onPressed: _loadingMoreAds ? null : _loadMoreAds,
                        icon: _loadingMoreAds
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.expand_more),
                        label: Text(_loadingMoreAds
                            ? (isArabic ? 'جارٍ التحميل...' : 'Chargement...')
                            : (isArabic ? 'تحميل المزيد' : 'Charger plus')),
                      ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: 0,
          onDestinationSelected: (index) {
            if (index == 1) _openFavorites(context);
            if (index == 2) _openCreateAd(context);
            if (index == 3) _openMessages(context);
            if (index == 4) _openAccount(context);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              label: isArabic ? 'الرئيسية' : 'Accueil',
            ),
            NavigationDestination(
              icon: const Icon(Icons.favorite_border),
              label: isArabic ? 'المفضلة' : 'Favoris',
            ),
            NavigationDestination(
              icon: const Icon(Icons.add_circle_outline),
              label: isArabic ? 'أضف إعلاناً' : 'Publier',
            ),
            NavigationDestination(
              icon: const Icon(Icons.chat_bubble_outline),
              label: isArabic ? 'الرسائل' : 'Messages',
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              label: isArabic ? 'حسابي' : 'Compte',
            ),
          ],
        ),
      ),
    );
  }

  Widget _conditionChip(String? value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _selectedCondition == value,
      onSelected: (_) => setState(() => _selectedCondition = value),
    );
  }

  Widget _emptyState(
    BuildContext context,
    String message, {
    VoidCallback? onReset,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  color: theme.colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(message)),
              ],
            ),
            if (onReset != null) ...[
              const SizedBox(height: 14),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: Text(isArabic ? 'مسح البحث والمرشحات' : 'Effacer la recherche et les filtres'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
