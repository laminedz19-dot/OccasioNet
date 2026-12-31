import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/category.dart';

class CategoryRepository {
  CategoryRepository(this._client);

  final SupabaseClient _client;

  Future<List<MarketplaceCategory>> getActiveCategories() async {
    final rows = await _client
        .from('categories')
        .select('id,slug,name_ar,name_fr,is_active,sort_order')
        .eq('is_active', true)
        .order('sort_order');
    return rows.map(MarketplaceCategory.fromJson).toList(growable: false);
  }
}
