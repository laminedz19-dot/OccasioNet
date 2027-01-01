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
  late final RealtimeChannel _messageChannel;

  bool get isArabic => widget.locale.languageCode == 'ar';
  MessagingRepository get _repository =>
      MessagingRepository(Supabase.instance.client);

  @override
  void initState() {
    super.initState();
    _reload();
    unawaited(_markReadAndRefresh());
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

  Future<void> _markReadAndRefresh() async {
    try {
      await _repository.markConversationRead(widget.conversationId);
      if (mounted) await _refresh();
    } catch (_) {
      // The chat remains usable if read receipts are not yet deployed.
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
    if (body.isEmpty) return;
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
            IconButton(
              tooltip: isArabic ? 'تحديث الرسائل' : 'Actualiser',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Column(
          children: [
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
                      onPressed: _sending ? null : _send,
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
