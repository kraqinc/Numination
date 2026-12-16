import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/error_messages.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/theme_controller.dart';
import 'package:numination/core/numi_icons.dart';
import '../widgets/numi_loading_animation.dart';

class GhostChatScreen extends ConsumerStatefulWidget {
  const GhostChatScreen({super.key});

  @override
  ConsumerState<GhostChatScreen> createState() => _GhostChatScreenState();
}

class _GhostMessage {
  final String text;
  final bool fromUser;
  const _GhostMessage({required this.text, required this.fromUser});
}

class _GhostChatScreenState extends ConsumerState<GhostChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<_GhostMessage> _messages = [];
  bool _isSending = false;

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() {
      _messages.add(_GhostMessage(text: text, fromUser: true));
      _isSending = true;
      _messageController.clear();
    });
    _scrollToBottom();

    try {
      // El chat privado no persiste mensajes en Chat/Message.
      final response = await ApiClient.postQueued('/ai/chat/queue', {
        'prompt': text,
        'mode': 'chat',
      });
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final chatResponse = ChatResponse.fromJson(data);
      if (!mounted) return;
      setState(() {
        _messages.add(
          _GhostMessage(text: chatResponse.response, fromUser: false),
        );
      });
    } catch (e) {
      if (!mounted) return;
      final message = e is ApiException
          ? e.message
          : AppErrorMessages.fromException(
              e,
              fallback: AppErrorMessages.aiUnavailable,
            );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$message No se descontaron créditos si la IA no respondió.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(AppLocale.t('incognito_chat')),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  AppLocale.t('incognito_notice'),
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Text(
                        'Preguntá lo que quieras, sin dejar rastro',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 15,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final msg = _messages[index];
                        return Align(
                          alignment: msg.fromUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.78,
                            ),
                            decoration: BoxDecoration(
                              color: msg.fromUser
                                  ? palette.accent
                                  : palette.surfaceAlt,
                              borderRadius: BorderRadius.circular(19),
                            ),
                            child: Text(
                              msg.text,
                              style: TextStyle(
                                color: msg.fromUser
                                    ? Colors.white
                                    : palette.textPrimary,
                                fontSize: 15,
                                height: 1.42,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 7, 6),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                        ),
                        cursorColor: palette.accent,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendMessage(),
                        decoration: InputDecoration(
                          hintText: AppLocale.t('ask_something'),
                          hintStyle: TextStyle(color: palette.textSecondary),
                          border: InputBorder.none,
                          filled: false,
                          isCollapsed: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                    _isSending
                        ? const SizedBox(
                            width: 40,
                            height: 40,
                            child: Padding(
                              padding: EdgeInsets.all(10),
                              child: NumiLoadingAnimation(),
                            ),
                          )
                        : IconButton.filled(
                            tooltip: AppErrorMessages.isEnglish
                                ? 'Send message'
                                : 'Enviar mensaje',
                            onPressed: _sendMessage,
                            style: IconButton.styleFrom(
                              fixedSize: const Size.square(40),
                              backgroundColor: palette.accent,
                              foregroundColor: Colors.white,
                              shape: const CircleBorder(),
                            ),
                            icon: const Icon(NumiIcons.send_rounded, size: 18),
                          ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
