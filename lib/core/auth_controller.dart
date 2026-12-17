import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import 'api.dart';

sealed class AuthState {
  const AuthState();
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated();
}

class AuthPasswordRecovery extends AuthState {
  const AuthPasswordRecovery();
}

class AccountSuspension {
  const AccountSuspension({
    required this.reason,
    required this.startedAt,
    required this.permanent,
    required this.serverClockOffset,
    this.durationSeconds,
    this.expiresAt,
  });

  final String reason;
  final DateTime startedAt;
  final bool permanent;
  final Duration serverClockOffset;
  final int? durationSeconds;
  final DateTime? expiresAt;
  DateTime serverNow() => DateTime.now().add(serverClockOffset);

  factory AccountSuspension.fromJson(Map<String, dynamic> json) {
    final deviceNow = DateTime.now();
    final serverTime = DateTime.tryParse(
      json['serverTime']?.toString() ?? '',
    )?.toLocal();
    return AccountSuspension(
      reason: json['reason']?.toString().trim().isNotEmpty == true
          ? json['reason'].toString()
          : 'No se indicó un motivo.',
      startedAt:
          DateTime.tryParse(json['startedAt']?.toString() ?? '')?.toLocal() ??
          deviceNow,
      permanent: json['permanent'] == true,
      serverClockOffset: serverTime?.difference(deviceNow) ?? Duration.zero,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      expiresAt: DateTime.tryParse(
        json['expiresAt']?.toString() ?? '',
      )?.toLocal(),
    );
  }
}

class AuthAccountSuspended extends AuthState {
  const AuthAccountSuspended(this.suspension);
  final AccountSuspension suspension;
}

class AuthVerificationUnavailable extends AuthState {
  const AuthVerificationUnavailable();
}

class AuthAuthenticated extends AuthState {
  final String userId;
  final String email;
  final bool ageConfirmed;
  final bool bannedUnderage;
  final bool needsPasswordAfterEmailConfirmation;

  const AuthAuthenticated({
    required this.userId,
    required this.email,
    this.ageConfirmed = false,
    this.bannedUnderage = false,
    this.needsPasswordAfterEmailConfirmation = false,
  });

  factory AuthAuthenticated.fromUser(supabase.User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};

    return AuthAuthenticated(
      userId: user.id,
      email: user.email ?? '',
      ageConfirmed: meta['age_14_plus'] == true,
      bannedUnderage: meta['banned_underage'] == true,
      needsPasswordAfterEmailConfirmation:
          meta['numination_email_pending'] == true &&
          user.emailConfirmedAt != null,
    );
  }
}

class AuthController extends Notifier<AuthState> with WidgetsBindingObserver {
  static bool _passwordRecoveryLinkPending = false;

  static void markPasswordRecoveryLink() {
    _passwordRecoveryLinkPending = true;
  }

  StreamSubscription<supabase.AuthState>? _sub;
  int _syncGeneration = 0;
  bool _passwordRecoveryActive = false;
  bool _signOutInProgress = false;

  @override
  AuthState build() {
    final client = supabase.Supabase.instance.client;

    WidgetsBinding.instance.addObserver(this);

    ref.onDispose(() {
      _sub?.cancel();
      WidgetsBinding.instance.removeObserver(this);
    });

    _sub = client.auth.onAuthStateChange.listen(
      (authState) {
        final session = authState.session;

        if (session == null) {
          _syncGeneration++;
          _passwordRecoveryActive = false;
          ApiClient.setToken(null);
          state = const AuthUnauthenticated();
          return;
        }

        ApiClient.setToken(session.accessToken);

        if (authState.event == supabase.AuthChangeEvent.signedIn) {
          unawaited(_reportNewLogin(session.user));
        }

        if (_passwordRecoveryLinkPending) {
          _passwordRecoveryLinkPending = false;
          _passwordRecoveryActive = true;
          _syncGeneration++;
          state = const AuthPasswordRecovery();
          return;
        }

        if (authState.event == supabase.AuthChangeEvent.passwordRecovery) {
          _passwordRecoveryActive = true;
          _syncGeneration++;
          state = const AuthPasswordRecovery();
          return;
        }

        // No sacar al usuario de la pantalla de recuperación
        // mientras esté estableciendo su nueva contraseña.
        if (_passwordRecoveryActive) {
          state = const AuthPasswordRecovery();
          return;
        }

        state = const AuthInitial();
        unawaited(_syncWithBackend(session.user));
      },
      onError: (Object _, StackTrace _) {
        final session = client.auth.currentSession;

        if (session != null) {
          ApiClient.setToken(session.accessToken);
          state = const AuthVerificationUnavailable();
        }
      },
    );

    final session = client.auth.currentSession;

    if (session == null) {
      return const AuthUnauthenticated();
    }

    ApiClient.setToken(session.accessToken);

    if (_passwordRecoveryLinkPending) {
      _passwordRecoveryLinkPending = false;
      _passwordRecoveryActive = true;
      return const AuthPasswordRecovery();
    }

    if (_passwordRecoveryActive) {
      return const AuthPasswordRecovery();
    }

    unawaited(_syncWithBackend(session.user));
    return const AuthInitial();
  }

