import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/category.dart';

class CategoryRepository {
  CategoryRepository(this._client);

  final SupabaseClient _client;

  Future<List<MarketplaceCategory>> getActiveCategories() async {
    final rows = await _client
        .from('categories')
        .select('id,slug,name_ar,name_fr,parent_id')
        .eq('is_active', true)
        .isFilter('parent_id', null)
        .order('sort_order');
    return rows.map(MarketplaceCategory.fromJson).toList(growable: false);
  }
}
