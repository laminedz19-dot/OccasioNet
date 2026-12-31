import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../ads/presentation/my_listings_page.dart';
import '../../admin/presentation/admin_dashboard_page.dart';
import '../../notifications/presentation/notifications_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({required this.locale, super.key});

  final Locale locale;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _nameController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _isAdmin = false;
  String? _phone;
  String? _loadError;

  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _checkAdminRole();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _checkAdminRole() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final role = await Supabase.instance.client
          .from('user_roles')
          .select('role')
          .eq('user_id', user.id)
          .eq('role', 'admin')
          .maybeSingle();
      if (mounted) setState(() => _isAdmin = role != null);
    } catch (_) {
      // Keep the administrator entry hidden if role data is unavailable.
    }
  }

  Future<void> _loadProfile() async {
    if (!AppConfig.hasSupabaseConfiguration) {
      setState(() {
        _loading = false;
        _loadError = isArabic
            ? 'خدمة الحسابات غير مهيأة حالياً.'
            : 'Le service des comptes n’est pas encore configuré.';
      });
      return;
    }

    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final profile = await client
          .from('profiles')
          .select('full_name, phone')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;
      _nameController.text =
          (profile?['full_name'] as String?) ??
          (user.userMetadata?['full_name'] as String?) ??
          '';
      _phone = (profile?['phone'] as String?) ??
          (user.userMetadata?['phone'] as String?);
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = isArabic
            ? 'تعذر تحميل بيانات الحساب. تحقق من الاتصال ثم أعد المحاولة.'
            : 'Impossible de charger le profil. Vérifiez votre connexion.';
      });
    }
  }

  Future<void> _saveProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      final name = _nameController.text.trim();
      await Supabase.instance.client
          .from('profiles')
          .update({'full_name': name})
          .eq('id', user.id);

      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'full_name': name}),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isArabic ? 'تم حفظ بياناتك بنجاح.' : 'Profil mis à jour.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isArabic
                ? 'تعذر حفظ التغييرات. حاول مرة أخرى.'
                : 'Échec de la mise à jour. Réessayez.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    try {
      await Supabase.instance.client.auth.signOut();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isArabic ? 'تعذر تسجيل الخروج. حاول مجدداً.' : 'Déconnexion impossible.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = AppConfig.hasSupabaseConfiguration
        ? Supabase.instance.client.auth.currentUser
        : null;

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isArabic ? 'حسابي' : 'Mon compte'),
          actions: [
            IconButton(
              tooltip: isArabic ? 'الإشعارات' : 'Notifications',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => NotificationsPage(locale: widget.locale),
                ),
              ),
              icon: const Icon(Icons.notifications_outlined),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline, size: 42),
                          const SizedBox(height: 12),
                          Text(_loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () {
                              setState(() {
                                _loading = true;
                                _loadError = null;
                              });
                              _loadProfile();
                            },
                            child: Text(isArabic ? 'إعادة المحاولة' : 'Réessayer'),
                          ),
                        ],
                      ),
                    ),
                  )
                : user == null
                    ? Center(
                        child: Text(
                          isArabic
                              ? 'يرجى تسجيل الدخول لعرض حسابك.'
                              : 'Connectez-vous pour consulter votre compte.',
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 38,
                                    backgroundColor: theme.colorScheme.primaryContainer,
                                    child: Icon(
                                      Icons.person_outline,
                                      size: 42,
                                      color: theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _nameController.text.trim().isEmpty
                                        ? (isArabic ? 'مستخدم OccasioNet' : 'Utilisateur OccasioNet')
                                        : _nameController.text.trim(),
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(user.email ?? ''),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            isArabic ? 'المعلومات الشخصية' : 'Informations personnelles',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nameController,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: isArabic ? 'الاسم الكامل' : 'Nom complet',
                              prefixIcon: const Icon(Icons.person_outline),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Card(
                            child: Column(
                              children: [
                                ListTile(
                                  leading: const Icon(Icons.email_outlined),
                                  title: Text(isArabic ? 'البريد الإلكتروني' : 'E-mail'),
                                  subtitle: Text(user.email ?? '—'),
                                ),
                                const Divider(height: 1),
                                ListTile(
                                  leading: const Icon(Icons.phone_outlined),
                                  title: Text(isArabic ? 'رقم الهاتف' : 'Téléphone'),
                                  subtitle: Text(_phone ?? '—'),
                                  trailing: const Icon(Icons.lock_outline, size: 18),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              isArabic
                                  ? 'رقم الهاتف للعرض حالياً؛ تغييره يتطلب التحقق من ملكيته.'
                                  : 'Le numéro est en lecture seule jusqu’à la mise en place de sa vérification.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(height: 22),
                          FilledButton.icon(
                            onPressed: _saving ? null : _saveProfile,
                            icon: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.save_outlined),
                            label: Text(isArabic ? 'حفظ التغييرات' : 'Enregistrer'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => MyListingsPage(locale: widget.locale),
                                      ),
                                    ),
                            icon: const Icon(Icons.inventory_2_outlined),
                            label: Text(isArabic ? 'إعلاناتي' : 'Mes annonces'),
                          ),
                          if (_isAdmin) ...[
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => AdminDashboardPage(locale: widget.locale),
                                        ),
                                      ),
                              icon: const Icon(Icons.admin_panel_settings_outlined),
                              label: Text(isArabic ? 'لوحة الإدارة' : 'Administration'),
                            ),
                          ],
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _saving ? null : _signOut,
                            icon: const Icon(Icons.logout),
                            label: Text(isArabic ? 'تسجيل الخروج' : 'Se déconnecter'),
                          ),
                        ],
                      ),
      ),
    );
  }
}
