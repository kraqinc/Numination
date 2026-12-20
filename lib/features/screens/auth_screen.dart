import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_controller.dart';
import '../../core/env.dart';
import '../../core/error_messages.dart';
import '../../core/theme.dart';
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

  bool _passwordStep = true;
  bool _showEmailForm = true;
  bool _isLoading = false;
  bool _showPassword = false;
  bool _isSendingReset = false;
  String? _errorText;
  String? _successText;

  static const _ink = AuthColors.text;
  static const _navy = AuthColors.accent;
  static const _muted = AuthColors.muted;
  static const _line = AuthColors.borderStrong;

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
      height: 54,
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
        cursorColor: AuthColors.accent,
        style: const TextStyle(color: AuthColors.text, fontSize: 15),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AuthColors.muted, fontSize: 15),
          suffixIcon: suffix,
          filled: true,
          fillColor: const Color(0xFF101010),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AuthColors.borderStrong)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AuthColors.borderStrong)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AuthColors.text, width: 1.2)),
        ),
      ),
    );
  }

 
  Widget _buildForm({required bool desktop}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: desktop ? 32 : 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 28),
              const Text('Iniciar sesión', textAlign: TextAlign.center, style: TextStyle(color: AuthColors.text, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.8)),
              const SizedBox(height: 10),
              const Text('Bienvenido de nuevo a Numination', textAlign: TextAlign.center, style: TextStyle(color: AuthColors.muted, fontSize: 16)),
              const SizedBox(height: 34),
              Container(
                padding: EdgeInsets.all(desktop ? 28 : 20),
                decoration: BoxDecoration(color: const Color(0xFF151515), borderRadius: BorderRadius.circular(18), border: Border.all(color: AuthColors.borderStrong)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Correo electrónico', style: TextStyle(color: AuthColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    _field(controller: _emailController, focusNode: _emailFocus, hint: 'nombre@ejemplo.com', icon: Icons.mail_outline_rounded, keyboardType: TextInputType.emailAddress, action: TextInputAction.next),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Expanded(child: Text('Contraseña', style: TextStyle(color: AuthColors.text, fontSize: 14, fontWeight: FontWeight.w600))),
                        TextButton(
                          onPressed: _isLoading || _isSendingReset ? null : _sendPasswordReset,
                          style: TextButton.styleFrom(foregroundColor: AuthColors.muted, padding: EdgeInsets.zero, minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          child: const Text('¿Olvidaste tu contraseña?', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _field(controller: _passwordController, focusNode: _passwordFocus, hint: '••••••••', icon: Icons.lock_outline_rounded, obscure: !_showPassword, action: TextInputAction.done, onSubmitted: (_) => _signInWithPassword(), suffix: IconButton(
                      tooltip: _showPassword ? 'Ocultar contraseña' : 'Mostrar contraseña',
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                      icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AuthColors.muted),
                    )),
                    if (_errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(_errorText!, textAlign: TextAlign.center, style: const TextStyle(color: AuthColors.error, fontSize: 13)),
                    ],
                    if (_successText != null) ...[
                      const SizedBox(height: 12),
                      Text(_successText!, textAlign: TextAlign.center, style: const TextStyle(color: AuthColors.success, fontSize: 13)),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _signInWithPassword,
                        style: ElevatedButton.styleFrom(backgroundColor: AuthColors.accent, foregroundColor: const Color(0xFF171717), disabledBackgroundColor: const Color(0xFFB7B4AD), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: _isLoading ? const SizedBox(width: 21, height: 21, child: NumiLoadingAnimation()) : const Text('Continuar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Expanded(child: Divider(color: AuthColors.borderStrong)),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('o', style: TextStyle(color: AuthColors.muted))),
                        const Expanded(child: Divider(color: AuthColors.borderStrong)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _authOptionButton(label: 'Continuar con Google', icon: Image.asset('assets/images/google.png', width: 21, height: 21), onPressed: _onGoogleSignIn),
                    const SizedBox(height: 10),
                    _authOptionButton(label: 'Continuar con GitHub', icon: Image.asset('assets/images/github.png', width: 21, height: 21), onPressed: _onGithubSignIn),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    const Text('¿No tienes una cuenta? ', style: TextStyle(color: AuthColors.muted, fontSize: 14)),
                    GestureDetector(
                      onTap: _isLoading ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CreateAccountScreen())),
                      child: const Text('Regístrate', style: TextStyle(color: AuthColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                  ],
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
          backgroundColor: const Color(0xFF191919),
          foregroundColor: AuthColors.text,
          side: const BorderSide(color: AuthColors.borderStrong),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Row(
          children: [
            SizedBox(width: 22, height: 22, child: icon),
            Expanded(child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
            const SizedBox(width: 22),
          ],
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthColors.background,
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
