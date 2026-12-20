import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

import '../../core/ai_modes_controller.dart';
import '../../core/api.dart';
import '../../core/connector_mentions.dart';
import '../../core/auth_controller.dart';
import '../../core/error_messages.dart';
import '../../core/l10n_extensions.dart';
import '../../core/module_warmup.dart';
import '../../core/models.dart';
import '../../core/theme_controller.dart';
import '../../core/update_service.dart';
import '../widgets/update_bottom_sheets.dart';
import '../widgets/ai_response.dart';
import '../widgets/chat_sources.dart';
import 'image_viewer_screen.dart';
import '../widgets/hamburger.dart';
import '../widgets/no_credits_widget.dart';
import '../widgets/search_chats.dart';
import 'coder_chat_screen.dart' as coder_chat;
import 'projects_screen.dart' as projects;
import 'notification_screen.dart';
import 'connectors_screen.dart';
import 'ghost_chat.dart';
import 'plans_screen.dart';
import 'numi_voice_live_screen.dart';
import '../widgets/numi_loading_animation.dart';

class ChatPlace {
  final String name;
  final String address;
  final String mapImageUrl;
  final String googleMapsUri;

  const ChatPlace({
    required this.name,
    required this.address,
    required this.mapImageUrl,
    required this.googleMapsUri,
  });

  factory ChatPlace.fromJson(Map<String, dynamic> json) {
    return ChatPlace(
      name: json['name']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      mapImageUrl: json['mapImageUrl']?.toString() ?? '',
      googleMapsUri: json['googleMapsUri']?.toString() ?? '',
    );
  }
}

class ChatMessage {
  final String text;
  final bool fromUser;
  final String? id;
  final String? chatId;
  final bool memorySaved;
  final String? imageUrl;
  final String? imagePrompt;
  final String? memoryId;
  final String? memoryTitle;
  final String? memoryContent;
  final List<Map<String, dynamic>> activities;
  final List<ChatPlace> places;
  final List<Map<String, dynamic>> sources;

  const ChatMessage({
    required this.text,
    required this.fromUser,
    this.id,
    this.chatId,
    this.memorySaved = false,
    this.imageUrl,
    this.imagePrompt,
    this.memoryId,
    this.memoryTitle,
    this.memoryContent,
    this.activities = const [],
    this.places = const [],
    this.sources = const [],
  });
}

class PendingAttachment {
  final String name;
  final String content;
  final int sizeBytes;

  const PendingAttachment({
    required this.name,
    required this.content,
    required this.sizeBytes,
  });
}

class _PromptStarter {
  const _PromptStarter({
    required this.label,
    required this.icon,
    required this.prompt,
  });

  final String label;
  final IconData icon;
  final String prompt;
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<Map<String, dynamic>> _mentionConnectors = [];
  bool _showMentionSuggestions = false;
  bool _loadingMentionConnectors = false;
  bool _mentionConnectorsLoaded = false;
  String _mentionQuery = '';
  String? _mentionLoadError;
  DateTime? _mentionConnectorsLoadedAt;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final FocusNode _messageFocusNode = FocusNode();
  final stt.SpeechToText _speech = stt.SpeechToText();

  String _composerHint = '¿Qué quieres resolver hoy?';
  bool _webSearchForNextMessage = false;
  bool _toolsExpanded = false;
  bool _imageGenerationForNextMessage = false;
  String? _pendingImageEditSourceUrl;
  final List<Map<String, dynamic>> _currentActivities = [];
  bool _activityExpanded = false;
  bool _isSearchingWebForCurrentRequest = false;

  static const _hintPreferenceKey = 'numination.lastComposerHintIndex';

  static const _composerHintsEs = <String>[
    '¿Qué quieres resolver hoy?',
    'Explícame una idea con un ejemplo.',
    'Ayúdame a escribir algo con claridad.',
    'Resume este tema sin perder lo importante.',
    'Enséñame paso a paso.',
    'Revisa este código y detecta errores.',
    'Ayúdame a entender este mensaje de error.',
    'Dame ideas para iniciar un proyecto.',
    'Compara estas opciones con pros y contras.',
    'Organiza estas tareas por prioridad.',
    'Convierte estas notas en un plan.',
    'Prepárame preguntas para practicar.',
    'Explícame este concepto desde cero.',
    'Ayúdame a encontrar una solución práctica.',
    'Mejora la claridad de este texto.',
    'Extrae las ideas principales.',
    'Ayúdame a preparar una presentación.',
    'Diseña un esquema antes de empezar.',
    'Simplifica este fragmento de código.',
    'Revisa la lógica de esta propuesta.',
    'Ayúdame a aprender algo nuevo.',
    'Divide esta meta en pasos concretos.',
    'Sugiere mejoras para mi proyecto.',
    'Guíame para depurar este problema.',
    '¿Por dónde empezamos?',
  ];

  static const _composerHintsEn = <String>[
    'What would you like to solve today?',
    'Explain an idea with a simple example.',
    'Help me write this more clearly.',
    'Summarize this without losing key details.',
    'Teach me step by step.',
    'Review this code and find errors.',
    'Help me understand this error message.',
    'Give me ideas for a new project.',
    'Compare these options and their trade-offs.',
    'Help me prioritize these tasks.',
    'Turn these notes into a plan.',
    'Create practice questions for me.',
    'Explain this concept from scratch.',
    'Help me find a practical solution.',
    'Make this text clearer.',
    'Extract the main ideas.',
    'Help me prepare a presentation.',
    'Create an outline before we begin.',
    'Simplify this code snippet.',
    'Check the logic of this idea.',
    'Help me learn something new.',
    'Break this goal into concrete steps.',
    'Suggest improvements for my project.',
    'Guide me through debugging this issue.',
    'Where should we start?',
  ];

  bool _isSending = false;
  bool _isListening = false;
  bool _speechAvailable = false;
  bool _speechStartInProgress = false;
  bool _speechReceivedWords = false;
  bool _isAttaching = false;
  bool _overthink = false;

  String _speechLocaleId = 'es_ES';
  void Function(String status)? _voiceSpeechStatusHandler;
  void Function(Object error)? _voiceSpeechErrorHandler;
  String _speechBaseText = '';
  String _modeId = 'chat';

  ApiCancelToken? _generationToken;

  final List<PendingAttachment> _pendingAttachments = [];
  final List<ChatMessage> _messages = [];

  String? _activeChatId;
  bool _isLoadingHistory = false;
  int _chatLoadRevision = 0;
  String? _animatedAssistantMessageId;
  String? _editingMessageId;
  bool _savingMessageEdit = false;

  AppUser? _profile;
  int _chatRevision = 0;
  Offset? _mobileGestureStart;
  int? _mobileGesturePointer;
  List<int> _mobilePromptStarterIndices = <int>[0, 1, 2, 3, 4, 5];
  int _mobilePromptStarterCursor = 6;

  // Créditos
  int? _creditsBalance;
  DateTime? _creditsResetAt;
  bool _loadingCredits = false;

  bool get _hasNoCredits => _creditsBalance != null && _creditsBalance! <= 0;

  Future<void> _loadCredits() async {
    if (_loadingCredits) return;

    _loadingCredits = true;

    try {
      final response = await ApiClient.get('/credits');
      final data = ApiClient.decode(response) as Map<String, dynamic>;
      final rawResetAt = data['creditsResetAt'];

      if (!mounted) return;

      setState(() {
        _creditsBalance = (data['balance'] as num?)?.toInt() ?? 0;
        _creditsResetAt = rawResetAt is String
            ? DateTime.tryParse(rawResetAt)?.toLocal()
            : null;
      });
    } catch (_) {
      // Si falla la consulta, no asumir que el saldo es cero.
    } finally {
      _loadingCredits = false;
    }
  }

