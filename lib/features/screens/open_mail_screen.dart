import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import '../../core/auth_controller.dart';
import 'auth_screen.dart';
import 'confirm_age_screen.dart';
import 'home_screen.dart';
import '../widgets/numi_loading_animation.dart';

class OpenMailScreen extends ConsumerStatefulWidget {
  const OpenMailScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<OpenMailScreen> createState() => _OpenMailScreenState();
}

class _OpenMailScreenState extends ConsumerState<OpenMailScreen> {
  final _codeController = TextEditingController();
  final _codeFocus = FocusNode();

  static const _background = Color(0xFF101010);
  static const _surface = Color(0xFF191919);
  static const _border = Color(0xFF343434);
  static const _text = Color(0xFFF2F2F2);
  static const _muted = Color(0xFF929292);
  static const _purple = Color(0xFF9362E8);
  static const _cream = Color(0xFFF3F0E9);
  static const _error = Color(0xFFFF8888);
  static const _success = Color(0xFF9BD7AE);

  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorText;
  String? _successText;

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _verifyCode() async {
    final code = _codeController.text.trim();

    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _errorText = 'Introduce el código de 6 dígitos que recibiste.';
        _successText = null;
      });
      return;
    }

    if (_isVerifying || _isResending) return;

    setState(() {
      _isVerifying = true;
      _errorText = null;
      _successText = null;
    });

    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.signup,
        email: widget.email,
        token: code,
      );

      if (response.session == null || response.user == null) {
        throw const AuthException(
          'No se pudo iniciar la sesión. Solicita un código nuevo.',
        );
      }

      if (response.user!.emailConfirmedAt == null) {
        throw const AuthException('El correo todavía no aparece verificado.');
      }

      await ref.read(authControllerProvider.notifier).refresh();
      if (!mounted) return;

      final authState = ref.read(authControllerProvider);
      final Widget destination =
          authState is AuthAuthenticated &&
              authState.ageConfirmed &&
              !authState.bannedUnderage
          ? const HomeScreen()
          : const ConfirmAgeScreen();

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => destination),
        (route) => false,
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() => _errorText = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorText = 'No se pudo verificar el código. Inténtalo de nuevo.';
      });
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _resendCode() async {
    if (_isResending || _isVerifying) return;

    setState(() {
      _isResending = true;
      _errorText = null;
      _successText = null;
    });

    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: widget.email,
      );

      if (!mounted) return;
      setState(() {
        _codeController.clear();
        _successText = 'Enviamos un código nuevo a tu correo.';
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() => _errorText = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorText = 'No se pudo reenviar el código.');
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _useAnotherAccount() async {
    if (_isVerifying || _isResending) return;

    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } catch (_) {}

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const AuthScreen()),
      (route) => false,
    );
  }

  Widget _codeBoxes() {
    final code = _codeController.text;
    return GestureDetector(
      onTap: () => _codeFocus.requestFocus(),
      child: SizedBox(
        height: 58,
        child: Stack(
          children: [
            Row(children: List.generate(6, (index) {
              final digit = index < code.length ? code[index] : '';
              final active = index == code.length.clamp(0, 5);
              return Expanded(
                child: Container(
                  height: 58,
                  margin: EdgeInsets.only(right: index == 5 ? 0 : 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFF101010), borderRadius: BorderRadius.circular(11), border: Border.all(color: active ? _text : _border, width: active ? 1.7 : 1)),
                  child: Text(digit, style: const TextStyle(color: _text, fontSize: 22, fontWeight: FontWeight.w600)),
                ),
              );
            })),
            Positioned.fill(
              child: TextField(
                controller: _codeController,
                focusNode: _codeFocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                onChanged: (_) => setState(() => _errorText = null),
                onSubmitted: (_) => _verifyCode(),
                showCursor: false,
                style: const TextStyle(color: Colors.transparent, fontSize: 22),
                cursorColor: Colors.transparent,
                decoration: const InputDecoration(counterText: '', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, contentPadding: EdgeInsets.zero),
              ),
            ),
          ],
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final busy = _isVerifying || _isResending;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _useAnotherAccount(); },
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned(top: 2, left: 8, child: IconButton(tooltip: 'Volver', onPressed: busy ? null : _useAnotherAccount, icon: const Icon(Icons.arrow_back, color: _text, size: 25))),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(child: Container(width: 76, height: 76, decoration: BoxDecoration(shape: BoxShape.circle, color: _surface, border: Border.all(color: _border)), child: const Icon(Icons.mail_outline_rounded, color: _text, size: 37))),
                        const SizedBox(height: 30),
                        const Text('Verifica tu correo', textAlign: TextAlign.center, style: TextStyle(color: _text, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                        const SizedBox(height: 10),
                        Text('Enviamos un código de 6 dígitos a\n' + widget.email, textAlign: TextAlign.center, style: const TextStyle(color: _muted, fontSize: 15, height: 1.45)),
                        const SizedBox(height: 38),
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _codeBoxes(),
                              if (_errorText != null) ...[
                                const SizedBox(height: 12),
                                Text(_errorText!, textAlign: TextAlign.center, style: const TextStyle(color: _error, fontSize: 13)),
                              ],
                              if (_successText != null) ...[
                                const SizedBox(height: 12),
                                Text(_successText!, textAlign: TextAlign.center, style: const TextStyle(color: _success, fontSize: 13)),
                              ],
                              const SizedBox(height: 22),
                              SizedBox(height: 52, child: ElevatedButton(
                                onPressed: busy ? null : _verifyCode,
                                style: ElevatedButton.styleFrom(backgroundColor: _cream, foregroundColor: const Color(0xFF171717), disabledBackgroundColor: const Color(0xFFB9B6B0), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                                child: _isVerifying ? const SizedBox(width: 20, height: 20, child: NumiLoadingAnimation()) : const Text('Verificar correo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                              )),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        Center(child: Wrap(alignment: WrapAlignment.center, children: [
                          const Text('¿No te llegó el Mail? ', style: TextStyle(color: _muted, fontSize: 14)),
                          GestureDetector(onTap: busy ? null : _resendCode, child: Text(_isResending ? 'Enviando...' : 'Enviar de nuevo', style: const TextStyle(color: _text, fontSize: 14, fontWeight: FontWeight.w700))),
                        ])),
                        const SizedBox(height: 16),
                        Center(child: Wrap(alignment: WrapAlignment.center, children: [
                          const Text('¿Correo incorrecto? ', style: TextStyle(color: _muted, fontSize: 14)),
                          GestureDetector(onTap: busy ? null : _useAnotherAccount, child: const Text('Usar otra cuenta', style: TextStyle(color: _text, fontSize: 14, fontWeight: FontWeight.w700))),
                        ])),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}
