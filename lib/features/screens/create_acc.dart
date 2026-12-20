import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:numination/core/env.dart';
import 'package:numination/core/numi_icons.dart';

import 'open_mail_screen.dart';
import '../widgets/numi_loading_animation.dart';

class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() =>
      _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorText;

  static const _navy = Color(0xFFF3F0E9);
  static const _ink = Color(0xFFF2F2F2);
  static const _muted = Color(0xFF929292);
  static const _line = Color(0xFF343434);
  static const _error = Color(0xFFFF8888);

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  }

  Future<void> _onCreateAccount() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (name.length < 2) {
      setState(() => _errorText = 'Ingresa tu nombre completo.');
      return;
    }

    if (!_isValidEmail(email)) {
      setState(() => _errorText = 'Ingresa un correo válido');
      return;
    }

    if (password.length < 8) {
      setState(
        () => _errorText = 'La contraseña debe tener al menos 8 caracteres',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: Env.authRedirectUrl,
        data: {'full_name': name, 'numination_email_pending': true},
      );

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => OpenMailScreen(email: response.user?.email ?? email),
        ),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      setState(() {
        _errorText = e.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _errorText = 'Ocurrió un error inesperado';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _socialSignIn(OAuthProvider provider) async {
    if (_isLoading) return;
    setState(() { _isLoading = true; _errorText = null; });
    try {
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        provider,
        redirectTo: kIsWeb ? null : Env.authRedirectUrl,
        authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
      if (!launched) throw StateError('No se pudo abrir el inicio de sesión.');
    } catch (error) {
      if (mounted) setState(() => _errorText = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _socialButton({required String label, required String asset, required VoidCallback onPressed}) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(backgroundColor: const Color(0xFF191919), foregroundColor: _ink, side: BorderSide(color: _line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: Row(children: [
          Image.asset(asset, width: 22, height: 22),
          Expanded(child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
          const SizedBox(width: 22),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101010),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  const Text('Crear cuenta', textAlign: TextAlign.center, style: TextStyle(color: _ink, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8)),
                  const SizedBox(height: 10),
                  const Text('Crea tu cuenta para empezar en Numination', textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 16)),
                  const SizedBox(height: 34),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: const Color(0xFF151515), borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Nombre completo', style: TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        _buildField(controller: _nameController, hint: 'Tu nombre', textInputAction: TextInputAction.next),
                        const SizedBox(height: 18),
                        const Text('Correo electrónico', style: TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        _buildField(controller: _emailController, hint: 'nombre@ejemplo.com', keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next),
                        const SizedBox(height: 18),
                        const Text('Contraseña', style: TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        _buildField(
                          controller: _passwordController,
                          hint: '••••••••',
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _onCreateAccount(),
                          suffix: IconButton(
                            icon: Icon(_obscurePassword ? NumiIcons.visibility_outlined : NumiIcons.visibility_off_outlined, color: _muted, size: 21),
                            onPressed: _isLoading ? null : () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        if (_errorText != null) ...[
                          const SizedBox(height: 12),
                          Text(_errorText!, textAlign: TextAlign.center, style: const TextStyle(color: _error, fontSize: 13)),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _onCreateAccount,
                            style: ElevatedButton.styleFrom(backgroundColor: _navy, foregroundColor: const Color(0xFF171717), disabledBackgroundColor: const Color(0xFFB7B4AD), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                            child: _isLoading ? const SizedBox(width: 21, height: 21, child: NumiLoadingAnimation()) : const Text('Crear cuenta', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(children: [
                          const Expanded(child: Divider(color: _line)),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('o', style: TextStyle(color: _muted))),
                          const Expanded(child: Divider(color: _line)),
                        ]),
                        const SizedBox(height: 16),
                        _socialButton(label: 'Continuar con Google', asset: 'assets/images/google.png', onPressed: () => _socialSignIn(OAuthProvider.google)),
                        const SizedBox(height: 10),
                        _socialButton(label: 'Continuar con GitHub', asset: 'assets/images/github.png', onPressed: () => _socialSignIn(OAuthProvider.github)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Center(
                    child: GestureDetector(
                      onTap: _isLoading ? null : () => Navigator.of(context).pop(),
                      child: const Text.rich(TextSpan(style: TextStyle(fontSize: 14, color: _muted), children: [
                        TextSpan(text: '¿Ya tienes una cuenta? '),
                        TextSpan(text: 'Inicia sesión', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                      ])),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    bool obscureText = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    Widget? suffix,
    ValueChanged<String>? onSubmitted,
  }) {
    return SizedBox(
      height: 54,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        enabled: !_isLoading,
        autocorrect: false,
        style: const TextStyle(fontSize: 15, color: _ink),
        cursorColor: _navy,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: _muted, fontSize: 15),
          suffixIcon: suffix,
          filled: true,
          fillColor: const Color(0xFF101010),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _line)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _line)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF2F2F2), width: 1.2)),
        ),
      ),
    );
  }
}
}