  void _openPlans() {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => const PlansScreen()));
  }

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onComposerChanged);

    _rotateComposerHint();
    UpdateService.startAutomaticChecks();

    if (Platform.isWindows || Platform.isLinux) {
      UpdateBottomSheets.startAutomaticChecks(context);
    }

    WidgetsBinding.instance.addObserver(this);

    _loadProfile();
    _loadCredits();
    unawaited(ModuleWarmup.start());

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      if (Platform.isWindows || Platform.isLinux) {
        await UpdateBottomSheets.checkOnLaunch(context, force: true);
        return;
      }

      if (Platform.isIOS || !mounted) return;

      final openedSettings = await UpdateService.promptForAutoUpdatesPermission(
        context,
      );

      if (!mounted || openedSettings) return;

      await UpdateService.checkAndInstallIfEnabled(
        force: true,
        onError: (_) {
          if (!mounted) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudo completar la actualización. '
                'Comprueba tu conexión e inténtalo de nuevo.',
              ),
            ),
          );
        },
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;

    if (Platform.isWindows || Platform.isLinux) {
      unawaited(UpdateBottomSheets.checkOnLaunch(context, force: false));
    } else if (Platform.isAndroid) {
      UpdateService.resumeAfterInstallPermission().then((_) {
        if (!mounted) return;

        UpdateService.checkAndInstallIfEnabled(
          onError: (_) {
            if (!mounted) return;

            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(
                content: Text('No se pudo iniciar la instalación del APK.'),
              ),
            );
          },
        );
      });
    }

    _loadCredits();
  }

  Future<void> _rotateComposerHint() async {
    final hints = AppErrorMessages.isEnglish
        ? _composerHintsEn
        : _composerHintsEs;

    try {
      final prefs = await SharedPreferences.getInstance();
      final previous = prefs.getInt(_hintPreferenceKey) ?? -1;

      final choices = List<int>.generate(
        hints.length,
        (index) => index,
      ).where((index) => index != previous).toList();

      final next = choices.isEmpty
          ? math.Random().nextInt(hints.length)
          : choices[math.Random().nextInt(choices.length)];

      await prefs.setInt(_hintPreferenceKey, next);

      if (!mounted) return;

      setState(() => _composerHint = hints[next]);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _composerHint = hints[math.Random().nextInt(hints.length)];
      });
    }
  }

  List<_PromptStarter> get _promptStarters {
    final english = AppErrorMessages.isEnglish;
    final items = english
        ? <(String, String, IconData)>[
            (
              'Design an interface',
              'Design an interface for [product] with a [visual style] direction.',
              LucideIcons.layoutDashboard,
            ),
            (
              'Design a mobile app',
              'Help me design the screens and flow for a mobile app about [idea].',
              LucideIcons.smartphone,
            ),
            (
              'Summarize an article',
              'Summarize this article into its key ideas: [paste text or link].',
              LucideIcons.fileText,
            ),
            (
              'Explain code',
              'Explain what this code does, step by step: [code].',
              LucideIcons.code,
            ),
            (
              'Create a project idea',
              'Suggest a practical project idea about [topic] and break it into steps.',
              LucideIcons.lightbulb,
            ),
            (
              'Write an essay',
              'Help me outline an essay about [topic], with a thesis and arguments.',
              LucideIcons.notebookPen,
            ),
            (
              'Translate text',
              'Translate this text into [language], preserving its tone: [text].',
              LucideIcons.languages,
            ),
            (
              'Create an image',
              'Create an image of [visual description].',
              LucideIcons.image,
            ),
            (
              'Find me a book',
              'Help me find a book about [topic].',
              LucideIcons.bookOpen,
            ),
            (
              'Explain a concept',
              'Explain [concept] with a clear example.',
              LucideIcons.lightbulb,
            ),
            (
              'Plan my week',
              'Help me plan my week around these priorities: [list].',
              LucideIcons.calendarDays,
            ),
            (
              'Improve this text',
              'Improve this text while keeping my tone: [text].',
              LucideIcons.pencil,
            ),
            (
              'Debug my code',
              'Help me find the bug in this code: [paste code].',
              LucideIcons.bug,
            ),
            (
              'Learn a language',
              'Create a short daily plan to learn [language].',
              LucideIcons.languages,
            ),
            (
              'Summarize this',
              'Summarize this in clear key points: [text].',
              LucideIcons.listChecks,
            ),
            (
              'Brainstorm ideas',
              'Give me 10 original ideas for [goal].',
              LucideIcons.lightbulb,
            ),
            (
              'Write an email',
              'Draft a concise email to [person] about [topic].',
              LucideIcons.mail,
            ),
            (
              'Make a study guide',
              'Make a study guide from these notes: [notes].',
              LucideIcons.graduationCap,
            ),
            (
              'Compare options',
              'Compare [option A] and [option B] for my needs: [needs].',
              LucideIcons.scale,
            ),
            (
              'Create a recipe',
              'Suggest a simple recipe using [ingredients].',
              LucideIcons.utensils,
            ),
            (
              'Plan a trip',
              'Plan a [number]-day trip to [place] on [budget].',
              LucideIcons.map,
            ),
            (
              'Practice an interview',
              'Interview me for a [role] position, one question at a time.',
              LucideIcons.messagesSquare,
            ),
            (
              'Build a project plan',
              'Break this project into practical steps: [project].',
              LucideIcons.kanban,
            ),
            (
              'Translate naturally',
              'Translate this to [language], keeping the tone natural: [text].',
              LucideIcons.languages,
            ),
            (
              'Write a CV bullet',
              'Turn this work into a strong CV bullet: [experience].',
              LucideIcons.briefcaseBusiness,
            ),
            (
              'Explain this document',
              'Explain the important parts of this document: [text].',
              LucideIcons.fileText,
            ),
            (
              'Create a workout',
              'Suggest a [duration]-minute workout for [goal and level].',
              LucideIcons.dumbbell,
            ),
            (
              'Organize my notes',
              'Organize these notes into a clear action plan: [notes].',
              LucideIcons.listTodo,
            ),
          ]
        : <(String, String, IconData)>[
            (
              'Diseña una interfaz',
              'Diseña una interfaz para [producto] con un estilo [referencia visual].',
              LucideIcons.layoutDashboard,
            ),
            (
              'Diseña una app móvil',
              'Ayúdame a diseñar las pantallas y el flujo de una app móvil sobre [idea].',
              LucideIcons.smartphone,
            ),
            (
              'Resume un artículo',
              'Resume este artículo en sus ideas principales: [pega el texto o enlace].',
              LucideIcons.fileText,
            ),
            (
              'Explica código',
              'Explícame qué hace este código paso a paso: [código].',
              LucideIcons.code,
            ),
            (
              'Crea una idea de proyecto',
              'Propón una idea de proyecto sobre [tema] y divídela en pasos.',
              LucideIcons.lightbulb,
            ),
            (
              'Escribe un ensayo',
              'Ayúdame a estructurar un ensayo sobre [tema], con tesis y argumentos.',
              LucideIcons.notebookPen,
            ),
            (
              'Traduce un texto',
              'Traduce este texto al [idioma] y conserva su tono: [texto].',
              LucideIcons.languages,
            ),
            (
              'Crea una imagen',
              'Crea una imagen de [descripción visual].',
              LucideIcons.image,
            ),
            (
              'Busca un libro',
              'Ayúdame a buscar un libro sobre [tema].',
              LucideIcons.bookOpen,
            ),
            (
              'Explícame un concepto',
              'Explícame [concepto] con un ejemplo claro.',
              LucideIcons.lightbulb,
            ),
            (
              'Planea mi semana',
              'Ayúdame a organizar mi semana con estas prioridades: [lista].',
              LucideIcons.calendarDays,
            ),
            (
              'Mejora este texto',
              'Mejora este texto manteniendo mi tono: [texto].',
              LucideIcons.pencil,
            ),
            (
              'Revisa mi código',
              'Ayúdame a encontrar el error en este código: [pega el código].',
              LucideIcons.bug,
            ),
            (
              'Aprende un idioma',
              'Crea un plan diario corto para aprender [idioma].',
              LucideIcons.languages,
            ),
            (
              'Resume esto',
              'Resume esto en puntos clave y claros: [texto].',
              LucideIcons.listChecks,
            ),
            (
              'Dame ideas',
              'Dame 10 ideas originales para [objetivo].',
              LucideIcons.lightbulb,
            ),
            (
              'Escribe un correo',
              'Redacta un correo breve para [persona] sobre [tema].',
              LucideIcons.mail,
            ),
            (
              'Crea una guía de estudio',
              'Haz una guía de estudio con estas notas: [notas].',
              LucideIcons.graduationCap,
            ),
            (
              'Compara opciones',
              'Compara [opción A] y [opción B] según esto: [necesidades].',
              LucideIcons.scale,
            ),
            (
              'Inventa una receta',
              'Sugiere una receta sencilla con [ingredientes].',
              LucideIcons.utensils,
            ),
            (
              'Planea un viaje',
              'Planea un viaje de [días] a [lugar] con [presupuesto].',
              LucideIcons.map,
            ),
            (
              'Practica una entrevista',
              'Entrevístame para un puesto de [cargo], una pregunta a la vez.',
              LucideIcons.messagesSquare,
            ),
            (
              'Organiza un proyecto',
              'Divide este proyecto en pasos prácticos: [proyecto].',
              LucideIcons.kanban,
            ),
            (
              'Traduce naturalmente',
              'Traduce esto al [idioma] con un tono natural: [texto].',
              LucideIcons.languages,
            ),
            (
              'Mejora mi CV',
              'Convierte esta experiencia en un logro para mi CV: [experiencia].',
              LucideIcons.briefcaseBusiness,
            ),
            (
              'Explícame este documento',
              'Explícame las partes importantes de este documento: [texto].',
              LucideIcons.fileText,
            ),
            (
              'Crea una rutina',
              'Sugiere una rutina de [minutos] para [objetivo y nivel].',
              LucideIcons.dumbbell,
            ),
            (
              'Ordena mis notas',
              'Organiza estas notas en un plan de acción: [notas].',
              LucideIcons.listTodo,
            ),
          ];
    return [
      for (final item in items)
        _PromptStarter(label: item.$1, prompt: item.$2, icon: item.$3),
    ];
  }

  List<_PromptStarter> get _mobileVisiblePromptStarters {
    final all = _promptStarters;
    return [
      for (final index in _mobilePromptStarterIndices)
        if (index >= 0 && index < all.length) all[index],
    ];
  }

  void _showMoreMobilePromptStarters() {
    final all = _promptStarters;
    final currentIndices = _mobilePromptStarterIndices.toSet();
    final remainingCount = all.length - currentIndices.length;
    if (remainingCount <= 0 || all.length <= 1) return;

    final nextIndices = <int>[];
    var cursor = _mobilePromptStarterCursor;

    while (nextIndices.length < math.min(6, remainingCount)) {
      final candidate = cursor % all.length;
      cursor++;
      if (!currentIndices.contains(candidate)) {
        nextIndices.add(candidate);
      }
    }

    setState(() {
      _mobilePromptStarterIndices = nextIndices;
      _mobilePromptStarterCursor = cursor % all.length;
    });
  }

  void _selectPromptStarter(_PromptStarter starter) {
    final prompt = starter.prompt;
    final placeholder = RegExp(r'\[[^\]]+\]').firstMatch(prompt);

    setState(() {
      _webSearchForNextMessage = false;
      _imageGenerationForNextMessage =
          starter.label == 'Crea una imagen' ||
          starter.label == 'Create an image';

      _messageController.value = TextEditingValue(
        text: prompt,
        selection: placeholder == null
            ? TextSelection.collapsed(offset: prompt.length)
            : TextSelection(
                baseOffset: placeholder.start,
                extentOffset: placeholder.end,
              ),
      );
    });

    _messageFocusNode.requestFocus();
  }

  Future<void> _initSpeech() async {
    try {
      _speechAvailable = await _speech.initialize(
        onStatus: (status) {
          final voiceStatusHandler = _voiceSpeechStatusHandler;
          if (voiceStatusHandler != null) {
            voiceStatusHandler(status);
            return;
          }
          if (!mounted || !_isListening) return;

          if (status == 'done' || status == 'notListening') {
            final noSpeechDetected = !_speechReceivedWords;

            setState(() => _isListening = false);

            if (noSpeechDetected) {
              _showSpeechMessage(
                'No se detectó voz. El micrófono se ha detenido.',
              );
            }
          }
        },
        onError: (error) {
          final voiceErrorHandler = _voiceSpeechErrorHandler;
          if (voiceErrorHandler != null) {
            voiceErrorHandler(error);
            return;
          }
          if (!mounted || !_isListening) return;

          setState(() => _isListening = false);
          _showSpeechMessage('Tenemos problemas para iniciar tu voz.');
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
          const preferred = <String>['es_CO', 'es_ES', 'es_MX', 'es_US'];

          for (final wanted in preferred) {
            if (locales.any((locale) => locale.localeId == wanted)) {
              _speechLocaleId = wanted;
              break;
            }
          }
        } catch (_) {}
      }
    } catch (_) {
      _speechAvailable = false;
    }

    if (mounted) setState(() {});
  }

  void _showSpeechMessage(String message) {
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _onComposerChanged() {
    final value = _messageController.value;
    final cursor = value.selection.baseOffset;
    final safeCursor = cursor < 0 || cursor > value.text.length
        ? value.text.length
        : cursor;
    final match = ConnectorMentionParser.activeAtCursor(value.text, safeCursor);

    if (match == null) {
      if (_showMentionSuggestions) {
        setState(() {
          _showMentionSuggestions = false;
          _mentionQuery = '';
        });
      }
      return;
    }

    final query = match.query;
    if (!_showMentionSuggestions || _mentionQuery != query.toLowerCase()) {
      setState(() {
        _showMentionSuggestions = true;
        _mentionQuery = query.toLowerCase();
      });
    }

    final loadedAt = _mentionConnectorsLoadedAt;
    final needsRefresh =
        _mentionLoadError == null &&
        (!_mentionConnectorsLoaded ||
            loadedAt == null ||
            DateTime.now().difference(loadedAt) > const Duration(seconds: 30));
    if (needsRefresh && !_loadingMentionConnectors) {
      unawaited(_loadMentionConnectors());
    }
  }

  Future<void> _loadMentionConnectors({bool force = false}) async {
    if (_loadingMentionConnectors) return;
    final loadedAt = _mentionConnectorsLoadedAt;
    if (!force &&
        _mentionConnectorsLoaded &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) <= const Duration(seconds: 30)) {
      return;
    }

    if (mounted) {
      setState(() {
        _loadingMentionConnectors = true;
        _mentionLoadError = null;
      });
    }

    try {
      final response = await ApiClient.get('/integrations');
      final decoded = ApiClient.decode(response) as Map<String, dynamic>;
      final providers =
          (decoded['providers'] as List? ?? const [])
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .where(
                (row) => const {
                  'google',
                  'microsoft',
                  'github',
                  'notion',
                  'figma',
                  'vercel',
                  'supabase',
                  'linear',
                }.contains(row['id']?.toString().toLowerCase()),
              )
              .toList()
            ..sort((a, b) {
              const order = {
                'google': 0,
                'microsoft': 1,
                'github': 2,
                'notion': 3,
                'figma': 4,
                'vercel': 5,
                'supabase': 6,
                'linear': 7,
              };
              return (order[a['id']] ?? 99).compareTo(order[b['id']] ?? 99);
            });

      if (!mounted) return;
      setState(() {
        _mentionConnectors
          ..clear()
          ..addAll(providers);
        _mentionConnectorsLoaded = true;
        _mentionConnectorsLoadedAt = DateTime.now();
        _mentionLoadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _mentionLoadError = error is ApiException
            ? error.message
            : 'No se pudieron cargar tus conectores.';
        _mentionConnectorsLoaded = false;
      });
    } finally {
      if (mounted) {
        setState(() => _loadingMentionConnectors = false);
      }
    }
  }

  void _selectMentionConnector(String provider) {
    final value = _messageController.value;
    final text = value.text;
    final cursor =
        value.selection.baseOffset < 0 ||
            value.selection.baseOffset > text.length
        ? text.length
        : value.selection.baseOffset;
    final match = ConnectorMentionParser.activeAtCursor(text, cursor);
    final start = match?.start ?? cursor;
    final end = match?.end ?? cursor;
    final token = '@$provider ';
    final nextText = text.substring(0, start) + token + text.substring(end);
    _messageController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + token.length),
    );

    setState(() {
      _showMentionSuggestions = false;
      _mentionQuery = '';
    });
    _messageFocusNode.requestFocus();
  }

  void _openMentionPicker() {
    final value = _messageController.value;
    final text = value.text;
    final rawCursor = value.selection.baseOffset;
    final cursor = rawCursor < 0 || rawCursor > text.length
        ? text.length
        : rawCursor;
    final needsSpace =
        cursor > 0 &&
        !RegExp(r'\s').hasMatch(text.substring(cursor - 1, cursor));
    final insertion = needsSpace ? ' @' : '@';
    final nextText =
        text.substring(0, cursor) + insertion + text.substring(cursor);
    _messageController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursor + insertion.length),
    );
    _messageFocusNode.requestFocus();
  }

  Future<void> _openConnectorsFromMention() async {
    if (!mounted) return;
    setState(() {
      _showMentionSuggestions = false;
      _mentionQuery = '';
    });
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ConnectorsScreen()),
    );
    if (!mounted) return;
    _mentionConnectorsLoaded = false;
    await _loadMentionConnectors(force: true);
  }

  Future<void> _loadProfile() async {
    try {
      final response = await ApiClient.get('/auth/me');
      final data = ApiClient.decode(response) as Map<String, dynamic>;

      if (!mounted) return;

      setState(() {
        _profile = AppUser.fromJson(data['user'] as Map<String, dynamic>);
      });
    } catch (_) {
      // El perfil no debe impedir que cargue el chat.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    UpdateService.stopAutomaticChecks();
    UpdateBottomSheets.stopAutomaticChecks();
    _messageController.removeListener(_onComposerChanged);
    _messageController.dispose();
    _scrollController.dispose();
    _messageFocusNode.dispose();
    _speech.stop();
    super.dispose();
  }

  String? _coderHandoffPromptForResponse(int responseIndex) {
    if (_modeId == 'coder' ||
        responseIndex <= 0 ||
        responseIndex >= _messages.length) {
      return null;
    }
    final request = _messages[responseIndex - 1];
    if (!request.fromUser || request.text.trim().isEmpty) return null;
    return _looksLikeCodingRequest(request.text) ? request.text.trim() : null;
  }

  bool _looksLikeCodingRequest(String prompt) {
    final value = prompt.toLowerCase();
    final hasAction = RegExp(
      r'\b(crea|crear|haz|hazme|hacer|construye|construir|implementa|implementar|desarrolla|desarrollar|escribe|escribir|genera|generar|programa|programar|corrige|corregir|arregla|arreglar|depura|debug|refactoriza|refactorizar|modifica|modificar|añade|agrega|configura|monta|arma|revisa|analiza|optimiza|create|make|build|develop|implement|write|generate|fix|refactor|review|analyze|optimize|add|update|configure)\b',
    ).hasMatch(value);
    final hasProgrammingContext = RegExp(
      r'\b(c[oó]digo|programa|programaci[oó]n|software|aplicaci[oó]n|app|bot|chatbot|web|sitio|p[aá]gina|script|componente|api|backend|frontend|base de datos|interfaz|repositorio|proyecto|proyectos|repo|dashboard|m[oó]dulo|funci[oó]n|endpoint|clase|website|site|code|coding|programming|application|project|projects|database|component|interface|repository|dashboard|module|function|endpoint|class|server|client|feature|flutter|dart|react|next\.?js|javascript|typescript|python|node\.?js|java|kotlin|swift|sql|html|css|rust|golang|c\+\+)\b',
    ).hasMatch(value);
    return hasAction && hasProgrammingContext;
  }

  void _toggleMode(String modeId, [String? initialPrompt]) {
    if (modeId == 'coder') {
      _generationToken?.cancel();
      _chatLoadRevision++;

      if (mounted) {
        setState(() {
          _isSending = false;
          _isLoadingHistory = false;
          _generationToken = null;
        });
      }

      if (_scaffoldKey.currentState?.isDrawerOpen == true) {
        Navigator.of(context).pop();
      }

      Navigator.of(context)
          .push<void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  projects.ProjectsScreen(initialPrompt: initialPrompt),
            ),
          )
          .then((_) {
            if (mounted) setState(() => _chatRevision++);
          });

      return;
    }

    if (modeId == _modeId) return;

    _generationToken?.cancel();
    _chatLoadRevision++;

    setState(() {
      _modeId = modeId;
      _activeChatId = null;
      _messages.clear();
      _isSending = false;
      _isLoadingHistory = false;
      _generationToken = null;
      _animatedAssistantMessageId = null;
    });
  }

  void _startNewChat() {
    _generationToken?.cancel();
    _chatLoadRevision++;

    setState(() {
      _activeChatId = null;
      _messages.clear();
      _messageController.clear();
      _pendingAttachments.clear();
      _isSending = false;
      _isLoadingHistory = false;
      _generationToken = null;
      _animatedAssistantMessageId = null;
    });

    _scrollToBottom();
  }

  void _trackMobileGestureDown(PointerDownEvent event) {
    if (kIsWeb ||
        !(Platform.isAndroid || Platform.isIOS) ||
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

    // Observe the pointer without claiming Flutter's scroll gesture arena.
    // Down from the top starts a fresh chat; a right swipe from the edge opens
    // the same drawer as the panel button.
    if (start.dy < 100 && delta.dy > 96 && delta.dy > delta.dx.abs() * 1.25) {
      HapticFeedback.selectionClick();
      _startNewChat();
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

  void _onChatDeleted(ChatSession chat) {
    if (_activeChatId != chat.id) return;

    _generationToken?.cancel();
    _chatLoadRevision++;

    setState(() {
      _activeChatId = null;
      _messages.clear();
      _isSending = false;
      _isLoadingHistory = false;
      _generationToken = null;
      _animatedAssistantMessageId = null;
    });
  }

  Future<void> _openChat(ChatSession chat) async {
    _generationToken?.cancel();
    _generationToken = null;
    final loadRevision = ++_chatLoadRevision;

    if (chat.mode.toLowerCase() == 'coder') {
      final projectId = chat.projectId;

      if (projectId == null || projectId.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Esta conversación Coder no tiene un proyecto asociado.',
              ),
            ),
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _isSending = false;
          _isLoadingHistory = false;
          _animatedAssistantMessageId = null;
        });
      }

      var projectName = 'Proyecto';

      try {
        final response = await ApiClient.get('/projects');
        final data = ApiClient.decode(response) as Map<String, dynamic>;

        final projects = (data['projects'] as List? ?? []).whereType<Map>().map(
          (row) => Project.fromJson(Map<String, dynamic>.from(row)),
        );

        for (final project in projects) {
          if (project.id == projectId) {
            projectName = project.name;
            break;
          }
        }
      } catch (_) {
        // Abrir el historial no debe depender del nombre del proyecto.
      }

      if (!mounted || loadRevision != _chatLoadRevision) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => coder_chat.CoderChatScreen(
            projectId: projectId,
            projectName: projectName,
            chatId: chat.id,
          ),
        ),
      );

      if (mounted) setState(() => _chatRevision++);
      return;
    }

    setState(() {
      _activeChatId = chat.id;
      _modeId = chat.mode;
      _messages.clear();
      _isLoadingHistory = true;
      _isSending = false;
      _animatedAssistantMessageId = null;
    });

    try {
      final encodedChatId = Uri.encodeComponent(chat.id);
      final response = await ApiClient.get('/chats/$encodedChatId/messages');
      final data = ApiClient.decode(response) as Map<String, dynamic>;

      final list = (data['messages'] as List? ?? [])
          .map(
            (row) =>
                ChatMessageDto.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList();

      if (!mounted ||
          loadRevision != _chatLoadRevision ||
          _activeChatId != chat.id) {
        return;
      }

      setState(() {
        _isLoadingHistory = false;
        _messages
          ..clear()
          ..addAll(
            list.asMap().entries.map((entry) {
              final index = entry.key;
              final message = entry.value;
              const imageMarker = '[[NUMINATION_IMAGE]]\n';
              final isGeneratedImage =
                  message.role != 'user' &&
                  message.content.startsWith(imageMarker);
              final imageUrl = isGeneratedImage
                  ? message.content.substring(imageMarker.length).trim()
                  : null;
              final imagePrompt =
                  isGeneratedImage &&
                      index > 0 &&
                      list[index - 1].role == 'user'
                  ? list[index - 1].content
                  : null;
              return ChatMessage(
                text: isGeneratedImage ? '' : message.content,
                fromUser: message.role == 'user',
                id: message.id,
                chatId: message.chatId,
                imageUrl: imageUrl != null && imageUrl.isNotEmpty
                    ? imageUrl
                    : null,
                imagePrompt: imagePrompt,
                sources: message.sources,
              );
            }),
          );
      });

      _scrollToBottom();
    } catch (_) {
      if (!mounted ||
          loadRevision != _chatLoadRevision ||
          _activeChatId != chat.id) {
        return;
      }

      setState(() {
        _isLoadingHistory = false;
        _messages
          ..clear()
          ..add(
            const ChatMessage(
              text:
                  'No pudimos cargar este chat. Comprueba la conexión e inténtalo de nuevo.',
              fromUser: false,
            ),
          );
      });
    }
  }

  Future<void> _openSearch() async {
    final selected = await showSearchChats(context);

    if (selected != null) {
      await _openChat(selected);
    }
  }

  void _openGhostChat() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const GhostChatScreen()));
  }

  Future<void> _openNumiVoice() async {
    var chatId = _activeChatId;

    if (chatId == null || chatId.isEmpty) {
      try {
        final response = await ApiClient.post('/chats', {
          'title': 'Conversación de voz',
          'mode': 'chat',
        });

        final data = ApiClient.decode(response) as Map<String, dynamic>;
        final chat = Map<String, dynamic>.from(data['chat'] as Map);
        final createdChatId = chat['id']?.toString();

        if (createdChatId == null || createdChatId.isEmpty) {
          throw StateError('No se pudo crear la conversación de voz.');
        }

        chatId = createdChatId;

        if (mounted) {
          setState(() => _activeChatId = createdChatId);
        }
      } catch (error) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo iniciar Numi Voice: $error')),
        );
        return;
      }
    }

    if (!mounted) return;

    final voiceChatId = chatId;
    if (voiceChatId.isEmpty) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NumiVoiceLiveScreen(chatId: voiceChatId),
      ),
    );

    if (!mounted) return;

    try {
      final response = await ApiClient.get('/chats');
      final data = ApiClient.decode(response) as Map<String, dynamic>;

      final sessions = (data['chats'] as List? ?? [])
          .whereType<Map>()
          .map((row) => ChatSession.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false);

      for (final session in sessions) {
        if (session.id == voiceChatId) {
          await _openChat(session);
          break;
        }
      }
    } catch (_) {
      // Las transcripciones permanecen guardadas en el servidor.
    }
  }

  void _openNotifications() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const NotificationScreen()));
  }

  Future<void> _toggleListening() async {
    if (_speechStartInProgress) return;

    // El botón cuadrado detiene la sesión sin reiniciarla.
    if (_isListening) {
      setState(() => _isListening = false);

      try {
        await _speech.stop();
      } catch (_) {}

      return;
    }

    _speechStartInProgress = true;

    try {
      if (!_speechAvailable) {
        await _initSpeech();
      }

      if (!mounted) return;

      if (!_speechAvailable) {
        _showSpeechMessage('Tenemos problemas para iniciar tu voz.');
        return;
      }

      _speechBaseText = _messageController.text.trimRight();
      _speechReceivedWords = false;

      setState(() => _isListening = true);

      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: _speechLocaleId,
          partialResults: true,
          listenFor: const Duration(minutes: 5),
          pauseFor: const Duration(seconds: 3),
        ),
        onResult: (result) {
          if (!mounted || !_isListening) return;

          final spoken = result.recognizedWords.trim();
          if (spoken.isNotEmpty) {
            _speechReceivedWords = true;
          }

          final merged = [
            if (_speechBaseText.isNotEmpty) _speechBaseText,
            if (spoken.isNotEmpty) spoken,
          ].join(_speechBaseText.isNotEmpty ? ' ' : '');

          if (spoken.isEmpty) return;

          setState(() {
            _messageController.text = merged;
            _messageController.selection = TextSelection.fromPosition(
              TextPosition(offset: merged.length),
            );
          });
        },
      );
    } catch (_) {
      if (mounted && _isListening) {
        setState(() => _isListening = false);
      }

      try {
        await _speech.stop();
      } catch (_) {}

      _showSpeechMessage('Tenemos problemas para iniciar tu voz.');
    } finally {
      _speechStartInProgress = false;
    }
  }

  Future<void> _attachFile() async {
    if (_isAttaching) return;

    final picked = await FilePicker.pickFile();

    if (picked == null || picked.path == null) return;

    setState(() => _isAttaching = true);

    try {
      const textExtensions = <String>{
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

      final extension = (picked.extension ?? '').toLowerCase();

      if (!textExtensions.contains(extension)) {
        throw Exception(
          'Por ahora la vista previa admite archivos de texto y código.',
        );
      }

      final file = File(picked.path!);
      final size = await file.length();

      if (size <= 0) {
        throw Exception('El archivo está vacío.');
      }

      if (size > 1024 * 1024) {
        throw Exception(
          'Por ahora cada archivo de texto debe pesar máximo 1 MB.',
        );
      }

      final content = await file.readAsString();

      if (content.length > 100000) {
        throw Exception('El contenido del archivo es demasiado largo.');
      }

      if (!mounted) return;

      setState(() {
        _pendingAttachments.add(
          PendingAttachment(
            name: picked.name,
            content: content,
            sizeBytes: size,
          ),
        );
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) {
        setState(() => _isAttaching = false);
      }
    }
  }

  void _cancelGeneration() {
    _generationToken?.cancel();
  }

  String _normalizeImageIntentText(String value) {
    return value
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _isGreetingOnly(String value) {
    final normalized = _normalizeImageIntentText(value);
    return RegExp(
      r'^(?:hola|holi|hey|hello|hi|buenos dias|buenas tardes|buenas noches|saludos|que tal|como estas|como vas)[.!?,\s]*$',
    ).hasMatch(normalized);
  }

  bool _isExplicitImageRequest(String value) {
    final normalized = _normalizeImageIntentText(value);
    if (normalized.isEmpty || _isGreetingOnly(normalized)) return false;

    final hasAction = RegExp(
      r'\b(?:genera(?:r|me)?|crea(?:r|me)?|haz(?:me)?|hacer|dibuja(?:r|me)?|ilustra(?:r|me)?|pinta(?:r|me)?|edita(?:r|me)?|convierte|transforma|disena|make|generate|create|draw|illustrate|paint|edit|turn)\b',
    ).hasMatch(normalized);
    final hasVisualTarget = RegExp(
      r'\b(?:imagen(?:es)?|foto(?:grafia|grafias|s)?|dibujo|ilustracion|retrato|paisaje|escena|logo|icono|avatar|wallpaper|fondo|portada|poster|cartel|banner|thumbnail|miniatura|pixel art|picture|image|photo|drawing|illustration|portrait|landscape|background|artwork|gato|perro|robot|personaje|ciudad|casa|arbol|flor)\b',
    ).hasMatch(normalized);
    final directImagePhrase = RegExp(
      r'\b(?:una imagen|un dibujo|una foto|una ilustracion|un retrato|a picture|an image|a photo|a drawing)\b',
    ).hasMatch(normalized);

    return (hasAction && hasVisualTarget) || directImagePhrase;
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final attachments = List<PendingAttachment>.from(_pendingAttachments);

    if (_editingMessageId != null) {
      if (_savingMessageEdit || _isSending) return;
      await _saveMessageEdit();
      return;
    }
    if ((text.isEmpty && attachments.isEmpty) || _isSending) return;

    if (_hasNoCredits) {
      _messageFocusNode.unfocus();
      setState(() {});
      return;
    }

    final useImageGeneration =
        !_isGreetingOnly(text) &&
        (_imageGenerationForNextMessage || _isExplicitImageRequest(text));
    final sourceImageUrl = _pendingImageEditSourceUrl;
    final useWebSearch = _webSearchForNextMessage && !useImageGeneration;
    final visibleText = text.isEmpty ? 'Revisa los archivos adjuntos.' : text;

    if (useImageGeneration && visibleText.length > 1800) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.isEnglish
                ? 'Image prompts must be 1800 characters or fewer.'
                : 'El prompt de imagen debe tener máximo 1800 caracteres.',
          ),
        ),
      );
      return;
    }

    final attachmentContext = attachments
        .map((file) => '--- ${file.name} ---\n${file.content}')
        .join('\n\n');

    var effectivePrompt = visibleText;

    if (attachmentContext.isNotEmpty) {
      effectivePrompt += '\n\nArchivos adjuntos:\n$attachmentContext';
    }

    if (effectivePrompt.length > 9900) {
      effectivePrompt =
          '${effectivePrompt.substring(0, 9900)}\n[Contenido truncado]';
    }

    final token = ApiCancelToken();
    final userMessageIndex = _messages.length;

    setState(() {
      _messages.add(
        ChatMessage(
          text: attachments.isEmpty
              ? visibleText
              : '$visibleText\n\n${attachments.length} archivo(s) adjunto(s)',
          fromUser: true,
        ),
      );

      _isSending = true;
      _generationToken = token;
      _messageController.clear();
      _pendingAttachments.clear();
      _animatedAssistantMessageId = null;
      _webSearchForNextMessage = false;
      _imageGenerationForNextMessage = false;
      _pendingImageEditSourceUrl = null;
      _currentActivities.clear();
      _activityExpanded = false;
      _isSearchingWebForCurrentRequest = useWebSearch;
    });

    _scrollToBottom();

    String? requestChatId = _activeChatId;
    var createdChat = false;
    var assistantIndex = -1;
    var responseText = '';
    List<Map<String, dynamic>> responseSources = const [];
    var streamCompleted = false;

    List<ChatPlace> responsePlaces = const [];
    try {
      if (requestChatId == null) {
        final createRes = await ApiClient.post('/chats', {
          'title': visibleText.length > 40
              ? '${visibleText.substring(0, 40)}...'
              : visibleText,
          'mode': _modeId,
        });

        final createData = ApiClient.decode(createRes) as Map<String, dynamic>;
        final chat = Map<String, dynamic>.from(createData['chat'] as Map);

        requestChatId = '${chat['id']}';
        createdChat = true;

        if (token.isCancelled ||
            !mounted ||
            !identical(_generationToken, token)) {
          if (responseText.isEmpty) {
            await _discardEmptyChat(requestChatId);
          }
          throw const ApiRequestCancelled();
        }

        setState(() {
          _activeChatId = requestChatId;
          _chatRevision++;
        });
      }

      final chatId = requestChatId;

      if (token.isCancelled ||
          !mounted ||
          !identical(_generationToken, token) ||
          _activeChatId != chatId) {
        throw const ApiRequestCancelled();
      }

      if (useImageGeneration) {
        final imageResponse = await ApiClient.postCancelable(
          '/ai/images/generate',
          {
            'prompt': visibleText,
            'chatId': chatId,
            if (sourceImageUrl != null && sourceImageUrl.isNotEmpty)
              'sourceImageUrl': sourceImageUrl,
          },
          token,
          timeout: const Duration(seconds: 110),
        );

        final imageData = Map<String, dynamic>.from(
          ApiClient.decode(imageResponse) as Map,
        );

        final generatedImageUrl = imageData['imageUrl']?.toString().trim();

        if (imageData['success'] != true ||
            generatedImageUrl == null ||
            generatedImageUrl.isEmpty) {
          throw const ApiException(
            502,
            'El servidor no devolvió una imagen válida. Inténtalo de nuevo.',
          );
        }

        if (token.isCancelled ||
            !mounted ||
            !identical(_generationToken, token) ||
            _activeChatId != chatId) {
          throw const ApiRequestCancelled();
        }

        final userMessageId = imageData['userMessageId']?.toString();
        final assistantMessageId = imageData['assistantMessageId']?.toString();

        responseText = AppErrorMessages.isEnglish
            ? 'Image generated successfully.'
            : 'Imagen generada correctamente.';

        streamCompleted = true;

        setState(() {
          if (userMessageIndex >= 0 && userMessageIndex < _messages.length) {
            final old = _messages[userMessageIndex];

            _messages[userMessageIndex] = ChatMessage(
              text: old.text,
              fromUser: true,
              id: userMessageId,
              chatId: chatId,
            );
          }

          _messages.add(
            ChatMessage(
              text: responseText,
              fromUser: false,
              id: assistantMessageId,
              chatId: chatId,
              imageUrl: generatedImageUrl,
              imagePrompt: visibleText,
            ),
          );

          _animatedAssistantMessageId = assistantMessageId;
          _chatRevision++;
        });

        _scrollToBottom();
        return;
      }

      assistantIndex = _messages.length;

      setState(() {
        _messages.add(ChatMessage(text: '', fromUser: false, chatId: chatId));
      });

      _scrollToBottom();

      await for (final event in ApiClient.postQueuedSse('/ai/chat/queue', {
        'prompt': effectivePrompt,
        'mode': _modeId,
        'chatId': chatId,
        'overthink': _overthink,
        'webSearch': useWebSearch,
      }, token)) {
        if (token.isCancelled) throw const ApiRequestCancelled();

        final eventName = event['event']?.toString() ?? 'message';
        final rawPayload = event['data'];

        final payload = rawPayload is Map
            ? Map<String, dynamic>.from(rawPayload)
            : <String, dynamic>{};

        final rawSources = payload['sources'];
        if (rawSources is List) {
          responseSources = rawSources
              .whereType<Map>()
              .map((source) => Map<String, dynamic>.from(source))
              .take(8)
              .toList(growable: false);
          if (mounted &&
              !token.isCancelled &&
              identical(_generationToken, token) &&
              _activeChatId == chatId) {
            setState(() {
              if (assistantIndex >= 0 && assistantIndex < _messages.length) {
                _messages[assistantIndex] = ChatMessage(
                  text: responseText,
                  fromUser: false,
                  chatId: chatId,
                  activities: List<Map<String, dynamic>>.from(
                    _currentActivities,
                  ),
                  sources: responseSources,
                );
              }
            });
          }
        }

        if (eventName == 'status') {
          final stage = payload['stage']?.toString() ?? '';
          if (mounted && stage == 'searching_web') {
            setState(() => _isSearchingWebForCurrentRequest = true);
          }
          continue;
        } else if (eventName == 'activity') {
          final kind = payload['kind']?.toString() ?? 'thinking';
          final title = payload['title']?.toString().trim() ?? '';
          final url = payload['url']?.toString().trim() ?? '';
          if (mounted) {
            setState(() {
              if (kind == 'search' &&
                  url.isEmpty &&
                  title.toLowerCase().contains('buscando')) {
                _isSearchingWebForCurrentRequest = true;
              } else if (title.isNotEmpty) {
                final duplicate = _currentActivities.indexWhere(
                  (item) =>
                      (url.isNotEmpty && item['url'] == url) ||
                      (url.isEmpty &&
                          item['url'] == null &&
                          item['title'] == title),
                );
                final item = <String, dynamic>{
                  'kind': kind,
                  'status': payload['status']?.toString() ?? '',
                  'title': title,
                  'url': url,
                  'icon': payload['icon']?.toString() ?? '',
                };
                if (duplicate >= 0) {
                  _currentActivities[duplicate] = item;
                } else if (_currentActivities.length < 20) {
                  _currentActivities.add(item);
                }
              }
            });
          }
          continue;
        } else if (eventName == 'token') {
          final delta = payload['delta']?.toString() ?? '';
          if (delta.isEmpty) continue;

          _isSearchingWebForCurrentRequest = false;
          responseText += delta;

          if (mounted &&
              !token.isCancelled &&
              identical(_generationToken, token) &&
              _activeChatId == chatId) {
            setState(() {
              if (assistantIndex >= 0 && assistantIndex < _messages.length) {
                _messages[assistantIndex] = ChatMessage(
                  text: responseText,
                  fromUser: false,
                  chatId: chatId,
                  activities: List<Map<String, dynamic>>.from(
                    _currentActivities,
                  ),
                  sources: responseSources,
                );
              }
            });

            _scrollToBottom();
          }
        } else if (eventName == 'done') {
          streamCompleted = true;

          final completeText = payload['response']?.toString();
          if (completeText != null && completeText.isNotEmpty) {
            responseText = completeText;
          }
          // 67
          final rawPlaces = payload['places'];

          if (rawPlaces is List) {
            responsePlaces = rawPlaces
                .whereType<Map>()
                .map(
                  (item) => ChatPlace.fromJson(Map<String, dynamic>.from(item)),
                )
                .where((place) => place.name.trim().isNotEmpty)
                .take(3)
                .toList(growable: false);
          }
          final userId = payload['userMessageId']?.toString();
          final assistantId = payload['assistantMessageId']?.toString();

          if (mounted &&
              !token.isCancelled &&
              identical(_generationToken, token) &&
              _activeChatId == chatId) {
            setState(() {
              if (userMessageIndex >= 0 &&
                  userMessageIndex < _messages.length) {
                final old = _messages[userMessageIndex];

                _messages[userMessageIndex] = ChatMessage(
                  text: old.text,
                  fromUser: true,
                  id: userId,
                  chatId: chatId,
                );
              }

              if (assistantIndex >= 0 && assistantIndex < _messages.length) {
                _messages[assistantIndex] = ChatMessage(
                  text: responseText,
                  fromUser: false,
                  id: assistantId,
                  chatId: chatId,
                  memorySaved: payload['memorySaved'] == true,
                  memoryId: payload['memoryId']?.toString(),
                  memoryTitle: payload['memoryTitle']?.toString(),
                  memoryContent: payload['memoryContent']?.toString(),
                  activities: List<Map<String, dynamic>>.from(
                    _currentActivities,
                  ),
                  places: responsePlaces,
                  sources: responseSources,
                );
              }

              _animatedAssistantMessageId = assistantId;

              if (payload['chatTitle']?.toString().trim().isNotEmpty == true) {
                _chatRevision++;
              }
            });
          }
        } else if (eventName == 'error') {
          throw ApiException(
            503,
            ApiClient.friendlyMessage(
              503,
              payload['error']?.toString(),
              code: payload['code']?.toString(),
            ),
          );
        }
      }

      if (!streamCompleted) {
        throw const ApiException(
          502,
          'La respuesta se interrumpió antes de terminar. Inténtalo de nuevo.',
        );
      }

      if (responseText.trim().isEmpty) {
        throw const ApiException(
          502,
          'La IA devolvió una respuesta vacía. Inténtalo de nuevo.',
        );
      }
    } on ApiRequestCancelled {
      if (createdChat &&
          requestChatId != null &&
          !streamCompleted &&
          _activeChatId != requestChatId) {
        await _discardEmptyChat(requestChatId);
      }

      if (mounted &&
          _activeChatId == requestChatId &&
          assistantIndex >= 0 &&
          assistantIndex < _messages.length &&
          _messages[assistantIndex].text.isEmpty) {
        setState(() => _messages.removeAt(assistantIndex));
      }
    } on ApiException catch (e) {
      // El backend puede rechazar tanto el chat como la generación de imágenes.
      if (e.statusCode == 402) {
        if (mounted) {
          setState(() => _creditsBalance = 0);
        }
        await _loadCredits();
      }

      if (createdChat &&
          requestChatId != null &&
          !streamCompleted &&
          _activeChatId != requestChatId) {
        await _discardEmptyChat(requestChatId);
      }

      if (!mounted || token.isCancelled || _activeChatId != requestChatId) {
        return;
      }

      if (responseText.trim().isNotEmpty) {
        final failure = ChatMessage(
          text: '$responseText\n\n${AppErrorMessages.streamInterrupted}',
          fromUser: false,
          chatId: requestChatId,
        );
        setState(() {
          if (assistantIndex >= 0 && assistantIndex < _messages.length) {
            _messages[assistantIndex] = failure;
          } else {
            _messages.add(failure);
          }
        });
      } else {
        if (assistantIndex >= 0 && assistantIndex < _messages.length) {
          setState(() => _messages.removeAt(assistantIndex));
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${e.message}\nNo se descontaron créditos porque la IA no completó la respuesta.',
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (_) {
      if (createdChat &&
          requestChatId != null &&
          !streamCompleted &&
          _activeChatId != requestChatId) {
        await _discardEmptyChat(requestChatId);
      }

      if (!mounted || token.isCancelled || _activeChatId != requestChatId) {
        return;
      }

      if (responseText.trim().isNotEmpty) {
        final failure = ChatMessage(
          text: '$responseText\n\n${AppErrorMessages.streamInterrupted}',
          fromUser: false,
          chatId: requestChatId,
        );
        setState(() {
          if (assistantIndex >= 0 && assistantIndex < _messages.length) {
            _messages[assistantIndex] = failure;
          } else {
            _messages.add(failure);
          }
        });
      } else {
        if (assistantIndex >= 0 && assistantIndex < _messages.length) {
          setState(() => _messages.removeAt(assistantIndex));
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppErrorMessages.aiUnavailable}\nNo se descontaron créditos porque la IA no completó la respuesta.',
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted && identical(_generationToken, token)) {
        setState(() {
          _isSending = false;
          _generationToken = null;
        });
      }

      _scrollToBottom();
      _loadCredits();
    }
  }

  Future<void> _discardEmptyChat(String chatId) async {
    try {
      await ApiClient.delete('/chats/${Uri.encodeComponent(chatId)}');
    } catch (_) {
      // La limpieza no debe ocultar el error original.
    }
  }

  void _copyMessage(ChatMessage message) {
    Clipboard.setData(ClipboardData(text: message.text));

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Mensaje copiado')));
  }

  void _editMessage(ChatMessage message) {
    final messageId = message.id;
    if (!message.fromUser || messageId == null || messageId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este mensaje todavía no se puede editar.'),
        ),
      );
      return;
    }
    setState(() {
      _editingMessageId = messageId;
      _messageController.value = TextEditingValue(
        text: message.text,
        selection: TextSelection.collapsed(offset: message.text.length),
      );
    });
    _messageFocusNode.requestFocus();
  }

  Future<void> _saveMessageEdit() async {
    final messageId = _editingMessageId;
    final content = _messageController.text.trim();
    if (messageId == null || _savingMessageEdit) return;
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El mensaje no puede quedar vacío.')),
      );
      return;
    }
    setState(() => _savingMessageEdit = true);
    try {
      final response = await ApiClient.post(
        '/messages/${Uri.encodeComponent(messageId)}/edit',
        {'content': content},
      );
      final result = ApiClient.decode(response) as Map<String, dynamic>;
      if (result['success'] != true) {
        throw StateError('El servidor no confirmó la edición.');
      }
      if (!mounted) return;
      setState(() {
        final index = _messages.indexWhere((item) => item.id == messageId);
        if (index >= 0) {
          final old = _messages[index];
          _messages[index] = ChatMessage(
            text: content,
            fromUser: true,
            id: old.id,
            chatId: old.chatId,
          );
        }
        _editingMessageId = null;
        _messageController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mensaje editado. No se generó otra respuesta.'),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo editar el mensaje: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingMessageEdit = false);
    }
  }

  Future<void> _openGeneratedImage(ChatMessage message) async {
    final url = message.imageUrl;
    if (url == null || url.isEmpty) return;
    final editRequest = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute<Map<String, String>>(
        builder: (_) => ImageViewerScreen(
          imageUrl: url,
          originalPrompt: message.imagePrompt ?? '',
          messageId: message.id,
          chatId: message.chatId ?? _activeChatId,
        ),
      ),
    );
    final prompt = editRequest?['prompt'];
    final sourceImageUrl = editRequest?['sourceImageUrl'];
    if (!mounted || prompt == null || prompt.trim().isEmpty) return;
    setState(() {
      _messageController.text = prompt;
      _messageController.selection = TextSelection.fromPosition(
        TextPosition(offset: prompt.length),
      );
      _pendingImageEditSourceUrl = sourceImageUrl;
      _imageGenerationForNextMessage = true;
      _webSearchForNextMessage = false;
      _overthink = false;
    });
    _messageFocusNode.requestFocus();
  }

  Future<void> _sendFeedback(ChatMessage message, String kind) async {
    final messageId = message.id;

    if (messageId == null || messageId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar tu opinion, intenta de nuevo.'),
        ),
      );
      return;
    }

    String? note;
    TextEditingController? noteController;

    if (kind == 'negative') {
      noteController = TextEditingController();

      note = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('¿Qué pasó con esta respuesta?'),
          content: TextField(
            controller: noteController,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'Cuéntanos qué estuvo mal o qué te faltó...',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, noteController!.text.trim());
              },
              child: const Text('Enviar opinión'),
            ),
          ],
        ),
      );

      noteController.dispose();

      if (note == null) return;
    }

    try {
      await ApiClient.post('/feedback', {
        'messageId': messageId,
        'kind': kind,
        if (note != null && note.isNotEmpty) 'note': note,
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gracias. Tu opinión fue guardada.')),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No pudimos guardar tu opinión. Inténtalo de nuevo.'),
        ),
      );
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
    final auth = ref.watch(authControllerProvider);
    final palette = ref.watch(appPaletteProvider);
    final isPhonePlatform =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final isMobile = isPhonePlatform || MediaQuery.sizeOf(context).width < 520;
    final english = AppErrorMessages.isEnglish;
    final email = auth is AuthAuthenticated ? auth.email : '';
    final mobilePromptStarters = _mobileVisiblePromptStarters;

    Widget mobilePromptRow(List<_PromptStarter> starters) {
      return SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: starters.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final starter = starters[index];
            return ActionChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(
                starter.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () => _selectPromptStarter(starter),
              backgroundColor: palette.surface,
              side: BorderSide(color: palette.border),
              labelStyle: TextStyle(
                color: palette.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5),
            );
          },
        ),
      );
    }

    final availableModes =
        ref.watch(aiModesControllerProvider).value ?? const <AiModeConfig>[];
    final appDrawer = AppDrawer(
      email: email,
      avatarUrl: _profile?.avatarUrl,
      chatRevision: _chatRevision,
      modeId: _modeId,
      availableModes: availableModes,
      onSelectMode: _toggleMode,
      onSelectChat: _openChat,
      onSearchChats: _openSearch,
      onNewChat: _startNewChat,
      onChatDeleted: _onChatDeleted,
      desktopSidebar: !isMobile,
    );

    ref.listen(aiModesControllerProvider, (previous, next) {
      final list = next.value;

      if (list != null &&
          list.isNotEmpty &&
          !list.any((mode) => mode.id == _modeId)) {
        setState(() => _modeId = list.first.id);
      }
    });

    final Widget composerBar = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? 640 : 1080),
        child: _BottomInputBar(
          controller: _messageController,
          connectorSuggestions: _mentionConnectors,
          showConnectorSuggestions: _showMentionSuggestions,
          loadingConnectorSuggestions: _loadingMentionConnectors,
          connectorQuery: _mentionQuery,
          connectorLoadError: _mentionLoadError,
          onConnectorSelected: _selectMentionConnector,
          onManageConnectors: _openConnectorsFromMention,
          focusNode: _messageFocusNode,
          modeId: _modeId,
          availableModes: availableModes,
          isSending: _isSending,
          isListening: _isListening,
          isAttaching: _isAttaching,
          overthink: _overthink,
          pendingAttachments: _pendingAttachments,
          hintText: isMobile
              ? (english
                    ? 'How can I help you today?'
                    : '¿Cómo puedo ayudarte hoy?')
              : _composerHint,
          webSearchEnabled: _webSearchForNextMessage,
          imageGenerationEnabled: _imageGenerationForNextMessage,
          showPromptStarters:
              !isMobile && !_isLoadingHistory && _messages.isEmpty,
          promptStarters: _promptStarters,
          onRemoveAttachment: (file) {
            setState(() {
              _pendingAttachments.remove(file);
            });
          },
          onToggleOverthink: () {
            setState(() {
              final enable = !_overthink;
              _overthink = enable;

              if (enable) {
                _webSearchForNextMessage = false;
                _imageGenerationForNextMessage = false;
              }
            });
          },
          toolsExpanded: _toolsExpanded,
          onToggleTools: () {
            setState(() {
              _toolsExpanded = !_toolsExpanded;
            });
          },
          onToggleWebSearch: () {
            setState(() {
              final enable = !_webSearchForNextMessage;
              _webSearchForNextMessage = enable;

              if (enable) {
                _imageGenerationForNextMessage = false;
                _overthink = false;
              }
            });
          },
          onToggleImageGeneration: () {
            setState(() {
              final enable = !_imageGenerationForNextMessage;
              _imageGenerationForNextMessage = enable;

              if (enable) {
                _webSearchForNextMessage = false;
                _overthink = false;
              }
            });
          },
          onPromptSelected: _selectPromptStarter,
          onCancel: _cancelGeneration,
          onModeChange: _toggleMode,
          onSend: _sendMessage,
          onMicTap: _toggleListening,
          onVoiceTap: _openNumiVoice,
          voiceAvailable:
              !kIsWeb &&
              (Platform.isAndroid ||
                  Platform.isIOS ||
                  Platform.isLinux ||
                  Platform.isWindows),
          onAttachTap: _attachFile,
          onOpenMentionPicker: _openMentionPicker,
        ),
      ),
    );

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: palette.background,
      drawer: appDrawer,
      body: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  _TopBar(
                    onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
                    onSearchTap: _openSearch,
                    onGhostTap: _openGhostChat,
                    onWorkTap: () => _toggleMode('coder'),
                    onNewChatTap: _startNewChat,
                    onNotificationsTap: _openNotifications,
                  ),
                  Expanded(
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _trackMobileGestureDown,
                      onPointerUp: _trackMobileGestureUp,
                      onPointerCancel: _cancelMobileGesture,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: _isLoadingHistory
                                ? Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: palette.accent,
                                      ),
                                    ),
                                  )
                                : _messages.isEmpty
                                ? const SizedBox.shrink()
                                : ListView.builder(
                                    controller: _scrollController,
                                    padding: const EdgeInsets.fromLTRB(
                                      0,
                                      8,
                                      0,
                                      18,
                                    ),
                                    itemCount:
                                        _messages.length + (_isSending ? 1 : 0),
                                    itemBuilder: (context, index) {
                                      if (_isSending &&
                                          index == _messages.length) {
                                        return _ThinkingMessage(
                                          activities: _currentActivities,
                                          expanded: _activityExpanded,
                                          isSearching:
                                              _isSearchingWebForCurrentRequest,
                                          onToggle: () => setState(
                                            () => _activityExpanded =
                                                !_activityExpanded,
                                          ),
                                        );
                                      }

                                      final message = _messages[index];
                                      final coderPrompt = message.fromUser
                                          ? null
                                          : _coderHandoffPromptForResponse(
                                              index,
                                            );
                                      return _MessageBubble(
                                        message: message,
                                        coderHandoffPrompt: coderPrompt,
                                        onOpenCoder: (prompt) =>
                                            _toggleMode('coder', prompt),
                                        showActivityDisclosure: !_isSending,
                                        animateCharacters:
                                            !message.fromUser &&
                                            (message.id == null ||
                                                message.id ==
                                                    _animatedAssistantMessageId),
                                        onCopy: _copyMessage,
                                        onEdit: _editMessage,
                                        onFeedback: _sendFeedback,
                                        onOpenImage: _openGeneratedImage,
                                      );
                                    },
                                  ),
                          ),

                          if (!isMobile &&
                              !_hasNoCredits &&
                              !_isLoadingHistory &&
                              _messages.isEmpty)
                            Positioned.fill(
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 760,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        isMobile
                                            ? (english
                                                  ? 'What’s on your mind?'
                                                  : '¿Qué tienes en mente?')
                                            : (english
                                                  ? 'Ready when you are.'
                                                  : 'Listo cuando quieras.'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: isMobile ? 25 : 26,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -0.6,
                                        ),
                                      ),
                                      if (isMobile) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                          english
                                              ? 'Ask a question, explore an idea, or start something new.'
                                              : 'Pregunta, explora una idea o empieza algo nuevo.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 20),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                english
                                                    ? 'TRY A SUGGESTION'
                                                    : 'PRUEBA UNA IDEA',
                                                style: TextStyle(
                                                  color: palette.textSecondary,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.8,
                                                ),
                                              ),
                                            ),
                                            TextButton.icon(
                                              onPressed:
                                                  _showMoreMobilePromptStarters,
                                              icon: const Icon(
                                                LucideIcons.refreshCw,
                                                size: 14,
                                              ),
                                              label: Text(
                                                english
                                                    ? 'Show more'
                                                    : 'Mostrar más',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              style: TextButton.styleFrom(
                                                foregroundColor:
                                                    palette.textSecondary,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                    ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        SizedBox(
                                          height: 82,
                                          child: ClipRect(
                                            child: AnimatedSwitcher(
                                              duration: const Duration(
                                                milliseconds: 260,
                                              ),
                                              switchInCurve:
                                                  Curves.easeOutCubic,
                                              switchOutCurve:
                                                  Curves.easeInCubic,
                                              transitionBuilder: (
                                                child,
                                                animation,
                                              ) {
                                                final outgoing =
                                                    animation.status ==
                                                    AnimationStatus.reverse;
                                                final position = Tween<Offset>(
                                                  begin: outgoing
                                                      ? Offset.zero
                                                      : const Offset(0.10, 0),
                                                  end: outgoing
                                                      ? const Offset(-0.10, 0)
                                                      : Offset.zero,
                                                ).animate(
                                                  CurvedAnimation(
                                                    parent: animation,
                                                    curve: Curves.easeInOutCubic,
                                                  ),
                                                );
                                                return FadeTransition(
                                                  opacity: animation,
                                                  child: SlideTransition(
                                                    position: position,
                                                    child: child,
                                                  ),
                                                );
                                              },
                                              child: Column(
                                                key: ValueKey(
                                                  _mobilePromptStarterIndices
                                                      .join(','),
                                                ),
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  mobilePromptRow(
                                                    mobilePromptStarters
                                                        .take(3)
                                                        .toList(),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  mobilePromptRow(
                                                    mobilePromptStarters
                                                        .skip(3)
                                                        .take(3)
                                                        .toList(),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ] else ...[
                                        const SizedBox(height: 12),
                                        composerBar,
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_hasNoCredits)
                    NoCreditsWidged(
                      resetAt: _creditsResetAt,
                      onViewPlans: _openPlans,
                    )
                  else if (_messages.isNotEmpty ||
                      _isLoadingHistory ||
                      isMobile)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isMobile ? 20 : 10,
                        8,
                        isMobile ? 20 : 10,
                        isMobile ? 8 : 0,
                      ),
                      child: composerBar,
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

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.onMenuTap,
    required this.onSearchTap,
    required this.onGhostTap,
    required this.onWorkTap,
    required this.onNewChatTap,
    required this.onNotificationsTap,
  });

  final VoidCallback onMenuTap;

  final VoidCallback onSearchTap;
  final VoidCallback onGhostTap;
  final VoidCallback onWorkTap;
  final VoidCallback onNewChatTap;
  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appPaletteProvider);
    final phonePlatform =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final desktop = !phonePlatform && MediaQuery.sizeOf(context).width >= 1100;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Row(
        children: [
          if (desktop) ...[
            IconButton(
              tooltip: 'Menú',
              onPressed: onMenuTap,
              icon: Icon(LucideIcons.menu, color: palette.textPrimary),
            ),
            IconButton(
              tooltip: context.l10n.searchChats,
              onPressed: onSearchTap,
              icon: Icon(LucideIcons.search, color: palette.textSecondary),
            ),
            const Spacer(),
            Container(
              height: 38,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 112,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: Text(
                      'Chat',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 112,
                    child: TextButton(
                      onPressed: onWorkTap,
                      child: Text(
                        'Coder',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
          ] else ...[
            IconButton(
              tooltip: 'Abrir menú',
              onPressed: onMenuTap,
              icon: Icon(LucideIcons.panelLeft, color: palette.textPrimary),
            ),
            const SizedBox(width: 4),
            const Spacer(),
            Text(
              'Numination',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Modo privado',
              visualDensity: VisualDensity.compact,
              onPressed: onGhostTap,
              icon: Icon(
                LucideIcons.hatGlasses,
                color: palette.textSecondary,
                size: 21,
              ),
            ),
          ],
          if (desktop)
            IconButton(
              tooltip: 'Modo privado',
              onPressed: onGhostTap,
              icon: Icon(
                LucideIcons.hatGlasses,
                color: palette.textSecondary,
                size: 19,
              ),
            ),
        ],
      ),
    );
  }
}

class _MemorySavedWidget extends StatelessWidget {
  const _MemorySavedWidget({required this.title, this.content});

  final String? title;
  final String? content;

  @override
  Widget build(BuildContext context) {
    final displayTitle = title?.trim().isNotEmpty == true
        ? title!.trim()
        : 'Memoria guardada';
    final scheme = Theme.of(context).colorScheme;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - value)),
          child: Transform.scale(scale: 0.98 + (value * 0.02), child: child),
        ),
      ),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.18)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(LucideIcons.savePen, size: 17, color: scheme.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Memoria guardada',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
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

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({
    required this.message,
    this.coderHandoffPrompt,
    required this.onOpenCoder,
    this.animateCharacters = false,
    this.showActivityDisclosure = true,
    required this.onCopy,
    required this.onEdit,
    required this.onFeedback,
    required this.onOpenImage,
  });

  final ChatMessage message;
  final String? coderHandoffPrompt;
  final ValueChanged<String> onOpenCoder;
  final bool animateCharacters;
  final bool showActivityDisclosure;
  final ValueChanged<ChatMessage> onCopy;
  final ValueChanged<ChatMessage> onEdit;
  final void Function(ChatMessage, String) onFeedback;
  final ValueChanged<ChatMessage> onOpenImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appPaletteProvider);
    final isUser = message.fromUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.symmetric(vertical: 5, horizontal: isUser ? 0 : 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * (isUser ? 0.88 : 0.94),
        ),
        child: Column(
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!isUser &&
                showActivityDisclosure &&
                message.activities.isNotEmpty)
              _ActivityDisclosure(activities: message.activities),
            if (!isUser && message.memorySaved)
              _MemorySavedWidget(
                title: message.memoryTitle,
                content: message.memoryContent,
              ),
            if (message.imageUrl?.isNotEmpty == true) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  color: palette.surface,
                  child: GestureDetector(
                    onTap: () => onOpenImage(message),
                    child: Hero(
                      tag: 'numi-image-${message.id ?? message.imageUrl}',
                      child: Image.network(
                        message.imageUrl!,
                        width: MediaQuery.of(context).size.width * 0.82,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return SizedBox(
                            height: 220,
                            child: ColoredBox(
                              color: palette.surfaceAlt,
                              child: Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: palette.accent,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: MediaQuery.of(context).size.width * 0.82,
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            AppErrorMessages.isEnglish
                                ? 'This image could not be loaded. Try generating it again.'
                                : 'No pudimos cargar esta imagen. Intenta generarla de nuevo.',
                            style: TextStyle(color: palette.textSecondary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (message.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: AiResponse(text: message.text, palette: palette),
                ),
            ] else if (isUser)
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
                        color: palette.accent,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(19),
                          topRight: Radius.circular(19),
                          bottomLeft: Radius.circular(19),
                          bottomRight: Radius.circular(5),
                        ),
                      ),
                      child: SelectableText(
                        message.text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: AiResponse(
                  text: message.text,
                  palette: palette,
                  animateCharacters: animateCharacters,
                ),
              ),
            if (!isUser && coderHandoffPrompt != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 560),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    border: Border.all(color: palette.border),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.035),
                        blurRadius: 18,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              LucideIcons.code2,
                              color: palette.accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Continuar en Numination Coder',
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Workspace de desarrollo con archivos, editor, Diff y terminal.',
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
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: () => onOpenCoder(coderHandoffPrompt!),
                          icon: const Icon(LucideIcons.arrowUpRight, size: 16),
                          label: const Text('Abrir en Coder'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (!isUser && message.places.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...message.places.map((place) => _PlacePreviewCard(place: place)),
            ],
            if (!isUser && message.sources.isNotEmpty) ...[
              const SizedBox(height: 8),
              ChatSources(sources: message.sources, palette: palette),
            ],
            if ((isUser && message.text.trim().isNotEmpty) ||
                (!isUser &&
                    (message.text.trim().isNotEmpty ||
                        (message.imageUrl?.isNotEmpty ?? false))))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isUser)
                    IconButton(
                      tooltip: 'Editar mensaje',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onEdit(message),
                      icon: const Icon(LucideIcons.pencil, size: 17),
                    ),
                  IconButton(
                    tooltip: 'Copiar mensaje',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onCopy(message),
                    icon: const Icon(LucideIcons.copy, size: 17),
                  ),
                  if (!isUser &&
                      message.id != null &&
                      message.id!.isNotEmpty) ...[
                    IconButton(
                      tooltip: 'Me gustó esta respuesta',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onFeedback(message, 'positive'),
                      icon: const Icon(LucideIcons.thumbsUp, size: 17),
                    ),
                    IconButton(
                      tooltip: 'No me ayudó',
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

class _PlacePreviewCard extends StatelessWidget {
  const _PlacePreviewCard({required this.place});

  final ChatPlace place;

  Future<void> _openMaps() async {
    final name = place.name.trim();
    final address = place.address.trim();

    final originalUri = Uri.tryParse(place.googleMapsUri);

    final isGoogleMapsUrl =
        originalUri != null &&
        originalUri.scheme == 'https' &&
        (originalUri.host == 'google.com' ||
            originalUri.host.endsWith('.google.com') ||
            originalUri.host == 'maps.app.goo.gl' ||
            originalUri.host == 'goo.gl');

    final uri = isGoogleMapsUrl
        ? originalUri
        : Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': '$name, $address',
          });

    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _mapPlaceholder(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(LucideIcons.map, size: 32, color: colors.onSurfaceVariant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final imageUri = Uri.tryParse(place.mapImageUrl);

    final hasMapImage = imageUri != null && imageUri.scheme == 'https';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 5, bottom: 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _openMaps,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 116,
                    height: 94,
                    child: hasMapImage
                        ? Image.network(
                            place.mapImageUrl,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) {
                                return child;
                              }

                              return _mapPlaceholder(context);
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return _mapPlaceholder(context);
                            },
                          )
                        : _mapPlaceholder(context),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        place.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      if (place.address.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          place.address,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                      ],

                      const SizedBox(height: 9),

                      Row(
                        children: [
                          Icon(
                            LucideIcons.mapPin,
                            size: 14,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Abrir ubicación',
                            style: TextStyle(
                              color: colors.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                Icon(
                  LucideIcons.externalLink,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomInputBar extends ConsumerWidget {
  const _BottomInputBar({
    required this.controller,
    required this.connectorSuggestions,
    required this.showConnectorSuggestions,
    required this.loadingConnectorSuggestions,
    required this.connectorQuery,
    required this.connectorLoadError,
    required this.onConnectorSelected,
    required this.onManageConnectors,
    required this.focusNode,
    required this.modeId,
    required this.availableModes,
    required this.isSending,
    required this.isListening,
    required this.isAttaching,
    required this.overthink,
    required this.pendingAttachments,
    required this.hintText,
    required this.webSearchEnabled,
    required this.imageGenerationEnabled,
    required this.toolsExpanded,
    required this.onToggleTools,
    required this.showPromptStarters,
    required this.promptStarters,
    required this.onRemoveAttachment,
    required this.onToggleOverthink,
    required this.onToggleWebSearch,
    required this.onToggleImageGeneration,
    required this.onPromptSelected,
    required this.onCancel,
    required this.onModeChange,
    required this.onSend,
    required this.onMicTap,
    required this.onVoiceTap,
    required this.voiceAvailable,
    required this.onAttachTap,
    required this.onOpenMentionPicker,
  });

  final TextEditingController controller;
  final List<Map<String, dynamic>> connectorSuggestions;
  final bool showConnectorSuggestions;
  final bool loadingConnectorSuggestions;
  final String connectorQuery;
  final String? connectorLoadError;
  final ValueChanged<String> onConnectorSelected;
  final VoidCallback onManageConnectors;
  final FocusNode focusNode;
  final String modeId;
  final List<AiModeConfig> availableModes;
  final bool isSending;
  final bool isListening;
  final bool isAttaching;
  final bool overthink;
  final List<PendingAttachment> pendingAttachments;
  final String hintText;
  final bool webSearchEnabled;
  final bool imageGenerationEnabled;
  final bool toolsExpanded;
  final bool showPromptStarters;
  final List<_PromptStarter> promptStarters;
  final ValueChanged<PendingAttachment> onRemoveAttachment;
  final VoidCallback onToggleOverthink;
  final VoidCallback onToggleWebSearch;
  final VoidCallback onToggleImageGeneration;
  final ValueChanged<_PromptStarter> onPromptSelected;
  final VoidCallback onToggleTools;
  final VoidCallback onCancel;
  final ValueChanged<String> onModeChange;
  final VoidCallback onSend;
  final VoidCallback onMicTap;
  final VoidCallback onVoiceTap;
  final bool voiceAvailable;
  final VoidCallback onAttachTap;
  final VoidCallback onOpenMentionPicker;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appPaletteProvider);
    final english = AppErrorMessages.isEnglish;
    final hasActiveTool =
        webSearchEnabled || imageGenerationEnabled || overthink;

    final IconData? selectedToolIcon = webSearchEnabled
        ? LucideIcons.globe
        : imageGenerationEnabled
        ? LucideIcons.image
        : overthink
        ? LucideIcons.brain
        : null;

    final String? selectedToolName = webSearchEnabled
        ? (english ? 'Search the web' : 'Buscar en la web')
        : imageGenerationEnabled
        ? (english ? 'Generate images' : 'Generar imágenes')
        : overthink
        ? (english ? 'Deep analysis' : 'Análisis profundo')
        : null;

    final toolHeading = english ? 'TOOLS' : 'HERRAMIENTAS';

    Widget toolButton({
      required IconData icon,
      required String label,
      required VoidCallback onPressed,
      bool selected = false,
    }) {
      final foreground = selected ? palette.accent : palette.textSecondary;

      final background = selected
          ? palette.accent.withValues(alpha: 0.12)
          : palette.surfaceAlt;

      final borderColor = selected
          ? palette.accent.withValues(alpha: 0.28)
          : Colors.transparent;

      return Tooltip(
        message: label,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: onPressed,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: borderColor,
                    width: selected ? 1.2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: foreground),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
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

    void closeTools() {
      if (toolsExpanded) onToggleTools();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showConnectorSuggestions)
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 0, 5, 8),
              child: Material(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: palette.textSecondary.withValues(alpha: 0.18),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Builder(
                    builder: (context) {
                      final filtered = connectorSuggestions
                          .where((row) {
                            final id =
                                row['id']?.toString().toLowerCase() ?? '';
                            final label =
                                row['label']?.toString().toLowerCase() ?? id;
                            final aliasMatches =
                                id == 'supabase' && connectorQuery == 'supabse';
                            return connectorQuery.isEmpty ||
                                id.contains(connectorQuery) ||
                                label.contains(connectorQuery) ||
                                aliasMatches;
                          })
                          .take(4)
                          .toList();

                      if (loadingConnectorSuggestions) {
                        return const Padding(
                          padding: EdgeInsets.all(18),
                          child: Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: NumiLoadingAnimation(size: 18),
                            ),
                          ),
                        );
                      }

                      if (connectorLoadError != null &&
                          connectorSuggestions.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                connectorLoadError!,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: onManageConnectors,
                                  child: const Text('Administrar conectores'),
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      if (connectorSuggestions.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'No tienes conectores vinculados',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Conecta una cuenta para usarla desde el chat.',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: onManageConnectors,
                                  child: const Text('Ver conectores'),
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      if (filtered.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            'No hay conectores que coincidan con @$connectorQuery',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        );
                      }

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < filtered.length; i++) ...[
                            ListTile(
                              dense: true,
                              leading: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: palette.accent.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  LucideIcons.link2,
                                  size: 17,
                                  color: palette.accent,
                                ),
                              ),
                              title: Text(
                                '@${filtered[i]['id']?.toString() ?? ''}',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                filtered[i]['connected'] != true
                                    ? 'No conectado · toca para ver opciones'
                                    : (filtered[i]['accountEmail']
                                              ?.toString()
                                              .trim()
                                              .isNotEmpty ??
                                          false)
                                    ? filtered[i]['accountEmail'].toString()
                                    : (filtered[i]['label']?.toString() ?? ''),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                              onTap: () => onConnectorSelected(
                                filtered[i]['id'].toString(),
                              ),
                            ),
                            if (i < filtered.length - 1)
                              Divider(
                                height: 1,
                                indent: 54,
                                color: palette.textSecondary.withValues(
                                  alpha: 0.10,
                                ),
                              ),
                          ],
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 7, 12, 9),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Los datos consultados se enviarán a Numi para responder.',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          if (showPromptStarters)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: promptStarters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 7),
                  itemBuilder: (context, index) {
                    final starter = promptStarters[index];
                    return ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(starter.icon, size: 15),
                      label: Text(starter.label),
                      onPressed: () => onPromptSelected(starter),
                      backgroundColor: palette.surfaceAlt,
                      side: BorderSide(color: palette.border),
                      labelStyle: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    );
                  },
                ),
              ),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pendingAttachments.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(5, 6, 5, 8),
                    child: Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: pendingAttachments.map((file) {
                        return InputChip(
                          avatar: const Icon(LucideIcons.fileText, size: 16),
                          label: Text(
                            file.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: () => onRemoveAttachment(file),
                        );
                      }).toList(),
                    ),
                  ),
                if (toolsExpanded || hasActiveTool)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(7, 5, 5, 8),
                    child: Row(
                      children: [
                        if (toolsExpanded)
                          Text(
                            toolHeading,
                            style: TextStyle(
                              color: palette.accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          )
                        else if (selectedToolIcon != null)
                          Tooltip(
                            message: selectedToolName ?? toolHeading,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: palette.accent.withValues(alpha: 0.13),
                                border: Border.all(
                                  color: palette.accent.withValues(alpha: 0.65),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.accent.withValues(
                                      alpha: 0.12,
                                    ),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Icon(
                                selectedToolIcon,
                                size: 17,
                                color: palette.accent,
                              ),
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            height: 1,
                            color: palette.textSecondary.withValues(
                              alpha: 0.22,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: toolsExpanded
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Wrap(
                                spacing: 7,
                                runSpacing: 0,
                                children: [
                                  toolButton(
                                    icon: LucideIcons.globe,
                                    label: english
                                        ? 'Search the web'
                                        : 'Buscar en la web',
                                    selected: webSearchEnabled,
                                    onPressed: () {
                                      onToggleWebSearch();
                                      closeTools();
                                    },
                                  ),
                                  toolButton(
                                    icon: LucideIcons.image,
                                    label: english
                                        ? 'Generate images'
                                        : 'Generar imágenes',
                                    selected: imageGenerationEnabled,
                                    onPressed: () {
                                      onToggleImageGeneration();
                                      closeTools();
                                    },
                                  ),
                                  toolButton(
                                    icon: LucideIcons.paperclip,
                                    label: english
                                        ? 'Attach files'
                                        : 'Añadir archivos',
                                    onPressed: () {
                                      closeTools();
                                      onAttachTap();
                                    },
                                  ),
                                  toolButton(
                                    icon: LucideIcons.link2,
                                    label: english
                                        ? 'Connectors'
                                        : 'Conectores',
                                    onPressed: () {
                                      closeTools();
                                      onOpenMentionPicker();
                                    },
                                  ),
                                  toolButton(
                                    icon: LucideIcons.brain,
                                    label: english
                                        ? 'Deep analysis'
                                        : 'Análisis profundo',
                                    selected: overthink,
                                    onPressed: () {
                                      onToggleOverthink();
                                      closeTools();
                                    },
                                  ),
                                ],
                              ),
                              if (availableModes.length > 1) ...[
                                const SizedBox(height: 12),
                                Text(
                                  english ? 'MODE' : 'MODO',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: availableModes.map((mode) {
                                    return _ModeChip(
                                      label: mode.label,
                                      selected: modeId == mode.id,
                                      onTap: () {
                                        onModeChange(mode.id);
                                        closeTools();
                                      },
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),

                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, editingValue, _) {
                    final hasComposerContent =
                        editingValue.text.trim().isNotEmpty ||
                        pendingAttachments.isNotEmpty;
                    final isMobileComposer =
                        MediaQuery.sizeOf(context).width < 600;
                    final inputField = Focus(
                      onKeyEvent: (node, event) {
                        if (event is KeyDownEvent &&
                            event.logicalKey == LogicalKeyboardKey.enter &&
                            !HardwareKeyboard.instance.isShiftPressed) {
                          if (!isSending) onSend();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        enabled: !isSending,
                        minLines: 1,
                        maxLines: 4,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) {
                          if (!isSending) onSend();
                        },
                        textCapitalization: TextCapitalization.sentences,
                        enableInteractiveSelection: true,
                        cursorColor: palette.accent,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: isMobileComposer ? 16 : 15,
                          height: 1.3,
                        ),
                        decoration: InputDecoration(
                          hintText: hintText,
                          hintMaxLines: 2,
                          filled: false,
                          fillColor: Colors.transparent,
                          hintStyle: TextStyle(
                            color: palette.textSecondary.withValues(
                              alpha: 0.76,
                            ),
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    );
                    final addButton = SizedBox(
                      width: isMobileComposer ? 40 : 44,
                      height: isMobileComposer ? 40 : 44,
                      child: IconButton(
                        tooltip: toolsExpanded
                            ? (english ? 'Close tools' : 'Cerrar herramientas')
                            : (english ? 'More tools' : 'Más herramientas'),
                        onPressed: isAttaching ? null : onToggleTools,
                        padding: EdgeInsets.zero,
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: isAttaching
                              ? const SizedBox(
                                  key: ValueKey('loading'),
                                  width: 19,
                                  height: 19,
                                  child: NumiLoadingAnimation(),
                                )
                              : Icon(
                                  toolsExpanded
                                      ? LucideIcons.x
                                      : LucideIcons.plus,
                                  key: ValueKey(toolsExpanded),
                                  color: toolsExpanded
                                      ? palette.accent
                                      : palette.textSecondary,
                                ),
                        ),
                      ),
                    );
                    final micButton = SizedBox(
                      width: 40,
                      height: 44,
                      child: IconButton(
                        tooltip: isListening
                            ? (english ? 'Stop dictation' : 'Detener dictado')
                            : (english ? 'Dictate by voice' : 'Dictar por voz'),
                        onPressed: isSending ? null : onMicTap,
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          isListening ? LucideIcons.micOff : LucideIcons.mic,
                          color: isListening
                              ? palette.accent
                              : palette.textSecondary,
                          size: 21,
                        ),
                      ),
                    );
                    final sendButton = Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: IconButton.filled(
                        tooltip: isSending
                            ? (english
                                  ? 'Stop generation'
                                  : 'Detener generación')
                            : hasComposerContent
                            ? (english ? 'Send message' : 'Enviar mensaje')
                            : voiceAvailable
                            ? (english
                                  ? 'Start Numi Voice'
                                  : 'Iniciar Numi Voice')
                            : (english ? 'Dictate by voice' : 'Dictar por voz'),
                        style: IconButton.styleFrom(
                          minimumSize: Size.square(isMobileComposer ? 40 : 48),
                          fixedSize: Size.square(isMobileComposer ? 40 : 48),
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                          backgroundColor: palette.accent,
                          side: BorderSide(color: Colors.transparent),
                          foregroundColor:
                              palette.accent.computeLuminance() > 0.42
                              ? const Color(0xFF101820)
                              : Colors.white,
                        ),
                        onPressed: isSending
                            ? onCancel
                            : hasComposerContent
                            ? onSend
                            : voiceAvailable
                            ? onVoiceTap
                            : onMicTap,
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: animation,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                          child: Icon(
                            isSending
                                ? LucideIcons.square
                                : hasComposerContent
                                ? LucideIcons.arrowUp
                                : voiceAvailable
                                ? LucideIcons.audioLines
                                : LucideIcons.mic,
                            key: ValueKey((
                              isSending,
                              isListening,
                              hasComposerContent,
                            )),
                            size: isMobileComposer ? 19 : 22,
                          ),
                        ),
                      ),
                    );
                    return Container(
                      constraints: isMobileComposer
                          ? const BoxConstraints(minHeight: 92)
                          : const BoxConstraints(),
                      padding: isMobileComposer
                          ? const EdgeInsets.fromLTRB(14, 8, 9, 5)
                          : const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(isMobileComposer ? 22 : 20),
                        border: Border.all(
                          color: palette.border.withValues(alpha: 0.85),
                        ),
                      ),
                      child: isMobileComposer
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    2,
                                    0,
                                    2,
                                    6,
                                  ),
                                  child: inputField,
                                ),
                                const SizedBox(height: 1),
                                Row(
                                  children: [
                                    addButton,
                                    const Spacer(),
                                    micButton,
                                    const SizedBox(width: 2),
                                    sendButton,
                                  ],
                                ),
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                addButton,
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      3,
                                      9,
                                      3,
                                      11,
                                    ),
                                    child: inputField,
                                  ),
                                ),
                                const SizedBox(width: 1),
                                micButton,
                                sendButton,
                              ],
                            ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThinkingMessage extends StatelessWidget {
  const _ThinkingMessage({
    required this.activities,
    required this.expanded,
    required this.isSearching,
    required this.onToggle,
  });

  final List<Map<String, dynamic>> activities;
  final bool expanded;
  final bool isSearching;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final hasSources = activities.any(
      (item) =>
          item['kind'] == 'search' &&
          (item['url']?.toString().isNotEmpty ?? false),
    );
    final title = isSearching
        ? 'Buscando en la web'
        : hasSources
        ? 'Búsquedas (${activities.where((item) => item['url']?.toString().isNotEmpty == true).length})'
        : 'Pensando';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSearching ? LucideIcons.globe : LucideIcons.brain,
                    size: 17,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Icon(
                    expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 17,
                    color: color,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            if (activities.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 5, 8, 5),
                child: Text(
                  'Preparando la solicitud…',
                  style: TextStyle(color: color, fontSize: 12),
                ),
              )
            else
              ...activities.map((item) => _ActivityEntry(item: item)),
          ],
        ],
      ),
    );
  }
}

class _ActivityDisclosure extends StatefulWidget {
  const _ActivityDisclosure({required this.activities});
  final List<Map<String, dynamic>> activities;

  @override
  State<_ActivityDisclosure> createState() => _ActivityDisclosureState();
}

class _ActivityDisclosureState extends State<_ActivityDisclosure> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final sources = widget.activities
        .where(
          (item) =>
              item['kind'] == 'search' &&
              (item['url']?.toString().isNotEmpty ?? false),
        )
        .length;
    final title = sources > 0 ? 'Búsquedas ($sources)' : 'Pensando';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    sources > 0 ? LucideIcons.globe : LucideIcons.brain,
                    size: 16,
                    color: color,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    title,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 16,
                    color: color,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            ...widget.activities.map((item) => _ActivityEntry(item: item)),
        ],
      ),
    );
  }
}

class _ActivityEntry extends StatelessWidget {
  const _ActivityEntry({required this.item});
  final Map<String, dynamic> item;

  Future<void> _openUrl(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = item['title']?.toString().trim() ?? 'Actividad';
    final url = item['url']?.toString().trim() ?? '';
    final isLink = url.startsWith('https://');
    final isSearch = item['kind']?.toString() == 'search';
    return Padding(
      padding: const EdgeInsets.only(left: 27, right: 4, top: 3, bottom: 3),
      child: InkWell(
        onTap: isLink ? () => _openUrl(url) : null,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isLink
                    ? LucideIcons.globe
                    : (isSearch ? LucideIcons.search : LucideIcons.circle),
                size: 14,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isLink ? colors.primary : colors.onSurfaceVariant,
                    fontSize: 12,
                    decoration: isLink
                        ? TextDecoration.underline
                        : TextDecoration.none,
                  ),
                ),
              ),
              if (isLink) ...[
                const SizedBox(width: 6),
                Icon(
                  LucideIcons.externalLink,
                  size: 13,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends ConsumerWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appPaletteProvider);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? palette.surfaceAlt
              : palette.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? palette.textPrimary : palette.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
