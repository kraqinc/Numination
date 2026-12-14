import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error_messages.dart';
import '../../core/theme_controller.dart';
import '../../core/theme.dart';
import '../services/shared_chat_service.dart';
import '../widgets/shared_chat_widgets.dart';

class SharedChatMembersScreen extends ConsumerStatefulWidget {
  const SharedChatMembersScreen({
    super.key,
    required this.chat,
  });

  final SharedChat chat;

  @override
  ConsumerState<SharedChatMembersScreen> createState() =>
      _SharedChatMembersScreenState();
}

class _SharedChatMembersScreenState
    extends ConsumerState<SharedChatMembersScreen> {
  final _service = SharedChatService();

  List<SharedChatMember> _members = [];
  bool _loading = true;
  bool _working = false;
  String? _error;

  bool get _english => AppErrorMessages.isEnglish;
  String get _currentUserId => _service.currentUserId ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final members = await _service.getMembers(widget.chat.id);
      if (!mounted) return;
      setState(() {
        _members = members;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = SharedChatService.friendlyError(
          error,
          english: _english,
        );
      });
    }
  }

  String _myRole() {
    final matches = _members.where(
      (member) => member.userId == _currentUserId,
    );
    return matches.isEmpty ? 'member' : matches.first.role;
  }

  bool _canRemove(SharedChatMember member) {
    final role = _myRole();
    if (member.userId == _currentUserId ||
        member.userId == widget.chat.ownerId) {
      return false;
    }
    if (role == 'owner') return true;
    return role == 'admin' && member.role == 'member';
  }

  Future<void> _remove(SharedChatMember member) async {
    final palette = ref.read(appPaletteProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: palette.surface,
        title: Text(
          _english ? 'Remove member?' : '¿Quitar integrante?',
          style: TextStyle(color: palette.textPrimary),
        ),
        content: Text(
          (_english ? 'Remove ' : 'Quitar a ') + member.name +
              (_english ? ' from this group?' : ' de este grupo?'),
          style: TextStyle(color: palette.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_english ? 'Cancel' : 'Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_english ? 'Remove' : 'Quitar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted || _working) return;
    setState(() => _working = true);
    try {
      await _service.removeMember(
        chatId: widget.chat.id,
        userId: member.userId,
      );
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            SharedChatService.friendlyError(
              error,
              english: _english,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final myRole = _myRole();

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        title: Text(
          _english ? 'Group members' : 'Integrantes del grupo',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _english ? 'Refresh' : 'Actualizar',
            onPressed: _working ? null : _load,
            icon: Icon(Icons.refresh_rounded, color: palette.textPrimary),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: _loading
              ? Center(
                  child: CircularProgressIndicator(
                    color: palette.accent,
                    strokeWidth: 2,
                  ),
                )
              : _error != null
                  ? SharedChatEmptyState(
                      palette: palette,
                      title: _english
                          ? 'Members unavailable'
                          : 'No se pudieron cargar',
                      description: _error!,
                      icon: Icons.cloud_off_outlined,
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 26),
                      children: [
                        SharedChatPanel(
                          palette: palette,
                          child: Row(
                            children: [
                              const SharedChatAvatar(size: 46, iconSize: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.chat.title,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _members.length.toString() +
                                          ' / ' +
                                          widget.chat.maxMembers.toString() +
                                          (_english ? ' members' : ' integrantes'),
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 19),
                        Row(
                          children: [
                            Text(
                              _english ? 'PEOPLE' : 'PERSONAS',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 10,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _english
                                  ? 'Your role: ' + myRole
                                  : 'Tu rol: ' + myRole,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ..._members.map(
                          (member) => Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: _MemberCard(
                              member: member,
                              palette: palette,
                              english: _english,
                              canRemove: _canRemove(member),
                              working: _working,
                              onRemove: () => _remove(member),
                              isCurrentUser: member.userId == _currentUserId,
                            ),
                          ),
                        ),
                        if (_myRole() == 'admin' || _myRole() == 'owner')
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Text(
                              _english
                                  ? 'Admins can remove members. Only the owner can remove another admin.'
                                  : 'Los administradores pueden quitar integrantes. Solo el propietario puede quitar a otro admin.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11,
                                height: 1.4,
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

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.member,
    required this.palette,
    required this.english,
    required this.canRemove,
    required this.working,
    required this.onRemove,
    required this.isCurrentUser,
  });

  final SharedChatMember member;
  final AppPalette palette;
  final bool english;
  final bool canRemove;
  final bool working;
  final VoidCallback onRemove;
  final bool isCurrentUser;

  @override
  Widget build(BuildContext context) {
    final roleLabel = switch (member.role) {
      'owner' => english ? 'Owner' : 'Propietario',
      'admin' => 'Admin',
      _ => english ? 'Member' : 'Miembro',
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 8, 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: palette.surfaceAlt,
            backgroundImage: member.avatarUrl?.isNotEmpty == true
                ? NetworkImage(member.avatarUrl!)
                : null,
            child: member.avatarUrl?.isNotEmpty == true
                ? null
                : Text(
                    member.name.isEmpty
                        ? '?'
                        : member.name.substring(0, 1).toUpperCase(),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name + (isCurrentUser ? (english ? ' (you)' : ' (tú)') : ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  roleLabel,
                  style: TextStyle(
                    color: member.role == 'owner'
                        ? palette.accent
                        : palette.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (canRemove)
            IconButton(
              tooltip: english ? 'Remove member' : 'Quitar integrante',
              onPressed: working ? null : onRemove,
              icon: Icon(
                Icons.person_remove_alt_1_rounded,
                color: const Color(0xFFE17878),
                size: 19,
              ),
            ),
        ],
      ),
    );
  }
}
