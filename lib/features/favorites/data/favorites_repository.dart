import 'package:supabase_flutter/supabase_flutter.dart';

class FavoritesRepository {
  FavoritesRepository(this._client);

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Authentication is required.');
    }
    return user.id;
  }

  Future<List<Map<String, dynamic>>> getFavorites() async {
    final rows = await _client
        .from('listing_favorites')
        .select(
          'listing_id,created_at,'
          'listings!inner(id,title,description,price_dzd,price,condition,'
          'created_at,image_urls,categories(name_ar,name_fr))',
        )
        .eq('user_id', _userId)
        .eq('listings.status', 'published')
        .order('created_at', ascending: false);

    return rows
        .map((row) => Map<String, dynamic>.from(row))
        .where((row) => row['listings'] is Map)
        .toList(growable: false);
  }

  Future<bool> isFavorite(String listingId) async {
    final row = await _client
        .from('listing_favorites')
        .select('listing_id')
        .eq('user_id', _userId)
        .eq('listing_id', listingId)
        .maybeSingle();
    return row != null;
  }

  Future<void> addFavorite(String listingId) async {
    await _client.from('listing_favorites').insert({
      'user_id': _userId,
      'listing_id': listingId,
    });
  }

  Future<void> removeFavorite(String listingId) async {
    await _client
        .from('listing_favorites')
        .delete()
        .eq('user_id', _userId)
        .eq('listing_id', listingId);
  }
}
