import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/wilaya.dart';

class LocationRepository {
  LocationRepository(this._client);

  final SupabaseClient _client;

  Future<List<Wilaya>> getWilayas() async {
    final rows = await _client
        .from('wilayas')
        .select('code,name_ar,name_latin')
        .order('code');
    return rows.map(Wilaya.fromJson).toList(growable: false);
  }

  Future<List<Commune>> getCommunes(String wilayaCode) async {
    final rows = await _client
        .from('communes')
        .select('id,wilaya_code,name_ar,name_latin')
        .eq('wilaya_code', int.parse(wilayaCode))
        .order('name_ar');
    return rows.map(Commune.fromJson).toList(growable: false);
  }
}
