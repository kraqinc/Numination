import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error_messages.dart';
import '../../core/theme_controller.dart';
import '../../core/theme.dart';
import '../services/shared_chat_service.dart';
import '../widgets/shared_chat_widgets.dart';
import 'shared_chat_members.dart';

class SharedChatInfoScreen extends ConsumerStatefulWidget {
  const SharedChatInfoScreen({
    super.key,
    required this.chat,
  });

  final SharedChat chat;

  @override
  ConsumerState<SharedChatInfoScreen> createState() =>
      _SharedChatInfoScreenState();
}

class _SharedChatInfoScreenState
    extends ConsumerState<SharedChatInfoScreen> {
  final _service = SharedChatService();

  List<SharedChatMember> _members = [];
  bool _loading = true;
  bool _working = false;

  bool get _english => AppErrorMessages.isEnglish;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    try {
      final members = await _service.getMembers(widget.chat.id);
      if (!mounted) return;
      setState(() {
        _members = members;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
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
    }
  }

  Future<void> _openMembers() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SharedChatMembersScreen(chat: widget.chat),
      ),
    );
    if (mounted) await _loadMembers();
  }

  Future<void> _generateInvite() async {
    if (_working) return;
    final remaining = widget.chat.maxMembers - _members.length;

    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _english
                ? 'This group already has 10 members.'
                : 'Este grupo ya tiene 10 integrantes.',
          ),
        ),
      );
      return;
    }

    setState(() => _working = true);
    try {
      final invite = await _service.createInvite(
        chatId: widget.chat.id,
        maxUses: remaining.clamp(1, 9).toInt(),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final palette = ref.read(appPaletteProvider);
          return AlertDialog(
            backgroundColor: palette.surface,
            title: Text(
              _english ? 'Invite code created' : 'Código de invitación creado',
              style: TextStyle(
                color: palette.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _english
                      ? 'Share this private code with the people you want to invite. It can be used ' +
                          remaining.clamp(1, 9).toString() +
                          ' times and expires in 7 days.'
                      : 'Comparte este código privado con las personas que quieras invitar. Puede usarse ' +
                          remaining.clamp(1, 9).toString() +
                          ' veces y vence en 7 días.',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 15),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: palette.border),
                  ),
                  child: SelectableText(
                    invite.token,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 12,
                      height: 1.4,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  (_english ? 'Expires: ' : 'Vence: ') +
                      invite.expiresAt.toLocal().toString().substring(0, 16),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(_english ? 'Close' : 'Cerrar'),
              ),
              FilledButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: invite.token));
                  Navigator.of(dialogContext).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _english ? 'Invite code copied.' : 'Código copiado.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(_english ? 'Copy code' : 'Copiar código'),
              ),
            ],
          );
        },
      );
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

  Future<void> _leaveChat() async {
    final palette = ref.read(appPaletteProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: palette.surface,
        title: Text(
          _english ? 'Leave this group?' : '¿Salir de este grupo?',
          style: TextStyle(color: palette.textPrimary),
        ),
        content: Text(
          _english
              ? 'You will no longer receive or see messages from this group.'
              : 'Dejarás de recibir y ver los mensajes de este grupo.',
          style: TextStyle(color: palette.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_english ? 'Cancel' : 'Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_english ? 'Leave group' : 'Salir'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted || _working) return;
    setState(() => _working = true);
    try {
      await _service.leaveChat(widget.chat.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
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

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        title: Text(
          _english ? 'Group details' : 'Detalles del grupo',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            children: [
              SharedChatPanel(
                palette: palette,
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    const SharedChatAvatar(size: 72, iconSize: 34),
                    const SizedBox(height: 15),
                    Text(
                      widget.chat.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.chat.isOwner
                          ? (_english ? 'Created by you' : 'Creado por ti')
                          : (_english ? 'Private group conversation' : 'Conversación grupal privada'),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _StatPill(
                          icon: Icons.people_alt_outlined,
                          label: _loading
                              ? '—'
                              : _members.length.toString() +
                                  ' / ' +
                                  widget.chat.maxMembers.toString(),
                          palette: palette,
                        ),
                        const SizedBox(width: 8),
                        _StatPill(
                          icon: Icons.lock_outline_rounded,
                          label: _english ? 'Private' : 'Privado',
                          palette: palette,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SharedChatPanel(
                palette: palette,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.people_alt_outlined,
                        color: palette.accent,
                      ),
                      title: Text(
                        _english ? 'Members' : 'Integrantes',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        _loading
                            ? (_english ? 'Loading…' : 'Cargando…')
                            : _members.length.toString() +
                                (_english ? ' people in this group' : ' personas en el grupo'),
                        style: TextStyle(color: palette.textSecondary),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: palette.textSecondary,
                      ),
                      onTap: _openMembers,
                    ),
                    Divider(height: 1, color: palette.border),
                    ListTile(
                      leading: Icon(
                        Icons.person_add_alt_1_rounded,
                        color: palette.accent,
                      ),
                      title: Text(
                        _english ? 'Invite people' : 'Invitar personas',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        _english
                            ? 'Create a one-time private invite code'
                            : 'Genera un código privado de invitación',
                        style: TextStyle(color: palette.textSecondary),
                      ),
                      trailing: _working
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: palette.accent,
                              ),
                            )
                          : Icon(
                              Icons.chevron_right_rounded,
                              color: palette.textSecondary,
                            ),
                      onTap: widget.chat.canManage && !_working
                          ? _generateInvite
                          : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SharedChatPanel(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      color: palette.textSecondary,
                      size: 19,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        _english
                            ? 'Only group members can read messages. Admin actions are verified by Supabase, not just by the app interface.'
                            : 'Solo los integrantes pueden leer los mensajes. Supabase verifica los permisos de administración; no dependen solo de la interfaz.',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.chat.isOwner) ...[
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: _working ? null : _leaveChat,
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(_english ? 'Leave group' : 'Salir del grupo'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE17878),
                    side: BorderSide(
                      color: const Color(0xFFE17878).withValues(alpha: 0.5),
                    ),
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.label,
    required this.palette,
  });

  final IconData icon;
  final String label;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: palette.textSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