  Future<void> _reportNewLogin(supabase.User user) async {
    try {
      final provider = user.appMetadata['provider']?.toString() ?? 'unknown';
      final response = await ApiClient.post('/auth/login-event', {
        'provider': provider,
      });
      ApiClient.decode(response);
    } catch (_) {
      // A mail provider outage must never block account sign-in.
    }
  }

  Future<void> _syncWithBackend(supabase.User user) async {
    final client = supabase.Supabase.instance.client;
    final generation = ++_syncGeneration;

    bool isCurrentRequest() =>
        generation == _syncGeneration && client.auth.currentUser?.id == user.id;

    try {
      final response = await ApiClient.get(
        '/auth/me',
      ).timeout(const Duration(seconds: 12));

      final data = ApiClient.decode(response);

      if (data is! Map<String, dynamic>) {
        if (isCurrentRequest()) state = const AuthVerificationUnavailable();
        return;
      }

      final serverUser = data['user'];

      if (serverUser is! Map<String, dynamic>) {
        if (isCurrentRequest()) state = const AuthVerificationUnavailable();
        return;
      }

      if (!isCurrentRequest()) return;

      final suspension = serverUser['suspension'];
      if (suspension is Map && suspension['active'] == true) {
        state = AuthAccountSuspended(
          AccountSuspension.fromJson(Map<String, dynamic>.from(suspension)),
        );
        return;
      }

      state = AuthAuthenticated(
        userId: user.id,
        email: user.email ?? '',
        ageConfirmed: serverUser['ageVerified'] == true,
        bannedUnderage: false,
        needsPasswordAfterEmailConfirmation:
            user.userMetadata?['numination_email_pending'] == true &&
            user.emailConfirmedAt != null,
      );
    } on ApiException catch (e) {
      if (!isCurrentRequest()) return;

      if (e.statusCode == 403) {
        state = AuthAuthenticated(
          userId: user.id,
          email: user.email ?? '',
          ageConfirmed: false,
          bannedUnderage: true,
          needsPasswordAfterEmailConfirmation:
              user.userMetadata?['numination_email_pending'] == true &&
              user.emailConfirmedAt != null,
        );
      } else {
        if (isCurrentRequest()) state = const AuthVerificationUnavailable();
      }
    } catch (_) {
      if (isCurrentRequest()) state = const AuthVerificationUnavailable();
    }
  }

  Future<void> refresh() async {
    final client = supabase.Supabase.instance.client;
    final session = client.auth.currentSession;

    if (session == null) {
      ApiClient.setToken(null);
      state = const AuthUnauthenticated();
      return;
    }

    if (_passwordRecoveryActive) {
      state = const AuthPasswordRecovery();
      return;
    }

    ApiClient.setToken(session.accessToken);
    state = const AuthInitial();
    await _syncWithBackend(session.user);
  }

  Future<void> signOut() async {
    if (_signOutInProgress) return;

    final client = supabase.Supabase.instance.client;
    final session = client.auth.currentSession;

    _passwordRecoveryActive = false;
    _passwordRecoveryLinkPending = false;
    _syncGeneration++;

    if (session == null) {
      ApiClient.setToken(null);
      state = const AuthUnauthenticated();
      return;
    }

    _signOutInProgress = true;
    try {
      await client.auth.signOut();
    } finally {
      _signOutInProgress = false;

      final currentSession = client.auth.currentSession;
      if (currentSession == null) {
        ApiClient.setToken(null);
        state = const AuthUnauthenticated();
      } else {
        ApiClient.setToken(currentSession.accessToken);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refresh());
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
