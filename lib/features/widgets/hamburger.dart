import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/adaptive_bottom_sheet.dart';
import '../../core/api.dart';
import '../../core/error_messages.dart';
import '../../core/l10n_extensions.dart';
import '../../core/models.dart' show AiModeConfig, ChatSession, Project;
import '../../core/theme_controller.dart';
import '../screens/connectors_screen.dart';
import '../screens/projects_screen.dart';
import '../screens/notification_screen.dart';
import '../screens/shared_chats.dart';
import '../screens/settings_screen.dart';

import 'numi_skeleton.dart';

class AppDrawer extends ConsumerStatefulWidget {
  const AppDrawer({
    super.key,
    required this.email,
    required this.avatarUrl,
    required this.chatRevision,
    required this.modeId,
    required this.availableModes,
    required this.onSelectMode,
    required this.onSelectChat,
    required this.onSearchChats,
    required this.onNewChat,
    required this.onChatDeleted,
    this.desktopSidebar = false,
  });

  final String email;
  final String? avatarUrl;
  final int chatRevision;
  final String modeId;
  final List<AiModeConfig> availableModes;
  final ValueChanged<String> onSelectMode;
  final ValueChanged<ChatSession> onSelectChat;
  final VoidCallback onSearchChats;
  final VoidCallback onNewChat;
  final ValueChanged<ChatSession> onChatDeleted;
  final bool desktopSidebar;

  @override
  ConsumerState<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends ConsumerState<AppDrawer> {
  bool _isLoading = true;
  List<ChatSession> _chats = [];
  String? _resolvedAvatarUrl;
  String? _resolvedDisplayName;
  String? _resolvedTier;
  bool _isBusinessPlan = false;

  @override
  void initState() {
    super.initState();
    _resolvedAvatarUrl = widget.avatarUrl;
    _loadProfile();
    _loadChats();
  }

  @override
  void didUpdateWidget(covariant AppDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.chatRevision != widget.chatRevision) {
      _loadChats();
    }

    if (oldWidget.avatarUrl != widget.avatarUrl) {
      _resolvedAvatarUrl = widget.avatarUrl;
    }
  }

  void _openDrawerModule(Widget Function(bool desktopSheet) pageBuilder) {
    final desktop =
        !kIsWeb &&
        const {
          TargetPlatform.linux,
          TargetPlatform.windows,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform);

    final navigator = Navigator.of(context);
    if (!widget.desktopSidebar) navigator.pop();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !navigator.mounted) return;

