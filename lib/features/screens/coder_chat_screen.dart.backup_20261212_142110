import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/adaptive_bottom_sheet.dart';
import '../../core/auth_controller.dart';
import '../../core/api.dart';
import '../../core/error_messages.dart';
import '../../core/local_project_sync.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import '../widgets/ai_response.dart';
import '../widgets/coder_preview_screen.dart';
import 'coder_editor_screen.dart';
import 'coder_diff_dialog.dart';
import 'custom_strings.dart';
import 'settings_screen.dart';
import 'projects_screen.dart';
import 'plans_screen.dart';
import 'numi_voice_screen.dart';
import '../widgets/numi_skeleton.dart';

String _coderProviderLabel(String? provider) => switch (provider) {
  'nvidia-coder' => 'Nemotron Coder',
  'codestral' => 'Codestral',
  'pollinations-coder' => 'Qwen Coder',
  'openrouter-coder' => 'OpenRouter Coder',
  _ => 'Numination Coder',
};

bool _isDesktopCoder(BuildContext context) {
  final phonePlatform =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  return !phonePlatform && MediaQuery.sizeOf(context).width >= 1100;
}

class CoderPreviewState {
  final bool ready;
  final String? url;
  final String? message;

  const CoderPreviewState({this.ready = false, this.url, this.message});
}

class CoderPreviewNotifier extends Notifier<CoderPreviewState> {
  CoderPreviewNotifier(this.projectId);

  final String projectId;

  @override
  CoderPreviewState build() => const CoderPreviewState();

  void setPreview({required bool ready, String? url, String? message}) {
    state = CoderPreviewState(ready: ready, url: url, message: message);
  }

  void clear() {
    state = const CoderPreviewState();
  }
}

final coderPreviewProvider =
    NotifierProvider.family<CoderPreviewNotifier, CoderPreviewState, String>(
      CoderPreviewNotifier.new,
    );

class CoderChatScreen extends ConsumerStatefulWidget {
  const CoderChatScreen({
    super.key,
    required this.projectId,
    required this.projectName,
    this.chatId,
    this.localDirectoryPath,
  });

  final String projectId;
  final String projectName;
  final String? chatId;
  final String? localDirectoryPath;

  @override
  ConsumerState<CoderChatScreen> createState() => _CoderChatScreenState();
}

class _CoderMessage {
  final String text;
  final bool fromUser;
  final String? id;
  final bool animateCharacters;

  _CoderMessage({
    required this.text,
    required this.fromUser,
    this.id,
    this.animateCharacters = false,
  });
}

class _CoderAttachment {
  final String name;
  final String content;
  final int sizeBytes;

  const _CoderAttachment({
    required this.name,
    required this.content,
    required this.sizeBytes,
  });
}

