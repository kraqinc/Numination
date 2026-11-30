import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:numination/core/error_messages.dart';
import 'package:numination/core/numi_icons.dart';

/// Watches actual internet reachability, not only whether Wi-Fi/mobile data is
/// switched on. Network interfaces can remain present with no route to the
/// internet (for example, an access point without uplink or mobile radio with
/// no signal).
class ConnectivityBanner extends StatefulWidget {
  const ConnectivityBanner({super.key, required this.child});

  final Widget child;

  @override
  State<ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends State<ConnectivityBanner>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _probeTimer;
  bool _isOffline = false;
  bool _checking = false;
  int _failedChecks = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = Connectivity().onConnectivityChanged.listen((_) {
      unawaited(_checkInternet());
    });
    unawaited(_checkInternet());
    _probeTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(_checkInternet()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_checkInternet());
  }

  Future<void> _checkInternet() async {
    if (_checking) return;
    _checking = true;
    try {
      final networks = await Connectivity().checkConnectivity();
      if (networks.every((result) => result == ConnectivityResult.none)) {
        _failedChecks = 2;
        _setOffline(true);
        return;
      }

      // A successful link-layer check is not enough: test a tiny HTTPS
      // response so Wi-Fi without uplink and dead mobile data are detected.
      final response = await http
          .get(Uri.https('connectivitycheck.gstatic.com', '/generate_204'))
          .timeout(const Duration(seconds: 4));
      if (response.statusCode == 204) {
        _failedChecks = 0;
        _setOffline(false);
      } else {
        _recordFailure();
      }
    } catch (_) {
      _recordFailure();
    } finally {
      _checking = false;
    }
  }

  void _recordFailure() {
    _failedChecks++;
    if (_failedChecks >= 2) _setOffline(true);
  }

  void _setOffline(bool offline) {
    if (offline == _isOffline || !mounted) return;
    setState(() => _isOffline = offline);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _probeTimer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = AppErrorMessages.isEnglish
        ? 'No internet connection. Check Wi-Fi or mobile data.'
        : 'No hay conexión a internet. Revisa el Wi-Fi o los datos móviles.';

    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOut,
              offset: _isOffline ? Offset.zero : const Offset(0, -1.5),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _isOffline ? 1 : 0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xFFB3261E),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            NumiIcons.wifi_off_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              message,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
