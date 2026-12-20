import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../../core/api.dart';
import '../../core/theme_controller.dart';
import '../widgets/numi_skeleton.dart';

class NotificationScreen extends ConsumerStatefulWidget {
  const NotificationScreen({super.key, this.desktopSheet = false});

  final bool desktopSheet;

  @override
  ConsumerState<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends ConsumerState<NotificationScreen>
    with WidgetsBindingObserver {
  final List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];
  Timer? _refreshTimer;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _unread = 0;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 35), (_) {
      unawaited(_load(silent: true));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_load(silent: true));
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (_busy) {
      return;
    }
    _busy = true;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final response = await ApiClient.get('/notifications');
      final decoded = ApiClient.decode(response) as Map<String, dynamic>;
      final rows = (decoded['notifications'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
      if (!mounted) {
        return;
      }
      setState(() {
        _items
          ..clear()
          ..addAll(rows);
        _unread =
            (decoded['unread'] as num?)?.toInt() ??
            rows.where((row) => row['read'] != true).length;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error is ApiException
            ? error.message
            : 'No pudimos cargar las notificaciones.';
        _loading = false;
      });
    } finally {
      _busy = false;
    }
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (item['read'] == true) {
      return;
    }
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) {
      return;
    }
    setState(() {
      item['read'] = true;
      if (_unread > 0) {
        _unread -= 1;
      }
    });
    try {
      final response = await ApiClient.post('/notifications', {
        'action': 'mark_read',
        'id': id,
      });
      ApiClient.decode(response);
    } catch (_) {
      if (!mounted) {
        return;
      }
      await _load(silent: true);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo marcar como leída.')),
      );
    }
  }

  Future<void> _markAllRead() async {
    if (_unread == 0) {
      return;
    }
    try {
      final response = await ApiClient.post('/notifications', {
        'action': 'mark_all_read',
      });
      ApiClient.decode(response);
      if (!mounted) {
        return;
      }
      setState(() {
        for (final item in _items) {
          item['read'] = true;
        }
        _unread = 0;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudieron marcar todas como leídas.'),
        ),
      );
    }
  }

  IconData _iconFor(String type) {
    final normalized = type.toUpperCase();
    if (normalized.contains('FEEDBACK')) {
      return LucideIcons.messageSquare;
    }
    if (normalized.contains('PROJECT')) {
      return LucideIcons.folder;
    }
    if (normalized.contains('SECURITY') || normalized.contains('AUTH')) {
      return LucideIcons.shieldCheck;
    }
    if (normalized.contains('CREDIT') || normalized.contains('BILLING')) {
      return LucideIcons.coins;
    }
    if (normalized.contains('UPDATE') || normalized.contains('VERSION')) {
      return LucideIcons.packageCheck;
    }
    return LucideIcons.bell;
  }

  String _relativeTime(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (parsed == null) {
      return 'Fecha no disponible';
    }
    final elapsed = DateTime.now().difference(parsed);
    if (elapsed.inSeconds < 60) {
      return 'Ahora';
    }
    if (elapsed.inMinutes < 60) {
      return 'Hace ${elapsed.inMinutes} min';
    }
    if (elapsed.inHours < 24) {
      return 'Hace ${elapsed.inHours} h';
    }
    if (elapsed.inDays < 7) {
      return 'Hace ${elapsed.inDays} días';
    }
    return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final visibleItems = _items.where((item) {
      if (_filter == 'unread') return item['read'] != true;
      if (_filter == 'system') {
        final type = item['type']?.toString().toUpperCase() ?? '';
        return type == 'SYSTEM' || type.startsWith('SYSTEM_');
      }
      return true;
    }).toList();

    Widget filterChip(String value, String label) {
      final selected = _filter == value;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _filter = value),
        showCheckmark: false,
        selectedColor: palette.accent,
        backgroundColor: Colors.transparent,
        side: BorderSide(color: selected ? palette.accent : palette.border),
        labelStyle: TextStyle(
          color: selected ? const Color(0xFF171717) : palette.textPrimary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          fontSize: 13,
        ),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.desktopSheet,
        backgroundColor: palette.background,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        title: Text('Notificaciones', style: TextStyle(color: palette.textPrimary)),
        actions: [
          if (_unread > 0)
            TextButton(
              onPressed: _markAllRead,
              style: TextButton.styleFrom(foregroundColor: palette.textPrimary),
              child: const Text('Marcar leídas'),
            ),
          if (widget.desktopSheet)
            IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
            child: Row(
              children: [
                filterChip('all', 'Todas'),
                const SizedBox(width: 8),
                filterChip('unread', 'No leídas'),
                const SizedBox(width: 8),
                filterChip('system', 'Sistema'),
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _loading && _items.isEmpty
                  ? const Center(child: NumiSkeleton(kind: NumiSkeletonKind.notifications))
                  : _error != null && _items.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.cloudOff, size: 38),
                                const SizedBox(height: 14),
                                Text(_error!, textAlign: TextAlign.center),
                                const SizedBox(height: 14),
                                FilledButton.icon(onPressed: () => _load(), icon: const Icon(LucideIcons.refreshCw), label: const Text('Intentar de nuevo')),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: visibleItems.isEmpty
                              ? ListView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    const SizedBox(height: 100),
                                    Icon(LucideIcons.bellOff, size: 42, color: palette.textSecondary),
                                    const SizedBox(height: 16),
                                    Text(
                                      _items.isEmpty ? 'Todo al día' : 'No hay notificaciones en este filtro',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: palette.textPrimary, fontSize: 18, fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 6),
                                    Text('Aquí aparecerán los avisos de tu cuenta y tus proyectos.', textAlign: TextAlign.center, style: TextStyle(color: palette.textSecondary)),
                                  ],
                                )
                              : ListView.separated(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                                  itemCount: visibleItems.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                                  itemBuilder: (context, index) {
                                    final item = visibleItems[index];
                                    final read = item['read'] == true;
                                    final title = item['title']?.toString() ?? 'Notificación';
                                    final message = item['message']?.toString() ?? '';
                                    return Material(
                                      color: palette.surface,
                                      borderRadius: BorderRadius.circular(17),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(17),
                                        onTap: () => _markRead(item),
                                        child: Container(
                                          padding: const EdgeInsets.all(16),
                                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), border: Border.all(color: palette.border)),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.only(top: 3),
                                                child: Icon(_iconFor(item['type']?.toString() ?? ''), color: palette.textPrimary, size: 25),
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w700, fontSize: 15, height: 1.35)),
                                                        ),
                                                        if (!read)
                                                          Container(width: 8, height: 8, decoration: BoxDecoration(color: palette.accent, shape: BoxShape.circle)),
                                                      ],
                                                    ),
                                                    if (message.isNotEmpty) ...[
                                                      const SizedBox(height: 7),
                                                      Text(message, style: TextStyle(color: palette.textSecondary, height: 1.45, fontSize: 14)),
                                                    ],
                                                    const SizedBox(height: 9),
                                                    Text(_relativeTime(item['createdAt'] ?? item['created_at']), style: TextStyle(color: palette.textSecondary, fontSize: 11)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}



}