      if (!desktop) {
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => pageBuilder(false)),
        );
        return;
      }

      final size = MediaQuery.sizeOf(navigator.context);
      final width = size.width - 32 > 1120 ? 1120.0 : size.width - 32;
      final height = size.height * 0.80 > 820 ? 820.0 : size.height * 0.80;

      showDialog<void>(
        context: navigator.context,
        useRootNavigator: true,
        barrierColor: Colors.black.withValues(alpha: 0.48),
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(16),
          constraints: BoxConstraints(maxWidth: width, maxHeight: height),
          child: SizedBox(
            width: width,
            height: height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: pageBuilder(true),
            ),
          ),
        ),
      );
    });
  }

  Future<void> _loadProfile() async {
    String? avatarUrl;
    String? displayName;
    String? tier;
    var isBusinessPlan = false;

    try {
      final response = await ApiClient.get('/auth/me');
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final user = data['user'];

      if (user is Map) {
        avatarUrl = user['avatarUrl']?.toString();
        displayName = user['displayName']?.toString();
        tier = user['tier']?.toString();
        isBusinessPlan = user['plan']?.toString().trim().toLowerCase() == 'business';
      }
    } catch (_) {}

    final metadata =
        Supabase.instance.client.auth.currentUser?.userMetadata ?? {};

    avatarUrl ??=
        metadata['avatarUrl']?.toString() ?? metadata['avatar_url']?.toString();

    avatarUrl ??= widget.avatarUrl;
    displayName ??= metadata['full_name']?.toString();
    displayName ??= metadata['name']?.toString();
    if (displayName != null && displayName.trim().isEmpty) displayName = null;

    if (!mounted) return;

    setState(() {
      _resolvedAvatarUrl = avatarUrl;
      _resolvedDisplayName = displayName;
      _resolvedTier = tier;
      _isBusinessPlan = isBusinessPlan;
    });
  }

  Future<void> _loadChats() async {
    try {
      final response = await ApiClient.get('/chats');
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final list = (data['chats'] as List? ?? [])
          .map((e) => ChatSession.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (mounted) {
        setState(() {
          _chats = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showChatActions(ChatSession chat) async {
    final palette = ref.read(appPaletteProvider);

    final action = await showAdaptiveBottomSheet<String>(
      context: context,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 10),
                ListTile(
                  leading: Icon(LucideIcons.pencil, color: palette.textPrimary),
                  title: Text(
                    'Cambiar nombre',
                    style: TextStyle(color: palette.textPrimary),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('rename'),
                ),
                ListTile(
                  leading: Icon(LucideIcons.folder, color: palette.textPrimary),
                  title: Text(
                    'Mover a proyecto',
                    style: TextStyle(color: palette.textPrimary),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('move'),
                ),
                ListTile(
                  leading: Icon(LucideIcons.trash2, color: Colors.redAccent),
                  title: const Text(
                    'Eliminar',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop('delete'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;

    switch (action) {
      case 'rename':
        await _renameChat(chat);
        break;
      case 'move':
        await _moveChat(chat);
        break;
      case 'delete':
        await _deleteChat(chat);
        break;
    }
  }

  Future<void> _renameChat(ChatSession chat) async {
    final palette = ref.read(appPaletteProvider);
    final controller = TextEditingController(text: chat.title);

    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: palette.surface,
          title: Text(
            'Cambiar nombre',
            style: TextStyle(color: palette.textPrimary),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 100,
            style: TextStyle(color: palette.textPrimary),
            decoration: InputDecoration(
              hintText: 'Nombre del chat',
              hintStyle: TextStyle(color: palette.textSecondary),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                'Cancelar',
                style: TextStyle(color: palette.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text('Guardar', style: TextStyle(color: palette.accent)),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (!mounted || title == null || title.isEmpty) return;

    try {
      final encodedId = Uri.encodeComponent(chat.id);

      await ApiClient.patch('/chats/$encodedId', {'title': title});

      await _loadChats();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException
                ? e.message
                : 'No se pudo cambiar el nombre del chat',
          ),
        ),
      );
    }
  }

  Future<void> _moveChat(ChatSession chat) async {
    final palette = ref.read(appPaletteProvider);

    try {
      final response = await ApiClient.get('/projects');
      final data = ApiClient.decode(response) as Map<String, dynamic>;

      final projects = (data['projects'] as List? ?? [])
          .map((e) => Project.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();

      if (!mounted) return;

      final selected = await showAdaptiveBottomSheet<String?>(
        context: context,
        backgroundColor: palette.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Mover a proyecto',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(LucideIcons.x, color: palette.textSecondary),
                  title: Text(
                    'Sin proyecto',
                    style: TextStyle(color: palette.textPrimary),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(''),
                ),
                ...projects.map(
                  (project) => ListTile(
                    leading: Icon(LucideIcons.folder, color: palette.accent),
                    title: Text(
                      project.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.textPrimary),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(project.id),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );

      if (!mounted || selected == null) return;

      final encodedId = Uri.encodeComponent(chat.id);

      await ApiClient.patch('/chats/$encodedId', {
        'projectId': selected.isEmpty ? null : selected,
      });

      await _loadChats();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'No se pudo mover el chat',
          ),
        ),
      );
    }
  }

  Future<void> _deleteChat(ChatSession chat) async {
    final palette = ref.read(appPaletteProvider);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: palette.surface,
          title: Text(
            'Eliminar chat',
            style: TextStyle(color: palette.textPrimary),
          ),
          content: Text(
            'Esta conversación y sus mensajes se eliminarán permanentemente.',
            style: TextStyle(color: palette.textSecondary, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancelar',
                style: TextStyle(color: palette.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                'Eliminar',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      final encodedId = Uri.encodeComponent(chat.id);

      await ApiClient.delete('/chats/$encodedId');

      widget.onChatDeleted(chat);

      await _loadChats();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ApiException ? e.message : 'No se pudo eliminar el chat',
          ),
        ),
      );
    }
  }

  // Abre módulos como panel limitado en escritorio.
  // En móvil conserva la navegación por páginas.

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final english = AppErrorMessages.isEnglish;
    final username = _resolvedDisplayName?.trim().isNotEmpty == true
        ? _resolvedDisplayName!.trim()
        : (english ? 'Your account' : 'Usuario');
    final rawTier = _resolvedTier?.trim().toUpperCase();
    final tier = switch (rawTier) {
      'FREE' || 'BASIC' => 'Basic',
      'PRO' => 'Pro',
      'MAX' => 'Max',
      'BUSINESS' => 'Business',
      _ => rawTier == null || rawTier.isEmpty ? null : rawTier,
    };

    return Drawer(
      width: widget.desktopSidebar ? 304 : MediaQuery.sizeOf(context).width * 0.86,
      backgroundColor: palette.surface,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Numination',
                      style: TextStyle(color: palette.textPrimary, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                    ),
                  ),
                  IconButton(
                    tooltip: english ? 'Close' : 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(LucideIcons.panelLeftClose, color: palette.textPrimary),
                  ),
                  IconButton(
                    tooltip: english ? 'Search chats' : 'Buscar chats',
                    onPressed: () {
                      if (!widget.desktopSidebar) Navigator.of(context).pop();
                      widget.onSearchChats();
                    },
                    icon: Icon(LucideIcons.search, color: palette.textPrimary),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Material(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (!widget.desktopSidebar) Navigator.of(context).pop();
                    widget.onNewChat();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Icon(LucideIcons.squarePen, color: palette.textPrimary, size: 21),
                        const SizedBox(width: 12),
                        Text(english ? 'New chat' : 'Chat nuevo', style: TextStyle(color: palette.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                children: [
                  _DrawerItem(
                    icon: LucideIcons.folder,
                    label: english ? 'Projects' : 'Proyectos',
                    color: palette.textPrimary,
                    onTap: () {
                      if (!widget.desktopSidebar) Navigator.of(context).pop();
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProjectsScreen()));
                    },
                  ),
                  if (_isBusinessPlan)
                    _DrawerItem(
                      icon: LucideIcons.users,
                      label: english ? 'Group chats' : 'Chats grupales',
                      color: palette.textPrimary,
                      onTap: () => _openDrawerModule(
                        (desktopSheet) => SharedChatsScreen(desktopSheet: desktopSheet),
                      ),
                    ),
                  _DrawerItem(
                    icon: LucideIcons.bell,
                    label: english ? 'Notifications' : 'Notificaciones',
                    color: palette.textPrimary,
                    onTap: () {
                      if (!widget.desktopSidebar) Navigator.of(context).pop();
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
                    },
                  ),
                  _DrawerItem(
                    icon: LucideIcons.plug,
                    label: context.l10n.connectors,
                    color: palette.textPrimary,
                    onTap: () => _openDrawerModule((desktopSheet) => ConnectorsScreen(desktopSheet: desktopSheet)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: Row(
                children: [
                  Text(english ? 'RECENTS' : 'RECIENTES', style: TextStyle(color: palette.textSecondary, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.7)),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: NumiSkeleton(kind: NumiSkeletonKind.homeHistory, dense: true))
                  : _chats.isEmpty
                      ? Center(
                          child: Text(
                            english ? 'Your recent chats will appear here.' : 'Tus chats recientes aparecerán aquí.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: palette.textSecondary, fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          itemCount: _chats.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 3),
                          itemBuilder: (context, index) {
                            final chat = _chats[index];
                            return Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () {
                                  if (!widget.desktopSidebar) Navigator.of(context).pop();
                                  widget.onSelectChat(chat);
                                },
                                onLongPress: () => _showChatActions(chat),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
                                  child: Row(
                                    children: [
                                      Icon(chat.mode == 'coder' ? LucideIcons.code2 : LucideIcons.messageCircle, size: 19, color: palette.textSecondary),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(chat.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: palette.textPrimary, fontSize: 14, fontWeight: FontWeight.w500)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            Divider(height: 1, color: palette.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: palette.surfaceAlt,
                    backgroundImage: _resolvedAvatarUrl == null ? null : NetworkImage(_resolvedAvatarUrl!),
                    child: _resolvedAvatarUrl == null
                        ? Text(username.isNotEmpty ? username[0].toUpperCase() : 'U', style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w700))
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(username, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: palette.textPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
                        Text(
                          tier == null ? widget.email : 'Plan $tier',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: palette.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: english ? 'Settings' : 'Configuración',
                    onPressed: () => _openDrawerModule((desktopSheet) => SettingsScreen(desktopSheet: desktopSheet)),
                    icon: Icon(LucideIcons.settings, color: palette.textPrimary, size: 21),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          child: Row(
            children: [
              Icon(icon, color: color.withValues(alpha: 0.88), size: 19),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dropdown pill usado tanto en el drawer ("Sesiones") como espejado
/// visualmente por los chips Chat/Coder de la barra inferior. Ambos
/// llaman el mismo callback [onSelectMode] de HomeScreen.
class ModePillDropdown extends ConsumerWidget {
  const ModePillDropdown({
    super.key,
    required this.modeId,
    required this.availableModes,
    required this.onSelectMode,
  });
  final String modeId;
  final List<AiModeConfig> availableModes;
  final ValueChanged<String> onSelectMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appPaletteProvider);
    final current = availableModes.where((m) => m.id == modeId);
    final currentLabel = current.isNotEmpty ? current.first.label : 'Chat';
    return PopupMenuButton<String>(
      color: palette.surfaceAlt,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: onSelectMode,
      // Los items del menú son los modos que devuelve GET /modes, así que
      // agregar un modo nuevo en Supabase lo hace aparecer aquí también,
      // sin recompilar la app.
      itemBuilder: (context) => availableModes
          .map(
            (m) => PopupMenuItem(
              value: m.id,
              child: Text(
                m.label,
                style: TextStyle(color: palette.textPrimary),
              ),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currentLabel,
              style: TextStyle(color: palette.textPrimary, fontSize: 15),
            ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronDown, color: palette.textPrimary, size: 18),
          ],
        ),
      ),
    );
  }
}
