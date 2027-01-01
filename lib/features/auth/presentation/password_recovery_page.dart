import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PasswordRecoveryPage extends StatefulWidget {
  const PasswordRecoveryPage({required this.locale, super.key});

  final Locale locale;

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _saving = false;
  bool _obscure = true;

  bool get isArabic => widget.locale.languageCode == 'ar';

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _savePassword() async {
    final password = _passwordController.text;
    if (password.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'كلمة المرور يجب أن تتكون من 8 أحرف على الأقل.'
            : 'Le mot de passe doit contenir au moins 8 caractères.')),
      );
      return;
    }
    if (password != _confirmController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'كلمتا المرور غير متطابقتين.'
            : 'Les mots de passe ne correspondent pas.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تم تغيير كلمة المرور بنجاح.'
            : 'Votre mot de passe a été modifié.')),
      );
      Navigator.of(context).pop();
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'تعذر تغيير كلمة المرور: ${error.message}'
            : 'Impossible de modifier le mot de passe : ${error.message}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic
            ? 'حدث خطأ. أعد فتح رابط الاسترجاع وحاول مجدداً.'
            : 'Une erreur est survenue. Rouvrez le lien de récupération.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: Text(isArabic ? 'تعيين كلمة مرور جديدة' : 'Nouveau mot de passe'),
          ),
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.lock_reset_outlined,
                          size: 58, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 16),
                      Text(
                        isArabic
                            ? 'أدخل كلمة مرور جديدة لحسابك.'
                            : 'Saisissez un nouveau mot de passe pour votre compte.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: isArabic ? 'كلمة المرور الجديدة' : 'Nouveau mot de passe',
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _obscure = !_obscure),
                            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _confirmController,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: isArabic ? 'تأكيد كلمة المرور' : 'Confirmer le mot de passe',
                        ),
                        onSubmitted: (_) => _saving ? null : _savePassword(),
                      ),
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: _saving ? null : _savePassword,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: _saving
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(isArabic ? 'حفظ كلمة المرور' : 'Enregistrer'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
