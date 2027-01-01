import 'package:supabase_flutter/supabase_flutter.dart';

class MessagingRepository {
  MessagingRepository(this._client);

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Authentication is required.');
    return user.id;
  }

  Future<List<Map<String, dynamic>>> getConversations() async {
    final rows = await _client
        .from('listing_conversations')
        .select('id,listing_id,buyer_id,seller_id,created_at,listings(title),listing_messages(body,created_at,sender_id)')
        .or('buyer_id.eq.$_userId,seller_id.eq.$_userId')
        .order('created_at', referencedTable: 'listing_messages', ascending: false)
        .limit(1, referencedTable: 'listing_messages')
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<String> getOrCreateConversation({
    required String listingId,
    required String sellerId,
  }) async {
    final userId = _userId;
    if (userId == sellerId) {
      throw StateError('You cannot message yourself.');
    }

    final existing = await _client
        .from('listing_conversations')
        .select('id')
        .eq('listing_id', listingId)
        .eq('buyer_id', userId)
        .maybeSingle();
    if (existing != null) return existing['id'].toString();

    try {
      final created = await _client
          .from('listing_conversations')
          .insert({
            'listing_id': listingId,
            'buyer_id': userId,
            'seller_id': sellerId,
          })
          .select('id')
          .single();
      return created['id'].toString();
    } catch (_) {
      // A concurrent tap/device may have created the unique conversation.
      final raced = await _client
          .from('listing_conversations')
          .select('id')
          .eq('listing_id', listingId)
          .eq('buyer_id', userId)
          .maybeSingle();
      if (raced != null) return raced['id'].toString();
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getMessages(String conversationId) async {
    final rows = await _client
        .from('listing_messages')
        .select('id,sender_id,body,created_at,read_at')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList().reversed.toList();
  }

  Future<void> markConversationRead(String conversationId) async {
    await _client
        .from('listing_messages')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('conversation_id', conversationId)
        .neq('sender_id', _userId)
        .isFilter('read_at', null);
  }

  Future<Map<String, dynamic>?> getReviewContext(String conversationId) async {
    final row = await _client
        .from('listing_conversations')
        .select('listing_id,buyer_id,seller_id,listings(status,title)')
        .eq('id', conversationId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<bool> hasReviewedListing(String listingId) async {
    final result = await _client.rpc(
      'has_current_user_reviewed_listing',
      params: {'p_listing_id': listingId},
    );
    return result == true;
  }

  Future<void> submitSellerReview({
    required String listingId,
    required String sellerId,
    required int rating,
    required String comment,
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError('Rating must be between 1 and 5.');
    }
    final text = comment.trim();
    if (text.length > 500) {
      throw ArgumentError('Review must be 500 characters or fewer.');
    }
    await _client.from('listing_reviews').insert({
      'listing_id': listingId,
      'reviewer_id': _userId,
      'seller_id': sellerId,
      'rating': rating,
      'comment': text.isEmpty ? null : text,
    });
  }

  Future<Map<String, bool>> getConversationBlockStatus(
    String conversationId,
  ) async {
    final response = await _client.rpc(
      'get_conversation_block_status',
      params: {'p_conversation_id': conversationId},
    );
    if (response is! List || response.isEmpty || response.first is! Map) {
      throw StateError('Conversation block status is unavailable.');
    }
    final row = Map<String, dynamic>.from(response.first as Map);
    return {
      'blocked_by_me': row['blocked_by_me'] == true,
      'blocked_me': row['blocked_me'] == true,
    };
  }

  Future<void> blockUser(String otherUserId) async {
    if (otherUserId == _userId) {
      throw StateError('You cannot block yourself.');
    }
    await _client.from('user_blocks').insert({
      'blocker_id': _userId,
      'blocked_user_id': otherUserId,
    });
  }

  Future<void> unblockUser(String otherUserId) async {
    await _client
        .from('user_blocks')
        .delete()
        .eq('blocker_id', _userId)
        .eq('blocked_user_id', otherUserId);
  }

  Future<void> sendMessage(String conversationId, String body) async {
    final text = body.trim();
    if (text.isEmpty || text.length > 2000) {
      throw ArgumentError('Message must contain between 1 and 2000 characters.');
    }
    await _client.from('listing_messages').insert({
      'conversation_id': conversationId,
      'sender_id': _userId,
      'body': text,
    });
  }
}
