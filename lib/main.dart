import 'dart:io';
import 'package:app_links/app_links.dart';
import 'package:auto_updater/auto_updater.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/api.dart';
import 'core/auth_controller.dart';
import 'core/env.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await _startNumination();
  } catch (error, stackTrace) {
    debugPrint('[NuminationStartup] $error');
    debugPrintStack(stackTrace: stackTrace);
    runApp(_StartupFailureApp(details: error.toString()));
  }
}

Future<void> _startNumination() async {
  await dotenv.load(fileName: '.env');

  if (Env.supabaseUrl.isEmpty || Env.supabasePublishableKey.isEmpty) {
    runApp(const ProviderScope(child: _MissingEnvApp()));
    return;
  }

  // Observa el enlace antes de iniciar Supabase para no perder
  // el marcador de recuperación durante un arranque en frío.
  AppLinks().uriLinkStream.listen(
    (uri) {
      if (uri.scheme == 'numination' &&
          uri.host == 'auth' &&
          uri.queryParameters['flow'] == 'recovery') {
        AuthController.markPasswordRecoveryLink();
      }
    },
    onError: (Object error, StackTrace stackTrace) {
      debugPrint('[AUTH LINK] $error');
    },
  );

  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      detectSessionInUri: true,
    ),
  );

  try {
    final localTimezone = await FlutterTimezone.getLocalTimezone();
    ApiClient.setTimezone(localTimezone.identifier);
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('[Timezone] No se pudo obtener la zona horaria: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  final platform = defaultTargetPlatform;
  // Android uses Supabase browser OAuth; native Google Sign-In
  // remains enabled only on iOS and macOS.
  final supportsNativeGoogleSignIn =
      !kIsWeb &&
      (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS);

  if (supportsNativeGoogleSignIn && Env.googleClientId.trim().isNotEmpty) {
    await GoogleSignIn.instance.initialize(serverClientId: Env.googleClientId);
  }

  await _initializeMacOSUpdater();

  runApp(const ProviderScope(child: NuminationApp()));
}

Future<void> _initializeMacOSUpdater() async {
  if (!Platform.isMacOS) return;

  try {
    await autoUpdater.setFeedURL(
      'https://github.com/kraqinc/Numination/releases/latest/download/appcast.xml',
    );
    await autoUpdater.checkForUpdates();
    await autoUpdater.setScheduledCheckInterval(21600);
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('[NuminationUpdater] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

class _MissingEnvApp extends StatelessWidget {
  const _MissingEnvApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildTheme(AppPalette.of(AppThemeMode.light)),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Numination: configura SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY en .env.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

// numination-build-refresh-2026

// numination-build--refresh-2026

// numgination-build--refresh-2026


class _StartupFailureApp extends StatelessWidget {
  const _StartupFailureApp({required this.details});

  final String details;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Numination',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(AppPalette.of(AppThemeMode.dark)),
      home: Scaffold(
        backgroundColor: const Color(0xFF101010),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Color(0xFFFF7777),
                      size: 42,
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Numination no pudo iniciar',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFF5F5F7),
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'El inicio falló antes de abrir la interfaz. El detalle también quedó registrado en Logcat con la etiqueta NuminationStartup.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFA1A1A6),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF171719),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF343434)),
                      ),
                      child: SelectableText(
                        details,
                        style: const TextStyle(
                          color: Color(0xFFF0F0F0),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: main,
                      child: const Text('Reintentar'),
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
