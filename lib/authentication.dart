import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_localization.dart';
import 'app_theme.dart';
import 'kvkk_privacy_sheet.dart';

typedef EmailPasswordAction = Future<void> Function(
  String email,
  String password,
);

typedef RegisterWithNameAction = Future<void> Function(
  String displayName,
  String email,
  String password,
);

String firebaseAuthErrorMessage(FirebaseAuthException error) {
  switch (error.code) {
    case 'invalid-email':
      return 'E-posta adresi geçerli değil.';
    case 'user-disabled':
      return 'Bu hesap devre dışı bırakılmış.';
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
      return 'E-posta veya şifre hatalı.';
    case 'email-already-in-use':
      return 'Bu e-posta adresiyle zaten bir hesap var.';
    case 'operation-not-allowed':
      return 'E-posta ve şifre ile giriş Firebase projesinde etkin değil.';
    case 'weak-password':
      return 'Şifre en az 6 karakter olmalı.';
    case 'too-many-requests':
      return 'Çok fazla deneme yapıldı. Biraz sonra tekrar deneyin.';
    case 'network-request-failed':
      return 'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edin.';
    default:
      return 'Kimlik doğrulama başarısız: ${error.message ?? error.code}';
  }
}

typedef PasswordResetAction = Future<void> Function(String email);

class AuthPage extends StatefulWidget {
  const AuthPage({
    required this.onSignIn,
    required this.onRegister,
    this.onRegisterWithName,
    this.onResetPassword,
    this.onGoogleSignIn,
    super.key,
  });

