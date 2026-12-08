import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/auth_controller.dart';

class AccountSuspendedScreen extends ConsumerStatefulWidget {
  const AccountSuspendedScreen({super.key, required this.suspension});
  final AccountSuspension suspension;

  @override
  ConsumerState<AccountSuspendedScreen> createState() =>
      _AccountSuspendedScreenState();
}

class _AccountSuspendedScreenState
    extends ConsumerState<AccountSuspendedScreen> {
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _updateRemaining();
    if (!widget.suspension.permanent) {
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _updateRemaining(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant AccountSuspendedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suspension.expiresAt != widget.suspension.expiresAt) {
      _updateRemaining();
    }
  }

  void _updateRemaining() {
    final expiry = widget.suspension.expiresAt;
    if (expiry == null || widget.suspension.permanent) return;
    final remaining = expiry.difference(widget.suspension.serverNow());
    if (remaining <= Duration.zero) {
      _timer?.cancel();
      ref.read(authControllerProvider.notifier).refresh();
      return;
    }
    if (mounted) setState(() => _remaining = remaining);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _duration(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours.remainder(24);
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    final parts = <String>[];
    if (days > 0) parts.add('$days ${days == 1 ? 'día' : 'días'}');
    if (hours > 0 || days > 0) parts.add('$hours h');
    parts.add('$minutes min');
    parts.add('$seconds s');
    return parts.join(', ');
  }

  String _date(DateTime date) => DateFormat.yMMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  ).add_Hm().format(date);

  @override
  Widget build(BuildContext context) {
    final suspension = widget.suspension;
    final expiry = suspension.expiresAt;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.gpp_bad_outlined,
                      size: 40,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Tu cuenta ha sido baneada',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text('Motivo'),
                    const SizedBox(height: 4),
                    Text(
                      suspension.reason,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    Text('Aplicada: ${_date(suspension.startedAt)}'),
                    const SizedBox(height: 18),
                    if (suspension.permanent) ...[
                      const Text('La suspensión es permanente.'),
                      const SizedBox(height: 10),
                      const Text(
                        'Si crees que esto fue un error, contacta al equipo de soporte para solicitar una revisión.',
                      ),
                    ] else if (expiry != null) ...[
                      if (suspension.durationSeconds != null) ...[
                        Text(
                          'Duración: ${_duration(Duration(seconds: suspension.durationSeconds!))}',
                        ),
                        const SizedBox(height: 10),
                      ],
                      const Text('Podrás volver a utilizar tu cuenta en:'),
                      const SizedBox(height: 6),
                      Text(
                        _duration(_remaining),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text('Fecha de finalización: ${_date(expiry)}'),
                    ],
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
