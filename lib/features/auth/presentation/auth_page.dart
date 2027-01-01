import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({this.initialSignUp = true, this.onAuthenticated, super.key});

  final bool initialSignUp;
  final VoidCallback? onAuthenticated;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  late bool _isSignUp = widget.initialSignUp;
  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _normalizeAlgerianPhone(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9+]'), '');
    if (RegExp(r'^0[567][0-9]{8}$').hasMatch(digits)) {
      return '+213${digits.substring(1)}';
    }
    if (RegExp(r'^[+]213[567][0-9]{8}$').hasMatch(digits)) {
      return digits;
    }
    return null;
  }

  String _friendlyError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('already registered') || message.contains('already been registered')) {
      return 'هذا البريد الإلكتروني مستعمل من قبل.';
    }
    if (message.contains('duplicate key') || message.contains('profiles_phone_unique_idx')) {
      return 'رقم الهاتف مسجل في حساب آخر.';
    }
    if (message.contains('invalid login credentials')) {
      return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
    }
    if (message.contains('email not confirmed')) {
      return 'يرجى تأكيد بريدك الإلكتروني أولاً.';
    }
    return 'تعذر إتمام العملية. تحقق من الاتصال والبيانات ثم أعد المحاولة.';
  }

  Future<void> _resendConfirmation() async {
    final email = _emailController.text.trim();
    final at = email.indexOf('@');
    final validEmail = at > 0 &&
        at == email.lastIndexOf('@') &&
        email.substring(at + 1).contains('.') &&
        !email.contains(' ');
    if (!validEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic ? 'أدخل بريدك الإلكتروني الصحيح أولاً.' : 'Saisissez d’abord une adresse e-mail valide.')),
      );
      return;
    }
    if (!AppConfig.hasSupabaseConfiguration) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isArabic ? 'خدمة الحسابات غير مهيأة حالياً.' : 'Le service de compte n’est pas configuré.')),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(isArabic ? 'إذا كان الحساب ينتظر التأكيد، فستصلك رسالة جديدة. افحص الوارد والرسائل غير المرغوب فيها.' : 'Si le compte attend une confirmation, un nouvel e-mail sera envoyé. Vérifiez aussi les courriers indésirables.'),
          duration: Duration(seconds: 6),
        ),
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      final message = error.message.toLowerCase().contains('rate limit')
          ? (isArabic ? 'أرسلت طلبات كثيرة. انتظر قليلاً ثم أعد المحاولة.' : 'Trop de demandes. Patientez puis réessayez.')
          : _friendlyError(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error))),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = _emailController.text.trim();
    final at = email.indexOf('@');
    final validEmail = at > 0 &&
        at == email.lastIndexOf('@') &&
        email.substring(at + 1).contains('.') &&
        !email.contains(' ');
    if (!validEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل بريدك الإلكتروني الصحيح أولاً.')),
      );
      return;
    }
    if (!AppConfig.hasSupabaseConfiguration) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('خدمة الحسابات غير مهيأة حالياً.')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: kIsWeb ? null : 'io.supabase.flutter://reset-callback/',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(isArabic ? 'إذا كان البريد مسجلاً، فستصلك رسالة لاسترجاع كلمة المرور. افحص الوارد والرسائل غير المرغوب فيها.' : 'Si cette adresse est enregistrée, un e-mail de récupération vous sera envoyé. Vérifiez aussi les courriers indésirables.'),
          duration: Duration(seconds: 6),
        ),
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error))),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      if (!AppConfig.hasSupabaseConfiguration) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('خدمة الحسابات غير مهيأة بعد. أضف إعدادات Supabase أولاً.'),
            ),
          );
        }
        return;
      }
      final auth = Supabase.instance.client.auth;
      if (_isSignUp) {
        final phone = _normalizeAlgerianPhone(_phoneController.text)!;
        final response = await auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          data: {
            'phone': phone,
            'full_name': _nameController.text.trim(),
          },
        );

        if (!mounted) return;
        final message = response.session == null
            ? 'تم إنشاء الحساب. افتح بريدك الإلكتروني واضغط رابط التأكيد لتفعيل الحساب.'
            : 'تم إنشاء حسابك بنجاح.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
        );
        if (response.session != null) {
          final onAuthenticated = widget.onAuthenticated;
          if (onAuthenticated != null) {
            onAuthenticated();
          } else {
            Navigator.of(context).pop();
          }
        }
      } else {
        await auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        if (!mounted) return;
        final onAuthenticated = widget.onAuthenticated;
        if (onAuthenticated != null) {
          onAuthenticated();
        } else {
          Navigator.of(context).pop();
        }
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendlyError(error))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendlyError(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('حساب OccasioNet')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.storefront_outlined,
                          size: 58, color: theme.colorScheme.primary),
                      const SizedBox(height: 14),
                      Text(
                        _isSignUp ? 'أنشئ حسابك' : 'مرحباً بعودتك',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isSignUp
                            ? 'سجّل ببريدك الإلكتروني وأدخل رقم هاتفك للتواصل.'
                            : 'سجّل الدخول باستعمال بريدك الإلكتروني وكلمة المرور.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),
                      if (_isSignUp) ...[
                        TextFormField(
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'الاسم (اختياري)',
                            prefixIcon: Icon(Icons.person_outline),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'رقم الهاتف *',
                            hintText: '0550123456 أو +213550123456',
                            prefixIcon: Icon(Icons.phone_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'رقم الهاتف إجباري.';
                            }
                            if (_normalizeAlgerianPhone(value) == null) {
                              return 'أدخل رقماً جزائرياً صحيحاً يبدأ بـ 05 أو 06 أو 07.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                            return 'أدخل بريداً إلكترونياً صحيحاً.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(_obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.length < 8) {
                            return 'كلمة المرور يجب أن تتكون من 8 أحرف على الأقل.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: _isLoading ? null : _submit,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(_isSignUp ? 'إنشاء حساب' : 'تسجيل الدخول'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _isLoading
                            ? null
                            : () => setState(() => _isSignUp = !_isSignUp),
                        child: Text(
                          _isSignUp
                              ? 'لديك حساب؟ سجّل الدخول'
                              : 'ليس لديك حساب؟ أنشئ حساباً جديداً',
                        ),
                      ),
                      if (_isSignUp)
                        TextButton.icon(
                          onPressed: _isLoading ? null : _resendConfirmation,
                          icon: const Icon(Icons.mark_email_unread_outlined),
                          label: const Text('إعادة إرسال رسالة تأكيد البريد'),
                        ),
                      if (!_isSignUp)
                        TextButton.icon(
                          onPressed: _isLoading ? null : _sendPasswordReset,
                          icon: const Icon(Icons.lock_reset_outlined),
                          label: const Text('نسيت كلمة المرور؟'),
                        ),
                      if (!_isSignUp)
                        const Text(
                          'رقم الهاتف يُطلب عند إنشاء الحساب فقط. الدخول يكون بالبريد الإلكتروني.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