  final EmailPasswordAction onSignIn;
  final EmailPasswordAction onRegister;
  final RegisterWithNameAction? onRegisterWithName;
  final PasswordResetAction? onResetPassword;
  final Future<void> Function()? onGoogleSignIn;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegistering = false;
  bool _isPasswordVisible = false;
  bool _isSubmitting = false;
  bool _kvkkAccepted = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _showForgotPasswordDialog() async {
    var resetEmail = _emailController.text.trim();
    String? dialogError;
    var sending = false;

    final sentEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('Şifre Sıfırlama')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ctx.tr(
                  'E-posta adresini yaz; sana şifre sıfırlama bağlantısı gönderelim.',
                ),
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.inkSecondary(ctx),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('auth-reset-email-input'),
                initialValue: resetEmail,
                keyboardType: TextInputType.emailAddress,
                onChanged: (value) => resetEmail = value,
                decoration: InputDecoration(
                  labelText: ctx.tr('E-posta'),
                  prefixIcon: const Icon(Icons.mail_outline),
                  errorText: dialogError != null ? ctx.tr(dialogError!) : null,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(ctx),
              child: Text(ctx.tr('Vazgeç')),
            ),
            FilledButton(
              key: const Key('auth-reset-submit'),
              onPressed: sending
                  ? null
                  : () async {
                      final email = resetEmail.trim();
                      if (email.isEmpty ||
                          !email.contains('@') ||
                          !email.contains('.')) {
                        setLocal(
                          () => dialogError = 'Geçerli bir e-posta adresi girin.',
                        );
                        return;
                      }
                      setLocal(() {
                        sending = true;
                        dialogError = null;
                      });
                      try {
                        if (widget.onResetPassword != null) {
                          await widget.onResetPassword!(email);
                        } else {
                          await FirebaseAuth.instance.sendPasswordResetEmail(
                            email: email,
                          );
                        }
                        if (ctx.mounted) {
                          Navigator.pop(ctx, email);
                        }
                      } on FirebaseAuthException catch (error) {
                        if (ctx.mounted) {
                          setLocal(() {
                            sending = false;
                            dialogError = firebaseAuthErrorMessage(error);
                          });
                        }
                      } catch (_) {
                        if (ctx.mounted) {
                          setLocal(() {
                            sending = false;
                            dialogError =
                                'İşlem tamamlanamadı. Lütfen tekrar deneyin.';
                          });
                        }
                      }
                    },
              child: sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(ctx.tr('Sıfırlama Linki Gönder')),
            ),
          ],
        ),
      ),
    );

    if (sentEmail != null && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Şifre sıfırlama bağlantısı e-posta adresine gönderildi.',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isRegistering && !_kvkkAccepted) {
      setState(() {
        _errorMessage = 'Kayıt olmak için KVKK onayını işaretlemelisiniz.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final email = _emailController.text.trim();
      if (_isRegistering && widget.onRegisterWithName != null) {
        final rawName = _nameController.text.trim();
        final fallbackRaw = email.contains('@')
            ? email.split('@').first
            : 'Üye';
        final fallback = fallbackRaw.isNotEmpty
            ? '${fallbackRaw[0].toUpperCase()}${fallbackRaw.substring(1)}'
            : 'Üye';
        final displayName = rawName.isNotEmpty ? rawName : fallback;
        await widget.onRegisterWithName!(
          displayName,
          email,
          _passwordController.text,
        );
        unawaited(recordKvkkConsentAccepted());
      } else {
        final action = _isRegistering ? widget.onRegister : widget.onSignIn;
        await action(email, _passwordController.text);
        if (_isRegistering) {
          unawaited(recordKvkkConsentAccepted());
        }
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() => _errorMessage = firebaseAuthErrorMessage(error));
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Kimlik doğrulama başarısız: ${error.message ?? error.code}';
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _toggleMode() {
    setState(() {
      _isRegistering = !_isRegistering;
      _kvkkAccepted = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    return Scaffold(
      backgroundColor: AppColors.bg(context),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          const LanguagePickerButton(),
                          IconButton.filledTonal(
                            key: const Key('auth-theme-toggle'),
                            tooltip: context.tr(
                              dark ? 'Aydınlık Mod' : 'Koyu Mod',
                            ),
                            onPressed: toggleAppThemeMode,
                            icon: Icon(
                              dark
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: AppColors.magentaGradient,
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.magenta.withValues(alpha: .28),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(
                              Icons.swap_horiz_rounded,
                              size: 32,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Sıra Kimde?',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  context.tr(
                                    'Ortak görevleri adil paylaş, kolay takip et.',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.white.withValues(alpha: .88),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.stroke(context)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .06),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.tr(
                              _isRegistering
                                  ? 'Yeni Hesap Oluştur'
                                  : 'Tekrar Hoş Geldin',
                            ),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.tr(
                              _isRegistering
                                  ? 'Ev veya ekip grubuna katılmak için bilgilerini gir.'
                                  : 'Devam etmek için hesabına giriş yap.',
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (_isRegistering) ...[
                            TextFormField(
                              key: const Key('auth-display-name'),
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              autofillHints: const [AutofillHints.name],
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: context.tr('Ad Soyad (ör. Emre)'),
                                prefixIcon: const Icon(
                                  Icons.person_outline_rounded,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextFormField(
                            key: const Key('auth-email'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: context.tr('E-posta'),
                              prefixIcon: const Icon(Icons.email_outlined),
                            ),
                            validator: (value) {
                              final email = value?.trim() ?? '';
                              if (email.isEmpty) {
                                return context.tr('E-posta adresini girin.');
                              }
                              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(email)) {
                                return context.tr(
                                  'Geçerli bir e-posta adresi girin.',
                                );
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const Key('auth-password'),
                            controller: _passwordController,
                            obscureText: !_isPasswordVisible,
                            autofillHints: [
                              _isRegistering
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                            ],
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: context.tr('Şifre'),
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: context.tr(
                                  _isPasswordVisible
                                      ? 'Şifreyi gizle'
                                      : 'Şifreyi göster',
                                ),
                                onPressed: () => setState(
                                  () =>
                                      _isPasswordVisible = !_isPasswordVisible,
                                ),
                                icon: Icon(
                                  _isPasswordVisible
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return context.tr('Şifrenizi girin.');
                              }
                              if (_isRegistering && value.length < 6) {
                                return context.tr(
                                  'Şifre en az 6 karakter olmalı.',
                                );
                              }
                              return null;
                            },
                          ),
                          if (!_isRegistering) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                key: const Key('auth-forgot-password'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: _isSubmitting
                                    ? null
                                    : _showForgotPasswordDialog,
                                child: Text(context.tr('Şifremi unuttum?')),
                              ),
                            ),
                          ],
                          if (_isRegistering) ...[
                            const SizedBox(height: 14),
                            Material(
                              color: AppColors.muted(context),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: AppColors.stroke(context),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                child: CheckboxListTile(
                                  key: const Key('auth-kvkk-checkbox'),
                                  value: _kvkkAccepted,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  onChanged: _isSubmitting
                                      ? null
                                      : (val) => setState(() {
                                          _kvkkAccepted = val ?? false;
                                          if (_kvkkAccepted) {
                                            _errorMessage = null;
                                          }
                                        }),
                                  title: Text(
                                    context.tr(
                                      'KVKK Aydınlatma Metni: Yapay zeka puanlamasında yalnızca anonim kimlik ve görev verileri işlenir; kanıt fotoğrafları 7 gün sonra otomatik silinir.',
                                    ),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.inkSecondary(context),
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                key: const Key('auth-kvkk-read-more'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () => showKvkkNoticeDialog(context),
                                icon: const Icon(
                                  Icons.verified_user_outlined,
                                  size: 15,
                                ),
                                label: Text(
                                  context.tr('KVKK Aydınlatma Metnini Oku'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                          if (_errorMessage != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                context.tr(_errorMessage!),
                                key: const Key('auth-error'),
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          SizedBox(
                            height: 50,
                            child: FilledButton(
                              key: const Key('auth-submit'),
                              onPressed: _isSubmitting ? null : _submit,
                              child: _isSubmitting
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      context.tr(
                                        _isRegistering
                                            ? 'Kayıt ol'
                                            : 'Giriş yap',
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (widget.onGoogleSignIn != null && !_isRegistering) ...[
                            SizedBox(
                              height: 46,
                              child: OutlinedButton.icon(
                                key: const Key('auth-google-btn'),
                                onPressed: _isSubmitting
                                    ? null
                                    : () async {
                                        setState(() {
                                          _isSubmitting = true;
                                          _errorMessage = null;
                                        });
                                        try {
                                          await widget.onGoogleSignIn!();
                                        } on FirebaseAuthException catch (e) {
                                          if (mounted) {
                                            setState(
                                              () => _errorMessage =
                                                  firebaseAuthErrorMessage(e),
                                            );
                                          }
                                        } catch (_) {
                                          if (mounted) {
                                            setState(
                                              () => _errorMessage =
                                                  'Google ile giriş şu an tamamlanamadı.',
                                            );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => _isSubmitting = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
                                label: Text(context.tr('Google ile Devam Et')),
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                          TextButton(
                            key: const Key('auth-mode-toggle'),
                            onPressed: _isSubmitting ? null : _toggleMode,
                            child: Text(
                              context.tr(
                                _isRegistering
                                    ? 'Zaten hesabın var mı? Giriş yap'
                                    : 'Hesabın yok mu? Kayıt ol',
                              ),
                            ),
                          ),
                        ],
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
}
