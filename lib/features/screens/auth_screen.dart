import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_controller.dart';
import '../../core/env.dart';
import '../../core/error_messages.dart';
import '../widgets/numi_loading_animation.dart';
import 'confirm_age_screen.dart';
import 'create_acc.dart';
import 'home_screen.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _passwordStep = false;
  bool _showEmailForm = false;
  bool _isLoading = false;
  bool _showPassword = false;
  bool _isSendingReset = false;
  String? _errorText;
  String? _successText;

  static const _ink = Color(0xFF101116);
  static const _navy = Color(0xFF1E2A4B);
  static const _muted = Color(0xFF7C8094);
  static const _line = Color(0xFFE2E4EE);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool _isValidEmail(String email) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email.trim());

  void _continueWithEmail() {
    final email = _emailController.text.trim();
    if (!_isValidEmail(email)) {
      setState(() {
        _errorText = 'Ingresa un correo electrónico válido.';
        _successText = null;
      });
      return;
    }

    setState(() {
      _passwordStep = true;
      _errorText = null;
      _successText = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _passwordFocus.requestFocus();
    });
  }

  void _useAnotherEmail() {
    setState(() {
      _passwordStep = false;
      _passwordController.clear();
      _errorText = null;
      _successText = null;
      _showPassword = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  void _useEmailSignIn() {
    setState(() {
      _showEmailForm = true;
      _errorText = null;
      _successText = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  void _backToSignInOptions() {
    setState(() {
      _showEmailForm = false;
      _passwordStep = false;
      _emailController.clear();
      _passwordController.clear();
      _errorText = null;
      _successText = null;
      _showPassword = false;
    });
  }

  Future<void> _signInWithPassword() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (!_isValidEmail(email)) {
      setState(() => _errorText = 'Ingresa un correo electrónico válido.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorText = 'Ingresa tu contraseña.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    try {
      final client = Supabase.instance.client;
      await client.auth.signInWithPassword(email: email, password: password);

      if (client.auth.currentUser == null) {
        throw const AuthException('No se pudo crear la sesión.');
      }

      await ref.read(authControllerProvider.notifier).refresh();
      if (!mounted) return;

      final authState = ref.read(authControllerProvider);
      final isVerified =
          authState is AuthAuthenticated &&
          authState.ageConfirmed &&
          !authState.bannedUnderage;

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) =>
              isVerified ? const HomeScreen() : const ConfirmAgeScreen(),
        ),
        (route) => false,
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      final message = error.message.toLowerCase();
      setState(() {
        if (message.contains('invalid login credentials') ||
            message.contains('invalid_credentials') ||
            message.contains('invalid email or password')) {
          _errorText = 'El correo o la contraseña no son correctos.';
        } else if (message.contains('email not confirmed') ||
            message.contains('email_not_confirmed')) {
          _errorText = 'Primero confirma tu correo electrónico.';
        } else {
          _errorText = AppErrorMessages.fromAuthError(error.message);
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = AppErrorMessages.fromAuthError(error.toString());
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    if (_isLoading || _isSendingReset) return;
    final email = _emailController.text.trim();
    if (!_isValidEmail(email)) {
      setState(() => _errorText = 'Ingresa un correo válido primero.');
      return;
    }

    setState(() {
      _isSendingReset = true;
      _errorText = null;
      _successText = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: '${Env.authRedirectUrl}?flow=recovery',
      );
      if (!mounted) return;
      setState(() {
        _successText =
            'Te enviamos un enlace para restablecer la contraseña. Revisa tu correo.';
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(
        () => _errorText = AppErrorMessages.fromAuthError(error.message),
      );
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorText = 'No se pudo enviar el enlace de recuperación.',
      );
    } finally {
      if (mounted) setState(() => _isSendingReset = false);
    }
  }

  Future<void> _onGoogleSignIn() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });

    try {
      final usesSupabaseOAuth =
          kIsWeb ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows;

      if (usesSupabaseOAuth) {
        final launched = await Supabase.instance.client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: kIsWeb ? null : Env.authRedirectUrl,
          authScreenLaunchMode: kIsWeb
              ? LaunchMode.platformDefault
              : LaunchMode.externalApplication,
        );
        if (!launched) {
          throw StateError('No se pudo abrir la autenticación de Google.');
        }
        return;
      }

      if (Env.googleClientId.trim().isEmpty) {
        throw StateError(
          'Falta SUPABASE_AUTH_GOOGLE_CLIENT_ID en .env. Debe ser el Client ID web de Google.',
        );
      }

      final googleSignIn = GoogleSignIn.instance;
      await googleSignIn.signOut();
      final googleUser = await googleSignIn.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google no devolvió un ID token.');
      }

      final authorization = await googleUser.authorizationClient
          .authorizeScopes(const <String>['email', 'profile']);
      if (authorization.accessToken.isEmpty) {
        throw StateError('Google no devolvió un access token.');
      }

      final response = await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authorization.accessToken,
      );
      final user = response.user ?? Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw StateError('Google autenticó, pero no se creó la sesión.');
      }

      if (!mounted) return;
      await ref.read(authControllerProvider.notifier).refresh();
    } on GoogleSignInException catch (error) {
      if (!mounted) return;

      final description = error.description?.trim();

      debugPrint(
        '[GOOGLE_AUTH] ${error.code}: '
        '${description == null || description.isEmpty ? "sin descripción" : description}',
      );

      if (error.code == GoogleSignInExceptionCode.canceled) return;

      setState(() {
        _errorText = AppErrorMessages.fromAuthError(
          description ?? error.toString(),
          fallback: AppErrorMessages.googleSignInFailed,
        );
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(
        () => _errorText = AppErrorMessages.fromAuthError(error.message),
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _errorText = AppErrorMessages.fromAuthError(error.toString()),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onGithubSignIn() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _errorText = null;
      _successText = null;
    });
    try {
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.github,
        redirectTo: kIsWeb ? null : Env.authRedirectUrl,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!launched) {
        throw StateError('No se pudo abrir la autenticación de GitHub.');
      }
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(
        () => _errorText = AppErrorMessages.fromAuthError(error.message),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorText = AppErrorMessages.githubSignInFailed);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _field({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    required IconData icon,
    required TextInputAction action,
    TextInputType? keyboardType,
    bool obscure = false,
    Widget? suffix,
    ValueChanged<String>? onSubmitted,
  }) {
    return SizedBox(
      height: 62,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: !_isLoading,
        obscureText: obscure,
        keyboardType: keyboardType,
        textInputAction: action,
        autocorrect: false,
        enableSuggestions: !obscure,
        onSubmitted: onSubmitted,
        cursorColor: _navy,
        style: const TextStyle(
          color: Color(0xFF14151A),
          fontSize: 15.5,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            color: Color(0xFF8B8FA3),
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 20, right: 13),
            child: Icon(icon, size: 21, color: const Color(0xFF1F2A4A)),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 58),
          suffixIcon: suffix,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(40),
            borderSide: const BorderSide(color: _line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(40),
            borderSide: const BorderSide(color: _navy, width: 1.2),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(40),
            borderSide: const BorderSide(color: _line),
          ),
        ),
      ),
    );
  }

  Widget _buildForm({required bool desktop}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: desktop ? 32 : 24,
            vertical: desktop ? 44 : 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _NuminationMark(size: 42),
              const SizedBox(height: 28),
              Text(
                _showEmailForm
                    ? (_passwordStep
                          ? 'Te damos la bienvenida'
                          : 'Inicia sesión')
                    : 'Inicia sesión en\nNumination',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _ink,
                  fontSize: desktop ? 30 : 27,
                  height: 1.16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _showEmailForm && _passwordStep
                    ? _emailController.text.trim()
                    : 'Elige cómo quieres continuar',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 32),
              if (!_showEmailForm) ...[
                _authOptionButton(
                  label: 'Continuar con Google',
                  icon: Image.asset(
                    'assets/images/google.png',
                    width: 20,
                    height: 20,
                  ),
                  onPressed: _onGoogleSignIn,
                  primary: true,
                ),
                const SizedBox(height: 11),
                _authOptionButton(
                  label: 'Continuar con GitHub',
                  icon: Image.asset(
                    'assets/images/github.png',
                    width: 20,
                    height: 20,
                  ),
                  onPressed: _onGithubSignIn,
                ),
                const SizedBox(height: 11),
                _authOptionButton(
                  label: 'Usar correo electrónico',
                  icon: const Icon(Icons.mail_outline_rounded, size: 20),
                  onPressed: _useEmailSignIn,
                ),
              ] else if (!_passwordStep)
                _field(
                  controller: _emailController,
                  focusNode: _emailFocus,
                  hint: 'Correo electrónico',
                  icon: Icons.mail_outline_rounded,
                  keyboardType: TextInputType.emailAddress,
                  action: TextInputAction.continueAction,
                  onSubmitted: (_) => _continueWithEmail(),
                )
              else ...[
                _field(
                  controller: _passwordController,
                  focusNode: _passwordFocus,
                  hint: 'Contraseña',
                  icon: Icons.lock_outline_rounded,
                  obscure: !_showPassword,
                  action: TextInputAction.done,
                  onSubmitted: (_) => _signInWithPassword(),
                  suffix: IconButton(
                    tooltip: _showPassword
                        ? 'Ocultar contraseña'
                        : 'Mostrar contraseña',
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: const Color(0xFF8B8FA3),
                    ),
                  ),
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFCE3434),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (_successText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _successText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
              if (_showEmailForm) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isLoading
                        ? null
                        : (_passwordStep
                              ? _signInWithPassword
                              : _continueWithEmail),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF191A1B),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF777777),
                      elevation: 0,
                      shape: const StadiumBorder(),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: NumiLoadingAnimation(),
                          )
                        : const Text(
                            'Continuar',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                if (!_passwordStep) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _isLoading ? null : _backToSignInOptions,
                    child: const Text('Otras opciones de inicio de sesión'),
                  ),
                ],
                if (_passwordStep) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _isLoading ? null : _useAnotherEmail,
                      style: TextButton.styleFrom(
                        foregroundColor: _muted,
                        padding: const EdgeInsets.only(top: 8, left: 2),
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded, size: 15),
                      label: const Text('Usar otro correo'),
                    ),
                  ),
                  const SizedBox(height: 2),
                  TextButton(
                    onPressed: _isLoading || _isSendingReset
                        ? null
                        : _sendPasswordReset,
                    child: Text(
                      _isSendingReset
                          ? 'Enviando enlace...'
                          : '¿Olvidaste tu contraseña?',
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 28),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  const Text(
                    '¿No tienes una cuenta? ',
                    style: TextStyle(color: Color(0xFF6F7387), fontSize: 14),
                  ),
                  GestureDetector(
                    onTap: _isLoading
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CreateAccountScreen(),
                            ),
                          ),
                    child: const Text(
                      'Regístrate',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        decoration: TextDecoration.underline,
                        decorationThickness: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              const Text(
                'Al continuar, aceptas los Términos de uso y la Política de privacidad de Numination.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF85899C),
                  fontSize: 11,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _authOptionButton({
    required Widget icon,
    required String label,
    required VoidCallback onPressed,
    bool primary = false,
  }) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: primary ? const Color(0xFF191A1B) : Colors.white,
          foregroundColor: primary ? Colors.white : _ink,
          side: BorderSide(
            color: primary ? const Color(0xFF191A1B) : const Color(0xFFE1E1E1),
          ),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18),
        ),
        child: Row(
          children: [
            SizedBox(width: 22, height: 22, child: icon),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 22),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SafeArea(
            child: SizedBox.expand(
              child: _buildForm(
                desktop:
                    constraints.maxWidth >= 600 && constraints.maxHeight >= 600,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NuminationMark extends StatelessWidget {
  const _NuminationMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _NuminationMarkPainter(),
    );
  }
}

class _NuminationMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 40, size.height / 40);

    final navy = Paint()
      ..color = const Color(0xFF202744)
      ..style = PaintingStyle.fill;

    final violet = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF4438CE), Color(0xFF8060FF)],
      ).createShader(const Rect.fromLTWH(0, 0, 40, 40));

    final left = Path()
      ..moveTo(3, 7)
      ..quadraticBezierTo(3, 1, 9, 1)
      ..quadraticBezierTo(12, 1, 15, 5)
      ..lineTo(35, 23)
      ..lineTo(35, 33)
      ..quadraticBezierTo(35, 39, 29, 39)
      ..lineTo(7, 20)
      ..lineTo(7, 10)
      ..close();

    final right = Path()
      ..moveTo(35, 7)
      ..lineTo(35, 29)
      ..quadraticBezierTo(35, 37, 28, 37)
      ..lineTo(19, 29)
      ..lineTo(27, 22)
      ..lineTo(29, 24)
      ..lineTo(29, 8)
      ..close();

    canvas.drawPath(left, navy);
    canvas.drawPath(right, violet);
    canvas.drawCircle(
      const Offset(32, 5),
      3,
      Paint()..color = const Color(0xFF8060FF),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NuminationMarkPainter oldDelegate) => false;
}
