import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error_messages.dart';
import '../../core/theme_controller.dart';
import '../../core/theme.dart';
import '../services/shared_chat_service.dart';
import '../widgets/shared_chat_widgets.dart';
import 'shared_chat_create.dart';
import 'shared_chat_invite.dart';
import 'shared_chat_room.dart';

class SharedChatsScreen extends ConsumerStatefulWidget {
  const SharedChatsScreen({
    super.key,
    this.desktopSheet = false,
  });

  final bool desktopSheet;

  @override
  ConsumerState<SharedChatsScreen> createState() => _SharedChatsScreenState();
}

class _SharedChatsScreenState extends ConsumerState<SharedChatsScreen> {
  final _service = SharedChatService();
  final _searchController = TextEditingController();

  List<SharedChat> _chats = [];
  bool _loading = true;
  bool _accessDenied = false;
  String? _error;

  bool get _english => AppErrorMessages.isEnglish;

  @override
  void initState() {
    super.initState();
    _load();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _accessDenied = false;
        _error = null;
      });
    }

    try {
      final chats = await _service.listChats();
      if (!mounted) return;
      setState(() {
        _chats = chats;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _accessDenied = SharedChatService.isBusinessPlanRequired(error);
        _error = _accessDenied
            ? null
            : SharedChatService.friendlyError(
                error,
                english: _english,
              );
      });
    }
  }

  Future<void> _createChat() async {
    final chatId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const SharedChatCreateScreen(),
      ),
    );

    if (!mounted || chatId == null) return;
    await _load();
    if (!mounted) return;
    final created = _chats.where((chat) => chat.id == chatId);
    if (created.isNotEmpty) await _openChat(created.first);
  }

  Future<void> _joinChat() async {
    final chatId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const SharedChatInviteScreen(),
      ),
    );

    if (!mounted || chatId == null) return;
    await _load();
    if (!mounted) return;
    final joined = _chats.where((chat) => chat.id == chatId);
    if (joined.isNotEmpty) await _openChat(joined.first);
  }

  Future<void> _openChat(SharedChat chat) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SharedChatRoomScreen(chat: chat),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final filtered = _chats.where((chat) {
      return chat.title.toLowerCase().contains(
        _searchController.text.trim().toLowerCase(),
      );
    }).toList(growable: false);

    if (_accessDenied) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          elevation: 0,
          title: Text(
            _english ? 'Group chats' : 'Chats grupales',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SharedChatPanel(
                palette: palette,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline_rounded, color: palette.textSecondary, size: 30),
                    const SizedBox(height: 12),
                    Text(
                      _english ? 'Business plan required' : 'Se requiere el plan Business',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _english
                          ? 'The server did not confirm an active Business plan for this account. Group chats remain locked.'
                          : 'El servidor no confirmó un plan Business activo para esta cuenta. Los chats grupales permanecen bloqueados.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.textSecondary, height: 1.45),
                    ),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(_english ? 'Check access again' : 'Volver a comprobar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _english ? 'Shared Chats' : 'Chats compartidos',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _english ? 'Your group conversations' : 'Tus conversaciones grupales',
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _english ? 'Join with code' : 'Unirse con código',
            onPressed: _joinChat,
            icon: Icon(Icons.link_rounded, color: palette.textPrimary),
          ),
          IconButton(
            tooltip: _english ? 'Create group' : 'Crear grupo',
            onPressed: _createChat,
            icon: Icon(Icons.add_rounded, color: palette.accent),
          ),
          const SizedBox(width: 6),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createChat,
        backgroundColor: palette.accent,
        foregroundColor: palette.accent.computeLuminance() > 0.42
            ? const Color(0xFF101820)
            : Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: Text(_english ? 'New group' : 'Nuevo grupo'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: RefreshIndicator(
            onRefresh: _load,
            color: palette.accent,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
              children: [
                _SharedChatsHero(
                  english: _english,
                  palette: palette,
                  onCreate: _createChat,
                  onJoin: _joinChat,
                ),
                const SizedBox(height: 22),
                TextField(
                  controller: _searchController,
                  style: TextStyle(color: palette.textPrimary),
                  decoration: InputDecoration(
                    hintText: _english ? 'Search groups' : 'Buscar grupos',
                    hintStyle: TextStyle(color: palette.textSecondary),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: palette.textSecondary,
                    ),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: _searchController.clear,
                            icon: Icon(
                              Icons.close_rounded,
                              color: palette.textSecondary,
                            ),
                          ),
                    filled: true,
                    fillColor: palette.surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 15),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: palette.accent, width: 1.3),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(
                      _english ? 'YOUR GROUPS' : 'TUS GRUPOS',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (!_loading)
                      Text(
                        _chats.length.toString(),
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 11),
                if (_loading)
                  Padding(
                    padding: const EdgeInsets.only(top: 50),
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: palette.accent,
                      ),
                    ),
                  )
                else if (_error != null)
                  SharedChatPanel(
                    palette: palette,
                    child: Column(
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          color: palette.textSecondary,
                          size: 28,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: palette.textPrimary),
                        ),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(_english ? 'Try again' : 'Reintentar'),
                        ),
                      ],
                    ),
                  )
                else if (filtered.isEmpty)
                  SharedChatEmptyState(
                    palette: palette,
                    title: _searchController.text.trim().isNotEmpty
                        ? (_english ? 'No groups found' : 'No hay grupos')
                        : (_english ? 'Your group space is empty' : 'Todavía no tienes grupos'),
                    description: _searchController.text.trim().isNotEmpty
                        ? (_english
                            ? 'Try another group name.'
                            : 'Prueba con otro nombre.')
                        : (_english
                            ? 'Create a group for your team or join one with an invite code.'
                            : 'Crea un grupo para tu equipo o únete con un código de invitación.'),
                    icon: Icons.forum_outlined,
                  )
                else
                  ...filtered.map(
                    (chat) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SharedChatCard(
                        chat: chat,
                        palette: palette,
                        onTap: () => _openChat(chat),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SharedChatsHero extends StatelessWidget {
  const _SharedChatsHero({
    required this.english,
    required this.palette,
    required this.onCreate,
    required this.onJoin,
  });

  final bool english;
  final AppPalette palette;
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.accent.withValues(alpha: 0.18),
            palette.surface,
            palette.surface,
          ],
        ),
        border: Border.all(color: palette.accent.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SharedChatAvatar(size: 46, iconSize: 23),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  english ? 'Work better together' : 'Construyan juntos',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.surface.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '10 ' + (english ? 'MAX' : 'MÁX.'),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            english
                ? 'One shared conversation for your whole team, with live messages and simple member controls.'
                : 'Una conversación compartida para todo el equipo, con mensajes en tiempo real y control de integrantes.',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(english ? 'Create group' : 'Crear grupo'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onJoin,
                  icon: const Icon(Icons.link_rounded, size: 17),
                  label: Text(english ? 'Join group' : 'Unirse'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