class _CoderChatScreenState extends ConsumerState<CoderChatScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _messageController = TextEditingController();
  final _messageFocusNode = FocusNode();
  final _scrollController = ScrollController();
  final stt.SpeechToText _speech = stt.SpeechToText();

  final List<_CoderMessage> _messages = [];
  final List<_CoderAttachment> _pendingAttachments = [];
  final Set<String> _expandedFolders = <String>{};

  String _textBeforeListening = '';

  List<FileItem> _files = [];
  String? _chatId;
  String? _errorText;
  String? _savedZipPath;
  String? _coderProvider;
  String? _drawerAccountName;
  String? _drawerAvatarUrl;

  bool _loadingFiles = true;
  bool _loadingMessages = false;
  int _messageLoadRevision = 0;
  bool _isSending = false;
  bool _openingPreview = false;
  bool _isListening = false;
  bool _speechAvailable = false;
  String _speechLocaleId = 'es_CO';
  void Function(String status)? _voiceSpeechStatusHandler;
  void Function(Object error)? _voiceSpeechErrorHandler;
  String? _localDirectoryPath;
  bool _showFiles = false;
  bool _showDesktopExplorer = true;
  FileItem? _desktopSelectedFile;
  int _mobileCoderTab = 0;
  FileItem? _mobileSelectedFile;
  bool _overthink = false;
  bool _approvalRequired = false;
  bool _hasChanges = false;
  CoderChangeProposal? _pendingChangeProposal;
  bool _proposalDialogOpen = false;
  final List<String> _lastChangedPaths = [];
  final List<String> _lastDeletedPaths = [];
  final Map<String, String?> _diffOriginalContent = {};
  Offset? _mobileGestureStart;
  int? _mobileGesturePointer;
  bool _githubActionBusy = false;
  String? _githubOwner;
  String? _githubRepo;
  String? _githubBaseBranch;
  String? _publishedBranch;

  ApiCancelToken? _generationToken;

  void _startNewCoderChat() {
    _generationToken?.cancel();
    setState(() {
      _chatId = null;
      _messages.clear();
      _pendingAttachments.clear();
      _messageController.clear();
      _isSending = false;
      _errorText = null;
    });
  }

  void _trackMobileGestureDown(PointerDownEvent event) {
    if (!(Platform.isAndroid || Platform.isIOS) ||
        MediaQuery.sizeOf(context).width >= 700 ||
        _mobileGesturePointer != null) {
      return;
    }
    _mobileGesturePointer = event.pointer;
    _mobileGestureStart = event.localPosition;
  }

  void _trackMobileGestureUp(PointerEvent event) {
    if (event.pointer != _mobileGesturePointer) return;
    final start = _mobileGestureStart;
    final delta = event.localPosition - (start ?? event.localPosition);
    _mobileGesturePointer = null;
    _mobileGestureStart = null;
    if (start == null || !mounted) return;

    if (start.dy < 100 && delta.dy > 96 && delta.dy > delta.dx.abs() * 1.25) {
      HapticFeedback.selectionClick();
      _startNewCoderChat();
    } else if (start.dx < 28 &&
        delta.dx > 96 &&
        delta.dx > delta.dy.abs() * 1.25) {
      HapticFeedback.selectionClick();
      final scaffold = _scaffoldKey.currentState;
      if (scaffold != null && !scaffold.isDrawerOpen) scaffold.openDrawer();
    }
  }

  void _cancelMobileGesture(PointerCancelEvent event) {
    if (event.pointer != _mobileGesturePointer) return;
    _mobileGesturePointer = null;
    _mobileGestureStart = null;
  }

  @override
  void initState() {
    super.initState();
    _chatId = widget.chatId;
    _localDirectoryPath = widget.localDirectoryPath;
    if (_localDirectoryPath == null) unawaited(_restoreLocalDirectory());
    _loadingMessages = _chatId != null && _chatId!.isNotEmpty;
    unawaited(_loadDrawerAccount());
    _loadFiles();
    _loadMessages();
    _loadPreviewLink();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refreshPendingProposal(openDialog: true));
    });
  }

  @override
  void dispose() {
    _generationToken?.cancel();
    _speech.stop();
    _messageController.dispose();
    _messageFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDrawerAccount() async {
    String? name;
    String? avatar;
    try {
      final response = await ApiClient.get('/auth/me');
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final user = data['user'];
      if (user is Map) {
        name = user['displayName']?.toString();
        avatar = user['avatarUrl']?.toString();
      }
    } catch (_) {}
    final metadata =
        Supabase.instance.client.auth.currentUser?.userMetadata ?? {};
    name ??= metadata['full_name']?.toString();
    name ??= metadata['name']?.toString();
    avatar ??=
        metadata['avatarUrl']?.toString() ?? metadata['avatar_url']?.toString();
    if (!mounted) return;
    setState(() {
      _drawerAccountName = name?.trim().isEmpty == true ? null : name?.trim();
      _drawerAvatarUrl = avatar;
    });
  }

  Future<void> _initSpeech() async {
    _speechAvailable = await _speech.initialize(
      onStatus: (status) {
        final voiceStatusHandler = _voiceSpeechStatusHandler;
        if (voiceStatusHandler != null) {
          voiceStatusHandler(status);
          return;
        }
        if (status == 'done' || status == 'notListening') {
          if (mounted) {
            setState(() => _isListening = false);
          }
        }
      },
      onError: (error) {
        final voiceErrorHandler = _voiceSpeechErrorHandler;
        if (voiceErrorHandler != null) {
          voiceErrorHandler(error);
          return;
        }
        if (mounted) {
          setState(() => _isListening = false);
        }
      },
      options: Platform.isLinux
          ? [
              stt.SpeechConfigOption(
                'linux',
                'modelName',
                'vosk-model-small-es-0.42',
              ),
              stt.SpeechConfigOption(
                'linux',
                'modelUrl',
                'https://alphacephei.com/vosk/models/vosk-model-small-es-0.42.zip',
              ),
            ]
          : null,
    );

    if (_speechAvailable) {
      try {
        final locales = await _speech.locales();
        for (final wanted in const ['es_CO', 'es_ES', 'es_MX', 'es_US']) {
          if (locales.any((locale) => locale.localeId == wanted)) {
            _speechLocaleId = wanted;
            break;
          }
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _toggleListening() async {
    if (!_speechAvailable) {
      await _initSpeech();
      if (!_speechAvailable) return;
    }

    if (_isListening) {
      await _speech.stop();

      if (mounted) {
        setState(() => _isListening = false);
      }

      return;
    }

    _textBeforeListening = _messageController.text;

    setState(() => _isListening = true);

    await _speech.listen(
      listenOptions: stt.SpeechListenOptions(
        localeId: Platform.isLinux ? 'es_CO' : _speechLocaleId,
        partialResults: true,
        listenFor: const Duration(minutes: 5),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (result) {
        if (!mounted) return;

        final recognized = result.recognizedWords.trim();
        final prefix = _textBeforeListening.trim();

        final combined = prefix.isEmpty
            ? recognized
            : (recognized.isEmpty ? prefix : '$prefix $recognized');

        setState(() {
          _messageController.text = combined;
          _messageController.selection = TextSelection.fromPosition(
            TextPosition(offset: _messageController.text.length),
          );
        });
      },
    );
  }

  Future<void> _loadMessages() async {
    final requestedChatId = _chatId;
    if (requestedChatId == null || requestedChatId.isEmpty) return;

    final loadRevision = ++_messageLoadRevision;

    try {
      final response = await ApiClient.get(
        '/chats/${Uri.encodeComponent(requestedChatId)}/messages',
      );

      final data = ApiClient.decode(response) as Map<String, dynamic>;

      final loadedMessages = (data['messages'] as List? ?? [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .map(
            (row) => _CoderMessage(
              text: '${row['content'] ?? ''}',
              fromUser: row['role'] == 'user',
              id: row['id']?.toString(),
            ),
          )
          .where((message) => message.text.isNotEmpty)
          .toList();

      if (!mounted ||
          loadRevision != _messageLoadRevision ||
          _chatId != requestedChatId) {
        return;
      }

      setState(() {
        _messages
          ..clear()
          ..addAll(loadedMessages);
        _loadingMessages = false;
      });

      _scrollToBottom();
    } catch (_) {
      if (!mounted ||
          loadRevision != _messageLoadRevision ||
          _chatId != requestedChatId) {
        return;
      }

      setState(() {
        _loadingMessages = false;
        _messages.add(
          _CoderMessage(
            text: AppErrorMessages.historyLoadFailed,
            fromUser: false,
          ),
        );
      });
    }
  }

  String _canonicalPreviewUrl(String value) => value.trim();

  Future<Map<String, dynamic>> _requestPreview({
    bool waitForReady = false,
  }) async {
    final response = await ApiClient.postFunction('visual-integ-preview', {
      'action': 'start',
      'projectId': widget.projectId,
    });

    var data = Map<String, dynamic>.from(ApiClient.decode(response) as Map);

    if (!waitForReady ||
        data['previewReady'] == true ||
        data['status'] != 'starting') {
      return data;
    }

    final deadline = DateTime.now().add(const Duration(seconds: 70));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return data;

      final statusResponse = await ApiClient.postFunction(
        'visual-integ-preview',
        {'action': 'status', 'projectId': widget.projectId},
      );

      data = Map<String, dynamic>.from(ApiClient.decode(statusResponse) as Map);

      if (data['previewReady'] == true ||
          data['status'] == 'failed' ||
          data['status'] == 'stopped') {
        return data;
      }
    }

    return data;
  }

  Future<void> _loadPreviewLink() async {
    try {
      final data = await _requestPreview();
      final ready = data['previewReady'] == true;
      final rawUrl = data['previewUrl']?.toString().trim();
      final serverMessage = data['message']?.toString().trim();

      final available = ready && rawUrl != null && rawUrl.isNotEmpty;

      if (!mounted) return;

      ref
          .read(coderPreviewProvider(widget.projectId).notifier)
          .setPreview(
            ready: available,
            url: available ? _canonicalPreviewUrl(rawUrl) : null,
            message: available
                ? null
                : (serverMessage != null && serverMessage.isNotEmpty
                      ? serverMessage
                      : AppErrorMessages.previewNotReady),
          );
    } catch (_) {
      if (!mounted) return;

      ref
          .read(coderPreviewProvider(widget.projectId).notifier)
          .setPreview(
            ready: false,
            url: null,
            message: AppErrorMessages.previewLoadFailed,
          );
    }
  }

  Future<void> _restoreLocalDirectory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPath = prefs.getString(
        'numination.coder.localDirectory.${widget.projectId}',
      );
      if (!mounted || savedPath == null || savedPath.isEmpty) return;
      setState(() => _localDirectoryPath = savedPath);
    } catch (_) {
      // Local sync is optional for projects not created from a local folder.
    }
  }

  Future<void> _loadFiles() async {
    if (mounted) {
      setState(() {
        _loadingFiles = true;
        _errorText = null;
      });
    }

    try {
      final response = await ApiClient.get(
        '/projects/${Uri.encodeComponent(widget.projectId)}/files',
      );

      final data = ApiClient.decode(response) as Map<String, dynamic>;

      final files = (data['files'] as List? ?? [])
          .whereType<Map>()
          .map((row) => FileItem.fromJson(Map<String, dynamic>.from(row)))
          .toList();

      if (!mounted) return;

      setState(() {
        _files = files;
        _loadingFiles = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loadingFiles = false;
        _errorText = AppErrorMessages.filesLoadFailed;
      });
    }
  }

  Future<void> _attachFile() async {
    final picked = await FilePicker.pickFile();

    if (picked == null || picked.path == null) return;

    try {
      const extensions = <String>{
        'txt',
        'md',
        'dart',
        'py',
        'js',
        'jsx',
        'ts',
        'tsx',
        'json',
        'yaml',
        'yml',
        'html',
        'css',
        'xml',
        'sql',
        'sh',
        'kt',
        'java',
        'go',
        'rs',
        'swift',
        'env',
        'toml',
        'gradle',
        'properties',
        'c',
        'h',
        'cpp',
        'php',
      };

      if (!extensions.contains((picked.extension ?? '').toLowerCase())) {
        throw Exception(
          'Por ahora Coder admite archivos de texto y código en la vista previa.',
        );
      }

      final file = File(picked.path!);
      final size = await file.length();

      if (size <= 0 || size > 1024 * 1024) {
        throw Exception('El archivo debe pesar entre 1 byte y 1 MB.');
      }

      final content = await file.readAsString();

      if (content.length > 100000) {
        throw Exception('El archivo es demasiado largo para adjuntarlo.');
      }

      if (!mounted) return;

      setState(() {
        _pendingAttachments.add(
          _CoderAttachment(
            name: picked.name,
            content: content,
            sizeBytes: size,
          ),
        );
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppErrorMessages.fromException(e))),
      );
    }
  }

  Future<void> _openAddMenu() async {
    await showAdaptiveBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(LucideIcons.paperclip),
                    title: const Text('Añadir archivos'),
                    subtitle: const Text(
                      'Se mantienen como vista previa hasta enviar',
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _attachFile();
                    },
                  ),
                  ListTile(
                    leading: const Icon(LucideIcons.messageCircle),
                    title: const Text('Cambiar a chat'),
                    trailing: const Icon(LucideIcons.chevronRight),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      Navigator.of(context).maybePop();
                    },
                  ),
                  ListTile(
                    leading: const Icon(LucideIcons.link2),
                    title: const Text('Usar GitHub en este prompt'),
                    subtitle: const Text(
                      'Insertar @github para leer código del repositorio',
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _insertGitHubMention();
                    },
                  ),
                  ListTile(
                    enabled: _hasChanges && !_githubActionBusy,
                    leading: const Icon(LucideIcons.gitBranch),
                    title: const Text('Publicar cambios en GitHub'),
                    subtitle: Text(
                      _hasChanges
                          ? 'Crear rama nueva; la rama base queda intacta'
                          : 'Genera cambios en Coder primero',
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _publishChangesToGitHub();
                    },
                  ),
                  ListTile(
                    enabled: _publishedBranch != null && !_githubActionBusy,
                    leading: const Icon(LucideIcons.playCircle),
                    title: const Text('Ejecutar pruebas en GitHub Actions'),
                    subtitle: Text(
                      _publishedBranch == null
                          ? 'Publica una rama para ejecutar sus pruebas'
                          : 'Rama: $_publishedBranch',
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _runGitHubWorkflow();
                    },
                  ),
                  ListTile(
                    enabled:
                        _githubOwner != null &&
                        _githubRepo != null &&
                        !_githubActionBusy,
                    leading: const Icon(LucideIcons.activity),
                    title: const Text('Consultar resultado de pruebas'),
                    subtitle: const Text(
                      'Ver estado y abrir una ejecución de GitHub Actions',
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _checkGitHubRuns();
                    },
                  ),
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.brain),
                    title: const Text('Sobrepensar'),
                    subtitle: const Text(
                      'Revisión más profunda antes de aplicar cambios',
                    ),
                    value: _overthink,
                    onChanged: (value) {
                      setState(() => _overthink = value);
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openWorkFiles() async {
    await showAdaptiveBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('Archivos del proyecto'),
              trailing: Text('${_files.length}'),
            ),
            if (_files.isEmpty)
              const ListTile(
                title: Text('Este proyecto todavía no tiene archivos.'),
              ),
            for (final file in _files)
              ListTile(
                leading: Icon(
                  file.isDirectory ? LucideIcons.folder : LucideIcons.fileCode2,
                ),
                title: Text(
                  file.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                enabled: !file.isDirectory,
                onTap: file.isDirectory
                    ? null
                    : () {
                        Navigator.pop(sheetContext);
                        _previewFile(file);
                      },
              ),
          ],
        ),
      ),
    );
  }

  void _cancelGeneration() {
    _generationToken?.cancel();
  }

  Future<String?> _sendVoicePrompt(String prompt) async {
    if (_isSending) {
      throw StateError('Espera a que termine la respuesta actual.');
    }

    final firstNewMessage = _messages.length;
    final previousComposerValue = _messageController.value;
    _messageController.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
    await _sendMessage();

    if (!mounted) return null;
    final responses = _messages
        .skip(firstNewMessage)
        .where((message) => !message.fromUser && message.text.trim().isNotEmpty)
        .toList(growable: false);
    final response = responses.isEmpty ? null : responses.last.text.trim();
    _messageController.value = previousComposerValue;
    return response;
  }

  Future<void> _openNumiVoice() async {
    if (!_speechAvailable) await _initSpeech();
    if (!mounted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NumiVoiceScreen(
          speech: _speech,
          speechAvailable: _speechAvailable,
          localeId: Platform.isLinux ? 'es_CO' : _speechLocaleId,
          onSendPrompt: _sendVoicePrompt,
          onCancelResponse: _cancelGeneration,
          onSpeechHandlersChanged: (status, error) {
            _voiceSpeechStatusHandler = status;
            _voiceSpeechErrorHandler = error;
          },
        ),
      ),
    );
    _voiceSpeechStatusHandler = null;
    _voiceSpeechErrorHandler = null;
  }

  String get _changesPath =>
      '/projects/${Uri.encodeComponent(widget.projectId)}/changes';

  bool _isPendingStatus(dynamic value) {
    final status = value?.toString().toLowerCase().replaceAll('-', '_') ?? '';
    return status.isEmpty ||
        status == 'pending' ||
        status == 'pending_approval' ||
        status == 'awaiting_approval' ||
        status == 'awaiting_review' ||
        status == 'proposed' ||
        status == 'created';
  }

  List<dynamic> _proposalRows(dynamic payload) {
    if (payload is List) return payload;
    if (payload is! Map) return const [];
    for (final key in ['changes', 'changeSets', 'proposals', 'items']) {
      final value = payload[key];
      if (value is List && value.isNotEmpty) return value;
    }
    final proposal = payload['pendingChangeSet'] ?? payload['proposal'];
    if (proposal is Map) return [proposal];
    if (payload['changeSetId'] != null || payload['id'] != null) {
      return [payload];
    }
    return const [];
  }

  String? _rowId(dynamic row) {
    if (row is! Map) return null;
    final value = row['changeSetId'] ?? row['id'];
    final id = value?.toString();
    return id == null || id.isEmpty || id == 'null' ? null : id;
  }

  Map<String, String> _proposalFiles(dynamic value) {
    final result = <String, String>{};
    if (value is Map) {
      for (final entry in value.entries) {
        final path = entry.key.toString();
        final file = entry.value;
        final content = file is Map
            ? file['content'] ?? file['proposedContent'] ?? file['newContent']
            : file;
        if (path.isNotEmpty && content != null) result[path] = '$content';
      }
    } else if (value is List) {
      for (final item in value) {
        if (item is! Map) continue;
        final path = (item['path'] ?? item['name'] ?? '').toString();
        final content =
            item['content'] ?? item['proposedContent'] ?? item['newContent'];
        if (path.isNotEmpty && content != null) result[path] = '$content';
      }
    }
    return result;
  }

  List<String> _proposalDeleted(dynamic value) {
    if (value is! List) return const [];
    return value
        .map(
          (item) => item is Map
              ? (item['path'] ?? item['name'] ?? '').toString()
              : item.toString(),
        )
        .where((path) => path.isNotEmpty && path != 'null')
        .toSet()
        .toList(growable: false);
  }

  CoderChangeProposal _parseProposal(String id, dynamic payload) {
    final root = payload is Map
        ? Map<String, dynamic>.from(payload)
        : <String, dynamic>{};
    final data = root['changeSet'] is Map
        ? Map<String, dynamic>.from(root['changeSet'] as Map)
        : root['proposal'] is Map
        ? Map<String, dynamic>.from(root['proposal'] as Map)
        : root;
    final proposed = _proposalFiles(data['files']);
    final original = _proposalFiles(data['baseFiles']);
    final deleted = _proposalDeleted(data['deleted'] ?? data['deletedFiles']);
    final paths = <String>{...proposed.keys, ...deleted};
    final diffs = paths.toList()..sort();
    return CoderChangeProposal(
      id: id,
      status: data['status']?.toString() ?? 'pending',
      response: data['response']?.toString() ?? '',
      files: diffs
          .map(
            (path) => CoderFileDiff(
              path: path,
              before: original[path],
              after: deleted.contains(path) ? null : proposed[path],
            ),
          )
          .toList(growable: false),
    );
  }

  Future<CoderChangeProposal?> _fetchProposal(String id) async {
    final response = await ApiClient.get(
      '$_changesPath/${Uri.encodeComponent(id)}',
    );
    return _parseProposal(id, ApiClient.decode(response));
  }

  Future<CoderChangeProposal?> _refreshPendingProposal({
    bool openDialog = false,
  }) async {
    try {
      final response = await ApiClient.get(_changesPath);
      final payload = ApiClient.decode(response);
      final rows = _proposalRows(payload);
      dynamic pendingRow;
      for (final row in rows.reversed) {
        if (_rowId(row) != null &&
            _isPendingStatus(row is Map ? row['status'] : null)) {
          pendingRow = row;
          break;
        }
      }
      final id = _rowId(pendingRow);
      final proposal = id == null ? null : await _fetchProposal(id);
      if (!mounted) return proposal;
      setState(() => _pendingChangeProposal = proposal);
      if (openDialog && proposal != null) unawaited(_showProposal(proposal));
      return proposal;
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> _showProposal(CoderChangeProposal proposal) async {
    if (_proposalDialogOpen || !mounted) return;
    _proposalDialogOpen = true;
    try {
      await showCoderDiffDialog(
        context,
        proposal: proposal,
        onApply: () => _applyProposal(proposal),
        onDiscard: () => _discardProposal(proposal),
      );
    } finally {
      _proposalDialogOpen = false;
    }
  }

  Future<String?> _applyProposal(CoderChangeProposal proposal) async {
    final path = '$_changesPath/${Uri.encodeComponent(proposal.id)}/apply';
    try {
      final response = await ApiClient.post(path, {'confirmed': true});
      ApiClient.decode(response);
    } on ApiException catch (error) {
      if (error.statusCode == 409 && error.code == 'VERSION_CONFLICT') {
        await _loadFiles();
        if (mounted) {
          setState(() {
            _pendingChangeProposal = null;
            _hasChanges = false;
          });
        }
        return 'El proyecto cambió desde que se creó la propuesta. No se aplicó ningún archivo; genera una propuesta nueva.';
      }
      if (error.statusCode == 410) {
        if (mounted) setState(() => _pendingChangeProposal = null);
        return 'La propuesta caducó. Genera una nueva solicitud para revisar los cambios.';
      }
      return error.message;
    } catch (_) {
      return AppErrorMessages.connectionFailure;
    }

    if (!mounted) return null;
    final changedPaths = proposal.files
        .where((file) => !file.isDeleted)
        .map((file) => file.path)
        .toList(growable: false);
    final deletedPaths = proposal.files
        .where((file) => file.isDeleted)
        .map((file) => file.path)
        .toList(growable: false);
    setState(() {
      _pendingChangeProposal = null;
      _lastChangedPaths
        ..clear()
        ..addAll(changedPaths);
      _lastDeletedPaths
        ..clear()
        ..addAll(deletedPaths);
      _hasChanges = changedPaths.isNotEmpty || deletedPaths.isNotEmpty;
      _publishedBranch = null;
    });
    await _loadFiles();
    await _loadPreviewLink();
    final localPath = _localDirectoryPath;
    if (localPath != null && _hasChanges) {
      try {
        await LocalProjectSyncService.syncChangesToLocal(
          directoryPath: localPath,
          cloudFiles: _files,
          changedPaths: changedPaths,
          deletedPaths: deletedPaths,
        );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${AppLocale.t('local_sync_error')} $error'),
            ),
          );
        }
      }
    }
    return null;
  }

  Future<String?> _discardProposal(CoderChangeProposal proposal) async {
    try {
      final response = await ApiClient.post(
        '$_changesPath/${Uri.encodeComponent(proposal.id)}/discard',
        {'confirmed': true},
      );
      ApiClient.decode(response);
      if (mounted && _pendingChangeProposal?.id == proposal.id) {
        setState(() => _pendingChangeProposal = null);
      }
      return null;
    } on ApiException catch (error) {
      if (error.statusCode == 410) {
        if (mounted) setState(() => _pendingChangeProposal = null);
        return null;
      }
      return error.message;
    } catch (_) {
      return AppErrorMessages.connectionFailure;
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final attachments = List<_CoderAttachment>.from(_pendingAttachments);

    if ((text.isEmpty && attachments.isEmpty) || _isSending) {
      return;
    }

    if (_pendingChangeProposal != null) {
      await _showProposal(_pendingChangeProposal!);
      return;
    }
    try {
      final pending = await _refreshPendingProposal();
      if (pending != null) {
        await _showProposal(pending);
        return;
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo revisar la propuesta pendiente: ${error.message}',
            ),
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    if (_approvalRequired) {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Permitir generar una propuesta'),
          content: const Text(
            '¿Permites que Coder prepare una propuesta? Los archivos solo cambiarán después de que revises y confirmes la aplicación.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Permitir y generar'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
    }

    final prompt = text.isEmpty
        ? 'Revisa los archivos adjuntos y dime qué cambios recomiendas.'
        : text;

    final token = ApiCancelToken();
    final userIndex = _messages.length;

    setState(() {
      _messages.add(
        _CoderMessage(
          text: attachments.isEmpty
              ? prompt
              : '$prompt\n\n${attachments.length} archivo(s) adjunto(s)',
          fromUser: true,
        ),
      );

      _pendingAttachments.clear();
      _messageController.clear();
      _isSending = true;
      _generationToken = token;
      _errorText = null;
    });

    _scrollToBottom();

    try {
      if (_chatId == null) {
        final response = await ApiClient.post('/chats', {
          'title': prompt.length > 60
              ? '${prompt.substring(0, 60)}...'
              : prompt,
          'mode': 'coder',
          'projectId': widget.projectId,
        });

        final data = ApiClient.decode(response) as Map<String, dynamic>;

        final chat = Map<String, dynamic>.from(data['chat'] as Map);

        _chatId = '${chat['id']}';
      }

      if (token.isCancelled) {
        throw const ApiRequestCancelled();
      }

      final response = await ApiClient.postQueuedCancelable('/ai/coder/queue', {
        'prompt': prompt,
        'projectId': widget.projectId,
        'chatId': _chatId,
        'overthink': _overthink,
        'attachments': attachments
            .map((file) => {'name': file.name, 'content': file.content})
            .toList(),
      }, token);

      final data = ApiClient.decode(response) as Map<String, dynamic>;

      if (!mounted || token.isCancelled) return;

      _coderProvider = data['provider']?.toString();

      final changed = data['changedFiles'] as List? ?? [];
      final deleted = data['deletedFiles'] as List? ?? [];

      setState(() {
        if (userIndex < _messages.length) {
          final old = _messages[userIndex];

          _messages[userIndex] = _CoderMessage(
            text: old.text,
            fromUser: true,
            id: data['userMessageId']?.toString(),
          );
        }

        _messages.add(
          _CoderMessage(
            text: '${data['response'] ?? ''}',
            fromUser: false,
            id: data['assistantMessageId']?.toString(),
            animateCharacters: true,
          ),
        );
      });
      final changeSetId = data['changeSetId']?.toString();
      CoderChangeProposal? proposal;
      if (changeSetId != null &&
          changeSetId.isNotEmpty &&
          changeSetId != 'null') {
        proposal = await _fetchProposal(changeSetId);
      } else if (data['changesPendingApproval'] == true ||
          changed.isNotEmpty ||
          deleted.isNotEmpty) {
        proposal = await _refreshPendingProposal();
      }
      if (proposal != null && mounted) {
        setState(() => _pendingChangeProposal = proposal);
        await _showProposal(proposal);
      } else if ((changed.isNotEmpty || deleted.isNotEmpty) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Coder informó cambios, pero no se pudo cargar la propuesta. Los archivos no se modificaron.',
            ),
          ),
        );
      }
    } on ApiRequestCancelled {
      return;
    } on ApiException catch (e) {
      if (!mounted || token.isCancelled) return;
      if (e.statusCode == 409 && e.code == 'CODER_CHANGES_PENDING') {
        try {
          final pending = await _refreshPendingProposal();
          if (pending != null) {
            setState(() => _pendingChangeProposal = pending);
            await _showProposal(pending);
            return;
          }
        } catch (_) {
          // Se conserva el mensaje original si no se pudo consultar la propuesta.
        }
      }
      if (!mounted || token.isCancelled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${e.message}\nNo se cobra una solicitud que no terminó correctamente.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (_) {
      if (!mounted || token.isCancelled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppErrorMessages.aiUnavailable}\nNo se cobra una solicitud que no terminó correctamente.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;

          if (identical(_generationToken, token)) {
            _generationToken = null;
          }
        });
      }

      _scrollToBottom();
    }
  }

  void _insertGitHubMention() {
    final value = _messageController.value;
    final text = value.text;
    final rawCursor = value.selection.baseOffset;
    final cursor = rawCursor < 0 || rawCursor > text.length
        ? text.length
        : rawCursor;
    final needsSpace =
        cursor > 0 &&
        !RegExp(r'\s').hasMatch(text.substring(cursor - 1, cursor));
    final insertion = needsSpace ? ' @github ' : '@github ';
    final nextText =
        text.substring(0, cursor) + insertion + text.substring(cursor);
    _messageController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursor + insertion.length),
    );
    _messageFocusNode.requestFocus();
  }

  Future<void> _openGitHubUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _publishChangesToGitHub() async {
    if (!_hasChanges || _githubActionBusy) return;
    final fileByPath = <String, FileItem>{
      for (final file in _files.where((file) => !file.isDirectory))
        file.path: file,
    };
    final filesPayload = <Map<String, String>>[];
    for (final changedPath in _lastChangedPaths) {
      final file = fileByPath[changedPath];
      if (file == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No encontré $changedPath en el sandbox actualizado. Recarga los archivos e intenta otra vez.',
            ),
          ),
        );
        return;
      }
      filesPayload.add({'path': changedPath, 'content': file.content});
    }

    String initialOwner = _githubOwner ?? '';
    String initialRepo = _githubRepo ?? '';
    final lastUserMessage = _messages
        .where((message) => message.fromUser)
        .toList()
        .reversed;
    for (final message in lastUserMessage) {
      final urlMatch = RegExp(
        r'github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)',
        caseSensitive: false,
      ).firstMatch(message.text);
      final mentionMatch = RegExp(
        r'@github\s+([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)',
        caseSensitive: false,
      ).firstMatch(message.text);
      final match = urlMatch ?? mentionMatch;
      if (match != null) {
        initialOwner = match.group(1) ?? initialOwner;
        initialRepo = (match.group(2) ?? initialRepo).replaceFirst(
          RegExp(r'\.git$', caseSensitive: false),
          '',
        );
        break;
      }
    }

    final ownerController = TextEditingController(text: initialOwner);
    final repoController = TextEditingController(text: initialRepo);
    final branchController = TextEditingController(
      text: _githubBaseBranch ?? 'main',
    );
    final target = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publicar en GitHub'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Numination creará una rama nueva y un commit remoto. No modificará la rama base ni hará merge automáticamente.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ownerController,
                decoration: const InputDecoration(
                  labelText: 'Propietario / usuario',
                ),
              ),
              TextField(
                controller: repoController,
                decoration: const InputDecoration(labelText: 'Repositorio'),
              ),
              TextField(
                controller: branchController,
                decoration: const InputDecoration(labelText: 'Rama base'),
                textCapitalization: TextCapitalization.none,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext, {
                'owner': ownerController.text.trim(),
                'repo': repoController.text.trim().replaceFirst(
                  RegExp(r'\.git$', caseSensitive: false),
                  '',
                ),
                'baseBranch': branchController.text.trim(),
              });
            },
            child: const Text('Revisar cambios'),
          ),
        ],
      ),
    );
    ownerController.dispose();
    repoController.dispose();
    branchController.dispose();
    if (!mounted || target == null) return;
    final owner = target['owner'] ?? '';
    final repo = target['repo'] ?? '';
    final baseBranch = target['baseBranch'] ?? '';
    if (owner.isEmpty ||
        repo.isEmpty ||
        baseBranch.isEmpty ||
        filesPayload.isEmpty && _lastDeletedPaths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Completa el repositorio, la rama y asegúrate de tener cambios.',
          ),
        ),
      );
      return;
    }

    final previewLines = <String>[
      ...filesPayload.map((file) => '+ ${file['path']}'),
      ..._lastDeletedPaths.map((path) => '− $path'),
    ];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirmar publicación'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Repositorio: $owner/$repo'),
                Text('Base: $baseBranch'),
                const SizedBox(height: 8),
                const Text('Archivos que se incluirán en la rama nueva:'),
                const SizedBox(height: 6),
                SelectableText(previewLines.join('\n')),
                const SizedBox(height: 10),
                const Text(
                  'Revisa la rama y el diff en GitHub antes de abrir una pull request.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Crear rama y commit'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _githubActionBusy = true);
    try {
      final response = await ApiClient.post('/integrations/github/publish', {
        'owner': owner,
        'repo': repo,
        'baseBranch': baseBranch,
        'message': 'Numination: ${widget.projectName} — cambios revisados',
        'files': filesPayload,
        'deleted': List<String>.from(_lastDeletedPaths),
        'confirmed': true,
      });
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final branch = data['branch']?.toString() ?? '';
      final branchUrl = data['branchUrl']?.toString() ?? '';
      if (branch.isEmpty || branchUrl.isEmpty) {
        throw StateError('GitHub no devolvió el enlace de la rama.');
      }
      setState(() {
        _githubOwner = owner;
        _githubRepo = repo;
        _githubBaseBranch = baseBranch;
        _publishedBranch = branch;
        _lastChangedPaths.clear();
        _lastDeletedPaths.clear();
        _diffOriginalContent.clear();
        _hasChanges = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Rama publicada: $branch'),
          action: SnackBarAction(
            label: 'Abrir rama',
            onPressed: () => _openGitHubUrl(branchUrl),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo publicar: $error')));
    } finally {
      if (mounted) setState(() => _githubActionBusy = false);
    }
  }

  Future<void> _runGitHubWorkflow() async {
    final owner = _githubOwner;
    final repo = _githubRepo;
    final branch = _publishedBranch;
    if (owner == null || repo == null || branch == null || _githubActionBusy) {
      return;
    }

    setState(() => _githubActionBusy = true);
    try {
      final query = Uri(queryParameters: {'owner': owner, 'repo': repo}).query;
      final response = await ApiClient.get(
        '/integrations/github/workflows?$query',
      );
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final workflows = (data['workflows'] as List? ?? const [])
          .whereType<Map>()
          .map((workflow) => Map<String, dynamic>.from(workflow))
          .where((workflow) => workflow['state']?.toString() == 'active')
          .toList();
      if (!mounted) return;
      if (workflows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No hay workflows activos en este repositorio. Para ejecutar pruebas, debe existir uno habilitado con workflow_dispatch.',
            ),
          ),
        );
        return;
      }

      final selected = await showAdaptiveBottomSheet<Map<String, dynamic>>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Selecciona el workflow de pruebas')),
              for (final workflow in workflows)
                ListTile(
                  leading: const Icon(LucideIcons.playCircle),
                  title: Text(workflow['name']?.toString() ?? 'Workflow'),
                  subtitle: Text(workflow['path']?.toString() ?? ''),
                  onTap: () => Navigator.pop(sheetContext, workflow),
                ),
            ],
          ),
        ),
      );
      if (!mounted || selected == null) return;

      final workflowId =
          selected['id']?.toString() ??
          selected['path']?.toString().split('/').last ??
          '';
      final dispatchResponse =
          await ApiClient.post('/integrations/github/workflows/dispatch', {
            'owner': owner,
            'repo': repo,
            'workflowId': workflowId,
            'ref': branch,
            'inputs': <String, String>{},
            'confirmed': true,
          });
      final dispatchData =
          ApiClient.decode(dispatchResponse) as Map<String, dynamic>;
      final actionsUrl =
          dispatchData['actionsUrl']?.toString() ??
          'https://github.com/$owner/$repo/actions';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'GitHub aceptó la ejecución de ${selected['name'] ?? 'las pruebas'}. El resultado todavía está pendiente.',
          ),
          action: SnackBarAction(
            label: 'Ver Actions',
            onPressed: () => _openGitHubUrl(actionsUrl),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron iniciar las pruebas: $error')),
      );
    } finally {
      if (mounted) setState(() => _githubActionBusy = false);
    }
  }

  Future<void> _checkGitHubRuns() async {
    final owner = _githubOwner;
    final repo = _githubRepo;
    if (owner == null || repo == null || _githubActionBusy) return;
    setState(() => _githubActionBusy = true);
    try {
      final parameters = <String, String>{'owner': owner, 'repo': repo};
      if (_publishedBranch != null) parameters['branch'] = _publishedBranch!;
      final query = Uri(queryParameters: parameters).query;
      final response = await ApiClient.get(
        '/integrations/github/workflows/runs?$query',
      );
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final runs = (data['runs'] as List? ?? const [])
          .whereType<Map>()
          .map((run) => Map<String, dynamic>.from(run))
          .toList();
      if (!mounted) return;
      if (runs.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Todavía no hay ejecuciones registradas para esta rama.',
            ),
          ),
        );
        return;
      }
      await showAdaptiveBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Ejecuciones recientes')),
              for (final run in runs)
                ListTile(
                  leading: Icon(
                    run['conclusion'] == 'success'
                        ? LucideIcons.checkCircle2
                        : run['conclusion'] == 'failure'
                        ? LucideIcons.xCircle
                        : LucideIcons.activity,
                  ),
                  title: Text(run['name']?.toString() ?? 'Workflow'),
                  subtitle: Text(
                    '${run['status'] ?? 'desconocido'}${run['conclusion'] == null ? '' : ' · ${run['conclusion']}'} · ${run['branch'] ?? ''}',
                  ),
                  trailing: const Icon(LucideIcons.externalLink),
                  onTap: () {
                    final url = run['url']?.toString() ?? '';
                    Navigator.pop(sheetContext);
                    _openGitHubUrl(url);
                  },
                ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudieron consultar los resultados: $error'),
        ),
      );
    } finally {
      if (mounted) setState(() => _githubActionBusy = false);
    }
  }

  Future<void> _openChangesDiff() async {
    try {
      final proposal =
          _pendingChangeProposal ?? await _refreshPendingProposal();
      if (proposal == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No hay una propuesta pendiente para revisar.'),
            ),
          );
        }
        return;
      }
      if (mounted) setState(() => _pendingChangeProposal = proposal);
      await _showProposal(proposal);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudieron cargar las diferencias: ${error.message}',
            ),
          ),
        );
      }
    }
  }

  Future<void> _undoChanges() async {
    try {
      final response = await ApiClient.post(
        '/projects/${Uri.encodeComponent(widget.projectId)}/undo',
        {},
      );

      ApiClient.decode(response);

      if (!mounted) return;

      ref.read(coderPreviewProvider(widget.projectId).notifier).clear();

      setState(() {
        _hasChanges = false;
        _lastChangedPaths.clear();
        _lastDeletedPaths.clear();
        _diffOriginalContent.clear();
        _publishedBranch = null;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Cambios revertidos')));

      await _loadFiles();
    } on ApiException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppErrorMessages.undoFailed)));
    }
  }

  Future<void> _downloadProject() async {
    try {
      final response = await ApiClient.get(
        '/projects/${Uri.encodeComponent(widget.projectId)}/download',
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        ApiClient.decode(response);
        return;
      }

      final directory = await getApplicationDocumentsDirectory();

      final safeName = widget.projectName.replaceAll(
        RegExp(r'[^A-Za-z0-9._-]'),
        '-',
      );

      final file = File('${directory.path}/$safeName.zip');

      await file.writeAsBytes(response.bodyBytes, flush: true);

      if (!mounted) return;

      setState(() => _savedZipPath = file.path);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Se guardo el proyecto en ${file.path}'),
          duration: const Duration(seconds: 6),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppErrorMessages.downloadFailed)));
    }
  }

  void _previewFile(FileItem file) {
    if (Platform.isWindows ||
        Platform.isLinux ||
        MediaQuery.sizeOf(context).width >= 1100) {
      if (!file.isDirectory) setState(() => _desktopSelectedFile = file);
      return;
    }
    unawaited(_openCodeEditor(file));
  }

  void _closeFileDrawerIfOpen() {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
  }

  void _selectMobileFile(FileItem file) {
    if (file.isDirectory) return;
    _closeFileDrawerIfOpen();
    setState(() {
      _mobileSelectedFile = file;
      _mobileCoderTab = 1;
    });
  }

  void _updateDesktopFile(FileItem editedFile) {
    final previousFiles = _files
        .where((item) => item.path == editedFile.path && !item.isDirectory)
        .toList(growable: false);
    _diffOriginalContent.putIfAbsent(
      editedFile.path,
      () => previousFiles.isEmpty ? null : previousFiles.first.content,
    );
    setState(() {
      final index = _files.indexWhere((item) => item.id == editedFile.id);
      if (index >= 0) {
        _files[index] = editedFile;
      } else {
        _files.add(editedFile);
      }
      _lastDeletedPaths.remove(editedFile.path);
      if (!_lastChangedPaths.contains(editedFile.path)) {
        _lastChangedPaths.add(editedFile.path);
      }
      _hasChanges = true;
      _publishedBranch = null;
      _desktopSelectedFile = editedFile;
    });
  }

  Future<void> _openCodeEditor(FileItem file) async {
    if (file.isDirectory) return;
    final result = await Navigator.of(context).push<CoderEditorResult>(
      MaterialPageRoute<CoderEditorResult>(
        builder: (_) => CoderEditorScreen(
          projectId: widget.projectId,
          projectName: widget.projectName,
          file: file,
          onFileChanged: (editedFile) {
            if (!mounted) return;
            setState(() {
              final index = _files.indexWhere(
                (item) => item.id == editedFile.id,
              );
              if (index >= 0) {
                _files[index] = editedFile;
              } else {
                _files.add(editedFile);
              }
              if (editedFile.content != file.content) {
                _diffOriginalContent.putIfAbsent(
                  editedFile.path,
                  () => file.content,
                );
                _lastDeletedPaths.remove(editedFile.path);
                if (!_lastChangedPaths.contains(editedFile.path)) {
                  _lastChangedPaths.add(editedFile.path);
                }
                _hasChanges = true;
                _publishedBranch = null;
              } else {
                _diffOriginalContent.remove(editedFile.path);
                _lastChangedPaths.remove(editedFile.path);
                _hasChanges =
                    _lastChangedPaths.isNotEmpty ||
                    _lastDeletedPaths.isNotEmpty;
              }
            });
          },
        ),
      ),
    );
    if (!mounted || result == null) return;

    final editedFile = result.file;
    final contentChanged = editedFile.content != file.content;
    setState(() {
      final index = _files.indexWhere((item) => item.id == editedFile.id);
      if (index >= 0) {
        _files[index] = editedFile;
      } else {
        _files.add(editedFile);
      }
      if (contentChanged) {
        _lastDeletedPaths.remove(editedFile.path);
        if (!_lastChangedPaths.contains(editedFile.path)) {
          _lastChangedPaths.add(editedFile.path);
        }
        _hasChanges = true;
        _publishedBranch = null;
      }
    });

    if (result.requestCoderReview) {
      final prompt =
          'Revisa el archivo `${editedFile.path}` que adjunto y corrige los errores reales de sintaxis o lógica que encuentres. La versión adjunta es la fuente de verdad. Modifica únicamente este archivo, no elimines ni crees otros archivos y conserva el comportamiento que ya funciona. Aplica la corrección en el proyecto y explica brevemente los cambios.';
      setState(() {
        _pendingAttachments.removeWhere(
          (attachment) => attachment.name == editedFile.path,
        );
        _pendingAttachments.add(
          _CoderAttachment(
            name: editedFile.path,
            content: editedFile.content,
            sizeBytes: editedFile.content.length,
          ),
        );
        _messageController.text = prompt;
        _messageController.selection = TextSelection.collapsed(
          offset: prompt.length,
        );
      });
      await _sendMessage();
    }
  }

  Future<void> _feedback(_CoderMessage message, String kind) async {
    if (message.id == null || message.id!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Este mensaje todavía no tiene un ID guardado.'),
        ),
      );

      return;
    }

    String? note;
    final controller = TextEditingController();

    if (kind == 'negative') {
      note = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('¿Qué falló en esta respuesta?'),
          content: TextField(
            controller: controller,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'Describe qué salió mal...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('Enviar'),
            ),
          ],
        ),
      );

      if (note == null) {
        controller.dispose();
        return;
      }
    }

    controller.dispose();

    try {
      await ApiClient.post('/feedback', {
        'messageId': message.id,
        'kind': kind,
        if (note != null && note.isNotEmpty) 'note': note,
      });

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Se envio tu mensaje')));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo enviar: $e')));
    }
  }

  void _editMessage(_CoderMessage message) {
    setState(() {
      _messageController.text = message.text;
      _messageController.selection = TextSelection.fromPosition(
        TextPosition(offset: _messageController.text.length),
      );
    });
  }

  void _copyMessage(_CoderMessage message) {
    Clipboard.setData(ClipboardData(text: message.text));

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Mensaje copiado')));
  }

  Future<void> _openPreview() async {
    if (_openingPreview) return;

    setState(() => _openingPreview = true);

    try {
      final data = await _requestPreview(waitForReady: true);
      final ready = data['previewReady'] == true;
      final rawUrl = data['previewUrl']?.toString().trim();
      final serverMessage = data['message']?.toString().trim();

      if (!ready || rawUrl == null || rawUrl.isEmpty) {
        final reason = serverMessage != null && serverMessage.isNotEmpty
            ? serverMessage
            : AppErrorMessages.previewNotReady;

        ref
            .read(coderPreviewProvider(widget.projectId).notifier)
            .setPreview(ready: false, url: null, message: reason);

        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(reason)));
        }

        return;
      }

      final url = _canonicalPreviewUrl(rawUrl);

      ref
          .read(coderPreviewProvider(widget.projectId).notifier)
          .setPreview(ready: true, url: url, message: null);

      if (!mounted) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => CoderPreviewScreen(
            previewUrl: url,
            projectName: widget.projectName,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      final userMessage = AppErrorMessages.fromException(
        error,
        fallback: AppErrorMessages.previewLoadFailed,
      );

      ref
          .read(coderPreviewProvider(widget.projectId).notifier)
          .setPreview(ready: false, url: null, message: userMessage);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessage)));
    } finally {
      if (mounted) {
        setState(() => _openingPreview = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;

      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  List<Widget> _buildFileTree() {
    final widgets = <Widget>[];

    final rootFiles = <FileItem>[];
    final folders = <String, List<FileItem>>{};

    for (final file in _files) {
      if (file.isDirectory) continue;

      final parts = file.path.split('/');

      if (parts.length > 1) {
        folders.putIfAbsent(parts.first, () => <FileItem>[]).add(file);
      } else {
        rootFiles.add(file);
      }
    }

    for (final file in rootFiles) {
      widgets.add(
        ListTile(
          selected: _desktopSelectedFile?.id == file.id,
          leading: const Icon(LucideIcons.fileCode2, size: 20),
          title: Text(file.path),
          onTap: () {
            _closeFileDrawerIfOpen();
            _previewFile(file);
          },
        ),
      );
    }

    for (final entry in folders.entries) {
      final folderName = entry.key;
      final folderFiles = entry.value;
      final isExpanded = _expandedFolders.contains(folderName);

      widgets.add(
        ListTile(
          leading: const Icon(LucideIcons.folder, size: 20),
          title: Text(folderName),
          trailing: Icon(
            isExpanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
            size: 18,
          ),
          onTap: () {
            setState(() {
              if (isExpanded) {
                _expandedFolders.remove(folderName);
              } else {
                _expandedFolders.add(folderName);
              }
            });
          },
        ),
      );

      if (isExpanded) {
        for (final file in folderFiles) {
          final relative = file.path.substring(folderName.length + 1);

          widgets.add(
            Padding(
              padding: const EdgeInsets.only(left: 22),
              child: ListTile(
                dense: true,
                leading: const Icon(LucideIcons.fileCode2, size: 18),
                title: Text(relative),
                onTap: () {
                  _closeFileDrawerIfOpen();
                  _previewFile(file);
                },
              ),
            ),
          );
        }
      }
    }

    if (widgets.isEmpty) {
      widgets.add(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Este proyecto aún no tiene archivos.'),
        ),
      );
    }

    return widgets;
  }

  Future<void> _openMobileFiles(AppPalette palette) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        height: MediaQuery.sizeOf(sheetContext).height * 0.76,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: palette.textSecondary.withValues(alpha: 0.38),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  Icon(LucideIcons.folderOpen, color: palette.accent, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppLocale.t('project_files'),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${_files.length}',
                    style: TextStyle(color: palette.textSecondary),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                children: _buildFileTree(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopFilesPane(AppPalette palette) => Container(
    decoration: BoxDecoration(
      color: palette.surface,
      border: Border.all(color: palette.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      children: [
        SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(
              children: [
                Icon(LucideIcons.folderOpen, size: 15, color: palette.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'EXPLORER',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                Text(
                  '${_files.length}',
                  style: TextStyle(color: palette.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: palette.border),
        Expanded(
          child: _loadingFiles
              ? const Center(
                  child: NumiSkeleton(
                    kind: NumiSkeletonKind.files,
                    dense: true,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  children: _buildFileTree(),
                ),
        ),
      ],
    ),
  );

  Widget _buildDesktopActivityRail(AppPalette palette) => Container(
    width: 46,
    margin: const EdgeInsets.only(left: 10, right: 8),
    decoration: BoxDecoration(
      color: palette.surface,
      border: Border.all(color: palette.border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      children: [
        const SizedBox(height: 8),
        _activityRailButton(
          palette,
          LucideIcons.files,
          'Explorador de archivos',
          selected: _showDesktopExplorer,
          onPressed: () =>
              setState(() => _showDesktopExplorer = !_showDesktopExplorer),
        ),
        _activityRailButton(
          palette,
          LucideIcons.eye,
          'Vista previa',
          onPressed: _openPreview,
        ),
        _activityRailButton(
          palette,
          LucideIcons.gitCompareArrows,
          'Revisar cambios',
          onPressed: _pendingChangeProposal == null ? null : _openChangesDiff,
        ),
        const Spacer(),
        _activityRailButton(
          palette,
          LucideIcons.undo2,
          'Deshacer cambios',
          onPressed: _hasChanges ? _undoChanges : null,
        ),
        const SizedBox(height: 8),
      ],
    ),
  );

  Widget _activityRailButton(
    AppPalette palette,
    IconData icon,
    String tooltip, {
    bool selected = false,
    VoidCallback? onPressed,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: selected ? palette.accent : palette.textSecondary,
        backgroundColor: selected
            ? palette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      icon: Icon(icon, size: 18),
    ),
  );

  Widget _buildDesktopToolbar(AppPalette palette) => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    decoration: BoxDecoration(
      color: palette.surface,
      border: Border(bottom: BorderSide(color: palette.border)),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _desktopToolButton(
            palette,
            'Volver a tus chats',
            LucideIcons.arrowLeft,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          SizedBox(
            width: 210,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WORKSPACE / CODER',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Numination Coder',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          _desktopToolButton(
            palette,
            widget.projectName,
            LucideIcons.folderOpen,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProjectsScreen()),
            ),
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Nuevo proyecto',
            LucideIcons.plus,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProjectsScreen()),
            ),
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Nuevo chat',
            LucideIcons.plus,
            onPressed: _startNewCoderChat,
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Vista previa',
            LucideIcons.eye,
            onPressed: _openPreview,
          ),
          _desktopIconToolButton(
            palette,
            'Diferencias',
            LucideIcons.gitCompareArrows,
            onPressed: _pendingChangeProposal != null ? _openChangesDiff : null,
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Deshacer',
            LucideIcons.undo2,
            onPressed: _hasChanges ? _undoChanges : null,
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Exportar ZIP',
            LucideIcons.download,
            onPressed: _downloadProject,
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Dependencias',
            LucideIcons.package,
            onPressed: _openDependenciesFile,
          ),
          const SizedBox(width: 8),
          _desktopToolButton(
            palette,
            'Arquitectura',
            LucideIcons.gitBranch,
            onPressed: _openArchitectureFile,
          ),
        ],
      ),
    ),
  );

  void _openDependenciesFile() {
    for (final file in _files) {
      if (!file.isDirectory &&
          (file.path.endsWith('package.json') ||
              file.path.endsWith('pubspec.yaml'))) {
        _previewFile(file);
        return;
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No se encontró el archivo de dependencias.'),
      ),
    );
  }

  void _openArchitectureFile() {
    for (final file in _files) {
      final path = file.path.toLowerCase();
      if (!file.isDirectory &&
          (path.endsWith('readme.md') || path.endsWith('numination.md'))) {
        _previewFile(file);
        return;
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se encontró README ni NUMINATION.md.')),
    );
  }

  Widget _desktopIconToolButton(
    AppPalette palette,
    String tooltip,
    IconData icon, {
    VoidCallback? onPressed,
  }) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Tooltip(
      message: tooltip,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textSecondary,
          side: BorderSide(color: palette.border),
          padding: EdgeInsets.zero,
          minimumSize: const Size(38, 38),
          fixedSize: const Size(38, 38),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        child: Icon(icon, size: 17),
      ),
    ),
  );

  Widget _desktopToolButton(
    AppPalette palette,
    String label,
    IconData icon, {
    VoidCallback? onPressed,
  }) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.textSecondary,
        side: BorderSide(color: palette.border),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 38),
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    ),
  );

  Widget _buildDesktopPublishBar(AppPalette palette) => Container(
    margin: const EdgeInsets.fromLTRB(20, 12, 20, 8),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: palette.surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: palette.border),
    ),
    child: Row(
      children: [
        Icon(LucideIcons.gitBranch, size: 17, color: palette.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GitHub · Publicar cambios',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _publishedBranch == null
                    ? 'Conecta GitHub desde Conectores antes de publicar.'
                    : 'Rama publicada: $_publishedBranch',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.textSecondary, fontSize: 10),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _hasChanges && !_githubActionBusy
              ? _publishChangesToGitHub
              : null,
          icon: Icon(
            _githubActionBusy ? LucideIcons.loaderCircle : LucideIcons.upload,
            size: 15,
          ),
          label: Text(_githubActionBusy ? 'Publicando…' : 'Publicar rama'),
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.textSecondary,
            side: BorderSide(color: palette.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: const TextStyle(fontSize: 11),
          ),
        ),
      ],
    ),
  );

  Widget _buildMobileCodeWorkspace(AppPalette palette) {
    final selectedFile = _mobileSelectedFile;
    return Column(
      children: [
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border(bottom: BorderSide(color: palette.border)),
          ),
          child: Row(
            children: [
              if (selectedFile != null)
                IconButton(
                  tooltip: 'Volver a los archivos',
                  onPressed: () => setState(() => _mobileSelectedFile = null),
                  icon: const Icon(LucideIcons.arrowLeft, size: 19),
                ),
              Icon(
                selectedFile == null
                    ? LucideIcons.folder
                    : LucideIcons.fileCode2,
                size: 18,
                color: palette.accent,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  selectedFile?.path ?? 'Archivos del proyecto',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              if (selectedFile == null)
                Text(
                  '${_files.where((file) => !file.isDirectory).length}',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
            ],
          ),
        ),
        Expanded(
          child: selectedFile != null
              ? CoderEditorScreen(
                  key: ValueKey('mobile-${selectedFile.id}'),
                  projectId: widget.projectId,
                  projectName: widget.projectName,
                  file: selectedFile,
                  embedded: true,
                  onFileChanged: _updateDesktopFile,
                )
              : _loadingFiles
              ? const Center(child: NumiSkeleton(kind: NumiSkeletonKind.files))
              : _files.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _errorText ?? 'Este proyecto aún no tiene archivos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _files.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, indent: 58, color: palette.border),
                  itemBuilder: (context, index) {
                    final file = _files[index];
                    return ListTile(
                      minVerticalPadding: 8,
                      leading: Icon(
                        file.isDirectory
                            ? LucideIcons.folder
                            : LucideIcons.fileCode2,
                        color: palette.textSecondary,
                      ),
                      title: Text(
                        file.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: palette.textPrimary),
                      ),
                      trailing: file.isDirectory
                          ? const Icon(LucideIcons.chevronRight, size: 18)
                          : null,
                      onTap: () => _selectMobileFile(file),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildMobilePreviewWorkspace(CoderPreviewState previewState) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: CoderPreviewCard(
          ready: previewState.ready,
          openingPreview: _openingPreview,
          message: previewState.message,
          onOpen: _openPreview,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appPaletteProvider);
    final accountEmail = Supabase.instance.client.auth.currentUser?.email ?? '';
    final previewState = ref.watch(coderPreviewProvider(widget.projectId));
    final desktop =
        Platform.isWindows || Platform.isLinux || _isDesktopCoder(context);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final voiceSupported = Platform.isAndroid || Platform.isLinux;
    final workHome = _messages.isEmpty && !_loadingMessages;
    final mobileWorkHome = workHome && !desktop;

    return Theme(
      data: buildTheme(palette),
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: palette.background,
        drawer: desktop
            ? null
            : Drawer(
                backgroundColor: palette.surface,
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: palette.accent.withValues(alpha: 0.13),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  LucideIcons.code2,
                                  color: palette.accent,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'PROJECT EXPLORER',
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      widget.projectName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 5,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'ARCHIVOS',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                            Text(
                              '${_files.length}',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                          children: _buildFileTree(),
                        ),
                      ),
                      Divider(color: palette.border, height: 1),
                      ListTile(
                        leading: Icon(
                          LucideIcons.arrowLeft,
                          color: palette.textSecondary,
                          size: 19,
                        ),
                        title: Text(
                          AppLocale.t('back_to_chats'),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.of(context).maybePop();
                        },
                      ),
                      Divider(color: palette.border, height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  Navigator.pop(context);
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const CustomStringsScreen(),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: palette.surfaceAlt,
                                        backgroundImage:
                                            _drawerAvatarUrl == null
                                            ? null
                                            : NetworkImage(_drawerAvatarUrl!),
                                        child: _drawerAvatarUrl == null
                                            ? Icon(
                                                LucideIcons.userRound,
                                                size: 17,
                                                color: palette.textSecondary,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _drawerAccountName ?? 'Tu cuenta',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: palette.textPrimary,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            if (accountEmail.isNotEmpty)
                                              Text(
                                                accountEmail,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: palette.textSecondary,
                                                  fontSize: 10,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Ajustes',
                              onPressed: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const SettingsScreen(),
                                  ),
                                );
                              },
                              icon: Icon(
                                LucideIcons.settings2,
                                color: palette.textSecondary,
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Cerrar sesión',
                              onPressed: () => ref
                                  .read(authControllerProvider.notifier)
                                  .signOut(),
                              icon: Icon(
                                LucideIcons.logOut,
                                color: palette.textSecondary,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: palette.background,
          centerTitle: mobileWorkHome,
          leading: desktop
              ? null
              : IconButton(
                  tooltip: AppLocale.t('project_files'),
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  icon: const Icon(LucideIcons.panelLeft),
                ),
          title: phone
              ? TextButton.icon(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(LucideIcons.arrowLeft, size: 19),
                  label: Text(
                    AppLocale.t('back_to_chats'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                )
              : mobileWorkHome
              ? Container(
                  height: 38,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 104,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: Text(
                            'Chat',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 104,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Text(
                          'Coder',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.projectName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                    Text(
                      '${_coderProviderLabel(_coderProvider)} · Sandbox${_localDirectoryPath == null ? '' : ' · Local'}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
          actions: phone
              ? [
                  IconButton(
                    tooltip: 'Diferencias',
                    onPressed: _pendingChangeProposal != null
                        ? _openChangesDiff
                        : null,
                    icon: const Icon(LucideIcons.gitCompareArrows),
                  ),
                  IconButton(
                    tooltip: AppLocale.t('download_project_zip'),
                    onPressed: _downloadProject,
                    icon: const Icon(LucideIcons.cloudDownload),
                  ),
                ]
              : mobileWorkHome
              ? [
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PlansScreen(),
                      ),
                    ),
                    icon: const Icon(LucideIcons.sparkles, size: 17),
                    label: const Text('Gratis'),
                  ),
                ]
              : phone
              ? [
                  IconButton(
                    tooltip: AppLocale.t('project_files'),
                    onPressed: () => _openMobileFiles(palette),
                    icon: const Icon(LucideIcons.folderOpen),
                  ),
                  IconButton(
                    tooltip: AppLocale.t('undo_changes'),
                    onPressed: _hasChanges ? _undoChanges : null,
                    icon: const Icon(LucideIcons.undo2),
                  ),
                ]
              : [
                  IconButton(
                    tooltip: AppLocale.t('undo_changes'),
                    onPressed: _hasChanges ? _undoChanges : null,
                    icon: const Icon(LucideIcons.undo2),
                  ),
                  IconButton(
                    tooltip: _showFiles
                        ? AppLocale.t('hide_files')
                        : AppLocale.t('show_files'),
                    onPressed: () => setState(() {
                      if (desktop) {
                        _showDesktopExplorer = !_showDesktopExplorer;
                      } else {
                        _mobileCoderTab = 1;
                        _showFiles = false;
                      }
                    }),
                    icon: Icon(
                      (desktop ? _showDesktopExplorer : _showFiles)
                          ? LucideIcons.folderOpen
                          : LucideIcons.folder,
                    ),
                  ),
                  IconButton(
                    tooltip: AppLocale.t('download_project_zip'),
                    onPressed: _downloadProject,
                    icon: const Icon(LucideIcons.download),
                  ),
                ],
        ),
        body: SafeArea(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _trackMobileGestureDown,
            onPointerUp: _trackMobileGestureUp,
            onPointerCancel: _cancelMobileGesture,
            child: Column(
              children: [
                if (desktop) _buildDesktopToolbar(palette),
                if (desktop) _buildDesktopPublishBar(palette),
                Expanded(
                  child: !desktop && _mobileCoderTab == 1
                      ? _buildMobileCodeWorkspace(palette)
                      : !desktop && _mobileCoderTab == 2
                      ? _buildMobilePreviewWorkspace(previewState)
                      : mobileWorkHome
                      ? _buildWorkHome(palette)
                      : Row(
                          children: [
                            if (desktop) _buildDesktopActivityRail(palette),
                            if (desktop && _showDesktopExplorer)
                              SizedBox(
                                width: 230,
                                child: _buildDesktopFilesPane(palette),
                              ),
                            if (desktop && _showDesktopExplorer)
                              const SizedBox(width: 8),
                            if (desktop)
                              Expanded(
                                flex: 15,
                                child: Container(
                                  clipBehavior: desktop
                                      ? Clip.antiAlias
                                      : Clip.none,
                                  decoration: desktop
                                      ? BoxDecoration(
                                          color: palette.surface,
                                          border: Border.all(
                                            color: palette.border,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        )
                                      : null,
                                  child: _desktopSelectedFile == null
                                      ? Container(
                                          color: palette.background,
                                          alignment: Alignment.center,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                LucideIcons.fileCode2,
                                                size: 30,
                                                color: palette.textSecondary,
                                              ),
                                              const SizedBox(height: 12),
                                              Text(
                                                'Selecciona un archivo para editarlo',
                                                style: TextStyle(
                                                  color: palette.textSecondary,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      : CoderEditorScreen(
                                          key: ValueKey(
                                            _desktopSelectedFile!.id,
                                          ),
                                          projectId: widget.projectId,
                                          projectName: widget.projectName,
                                          file: _desktopSelectedFile!,
                                          embedded: true,
                                          onFileChanged: _updateDesktopFile,
                                        ),
                                ),
                              ),
                            if (desktop) const SizedBox(width: 8),
                            Expanded(
                              flex: 8,
                              child: Container(
                                clipBehavior: desktop
                                    ? Clip.antiAlias
                                    : Clip.none,
                                decoration: desktop
                                    ? BoxDecoration(
                                        color: palette.surface,
                                        border: Border.all(
                                          color: palette.border,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      )
                                    : null,
                                child: Column(
                                  children: [
                                    if (desktop)
                                      Container(
                                        height: 54,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.surface,
                                          border: Border(
                                            bottom: BorderSide(
                                              color: palette.border,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Conversación con Coder',
                                                    style: TextStyle(
                                                      color:
                                                          palette.textPrimary,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'Coder puede analizar y aplicar cambios en los archivos del proyecto.',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color:
                                                          palette.textSecondary,
                                                      fontSize: 10,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Nuevo chat de Coder',
                                              onPressed: _startNewCoderChat,
                                              icon: const Icon(
                                                LucideIcons.plus,
                                                size: 18,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (_showFiles && !desktop)
                                      Container(
                                        height: 196,
                                        decoration: BoxDecoration(
                                          color: palette.surface,
                                          border: Border(
                                            bottom: BorderSide(
                                              color: palette.border,
                                            ),
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            SizedBox(
                                              height: 38,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      LucideIcons.folderOpen,
                                                      size: 15,
                                                      color: palette.accent,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      AppLocale.t(
                                                        'project_files',
                                                      ),
                                                      style: TextStyle(
                                                        color: palette
                                                            .textSecondary,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.8,
                                                      ),
                                                    ),
                                                    const Spacer(),
                                                    Text(
                                                      '${_files.length}',
                                                      style: TextStyle(
                                                        color: palette
                                                            .textSecondary,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: _loadingFiles
                                                  ? const Center(
                                                      child: NumiSkeleton(
                                                        kind: NumiSkeletonKind
                                                            .files,
                                                        dense: true,
                                                      ),
                                                    )
                                                  : _files.isEmpty
                                                  ? Center(
                                                      child: Text(
                                                        _errorText ??
                                                            AppLocale.t(
                                                              'project_no_files',
                                                            ),
                                                        style: TextStyle(
                                                          color: palette
                                                              .textSecondary,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    )
                                                  : ListView.builder(
                                                      itemCount: _files.length,
                                                      itemBuilder: (context, index) {
                                                        final file =
                                                            _files[index];
                                                        return ListTile(
                                                          dense: true,
                                                          visualDensity:
                                                              VisualDensity
                                                                  .compact,
                                                          leading: Icon(
                                                            file.isDirectory
                                                                ? LucideIcons
                                                                      .folder
                                                                : LucideIcons
                                                                      .fileCode2,
                                                            color: palette
                                                                .textSecondary,
                                                            size: 18,
                                                          ),
                                                          title: Text(
                                                            file.path,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              color: palette
                                                                  .textPrimary,
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                          onTap: () =>
                                                              _previewFile(
                                                                file,
                                                              ),
                                                        );
                                                      },
                                                    ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    Expanded(
                                      child: desktop && workHome
                                          ? _buildAgentWelcome(palette)
                                          : ListView.builder(
                                              controller: _scrollController,
                                              padding: const EdgeInsets.all(14),
                                              itemCount:
                                                  _messages.length +
                                                  ((_isSending ||
                                                          _loadingMessages)
                                                      ? 1
                                                      : (!desktop ? 1 : 0)),
                                              itemBuilder: (context, index) {
                                                if (index == _messages.length) {
                                                  if (_isSending ||
                                                      _loadingMessages) {
                                                    return const _CoderThinking();
                                                  }

                                                  return desktop
                                                      ? const SizedBox.shrink()
                                                      : CoderPreviewCard(
                                                          ready: previewState
                                                              .ready,
                                                          openingPreview:
                                                              _openingPreview,
                                                          message: previewState
                                                              .message,
                                                          onOpen: _openPreview,
                                                        );
                                                }

                                                final message =
                                                    _messages[index];

                                                return _CoderMessageBubble(
                                                  message: message,
                                                  palette: palette,
                                                  onCopy: _copyMessage,
                                                  onEdit: _editMessage,
                                                  onFeedback: _feedback,
                                                );
                                              },
                                            ),
                                    ),
                                    if (_pendingAttachments.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Wrap(
                                            spacing: 6,
                                            children: _pendingAttachments.map((
                                              file,
                                            ) {
                                              return InputChip(
                                                avatar: const Icon(
                                                  LucideIcons.fileText,
                                                  size: 16,
                                                ),
                                                label: Text(file.name),
                                                onDeleted: () {
                                                  setState(
                                                    () => _pendingAttachments
                                                        .remove(file),
                                                  );
                                                },
                                              );
                                            }).toList(),
                                          ),
                                        ),
                                      ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        7,
                                        12,
                                        12,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(
                                          5,
                                          4,
                                          5,
                                          4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.surface,
                                          borderRadius: BorderRadius.circular(
                                            desktop ? 8 : 18,
                                          ),
                                          border: Border.all(
                                            color: palette.border,
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            SizedBox(
                                              width: 42,
                                              height: 44,
                                              child: IconButton(
                                                tooltip: 'Más herramientas',
                                                onPressed: _isSending
                                                    ? null
                                                    : _openAddMenu,
                                                padding: EdgeInsets.zero,
                                                icon: Icon(
                                                  LucideIcons.plus,
                                                  color: palette.textSecondary,
                                                  size: 21,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      3,
                                                      10,
                                                      3,
                                                      10,
                                                    ),
                                                child: Focus(
                                                  onKeyEvent: (node, event) {
                                                    if (event is KeyDownEvent &&
                                                        event.logicalKey ==
                                                            LogicalKeyboardKey
                                                                .enter &&
                                                        !HardwareKeyboard
                                                            .instance
                                                            .isShiftPressed) {
                                                      if (!_isSending) {
                                                        _sendMessage();
                                                      }
                                                      return KeyEventResult
                                                          .handled;
                                                    }
                                                    return KeyEventResult
                                                        .ignored;
                                                  },
                                                  child: TextField(
                                                    controller:
                                                        _messageController,
                                                    focusNode:
                                                        _messageFocusNode,
                                                    enabled: !_isSending,
                                                    minLines: 1,
                                                    maxLines: 5,
                                                    textCapitalization:
                                                        TextCapitalization
                                                            .sentences,
                                                    keyboardType:
                                                        TextInputType.multiline,
                                                    textInputAction:
                                                        TextInputAction.send,
                                                    cursorColor: palette.accent,
                                                    style: TextStyle(
                                                      color:
                                                          palette.textPrimary,
                                                      fontSize: 14,
                                                      height: 1.35,
                                                    ),
                                                    decoration: InputDecoration(
                                                      filled: false,
                                                      fillColor:
                                                          Colors.transparent,
                                                      hintText: AppLocale.t(
                                                        'coder_prompt',
                                                      ),
                                                      hintStyle: TextStyle(
                                                        color: palette
                                                            .textSecondary
                                                            .withValues(
                                                              alpha: 0.78,
                                                            ),
                                                        fontSize: 14,
                                                      ),
                                                      border: InputBorder.none,
                                                      enabledBorder:
                                                          InputBorder.none,
                                                      focusedBorder:
                                                          InputBorder.none,
                                                      isCollapsed: true,
                                                      contentPadding:
                                                          EdgeInsets.zero,
                                                    ),
                                                    onSubmitted: (_) {
                                                      if (!_isSending) {
                                                        _sendMessage();
                                                      }
                                                    },
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (!phone)
                                              SizedBox(
                                                width: 42,
                                                height: 44,
                                                child: IconButton(
                                                  tooltip: _isListening
                                                      ? AppLocale.t(
                                                          'stop_dictation',
                                                        )
                                                      : AppLocale.t(
                                                          'dictate_message',
                                                        ),
                                                  onPressed: _isSending
                                                      ? null
                                                      : _toggleListening,
                                                  padding: EdgeInsets.zero,
                                                  icon: Icon(
                                                    _isListening
                                                        ? LucideIcons.micOff
                                                        : LucideIcons.mic,
                                                    color: _isListening
                                                        ? palette.accent
                                                        : palette.textSecondary,
                                                    size: 21,
                                                  ),
                                                ),
                                              ),
                                            if (!phone)
                                              ValueListenableBuilder<
                                                TextEditingValue
                                              >(
                                                valueListenable:
                                                    _messageController,
                                                builder: (context, value, _) {
                                                  final hasText = value.text
                                                      .trim()
                                                      .isNotEmpty;
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          left: 2,
                                                          right: 1,
                                                          bottom: 1,
                                                        ),
                                                    child: IconButton.filled(
                                                      tooltip: _isSending
                                                          ? AppLocale.t('stop')
                                                          : hasText
                                                          ? AppLocale.t('send')
                                                          : voiceSupported
                                                          ? 'Iniciar Numi Voice'
                                                          : AppLocale.t(
                                                              'dictate_message',
                                                            ),
                                                      style: IconButton.styleFrom(
                                                        minimumSize: const Size(
                                                          42,
                                                          42,
                                                        ),
                                                        fixedSize: const Size(
                                                          42,
                                                          42,
                                                        ),
                                                        padding:
                                                            EdgeInsets.zero,
                                                        backgroundColor:
                                                            palette.accent,
                                                        foregroundColor:
                                                            Colors.white,
                                                        shape:
                                                            const CircleBorder(),
                                                      ),
                                                      onPressed: _isSending
                                                          ? _cancelGeneration
                                                          : hasText
                                                          ? _sendMessage
                                                          : voiceSupported
                                                          ? _openNumiVoice
                                                          : _toggleListening,
                                                      icon: Icon(
                                                        _isSending
                                                            ? LucideIcons.square
                                                            : hasText
                                                            ? LucideIcons
                                                                  .arrowUp
                                                            : voiceSupported
                                                            ? LucideIcons
                                                                  .audioLines
                                                            : LucideIcons.mic,
                                                        size: 19,
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            if (phone)
                                              SizedBox(
                                                width: 40,
                                                height: 44,
                                                child: IconButton(
                                                  tooltip: _isListening
                                                      ? 'Detener dictado'
                                                      : 'Dictar por voz',
                                                  onPressed: _isSending
                                                      ? null
                                                      : _toggleListening,
                                                  padding: EdgeInsets.zero,
                                                  icon: Icon(
                                                    _isListening
                                                        ? LucideIcons.micOff
                                                        : LucideIcons.mic,
                                                    color: _isListening
                                                        ? palette.accent
                                                        : palette.textSecondary,
                                                    size: 21,
                                                  ),
                                                ),
                                              ),
                                            if (phone)
                                              ValueListenableBuilder<
                                                TextEditingValue
                                              >(
                                                valueListenable:
                                                    _messageController,
                                                builder: (context, value, _) {
                                                  final hasText = value.text
                                                      .trim()
                                                      .isNotEmpty;
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          bottom: 1,
                                                        ),
                                                    child: IconButton.filled(
                                                      tooltip: _isSending
                                                          ? AppLocale.t('stop')
                                                          : hasText
                                                          ? AppLocale.t('send')
                                                          : voiceSupported
                                                          ? 'Iniciar Numi Voice'
                                                          : AppLocale.t(
                                                              'dictate_message',
                                                            ),
                                                      onPressed: _isSending
                                                          ? _cancelGeneration
                                                          : hasText
                                                          ? _sendMessage
                                                          : voiceSupported
                                                          ? _openNumiVoice
                                                          : _toggleListening,
                                                      style: IconButton.styleFrom(
                                                        minimumSize: const Size(
                                                          44,
                                                          44,
                                                        ),
                                                        fixedSize: const Size(
                                                          44,
                                                          44,
                                                        ),
                                                        padding:
                                                            EdgeInsets.zero,
                                                        backgroundColor:
                                                            palette.accent,
                                                        foregroundColor:
                                                            Colors.white,
                                                        shape:
                                                            const CircleBorder(),
                                                      ),
                                                      icon: Icon(
                                                        _isSending
                                                            ? LucideIcons.square
                                                            : hasText
                                                            ? LucideIcons
                                                                  .arrowUp
                                                            : voiceSupported
                                                            ? LucideIcons
                                                                  .audioLines
                                                            : LucideIcons.mic,
                                                        size: 20,
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (_savedZipPath != null)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: Text(
                                          '${AppLocale.t('zip_saved')} $_savedZipPath',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            if (desktop) const SizedBox(width: 20),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: desktop
            ? null
            : NavigationBarTheme(
                data: NavigationBarThemeData(
                  height: 62,
                  backgroundColor: palette.surface,
                  indicatorColor: palette.accent.withValues(alpha: 0.13),
                  labelTextStyle: WidgetStatePropertyAll(
                    TextStyle(color: palette.textSecondary, fontSize: 11),
                  ),
                ),
                child: NavigationBar(
                  height: 62,
                  selectedIndex: _mobileCoderTab,
                  onDestinationSelected: (index) {
                    FocusScope.of(context).unfocus();
                    setState(() => _mobileCoderTab = index);
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(LucideIcons.messagesSquare),
                      label: 'Chat',
                    ),
                    NavigationDestination(
                      icon: Icon(LucideIcons.code2),
                      label: 'Código',
                    ),
                    NavigationDestination(
                      icon: Icon(LucideIcons.eye),
                      label: 'Vista previa',
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildAgentWelcome(AppPalette palette) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Conversación con Coder',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Describe qué quieres construir, revisar o corregir en este proyecto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.textSecondary, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _buildWorkHome(AppPalette palette) {
    final desktop =
        Platform.isWindows || Platform.isLinux || _isDesktopCoder(context);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final voiceSupported = Platform.isAndroid || Platform.isLinux;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 56),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '¿En qué trabajamos?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: desktop ? 27 : 24,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 7),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(desktop ? 8 : 18),
                      border: Border.all(color: palette.border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.035),
                          blurRadius: 28,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        TextField(
                          controller: _messageController,
                          focusNode: _messageFocusNode,
                          minLines: phone ? 1 : 2,
                          maxLines: phone ? 4 : 6,
                          textCapitalization: TextCapitalization.sentences,
                          keyboardType: TextInputType.multiline,
                          decoration: InputDecoration(
                            filled: false,
                            fillColor: Colors.transparent,
                            hintText: 'Trabaja con Numination',
                            hintStyle: TextStyle(color: palette.textSecondary),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                          ),
                          onSubmitted: (_) => _sendMessage(),
                        ),
                        Row(
                          children: [
                            if (phone) ...[
                              IconButton(
                                tooltip: 'Adjuntar',
                                onPressed: _isSending ? null : _openAddMenu,
                                icon: const Icon(LucideIcons.plus, size: 20),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: _isListening
                                    ? 'Detener dictado'
                                    : 'Dictar por voz',
                                onPressed: _isSending ? null : _toggleListening,
                                icon: Icon(
                                  _isListening
                                      ? LucideIcons.micOff
                                      : LucideIcons.mic,
                                  color: _isListening
                                      ? palette.accent
                                      : palette.textSecondary,
                                ),
                              ),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _messageController,
                                builder: (context, value, _) {
                                  final hasText = value.text.trim().isNotEmpty;
                                  return IconButton.filled(
                                    tooltip: hasText
                                        ? 'Enviar'
                                        : voiceSupported
                                        ? 'Iniciar Numi Voice'
                                        : 'Dictar mensaje',
                                    onPressed: _isSending
                                        ? _cancelGeneration
                                        : hasText
                                        ? _sendMessage
                                        : voiceSupported
                                        ? _openNumiVoice
                                        : _toggleListening,
                                    style: IconButton.styleFrom(
                                      backgroundColor: palette.accent,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: Icon(
                                      _isSending
                                          ? LucideIcons.square
                                          : hasText
                                          ? LucideIcons.arrowUp
                                          : voiceSupported
                                          ? LucideIcons.audioLines
                                          : LucideIcons.mic,
                                      size: 19,
                                    ),
                                  );
                                },
                              ),
                            ] else ...[
                              TextButton.icon(
                                onPressed: _isSending ? null : _openAddMenu,
                                icon: const Icon(LucideIcons.plus, size: 17),
                                label: const Text('Adjuntar'),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => setState(
                                  () => _approvalRequired = !_approvalRequired,
                                ),
                                icon: Icon(
                                  _approvalRequired
                                      ? LucideIcons.checkSquare
                                      : LucideIcons.square,
                                  size: 15,
                                ),
                                label: const Text('Solicitar aprobación'),
                              ),
                              IconButton(
                                tooltip: _isListening
                                    ? 'Detener dictado'
                                    : 'Dictar mensaje',
                                onPressed: _isSending ? null : _toggleListening,
                                icon: Icon(
                                  _isListening
                                      ? LucideIcons.micOff
                                      : LucideIcons.mic,
                                ),
                              ),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _messageController,
                                builder: (context, value, _) {
                                  final hasText = value.text.trim().isNotEmpty;
                                  return IconButton.filled(
                                    tooltip: _isSending
                                        ? 'Detener'
                                        : hasText
                                        ? 'Enviar'
                                        : voiceSupported
                                        ? 'Iniciar Numi Voice'
                                        : 'Dictar mensaje',
                                    onPressed: _isSending
                                        ? _cancelGeneration
                                        : hasText
                                        ? _sendMessage
                                        : voiceSupported
                                        ? _openNumiVoice
                                        : _toggleListening,
                                    icon: Icon(
                                      _isSending
                                          ? LucideIcons.square
                                          : hasText
                                          ? LucideIcons.arrowUp
                                          : voiceSupported
                                          ? LucideIcons.audioLines
                                          : LucideIcons.mic,
                                      size: 19,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: const Icon(LucideIcons.folder, size: 16),
                        label: Text(
                          widget.projectName,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ProjectsScreen(),
                          ),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(LucideIcons.library, size: 16),
                        label: const Text('Archivos'),
                        onPressed: _openWorkFiles,
                      ),
                      ActionChip(
                        avatar: const Icon(LucideIcons.plug, size: 16),
                        label: const Text('Complementos'),
                        onPressed: _openAddMenu,
                      ),
                    ],
                  ),
                  if (_pendingAttachments.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        children: _pendingAttachments
                            .map(
                              (file) => InputChip(
                                avatar: const Icon(
                                  LucideIcons.fileText,
                                  size: 16,
                                ),
                                label: Text(file.name),
                                onDeleted: () => setState(
                                  () => _pendingAttachments.remove(file),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  if (_errorText != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoderMessageBubble extends ConsumerWidget {
  const _CoderMessageBubble({
    required this.message,
    required this.palette,
    required this.onCopy,
    required this.onEdit,
    required this.onFeedback,
  });

  final _CoderMessage message;
  final AppPalette palette;
  final ValueChanged<_CoderMessage> onCopy;
  final ValueChanged<_CoderMessage> onEdit;
  final void Function(_CoderMessage, String) onFeedback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Align(
      alignment: message.fromUser
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .9,
        ),
        child: Column(
          crossAxisAlignment: message.fromUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (message.fromUser)
              Align(
                alignment: Alignment.centerRight,
                widthFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                  ),
                  child: IntrinsicWidth(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: palette.accent.withValues(alpha: 0.13),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(18),
                          topRight: Radius.circular(18),
                          bottomLeft: Radius.circular(18),
                          bottomRight: Radius.circular(5),
                        ),
                        border: Border.all(
                          color: palette.accent.withValues(alpha: 0.24),
                        ),
                      ),
                      child: SelectableText(
                        message.text,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.border),
                ),
                child: AiResponse(
                  text: message.text,
                  palette: palette,
                  animateCharacters: message.animateCharacters,
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message.fromUser)
                  IconButton(
                    tooltip: 'Editar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onEdit(message),
                    icon: const Icon(LucideIcons.pencil, size: 17),
                  ),
                IconButton(
                  tooltip: 'Copiar',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onCopy(message),
                  icon: const Icon(LucideIcons.copy, size: 17),
                ),
                if (!message.fromUser) ...[
                  IconButton(
                    tooltip: 'Buena respuesta',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onFeedback(message, 'positive'),
                    icon: const Icon(LucideIcons.thumbsUp, size: 17),
                  ),
                  IconButton(
                    tooltip: 'Reportar respuesta',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onFeedback(message, 'negative'),
                    icon: const Icon(LucideIcons.thumbsDown, size: 17),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CoderThinking extends StatefulWidget {
  const _CoderThinking();

  @override
  State<_CoderThinking> createState() => _CoderThinkingState();
}

class _CoderThinkingState extends State<_CoderThinking>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (index) {
                final phase = (_controller.value * 3 - index).abs();

                return Opacity(
                  opacity: (1 - phase).clamp(.25, 1.0),
                  child: Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.onSurface,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}
