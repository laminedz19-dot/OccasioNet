import 'dart:async';
import 'dart:ui' as ui;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/messaging_repository.dart';
import 'chat_page.dart';

class MessagingPage extends StatefulWidget {
  const MessagingPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<MessagingPage> createState() => _MessagingPageState();
}

class _MessagingPageState extends State<MessagingPage> {
  late Future<List<Map<String, dynamic>>> _conversations;
  late final RealtimeChannel _inboxChannel;

  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _reload();
    final userId = Supabase.instance.client.auth.currentUser?.id ?? 'guest';
    _inboxChannel = Supabase.instance.client
        .channel('listing-inbox-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'listing_messages',
          callback: (_) {
            if (mounted) unawaited(_refresh());
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    unawaited(Supabase.instance.client.removeChannel(_inboxChannel));
    super.dispose();
  }

  void _reload() {
    _conversations = MessagingRepository(Supabase.instance.client).getConversations();
  }

  Future<void> _refresh() async {
    setState(_reload);
    try {
      await _conversations;
    } catch (_) {
      // FutureBuilder displays the error state.
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: Text(isArabic ? 'الرسائل' : 'Messages'),
            actions: [
              IconButton(
                tooltip: isArabic ? 'تحديث' : 'Actualiser',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _conversations,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 250),
                      const Center(child: CircularProgressIndicator()),
                    ],
                  );
                }
                if (snapshot.hasError) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 100),
                      Text(
                        isArabic
                            ? 'تعذر تحميل الرسائل. تحقق من الاتصال وحاول مجدداً.'
                            : 'Impossible de charger les messages. Réessayez.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }
                final items = snapshot.data ?? const [];
                if (items.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 110),
                      const Icon(Icons.chat_bubble_outline, size: 54),
                      const SizedBox(height: 14),
                      Text(
                        isArabic ? 'لا توجد محادثات بعد.' : 'Aucune conversation pour le moment.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isArabic
                            ? 'يمكنك مراسلة البائع من صفحة تفاصيل الإعلان.'
                            : 'Vous pouvez contacter le vendeur depuis la fiche d’une annonce.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final row = items[index];
                    final listing = row['listings'];
                    final title = listing is Map
                        ? (listing['title'] ?? '').toString()
                        : (isArabic ? 'إعلان' : 'Annonce');
                    final rawMessages = row['listing_messages'];
                    final latest = rawMessages is List && rawMessages.isNotEmpty
                        ? rawMessages.first
                        : null;
                    final preview = latest is Map
                        ? (latest['body'] ?? '').toString()
                        : (isArabic ? 'ابدأ المحادثة الآن' : 'Démarrer la discussion');
                    final rawDate = latest is Map ? latest['created_at'] : null;
                    final parsedDate = rawDate == null
                        ? null
                        : DateTime.tryParse(rawDate.toString());
                    final dateLabel = parsedDate == null
                        ? ''
                        : DateFormat('dd/MM HH:mm').format(parsedDate.toLocal());
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.chat_outlined)),
                        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
                        isThreeLine: dateLabel.isNotEmpty,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (dateLabel.isNotEmpty)
                              Text(dateLabel, style: Theme.of(context).textTheme.labelSmall),
                            const SizedBox(width: 6),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ChatPage(
                              conversationId: row['id'].toString(),
                              listingTitle: title,
                              locale: widget.locale,
                            ),
                          ),
                        ).then((_) => _refresh()),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      );
}
