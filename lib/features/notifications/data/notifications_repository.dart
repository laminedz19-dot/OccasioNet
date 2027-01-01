import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsRepository {
  NotificationsRepository(this._client);

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Authentication is required.');
    return user.id;
  }

  Future<List<Map<String, dynamic>>> getNotifications() async {
    final rows = await _client
        .from('user_notifications')
        .select('id,type,title,body,data,read_at,created_at')
        .eq('user_id', _userId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> markRead(String notificationId) async {
    await _client
        .from('user_notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', notificationId)
        .eq('user_id', _userId)
        .isFilter('read_at', null);
  }
}
