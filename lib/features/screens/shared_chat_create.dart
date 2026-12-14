import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error_messages.dart';
import '../../core/theme_controller.dart';
import '../services/shared_chat_service.dart';
import '../widgets/shared_chat_widgets.dart';
import 'plans_screen.dart';

class SharedChatCreateScreen extends ConsumerStatefulWidget {
  const SharedChatCreateScreen({super.key});

  @override
  ConsumerState<SharedChatCreateScreen> createState() =>
      _SharedChatCreateScreenState();
}

class _SharedChatCreateScreenState
    extends ConsumerState<SharedChatCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _service = SharedChatService();

  bool _creating = false;
  bool _businessRequired = false;

  bool get _english => AppErrorMessages.isEnglish;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate() || _creating) return;

    setState(() {
      _creating = true;
      _businessRequired = false;
    });

    try {
      final id = await _service.createChat(_titleController.text);
      if (!mounted) return;
      Navigator.of(context).pop(id);
    } catch (error) {
      if (!mounted) return;
      final businessRequired =
          SharedChatService.isBusinessPlanRequired(error);
      setState(() {
        _creating = false;
        _businessRequired = businessRequired;
      });

      if (businessRequired) {
        await _showBusinessDialog();
      } else {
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
  }

  Future<void> _showBusinessDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ref.read(appPaletteProvider).surface,
        title: Text(
          _english ? 'Business plan required' : 'Necesitas Business',
          style: TextStyle(
            color: ref.read(appPaletteProvider).textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          _english
              ? 'Creating shared groups is included in the Business plan. You can still join a group with a valid invite.'
              : 'La creación de grupos compartidos está incluida en el plan Business. Puedes unirte a un grupo con una invitación válida.',
          style: TextStyle(
            color: ref.read(appPaletteProvider).textSecondary,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_english ? 'Not now' : 'Ahora no'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const PlansScreen(),
                ),
              );
            },
            child: Text(_english ? 'View plans' : 'Ver planes'),
          ),
        ],
      ),
    );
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
          _english ? 'Create a group' : 'Crear grupo',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              const Center(
                child: SharedChatAvatar(size: 76, iconSize: 36),
              ),
              const SizedBox(height: 20),
              Text(
                _english ? 'Bring everyone into one chat.' : 'Reúne a todos en una conversación.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                _english
                    ? 'Create a private space for up to 10 people.'
                    : 'Crea un espacio privado para un máximo de 10 personas.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              SharedChatPanel(
                palette: palette,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _english ? 'GROUP NAME' : 'NOMBRE DEL GRUPO',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 10,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 9),
                      TextFormField(
                        controller: _titleController,
                        autofocus: true,
                        maxLength: 120,
                        textCapitalization: TextCapitalization.sentences,
                        style: TextStyle(color: palette.textPrimary),
                        decoration: InputDecoration(
                          hintText: _english
                              ? 'e.g. Product team'
                              : 'Ej. Equipo de producto',
                          hintStyle: TextStyle(color: palette.textSecondary),
                          filled: true,
                          fillColor: palette.surfaceAlt,
                          counterStyle: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 10,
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
                        validator: (value) {
                          final title = value?.trim() ?? '';
                          if (title.isEmpty) {
                            return _english
                                ? 'Enter a group name.'
                                : 'Escribe un nombre para el grupo.';
                          }
                          if (title.length > 120) {
                            return _english
                                ? 'Use 120 characters or fewer.'
                                : 'Usa 120 caracteres o menos.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: palette.textSecondary,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _english
                                  ? 'Only invited members can see this conversation.'
                                  : 'Solo los integrantes invitados pueden ver esta conversación.',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 13),
              SharedChatPanel(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.workspace_premium_outlined,
                      color: palette.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _english ? 'Business feature' : 'Función Business',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _english
                                ? 'Group creation requires an active Business entitlement. Invited members do not need to be on Business.'
                                : 'Crear grupos requiere una suscripción Business activa. Los invitados no necesitan tener Business.',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_businessRequired) ...[
                const SizedBox(height: 12),
                Text(
                  _english
                      ? 'Your account does not currently have Business access.'
                      : 'Tu cuenta no tiene acceso a Business actualmente.',
                  style: const TextStyle(
                    color: Color(0xFFE19A46),
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _creating ? null : _create,
                icon: _creating
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.add_rounded),
                label: Text(
                  _creating
                      ? (_english ? 'Creating…' : 'Creando…')
                      : (_english ? 'Create shared chat' : 'Crear chat compartido'),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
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
