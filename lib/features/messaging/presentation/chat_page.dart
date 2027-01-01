import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/messaging_repository.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({
    required this.conversationId,
    required this.listingTitle,
    required this.locale,
    super.key,
  });

  final String conversationId;
  final String listingTitle;
  final Locale locale;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  late Future<List<Map<String, dynamic>>> _messages;
  int _lastRenderedMessageCount = -1;
  bool _sending = false;
  bool _canReview = false;
  bool _reviewed = false;
  bool _reviewBusy = false;
  bool _blockBusy = false;
  bool _blockedByMe = false;
  bool _blockedMe = false;
  String? _otherUserId;
  String? _reviewListingId;
  String? _reviewSellerId;
  late final RealtimeChannel _messageChannel;

  bool get isArabic => widget.locale.languageCode == 'ar';
  MessagingRepository get _repository =>
      MessagingRepository(Supabase.instance.client);

  @override
  void initState() {
    super.initState();
    _reload();
    unawaited(_markReadAndRefresh());
    unawaited(_loadReviewEligibility());
    _messageChannel = Supabase.instance.client
        .channel('listing-messages-${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'listing_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (_) {
            if (mounted) unawaited(_markReadAndRefresh());
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'listing_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (_) {
            if (mounted) unawaited(_refresh());
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    unawaited(Supabase.instance.client.removeChannel(_messageChannel));
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _reload() {
    _messages = _repository.getMessages(widget.conversationId);
  }

  Future<void> _loadReviewEligibility() async {
    try {
      final conversation = await _repository.getReviewContext(widget.conversationId);
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (conversation == null || userId == null) return;
      final buyerId = conversation['buyer_id']?.toString();
      final sellerId = conversation['seller_id']?.toString();
      if (buyerId == null || sellerId == null) return;
      final otherUserId = buyerId == userId ? sellerId : buyerId;
      final blockStatus = await _repository.getConversationBlockStatus(
        widget.conversationId,
      );
      if (!mounted) return;
      setState(() {
        _otherUserId = otherUserId;
        _blockedByMe = blockStatus['blocked_by_me'] ?? false;
        _blockedMe = blockStatus['blocked_me'] ?? false;
      });

      final listing = conversation['listings'];
      final status = listing is Map ? listing['status']?.toString() : null;
      if (buyerId != userId || status != 'sold') return;
      final listingId = conversation['listing_id']?.toString();
      if (listingId == null) return;
      final reviewed = await _repository.hasReviewedListing(listingId);
      if (!mounted) return;
      setState(() {
        _reviewListingId = listingId;
        _reviewSellerId = sellerId;
        _reviewed = reviewed;
        _canReview = true;
      });
    } catch (_) {
      // Review and block metadata are optional; messaging remains available.
    }
  }

  Future<void> _toggleBlock() async {
    final otherUserId = _otherUserId;
    if (otherUserId == null || _blockBusy) return;
    setState(() => _blockBusy = true);
    try {
      if (_blockedByMe) {
        await _repository.unblockUser(otherUserId);
      } else {
        await _repository.blockUser(otherUserId);
      }
      if (!mounted) return;
      setState(() => _blockedByMe = !_blockedByMe);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_blockedByMe
            ? (isArabic ? 'تم حظر المستخدم. لن تتمكنوا من مراسلة بعضكما.' : 'Utilisateur bloqué. Vous ne pourrez plus échanger.')
            : (isArabic ? 'تم إلغاء الحظر.' : 'Blocage retiré.'))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر تحديث الحظر. حاول مجدداً.'
            : 'Impossible de modifier le blocage. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _blockBusy = false);
    }
  }

  Future<void> _writeSellerReview() async {
    if (!_canReview || _reviewed || _reviewBusy ||
        _reviewListingId == null || _reviewSellerId == null) {
      return;
    }
    final controller = TextEditingController();
    var rating = 5;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isArabic ? 'قيّم البائع' : 'Évaluer le vendeur'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(isArabic ? 'كيف كانت تجربتك مع البائع؟' : 'Comment s’est passée votre expérience ?'),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) => IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setDialogState(() => rating = index + 1),
                  icon: Icon(
                    index < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: Theme.of(context).colorScheme.secondary,
                    size: 30,
                  ),
                )),
              ),
              TextField(
                controller: controller,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: isArabic ? 'تعليق اختياري' : 'Commentaire facultatif',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(isArabic ? 'إلغاء' : 'Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop({
                'rating': rating,
                'comment': controller.text.trim(),
              }),
              child: Text(isArabic ? 'إرسال التقييم' : 'Envoyer'),
            ),
          ],
        ),
      ),
    );
    final comment = controller.text.trim();
    controller.dispose();
    if (result == null || !mounted) return;

    setState(() => _reviewBusy = true);
    try {
      await _repository.submitSellerReview(
        listingId: _reviewListingId!,
        sellerId: _reviewSellerId!,
        rating: result['rating'] as int,
        comment: comment,
      );
      if (!mounted) return;
      setState(() {
        _reviewed = true;
        _canReview = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'شكراً! تم إرسال تقييمك للبائع.'
            : 'Merci ! Votre évaluation a été envoyée.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر إرسال التقييم. ربما سبق أن قيّمت هذا الإعلان.'
            : 'Impossible d’envoyer l’évaluation. Vous l’avez peut-être déjà notée.')),
      );
    } finally {
      if (mounted) setState(() => _reviewBusy = false);
    }
  }

  Future<void> _markReadAndRefresh() async {
    try {
      await _repository.markConversationRead(widget.conversationId);
      if (mounted) await _refresh();
    } catch (_) {
      // The conversation remains usable if read receipts are not deployed yet.
    }
  }

  Future<void> _refresh() async {
    setState(_reload);
    try {
      await _messages;
    } catch (_) {
      // FutureBuilder renders the localized error state.
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    final body = _controller.text.trim();
    if (body.isEmpty || _blockedByMe || _blockedMe) return;
    setState(() => _sending = true);
    try {
      await _repository.sendMessage(widget.conversationId, body);
      if (!mounted) return;
      _controller.clear();
      setState(_reload);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر إرسال الرسالة. حاول مجدداً.'
            : 'Impossible d’envoyer le message. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToLatestMessage(int messageCount) {
    if (messageCount == _lastRenderedMessageCount) return;
    _lastRenderedMessageCount = messageCount;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  String _messageTimeLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.listingTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            if (_canReview)
              IconButton(
                tooltip: _reviewed
                    ? (isArabic ? 'تم تقييم البائع' : 'Vendeur évalué')
                    : (isArabic ? 'تقييم البائع' : 'Évaluer le vendeur'),
                onPressed: _reviewed || _reviewBusy ? null : _writeSellerReview,
                icon: _reviewBusy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_reviewed ? Icons.star_rounded : Icons.star_outline_rounded),
              ),
            if (_otherUserId != null)
              PopupMenuButton<String>(
                tooltip: isArabic ? 'خيارات المستخدم' : 'Options utilisateur',
                onSelected: (value) {
                  if (value == 'toggle-block') _toggleBlock();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'toggle-block',
                    child: Row(
                      children: [
                        Icon(_blockedByMe ? Icons.person_add_alt_1 : Icons.block),
                        const SizedBox(width: 10),
                        Text(_blockedByMe
                            ? (isArabic ? 'إلغاء حظر المستخدم' : 'Débloquer')
                            : (isArabic ? 'حظر المستخدم' : 'Bloquer')),
                      ],
                    ),
                  ),
                ],
              ),
            IconButton(
              tooltip: isArabic ? 'تحديث الرسائل' : 'Actualiser',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_blockedByMe || _blockedMe)
              Material(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _blockedByMe
                        ? (isArabic
                            ? 'لقد حظرت هذا المستخدم. ألغِ الحظر لإرسال الرسائل مجدداً.'
                            : 'Vous avez bloqué cet utilisateur. Débloquez-le pour envoyer des messages.')
                        : (isArabic
                            ? 'قام هذا المستخدم بحظرك. لا يمكنك إرسال رسائل جديدة إليه.'
                            : 'Cet utilisateur vous a bloqué. Vous ne pouvez plus lui envoyer de messages.'),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _messages,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(isArabic
                            ? 'تعذر تحميل المحادثة. تحقق من الاتصال وحاول مجدداً.'
                            : 'Impossible de charger la conversation. Réessayez.'),
                      ),
                    );
                  }
                  final messages = snapshot.data ?? const [];
                  _scrollToLatestMessage(messages.length);
                  if (messages.isEmpty) {
                    return Center(
                      child: Text(isArabic
                          ? 'ابدأ المحادثة برسالة حول هذا الإعلان.'
                          : 'Commencez la discussion à propos de cette annonce.'),
                    );
                  }
                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final mine = message['sender_id'] == userId;
                      return Align(
                        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 310),
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: mine
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(message['body']?.toString() ?? ''),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (mine) ...[
                                    Icon(
                                      message['read_at'] == null
                                          ? Icons.done
                                          : Icons.done_all,
                                      size: 13,
                                      color: message['read_at'] == null
                                          ? Theme.of(context).colorScheme.onSurfaceVariant
                                          : Theme.of(context).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    _messageTimeLabel(message['created_at']),
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        enabled: !_blockedByMe && !_blockedMe,
                        controller: _controller,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: isArabic ? 'اكتب رسالتك...' : 'Votre message...',
                          border: const OutlineInputBorder(),
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending || _blockedByMe || _blockedMe ? null : _send,
                      tooltip: isArabic ? 'إرسال' : 'Envoyer',
                      icon: _sending
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
