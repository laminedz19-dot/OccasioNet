import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../ads/presentation/ad_details_page.dart';
import '../../messaging/presentation/chat_page.dart';
import '../../payments/presentation/payment_requests_page.dart';
import '../data/notifications_repository.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late Future<List<Map<String, dynamic>>> _notifications;
  late final RealtimeChannel _channel;

  bool get isArabic => widget.locale.languageCode == 'ar';
  NotificationsRepository get _repository =>
      NotificationsRepository(Supabase.instance.client);

  @override
  void initState() {
    super.initState();
    _notifications = _repository.getNotifications();
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId != null) {
      _channel = Supabase.instance.client
          .channel('user-notifications-$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'user_notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) {
              if (mounted) unawaited(_refresh());
            },
          )
          .subscribe();
    } else {
      _channel = Supabase.instance.client.channel('user-notifications-guest');
    }
  }

  @override
  void dispose() {
    unawaited(Supabase.instance.client.removeChannel(_channel));
    super.dispose();
  }

  Future<void> _refresh() async {
    final next = _repository.getNotifications();
    setState(() => _notifications = next);
    try {
      await next;
    } catch (_) {
      // FutureBuilder displays the retry state.
    }
  }

  String _dateLabel(dynamic raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }

  Future<void> _openNotification(Map<String, dynamic> notification) async {
    final id = notification['id']?.toString();
    if (id != null && notification['read_at'] == null) {
      try {
        await _repository.markRead(id);
      } catch (_) {
        // Opening the notification should still work if read state fails.
      }
    }
    if (!mounted) return;
    await _refresh();
    if (!mounted) return;

    final data = notification['data'];
    final payload = data is Map ? data : const <String, dynamic>{};
    final type = notification['type']?.toString();
    if (type == 'new_message') {
      final conversationId = payload['conversation_id']?.toString();
      if (conversationId == null || conversationId.isEmpty) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(
            conversationId: conversationId,
            listingTitle: payload['listing_title']?.toString() ??
                notification['body']?.toString() ??
                (isArabic ? 'محادثة' : 'Conversation'),
            locale: widget.locale,
          ),
        ),
      );
    } else if (const {
      'listing_published',
      'listing_rejected',
      'listing_hidden',
      'listing_sold',
      'listing_paused',
    }.contains(type)) {
      final listingId = payload['listing_id']?.toString();
      if (listingId == null || listingId.isEmpty) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AdDetailsPage(
            adId: listingId,
            locale: widget.locale,
            ownerView: true,
          ),
        ),
      );
    } else if (type == 'payment_approved' || type == 'payment_rejected') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PaymentRequestsPage(locale: widget.locale),
        ),
      );
    }
  }

  String _notificationTitle(String? type, String? fallback) {
    if (isArabic) return fallback ?? 'إشعار';
    switch (type) {
      case 'new_message':
        return 'Nouveau message';
      case 'listing_published':
        return 'Votre annonce est publiée';
      case 'listing_rejected':
        return 'Votre annonce doit être modifiée';
      case 'listing_hidden':
        return 'Votre annonce a été masquée';
      case 'listing_sold':
        return 'Statut de votre annonce mis à jour';
      case 'listing_paused':
        return 'Votre annonce a été mise en pause';
      case 'payment_approved':
        return 'Paiement approuvé';
      case 'payment_rejected':
        return 'Paiement refusé';
      default:
        return 'Notification';
    }
  }

  IconData _icon(String? type) {
    switch (type) {
      case 'new_message':
        return Icons.chat_bubble_outline;
      case 'listing_published':
        return Icons.check_circle_outline;
      case 'listing_rejected':
      case 'listing_hidden':
        return Icons.warning_amber_outlined;
      case 'listing_sold':
        return Icons.sell_outlined;
      case 'listing_paused':
        return Icons.pause_circle_outline;
      case 'payment_approved':
        return Icons.payments_outlined;
      case 'payment_rejected':
        return Icons.warning_amber_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: Text(isArabic ? 'الإشعارات' : 'Notifications'),
            actions: [
              IconButton(
                tooltip: isArabic ? 'تحديث' : 'Actualiser',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: FutureBuilder<List<Map<String, dynamic>>>(
            future: _notifications,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 42),
                        const SizedBox(height: 12),
                        Text(
                          isArabic
                              ? 'تعذر تحميل الإشعارات. تحقق من الاتصال.'
                              : 'Impossible de charger les notifications.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh),
                          label: Text(isArabic ? 'إعادة المحاولة' : 'Réessayer'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final items = snapshot.data ?? const [];
              if (items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.notifications_none,
                            size: 54,
                            color: Theme.of(context).colorScheme.outline),
                        const SizedBox(height: 12),
                        Text(isArabic
                            ? 'لا توجد إشعارات حالياً.'
                            : 'Aucune notification pour le moment.'),
                      ],
                    ),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final unread = item['read_at'] == null;
                    return Card(
                      child: ListTile(
                        onTap: () => _openNotification(item),
                        leading: CircleAvatar(
                          backgroundColor: unread
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(context).colorScheme.surfaceContainerHighest,
                          child: Icon(
                            _icon(item['type']?.toString()),
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          _notificationTitle(item['type']?.toString(), item['title']?.toString()),
                          style: TextStyle(
                            fontWeight: unread ? FontWeight.w800 : FontWeight.w500,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item['body']?.toString() ?? ''),
                              const SizedBox(height: 4),
                              Text(
                                _dateLabel(item['created_at']),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        trailing: unread
                            ? Icon(Icons.circle,
                                size: 10,
                                color: Theme.of(context).colorScheme.primary)
                            : null,
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      );
}
