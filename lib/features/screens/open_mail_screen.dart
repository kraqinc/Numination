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

  Widget _buildBrand() {
    return RichText(
      text: const TextSpan(
        style: TextStyle(
          fontSize: 27,
          height: 1,
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
        ),
        children: [
          TextSpan(text: 'Numi', style: TextStyle(color: _text)),
          TextSpan(text: 'nation', style: TextStyle(color: _purple)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isVerifying || _isResending;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _useAnotherAccount();
      },
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                children: [
                  Positioned(
                    top: 22,
                    left: 24,
                    child: _buildBrand(),
                  ),
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 100, 24, 32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Imagina lo que está por nacer',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _text,
                                fontSize: 34,
                                height: 1.15,
                                fontWeight: FontWeight.w400,
                                letterSpacing: -0.8,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Tu espacio para convertir dudas en ideas',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _muted,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 42),
                            Container(
                              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: _border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Confirma tu bandeja de entrada',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _text,
                                      fontSize: 23,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 9),
                                  const Text(
                                    'Enviamos un código de 6 dígitos a',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    widget.email,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _text,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 30),
                                  const Text(
                                    'Introduce el código de verificación',
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 9),
                                  SizedBox(
                                    height: 54,
                                    child: TextField(
                                      controller: _codeController,
                                      enabled: !busy,
                                      keyboardType: TextInputType.number,
                                      textInputAction: TextInputAction.done,
                                      autofillHints: const [
                                        AutofillHints.oneTimeCode,
                                      ],
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(6),
                                      ],
                                      onSubmitted: (_) => _verifyCode(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: _text,
                                        fontSize: 22,
                                        letterSpacing: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      cursorColor: _purple,
                                      decoration: InputDecoration(
                                        hintText: '000000',
                                        hintStyle: const TextStyle(
                                          color: Color(0xFF666666),
                                          letterSpacing: 8,
                                          fontSize: 20,
                                        ),
                                        filled: true,
                                        fillColor: const Color(0xFF222222),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 13,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: const BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: const BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: const BorderSide(
                                            color: _purple,
                                            width: 1.3,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_errorText != null) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      _errorText!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: _error,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                  if (_successText != null) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      _successText!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: _success,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 20),
                                  SizedBox(
                                    height: 48,
                                    child: ElevatedButton(
                                      onPressed: busy ? null : _verifyCode,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _cream,
                                        foregroundColor:
                                            const Color(0xFF171717),
                                        disabledBackgroundColor:
                                            const Color(0xFFB9B6B0),
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      child: _isVerifying
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: NumiLoadingAnimation(),
                                            )
                                          : const Text(
                                              'Confirmar correo',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  Center(
                                    child: Wrap(
                                      alignment: WrapAlignment.center,
                                      children: [
                                        const Text(
                                          '¿No te llegó el código? ',
                                          style: TextStyle(
                                            color: _muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: busy ? null : _resendCode,
                                          child: Text(
                                            _isResending
                                                ? 'Enviando...'
                                                : 'Enviar de nuevo',
                                            style: const TextStyle(
                                              color: Color(0xFF8EB4E8),
                                              fontSize: 13,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 17),
                                  Center(
                                    child: GestureDetector(
                                      onTap: busy ? null : _useAnotherAccount,
                                      child: const Text(
                                        '¿Correo incorrecto? Usar otra cuenta',
                                        style: TextStyle(
                                          color: Color(0xFF8EB4E8),
                                          fontSize: 13,
                                          decoration: TextDecoration.underline,
                                        ),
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
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
