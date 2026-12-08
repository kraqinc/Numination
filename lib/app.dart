import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/auth_controller.dart';
import 'core/api.dart';
import 'core/connectivity_banner.dart';
import 'features/screens/confirm_age_screen.dart';
import 'core/i18n.dart';
import 'core/theme_controller.dart';
import 'core/theme.dart';
import 'features/screens/auth_screen.dart';
import 'features/screens/account_suspended_screen.dart';
import 'features/screens/home_screen.dart';
import 'features/screens/reset_password_screen.dart';
import 'l10n/gen/app_localizations.dart';
import 'features/widgets/numi_skeleton.dart';

class NuminationApp extends ConsumerWidget {
  const NuminationApp({super.key});

  static final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ApiClient.setAccountSuspensionHandler(
      () => ref.read(authControllerProvider.notifier).refresh(),
    );
    final AuthState auth = ref.watch(authControllerProvider);
    final palette = ref.watch(appPaletteProvider);

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthPasswordRecovery && previous is! AuthPasswordRecovery) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final navigator = _navigatorKey.currentState;
          if (navigator == null) return;
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => const ResetPasswordScreen(),
            ),
            (route) => false,
          );
        });
      }
    });

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Numination',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(palette),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      // Reproduce el comportamiento del i18n casero anterior: usa el
      // idioma del dispositivo si está soportado, si no cae a español.
      // No depende del orden en que gen-l10n genere supportedLocales.
      localeListResolutionCallback: (deviceLocales, supportedLocales) {
        for (final device in deviceLocales ?? const <Locale>[]) {
          for (final supported in supportedLocales) {
            if (supported.languageCode == device.languageCode) return supported;
          }
        }
        return const Locale('es');
      },
      builder: (context, child) {
        ApiClient.setLanguageCode(Localizations.localeOf(context).languageCode);
        AppLocale.bind(context);
        return ConnectivityBanner(child: child ?? const SizedBox.shrink());
      },
      home: switch (auth) {
        AuthPasswordRecovery() => const ResetPasswordScreen(),
        AuthAccountSuspended(:final suspension) => AccountSuspendedScreen(
          suspension: suspension,
        ),
        AuthVerificationUnavailable() => const _VerificationUnavailableScreen(),
        AuthAuthenticated(:final bannedUnderage, :final ageConfirmed) =>
          bannedUnderage || !ageConfirmed
              ? const ConfirmAgeScreen()
              : const HomeScreen(),
        AuthUnauthenticated() => const AuthScreen(),
        AuthInitial() => const _SplashScreen(),
      },
    );
  }
}

class _VerificationUnavailableScreen extends ConsumerWidget {
  const _VerificationUnavailableScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off, size: 42),
            const SizedBox(height: 16),
            const Text(
              'No se pudo verificar tu cuenta',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text('Comprueba tu conexión e inténtalo de nuevo.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).refresh(),
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFECECEC),
      body: Center(child: NumiSkeleton(kind: NumiSkeletonKind.splash)),
    );
  }
}
