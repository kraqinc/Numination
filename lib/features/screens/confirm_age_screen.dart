import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api.dart';
import '../../core/error_messages.dart';
import '../../core/auth_controller.dart';

import 'home_screen.dart';
import '../widgets/numi_loading_animation.dart';

const _ageConfirmedKey = 'age_14_plus';
const _bannedUnderageKey = 'banned_underage';

bool isAgeConfirmed(User? user) {
  return user?.userMetadata?[_ageConfirmedKey] == true;
}

bool isBannedUnderage(User? user) {
  return user?.userMetadata?[_bannedUnderageKey] == true;
}

Widget nextScreenAfterAuth(User? user) {
  if (user == null || !isAgeConfirmed(user) || isBannedUnderage(user)) {
    return const ConfirmAgeScreen();
  }
  return const HomeScreen();
}

class ConfirmAgeScreen extends ConsumerStatefulWidget {
  const ConfirmAgeScreen({super.key});

  @override
  ConsumerState<ConfirmAgeScreen> createState() => _ConfirmAgeScreenState();
}

class _ConfirmAgeScreenState extends ConsumerState<ConfirmAgeScreen> {
  bool _confirmed = false;
  bool _isLoading = false;
  bool _banned = false;
  String? _errorText;

  static const _bg = Color(0xFF101010);
  static const _navy = Color(0xFFF3F0E9);
  static const _ink = Color(0xFFF2F2F2);
  static const _muted = Color(0xFF929292);
  static const _line = Color(0xFF343434);

  @override
  void initState() {
    super.initState();
    final authState = ref.read(authControllerProvider);
    _banned =
        isBannedUnderage(Supabase.instance.client.auth.currentUser) ||
        (authState is AuthAuthenticated && authState.bannedUnderage);
  }

  Future<void> _onContinue() async {
    if (!_confirmed || _isLoading) return;

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        throw const ApiException(
          401,
          'Tu sesión expiró. Inicia sesión nuevamente.',
        );
      }
      ApiClient.setToken(session.accessToken);

      final response = await ApiClient.post('/auth/age', {
        'confirmed14Plus': true,
      });
      final data = ApiClient.decode(response);
      if (data is! Map<String, dynamic> || data['verified'] != true) {
        throw const ApiException(500, 'El backend no confirmó la edad.');
      }

      final currentUser = Supabase.instance.client.auth.currentUser;

      if (currentUser != null) {
        final metadata = <String, dynamic>{
          ...(currentUser.userMetadata ?? const <String, dynamic>{}),
          'age_14_plus': true,
          'banned_underage': false,
          'numination_email_pending': false,
        };

        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: metadata),
        );
      }

      await ref.read(authControllerProvider.notifier).refresh();
      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
        (route) => false,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => _errorText = AppErrorMessages.fromAuthError(
            e.message,
            fallback: AppErrorMessages.ageConfirmationFailed,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = AppErrorMessages.ageConfirmationFailed);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onUnderage() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Esta cuenta se bloqueará',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: _ink,
          ),
        ),
        content: const Text(
          'Numination es solo para mayores de 14 años. Si continúas, esta cuenta quedará baneada y no podrás entrar.',
          style: TextStyle(fontSize: 14, height: 1.4, color: _ink),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: _muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Bloquear cuenta',
              style: TextStyle(
                color: Color(0xFFC23B3B),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true || _isLoading) return;

    setState(() {
      _isLoading = true;
      _errorText = null;
    });
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null) {
        ApiClient.setToken(session.accessToken);
        try {
          await ApiClient.post('/auth/age', {'confirmedUnder14': true});
        } catch (_) {}
      }
    } finally {
      await Supabase.instance.client.auth.signOut();
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _signOut();
      },
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 480,
                      minHeight: constraints.maxHeight,
                    ),
                    child: _banned ? _bannedBody() : _confirmBody(),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _confirmBody() {
    final canContinue = _confirmed && !_isLoading;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerLeft, child: IconButton(tooltip: 'Volver', onPressed: _isLoading ? null : _signOut, icon: const Icon(Icons.arrow_back, color: _ink, size: 25))),
          const SizedBox(height: 24),
          Center(child: Container(width: 112, height: 112, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF171717), border: Border.all(color: _line)), child: const Icon(Icons.verified_user_outlined, color: _ink, size: 58))),
          const SizedBox(height: 30),
          const Text('Confirma tu edad', textAlign: TextAlign.center, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.12, letterSpacing: -0.6, color: _ink)),
          const SizedBox(height: 14),
          const Text('Para continuar usando Numination, confirma que cumples con el requisito mínimo de edad.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.45, color: _muted)),
          const SizedBox(height: 34),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(20), border: Border.all(color: _line)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: const Color(0xFF101010),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: _isLoading ? null : () => setState(() => _confirmed = !_confirmed),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: _confirmed ? _navy : Colors.transparent, borderRadius: BorderRadius.circular(7), border: Border.all(color: _confirmed ? _navy : _line, width: 1.4)),
                          child: _confirmed ? const Icon(Icons.check, size: 19, color: Color(0xFF171717)) : null,
                        ),
                        const SizedBox(width: 14),
                        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Confirmo que tengo 14 años o más', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3, color: _ink)),
                          SizedBox(height: 7),
                          Text.rich(TextSpan(style: TextStyle(fontSize: 13, height: 1.45, color: _muted), children: [
                            TextSpan(text: 'Acepto los '),
                            TextSpan(text: 'Términos de servicio', style: TextStyle(color: _ink)),
                            TextSpan(text: ' y la '),
                            TextSpan(text: 'Política de privacidad', style: TextStyle(color: _ink)),
                            TextSpan(text: ' de Numination.'),
                          ])),
                        ])),
                      ]),
                    ),
                  ),
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(_errorText!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFF8888), fontSize: 13)),
                ],
                const SizedBox(height: 18),
                SizedBox(height: 54, child: ElevatedButton(
                  onPressed: canContinue ? _onContinue : null,
                  style: ElevatedButton.styleFrom(backgroundColor: _navy, foregroundColor: const Color(0xFF171717), disabledBackgroundColor: const Color(0xFF555555), disabledForegroundColor: const Color(0xFFB0B0B0), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: _isLoading ? const SizedBox(width: 20, height: 20, child: NumiLoadingAnimation()) : const Text('Confirmar y continuar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                )),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text('Esta verificación nos ayuda a mantener un entorno seguro para todos.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.45, color: _muted)),
        ],
      ),
    );
  }

  Widget _bannedBody() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Account\nblocked.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: -0.6,
            color: _ink,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Esta cuenta está baneada porque se declaró\nmenor de 14 años. Numination no está\ndisponible para ti.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.45, color: _muted),
        ),
        const SizedBox(height: 36),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _signOut,
            style: ElevatedButton.styleFrom(
              backgroundColor: _navy,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            child: const Text(
              'Salir',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
