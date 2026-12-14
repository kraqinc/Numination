import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error_messages.dart';
import '../../core/theme_controller.dart';
import '../services/shared_chat_service.dart';
import '../widgets/shared_chat_widgets.dart';

class SharedChatInviteScreen extends ConsumerStatefulWidget {
  const SharedChatInviteScreen({super.key});

  @override
  ConsumerState<SharedChatInviteScreen> createState() =>
      _SharedChatInviteScreenState();
}

class _SharedChatInviteScreenState
    extends ConsumerState<SharedChatInviteScreen> {
  final _controller = TextEditingController();
  final _service = SharedChatService();

  bool _joining = false;
  String? _error;

  bool get _english => AppErrorMessages.isEnglish;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    _controller.text = data!.text!.trim();
  }

  Future<void> _join() async {
    if (_joining || _controller.text.trim().isEmpty) return;
    setState(() {
      _joining = true;
      _error = null;
    });

    try {
      final chatId = await _service.joinChat(_controller.text);
      if (!mounted) return;
      Navigator.of(context).pop(chatId);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _joining = false;
        _error = SharedChatService.friendlyError(
          error,
          english: _english,
        );
      });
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
          _english ? 'Join a shared chat' : 'Unirse a un chat',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              const Center(
                child: SharedChatAvatar(size: 74, iconSize: 35),
              ),
              const SizedBox(height: 20),
              Text(
                _english ? 'You have an invitation.' : 'Tienes una invitación.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _english
                    ? 'Paste the invite code you received to join the group.'
                    : 'Pega el código que recibiste para entrar al grupo.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 25),
              SharedChatPanel(
                palette: palette,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _english ? 'INVITE CODE' : 'CÓDIGO DE INVITACIÓN',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 11),
                    TextField(
                      controller: _controller,
                      minLines: 2,
                      maxLines: 4,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13,
                      ),
                      decoration: InputDecoration(
                        hintText: _english
                            ? 'Paste your invite code here'
                            : 'Pega aquí tu código',
                        hintStyle: TextStyle(color: palette.textSecondary),
                        filled: true,
                        fillColor: palette.surfaceAlt,
                        suffixIcon: IconButton(
                          tooltip: _english ? 'Paste' : 'Pegar',
                          onPressed: _paste,
                          icon: Icon(
                            Icons.content_paste_rounded,
                            color: palette.textSecondary,
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: palette.accent,
                            width: 1.3,
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Color(0xFFE17878),
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 15),
                    FilledButton.icon(
                      onPressed: _joining ? null : _join,
                      icon: _joining
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.login_rounded),
                      label: Text(
                        _joining
                            ? (_english ? 'Joining…' : 'Uniéndote…')
                            : (_english ? 'Join group' : 'Unirme al grupo'),
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              Text(
                _english
                    ? 'Invite codes are private. Only share them with people who should have access.'
                    : 'Los códigos son privados. Compártelos solo con personas que deban tener acceso.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
