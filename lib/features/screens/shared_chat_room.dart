import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/error_messages.dart';
import '../../core/theme_controller.dart';
import '../../core/theme.dart';
import '../services/shared_chat_service.dart';
import '../widgets/shared_chat_widgets.dart';
import 'shared_chat_info.dart';

class SharedChatRoomScreen extends ConsumerStatefulWidget {
  const SharedChatRoomScreen({
    super.key,
    required this.chat,
  });

  final SharedChat chat;

  @override
  ConsumerState<SharedChatRoomScreen> createState() =>
      _SharedChatRoomScreenState();
}

class _SharedChatRoomScreenState
    extends ConsumerState<SharedChatRoomScreen> {
  final _service = SharedChatService();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  StreamSubscription<List<Map<String, dynamic>>>? _messagesSubscription;
  List<Map<String, dynamic>> _messages = [];
  List<SharedChatMember> _members = [];
  bool _loading = true;
  bool _sending = false;
  String? _streamError;

  bool get _english => AppErrorMessages.isEnglish;
  String get _currentUserId => _service.currentUserId ?? '';

  @override
  void initState() {
    super.initState();
    _loadMembers();
    _messagesSubscription = _service.watchMessages(widget.chat.id).listen(
      (messages) {
        final wasNearBottom = !_scrollController.hasClients ||
            (_scrollController.position.maxScrollExtent -
                    _scrollController.position.pixels) <
                120;
        final previousLength = _messages.length;

        if (!mounted) return;
        setState(() {
          _messages = messages;
          _loading = false;
          _streamError = null;
        });

        if (messages.length >= previousLength && wasNearBottom) {
          _scrollToBottom();
        }
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _streamError = SharedChatService.friendlyError(
            error,
            english: _english,
          );
        });
      },
    );
  }

  @override
  void dispose() {
    _messagesSubscription?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      final members = await _service.getMembers(widget.chat.id);
      if (!mounted) return;
      setState(() => _members = members);
    } catch (_) {
      // The message stream remains usable if member metadata is unavailable.
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 230),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final content = _messageController.text.trim();
    if (content.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      await _service.sendMessage(
        chatId: widget.chat.id,
        content: content,
      );
      if (!mounted) return;
      _messageController.clear();
      _scrollToBottom();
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
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openInfo() async {
    final left = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SharedChatInfoScreen(chat: widget.chat),
      ),
    );
    if (left == true && mounted) {
      Navigator.of(context).pop(true);
    } else if (mounted) {
      _loadMembers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final memberNames = {
      for (final member in _members) member.userId: member.name,
    };
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        iconTheme: IconThemeData(color: palette.textPrimary),
        titleSpacing: 0,
        title: InkWell(
          onTap: _openInfo,
          borderRadius: BorderRadius.circular(12),
          child: Row(
            children: [
              const SharedChatAvatar(size: 38, iconSize: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.chat.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _members.isEmpty
                          ? (_english ? 'Shared conversation' : 'Conversación compartida')
                          : _members.length.toString() +
                              ' ' +
                              (_english ? 'members' : 'integrantes'),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: _english ? 'Group details' : 'Detalles del grupo',
            onPressed: _openInfo,
            icon: Icon(
              Icons.info_outline_rounded,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 15,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _english
                        ? 'Messages are visible only to group members.'
                        : 'Los mensajes solo son visibles para los integrantes.',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
                Text(
                  _members.length.toString() +
                      '/' +
                      widget.chat.maxMembers.toString(),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? Center(
                    child: CircularProgressIndicator(
                      color: palette.accent,
                      strokeWidth: 2,
                    ),
                  )
                : _streamError != null && _messages.isEmpty
                    ? SharedChatEmptyState(
                        palette: palette,
                        title: _english
                            ? 'Could not load messages'
                            : 'No se pudieron cargar los mensajes',
                        description: _streamError!,
                        icon: Icons.cloud_off_outlined,
                      )
                    : _messages.isEmpty
                        ? SharedChatEmptyState(
                            palette: palette,
                            title: _english
                                ? 'Start the conversation'
                                : 'Inicia la conversación',
                            description: _english
                                ? 'Send the first message to everyone in this group.'
                                : 'Envía el primer mensaje para todos los integrantes.',
                            icon: Icons.forum_outlined,
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final message = _messages[index];
                              final senderId =
                                  message['sender_id']?.toString() ?? '';
                              final isMine = senderId == _currentUserId;
                              final kind = message['kind']?.toString() ?? 'text';
                              final name = isMine
                                  ? (_english ? 'You' : 'Tú')
                                  : (memberNames[senderId] ??
                                      (kind == 'ai' ? 'Numination' : 'Usuario'));

                              return _SharedChatMessageBubble(
                                content: message['content']?.toString() ?? '',
                                sender: name,
                                createdAt: DateTime.tryParse(
                                  message['created_at']?.toString() ?? '',
                                ),
                                isMine: isMine,
                                kind: kind,
                                palette: palette,
                                maxWidth: size.width * 0.78,
                                english: _english,
                              );
                            },
                          ),
          ),
          _MessageComposer(
            palette: palette,
            controller: _messageController,
            sending: _sending,
            english: _english,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _SharedChatMessageBubble extends StatelessWidget {
  const _SharedChatMessageBubble({
    required this.content,
    required this.sender,
    required this.createdAt,
    required this.isMine,
    required this.kind,
    required this.palette,
    required this.maxWidth,
    required this.english,
  });

  final String content;
  final String sender;
  final DateTime? createdAt;
  final bool isMine;
  final String kind;
  final AppPalette palette;
  final double maxWidth;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final system = kind == 'system';
    final ai = kind == 'ai';
    final background = isMine
        ? palette.accent.withValues(alpha: 0.16)
        : palette.surface;

    return Align(
      alignment: system
          ? Alignment.center
          : isMine
              ? Alignment.centerRight
              : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: system ? maxWidth * 0.9 : maxWidth,
        ),
        margin: EdgeInsets.only(
          top: system ? 8 : 5,
          bottom: 5,
          left: isMine ? 36 : 0,
          right: isMine ? 0 : 36,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: system ? 12 : 14,
          vertical: system ? 8 : 11,
        ),
        decoration: BoxDecoration(
          color: system ? palette.surfaceAlt : background,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(17),
            topRight: const Radius.circular(17),
            bottomLeft: Radius.circular(isMine ? 17 : 5),
            bottomRight: Radius.circular(isMine ? 5 : 17),
          ),
          border: Border.all(
            color: isMine
                ? palette.accent.withValues(alpha: 0.22)
                : palette.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMine && !system) ...[
              Text(
                ai ? 'Numination' : sender,
                style: TextStyle(
                  color: ai ? palette.accent : palette.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
            ],
            SelectableText(
              content,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: system ? 11 : 14,
                height: 1.42,
              ),
            ),
            if (!system) ...[
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  createdAt == null
                      ? ''
                      : DateFormat('HH:mm').format(createdAt!.toLocal()),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 9,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.palette,
    required this.controller,
    required this.sending,
    required this.english,
    required this.onSend,
  });

  final AppPalette palette;
  final TextEditingController controller;
  final bool sending;
  final bool english;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 13),
        decoration: BoxDecoration(
          color: palette.background,
          border: Border(
            top: BorderSide(color: palette.border),
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: english ? 'Write a message…' : 'Escribe un mensaje…',
                      hintStyle: TextStyle(color: palette.textSecondary),
                      filled: true,
                      fillColor: palette.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: palette.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: palette.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(
                          color: palette.accent,
                          width: 1.2,
                        ),
                      ),
                    ),
                    onSubmitted: (_) => onSend(),
                  ),
                ),
                const SizedBox(width: 9),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: FilledButton(
                    onPressed: sending ? null : onSend,
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.arrow_upward_rounded, size: 21),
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
