import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_edge_tts/flutter_edge_tts.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../core/theme_controller.dart';

enum _VoicePhase { connecting, ready, listening, processing, speaking, error }

class NumiVoiceScreen extends ConsumerStatefulWidget {
  const NumiVoiceScreen({
    super.key,
    required this.speech,
    required this.speechAvailable,
    this.onInitializeSpeech,
    required this.localeId,
    required this.onSendPrompt,
    required this.onCancelResponse,
    required this.onSpeechHandlersChanged,
  });

  final stt.SpeechToText speech;
  final bool speechAvailable;
  final Future<bool> Function()? onInitializeSpeech;
  final String localeId;
  final Future<String?> Function(String prompt) onSendPrompt;
  final VoidCallback onCancelResponse;
  final void Function(
    void Function(String status)? statusHandler,
    void Function(Object error)? errorHandler,
  )
  onSpeechHandlersChanged;

  @override
  ConsumerState<NumiVoiceScreen> createState() => NumiVoiceScreenState();
}

class NumiVoiceScreenState extends ConsumerState<NumiVoiceScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final FlutterTts _nativeTts;
  late final AudioPlayer _linuxPlayer;
  FlutterEdgeTts? _linuxTts;
  StreamSubscription<void>? _playerCompleteSubscription;
  Completer<void>? _linuxPlaybackCompleter;
  Timer? _resultFallbackTimer;

  _VoicePhase _phase = _VoicePhase.connecting;
  bool _muted = false;
  late bool _speechReady;
  bool _active = true;
  bool _turnInProgress = false;
  bool _listenStartInProgress = false;
  Future<void>? _outputInitialization;
  bool _outputReady = false;
  bool _showTranscript = false;
  List<Map<String, String>> _voiceChoices = <Map<String, String>>[];
  String? _selectedVoiceKey;

  Future<void> _ensureOutputInitialized() {
    if (_outputReady) return Future<void>.value();
    final pending = _outputInitialization;
    if (pending != null) return pending;
    final initialization = _initializeOutput();
    _outputInitialization = initialization;
    return initialization;
  }

  Future<void> _initializeOutput() async {
    try {
      if (Platform.isLinux) {
        _linuxTts = FlutterEdgeTts(
          voice: 'es-CO-SalomeNeural',
          voiceLocale: 'es-CO',
        );
      } else {
        await _nativeTts.setLanguage(widget.localeId);
        await _nativeTts.setSpeechRate(0.48);
        await _nativeTts.setVolume(1.0);
        await _nativeTts.awaitSpeakCompletion(true);
        await _loadAvailableVoices();
      }
      _outputReady = true;
    } catch (_) {
      _outputInitialization = null;
      rethrow;
    }
  }

  String _draft = '';
  String? _errorMessage;
  double _soundLevel = 0;
  int _operation = 0;
  final List<_VoiceLine> _transcript = <_VoiceLine>[];

  @override
  void initState() {
    super.initState();
    _speechReady = widget.speechAvailable;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2300),
    )..repeat();
    _nativeTts = FlutterTts();
    _linuxPlayer = AudioPlayer();
    _playerCompleteSubscription = _linuxPlayer.onPlayerComplete.listen((_) {
      final playback = _linuxPlaybackCompleter;
      if (playback != null && !playback.isCompleted) {
        playback.complete();
      }
    });
    widget.onSpeechHandlersChanged(_handleSpeechStatus, _handleSpeechError);
    unawaited(_connectAndListen());
  }

  String get _phaseLabel => switch (_phase) {
    _VoicePhase.connecting => 'Conectando...',
    _VoicePhase.ready => 'Listo para hablar',
    _VoicePhase.listening => _muted ? 'Micrófono pausado' : 'Escuchando...',
    _VoicePhase.processing => 'Pensando...',
    _VoicePhase.speaking => 'Hablando...',
    _VoicePhase.error => 'No pude escucharte',
  };

  Future<void> _connectAndListen() async {
    if (!_speechReady) {
      if (mounted) setState(() => _phase = _VoicePhase.ready);
      return;
    }
    try {
      await _ensureOutputInitialized();
      if (!mounted || !_active) return;
      await _startListening();
    } catch (_) {
      _showError('No se pudo conectar con el micrófono.');
    }
  }

  Future<void> _loadAvailableVoices() async {
    try {
      final rawVoices = await _nativeTts.getVoices;
      if (rawVoices is! List) return;

      final allVoices = rawVoices
          .whereType<Map>()
          .map((raw) {
            final voice = Map<String, dynamic>.from(raw);
            return <String, String>{
              'name': voice['name']?.toString() ?? '',
              'locale': voice['locale']?.toString() ?? '',
            };
          })
          .where((voice) => voice['name']!.isNotEmpty)
          .toList();

      final spanishVoices = allVoices
          .where((voice) => voice['locale']!.toLowerCase().startsWith('es'))
          .toList();
      final choices = spanishVoices.isNotEmpty ? spanishVoices : allVoices;
      if (choices.isEmpty) return;

      final targetLocale = widget.localeId.replaceAll('_', '-').toLowerCase();
      choices.sort((a, b) {
        int score(Map<String, String> voice) {
          final locale = voice['locale']!.replaceAll('_', '-').toLowerCase();
          if (locale == targetLocale) return 0;
          if (locale.startsWith(targetLocale)) return 1;
          if (locale.startsWith('es-co')) return 2;
          if (locale.startsWith('es')) return 3;
          return 4;
        }
        return score(a).compareTo(score(b));
      });

      final preferences = await SharedPreferences.getInstance();
      final storedKey = preferences.getString('numi_voice_selected_tts');
      String keyOf(Map<String, String> voice) =>
          '${voice['name']}|${voice['locale']}';
      final selected = choices.firstWhere(
        (voice) => keyOf(voice) == storedKey,
        orElse: () => choices.first,
      );

      await _nativeTts.setVoice({
        'name': selected['name']!,
        'locale': selected['locale']!,
      });
      if (!mounted) return;
      setState(() {
        _voiceChoices = choices;
        _selectedVoiceKey = keyOf(selected);
      });
    } catch (error) {
      debugPrint('[NumiVoice] No se pudieron cargar las voces disponibles: $error');
    }
  }

  String _voiceKey(Map<String, String> voice) =>
      '${voice['name']}|${voice['locale']}';

  String get _selectedVoiceLabel {
    if (_voiceChoices.isEmpty) return 'Sol';
    final index = _voiceChoices.indexWhere(
      (voice) => _voiceKey(voice) == _selectedVoiceKey,
    );
    const labels = ['Sol', 'Luna', 'Nova', 'Vega', 'Aura', 'Atlas'];
    return index >= 0 && index < labels.length
        ? labels[index]
        : _voiceChoices[index < 0 ? 0 : index]['name']!;
  }

  Future<void> _selectVoice(String key) async {
    if (key == _selectedVoiceKey || Platform.isLinux) return;
    final index = _voiceChoices.indexWhere((voice) => _voiceKey(voice) == key);
    if (index < 0) return;

    final voice = _voiceChoices[index];
    try {
      await _nativeTts.stop();
      await _nativeTts.setVoice({
        'name': voice['name']!,
        'locale': voice['locale']!,
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('numi_voice_selected_tts', key);
      if (!mounted) return;
      setState(() => _selectedVoiceKey = key);
    } catch (_) {
      _showError('No se pudo cambiar la voz del dispositivo.');
    }
  }

  Future<void> _startListening() async {
    if (!mounted || !_active || _muted || _turnInProgress || _listenStartInProgress) return;
    _listenStartInProgress = true;
    try {
      if (!_speechReady) {
        setState(() => _phase = _VoicePhase.connecting);
        try {
          _speechReady = await widget.onInitializeSpeech?.call() ?? false;
        } catch (_) {
          _speechReady = false;
        }
        if (!mounted || !_active) return;
        if (!_speechReady) {
          setState(() {
            _phase = _VoicePhase.error;
            _errorMessage =
                'No se pudo activar el reconocimiento. Revisa los permisos del micrófono.';
          });
          return;
        }
      }
      _resultFallbackTimer?.cancel();
      _draft = '';
      _errorMessage = null;
      setState(() => _phase = _VoicePhase.connecting);
      final started = await widget.speech.listen(
        onResult: _handleSpeechResult,
        onSoundLevelChange: (level) => _soundLevel = level,
        listenOptions: stt.SpeechListenOptions(
          localeId: widget.localeId,
          partialResults: true,
          listenFor: const Duration(minutes: 1),
          pauseFor: const Duration(seconds: 3),
          cancelOnError: true,
        ),
      );
      if (!started) {
        throw StateError('El sistema no pudo iniciar el reconocimiento.');
      }
      if (mounted && _active && !_muted && !_turnInProgress) {
        setState(() => _phase = _VoicePhase.listening);
      }
    } catch (_) {
      if (mounted && _active) {
        _showError('No se pudo activar el micrófono. Revisa sus permisos e inténtalo de nuevo.');
      }
    } finally {
      _listenStartInProgress = false;
    }
  }

  void _handleSpeechResult(dynamic result) {
    if (!mounted || !_active || _turnInProgress) return;
    final words = result.recognizedWords.trim();
    if (words.isNotEmpty) {
      setState(() => _draft = words);
    }
    if (result.finalResult && words.isNotEmpty) {
      _resultFallbackTimer?.cancel();
      unawaited(_processTurn(words));
    }
  }

  void _handleSpeechStatus(String status) {
    if (!mounted || !_active || _turnInProgress || _muted) return;
    if (status == 'done' || status == 'notListening') {
      _resultFallbackTimer?.cancel();
      if (_draft.trim().isNotEmpty) {
        final text = _draft.trim();
        _resultFallbackTimer = Timer(
          const Duration(milliseconds: 250),
          () => unawaited(_processTurn(text)),
        );
      } else {
        _resultFallbackTimer = Timer(
          const Duration(milliseconds: 450),
          () => unawaited(_startListening()),
        );
      }
    }
  }

  void _handleSpeechError(Object error) {
    if (!mounted || !_active || _muted) return;
    _showError(
      'El reconocimiento de voz tuvo un problema. Inténtalo de nuevo.',
    );
  }

  Future<void> _processTurn(String text) async {
    final prompt = text.trim();
    if (!_active || !mounted || prompt.isEmpty || _turnInProgress) return;
    _turnInProgress = true;
    final operation = ++_operation;
    _resultFallbackTimer?.cancel();
    try {
      await widget.speech.stop();
    } catch (_) {}
    if (!mounted || !_active) return;

    setState(() {
      _draft = '';
      _phase = _VoicePhase.processing;
      _errorMessage = null;
      _transcript.add(_VoiceLine(prompt, true));
    });

    try {
      final response = await widget.onSendPrompt(prompt);
      if (!mounted || !_active || operation != _operation) return;
      if (response == null || response.trim().isEmpty) {
        throw StateError('No se recibió una respuesta del chat.');
      }
      final answer = response.trim();
      setState(() {
        _transcript.add(_VoiceLine(answer, false));
        _phase = _VoicePhase.speaking;
      });
      await _speak(_plainTextForSpeech(answer), operation);
    } catch (_) {
      if (!mounted || !_active || operation != _operation) return;
      setState(() {
        _phase = _VoicePhase.error;
        _errorMessage =
            'No se pudo obtener o reproducir la respuesta. Vuelve a intentarlo.';
      });
      await Future<void>.delayed(const Duration(milliseconds: 1300));
    } finally {
      if (mounted && _active && operation == _operation) {
        _turnInProgress = false;
        if (_muted) {
          setState(() => _phase = _VoicePhase.listening);
        } else {
          unawaited(_startListening());
        }
      }
    }
  }

  String _plainTextForSpeech(String source) {
    var value = source.replaceAll('\r\n', '\n');
    // No leer código ni la sintaxis visual de Markdown en voz alta.
    value = value.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
    value = value.replaceAll(RegExp(r'`([^`]+)`'), r'$1');
    value = value.replaceAll(RegExp(r'!\[([^\]]*)\]\([^)]+\)'), r'$1');
    value = value.replaceAll(RegExp(r'\[([^\]]+)\]\((?:https?://)[^)]+\)'), r'$1');
    value = value.replaceAll(RegExp(r'^\s{0,3}#{1,6}\s*', multiLine: true), '');
    value = value.replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '');
    value = value.replaceAll(RegExp(r'^\s*\d+[.)]\s+', multiLine: true), '');
    value = value.replaceAll(RegExp(r'\*\*|__|~~|(?<!\*)\*(?!\*)|(?<!_)_(?!_)'), '');
    value = value.replaceAll(RegExp(r'[ \t]+'), ' ');
    value = value.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return value.trim();
  }

  Future<void> _speak(String text, int operation) async {
    await _ensureOutputInitialized();
    if (Platform.isLinux) {
      final tts = _linuxTts;
      if (tts == null) throw StateError('TTS no disponible');
      final audio = await tts.synthesize(text);
      if (!mounted || !_active || operation != _operation) return;
      final playback = Completer<void>();
      _linuxPlaybackCompleter = playback;
      await _linuxPlayer.play(
        BytesSource(audio.audioBytes, mimeType: 'audio/mpeg'),
      );
      await playback.future;
      if (identical(_linuxPlaybackCompleter, playback)) {
        _linuxPlaybackCompleter = null;
      }
    } else {
      await _nativeTts.speak(text);
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_phase == _VoicePhase.connecting) return;
    if (_phase == _VoicePhase.error || _phase == _VoicePhase.ready) {
      setState(() {
        _muted = false;
        _phase = _VoicePhase.connecting;
        _errorMessage = null;
      });
      await _startListening();
      return;
    }
    if (_muted) {
      setState(() {
        _muted = false;
        _phase = _VoicePhase.connecting;
      });
      await _startListening();
    } else {
      setState(() {
        _muted = true;
        _draft = '';
        if (_phase == _VoicePhase.listening) _phase = _VoicePhase.listening;
      });
      _resultFallbackTimer?.cancel();
      try {
        await widget.speech.stop();
      } catch (_) {}
    }
  }

  Future<void> _stopResponse() async {
    if (_phase == _VoicePhase.processing) {
      ++_operation;
      widget.onCancelResponse();
    } else if (_phase == _VoicePhase.speaking) {
      if (Platform.isLinux) {
        try {
          await _linuxPlayer.stop();
        } catch (_) {}
        final playback = _linuxPlaybackCompleter;
        if (playback != null && !playback.isCompleted) playback.complete();
      } else {
        try {
          await _nativeTts.stop();
        } catch (_) {}
      }
      // _processTurn's finally block restarts the microphone after playback stops.
      return;
    }

    _turnInProgress = false;
    if (!mounted || !_active) return;
    if (_muted) {
      setState(() => _phase = _VoicePhase.listening);
    } else {
      await _startListening();
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _phase = _VoicePhase.error;
      _errorMessage = message;
    });
  }

  Future<void> _exit() async {
    if (_phase == _VoicePhase.processing) widget.onCancelResponse();
    _active = false;
    ++_operation;
    _resultFallbackTimer?.cancel();
    widget.onSpeechHandlersChanged(null, null);
    try {
      await widget.speech.cancel();
    } catch (_) {}
    try {
      if (!Platform.isLinux) await _nativeTts.stop();
      if (Platform.isLinux) await _linuxPlayer.stop();
      await _linuxTts?.close();
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    if (_phase == _VoicePhase.processing) widget.onCancelResponse();
    _active = false;
    _resultFallbackTimer?.cancel();
    widget.onSpeechHandlersChanged(null, null);
    unawaited(widget.speech.cancel());
    if (!Platform.isLinux) unawaited(_nativeTts.stop());
    unawaited(_linuxPlayer.dispose());
    unawaited(_linuxTts?.close() ?? Future<void>.value());
    unawaited(_playerCompleteSubscription?.cancel() ?? Future<void>.value());
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 600;
    final orbSize = compact
        ? math.min(size.width * .76, 330.0)
        : math.min(size.width * .42, 390.0);
    final active = _phase == _VoicePhase.listening ||
        _phase == _VoicePhase.speaking;
    final isStopAction = _phase == _VoicePhase.processing ||
        _phase == _VoicePhase.speaking;

    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      body: SafeArea(
        child: Column(
          children: [
            _VoiceHeader(
              compact: compact,
              voiceLabel: _selectedVoiceLabel,
              voices: _voiceChoices,
              selectedVoiceKey: _selectedVoiceKey,
              online: active && !_muted,
              onSelectVoice: _selectVoice,
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 16 : 40,
                    vertical: 8,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: orbSize,
                          height: orbSize,
                          child: AnimatedBuilder(
                            animation: _pulseController,
                            builder: (context, _) {
                              final wave = _pulseController.value * math.pi * 2;
                              final audioBoost = _phase == _VoicePhase.listening
                                  ? (_soundLevel.clamp(0, 12) / 12) * .055
                                  : 0.0;
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  for (var i = 3; i >= 1; i--)
                                    Transform.scale(
                                      scale: 1 + (i * .10) +
                                          (active ? math.sin(wave - i) * .015 : 0),
                                      child: Container(
                                        width: orbSize * .57,
                                        height: orbSize * .57,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xFF777777)
                                                .withValues(alpha: .22 / i),
                                            width: 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Transform.scale(
                                    scale: 1 + math.sin(wave) * (active ? .025 : .012) + audioBoost,
                                    child: _NumiOrb(
                                      size: orbSize * .78,
                                      phase: _phase,
                                      progress: _pulseController.value,
                                      soundLevel: _soundLevel,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 28),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Text(
                            _phaseLabel,
                            key: ValueKey(_phaseLabel),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: const Color(0xFFF2F2F0),
                              fontSize: compact ? 25 : 29,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -.45,
                            ),
                          ),
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 9),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFE28A8A),
                              fontSize: 13,
                            ),
                          ),
                        ] else if (!_showTranscript &&
                            _transcript.isEmpty &&
                            _draft.isEmpty) ...[
                          const SizedBox(height: 11),
                          Text(
                            _muted
                                ? 'Activa el micrófono para continuar.'
                                : '¿En qué te puedo ayudar hoy?',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: const Color(0xFFD0D0D0),
                              fontSize: compact ? 17 : 19,
                              fontWeight: FontWeight.w400,
                              letterSpacing: -.2,
                            ),
                          ),
                        ],
                        if (_showTranscript &&
                            (_transcript.isNotEmpty || _draft.isNotEmpty)) ...[
                          const SizedBox(height: 22),
                          _TranscriptPanel(
                            lines: _transcript,
                            draft: _draft,
                            palette: AppPalette.of(AppThemeMode.dark),
                            compact: compact,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 24 : 40,
                12,
                compact ? 24 : 40,
                compact ? 24 : 30,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _ControlButton(
                      icon: _muted ? LucideIcons.micOff : LucideIcons.mic,
                      label: _muted || _phase == _VoicePhase.ready
                          ? 'Activar micrófono'
                          : 'Silenciar',
                      compact: compact,
                      onPressed: _toggleMicrophone,
                    ),
                    _ControlButton(
                      icon: isStopAction
                          ? LucideIcons.square
                          : LucideIcons.alignLeft,
                      label: isStopAction
                          ? 'Detener respuesta'
                          : _showTranscript
                              ? 'Ocultar transcripción'
                              : 'Ver transcripción',
                      compact: compact,
                      active: _showTranscript,
                      onPressed: isStopAction
                          ? _stopResponse
                          : () => setState(
                                () => _showTranscript = !_showTranscript,
                              ),
                    ),
                    _ControlButton(
                      icon: LucideIcons.x,
                      label: 'Salir de Numi Voice',
                      compact: compact,
                      danger: true,
                      onPressed: _exit,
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

class _VoiceHeader extends StatelessWidget {
  const _VoiceHeader({
    required this.compact,
    required this.voiceLabel,
    required this.voices,
    required this.selectedVoiceKey,
    required this.online,
    required this.onSelectVoice,
  });

  final bool compact;
  final String voiceLabel;
  final List<Map<String, String>> voices;
  final String? selectedVoiceKey;
  final bool online;
  final ValueChanged<String> onSelectVoice;

  String _labelFor(int index, Map<String, String> voice) {
    const labels = ['Sol', 'Luna', 'Nova', 'Vega', 'Aura', 'Atlas'];
    if (index < labels.length) return labels[index];
    return voice['name'] ?? 'Voz';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 18 : 28, 11, compact ? 18 : 28, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              border: Border.all(color: const Color(0xFF303030)),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: online
                        ? const Color(0xFF69D8B4)
                        : const Color(0xFF777777),
                  ),
                ),
                const SizedBox(width: 9),
                const Text(
                  'Numi Voice',
                  style: TextStyle(
                    color: Color(0xFFF1F1EF),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          PopupMenuButton<String>(
            enabled: voices.isNotEmpty,
            tooltip: 'Elegir voz',
            onSelected: onSelectVoice,
            color: const Color(0xFF1A1A1A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
              side: const BorderSide(color: Color(0xFF383838)),
            ),
            itemBuilder: (context) => [
              for (var i = 0; i < voices.length; i++)
                PopupMenuItem<String>(
                  value: '${voices[i]['name']}|${voices[i]['locale']}',
                  child: Row(
                    children: [
                      Icon(
                        selectedVoiceKey == '${voices[i]['name']}|${voices[i]['locale']}'
                            ? Icons.check_rounded
                            : Icons.circle_outlined,
                        size: 16,
                        color: const Color(0xFFEDEDEB),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_labelFor(i, voices[i])} · ${voices[i]['locale']}',
                        style: const TextStyle(
                          color: Color(0xFFF1F1EF),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            child: Container(
              constraints: const BoxConstraints(minWidth: 104),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF111111),
                border: Border.all(color: const Color(0xFF303030)),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.audioLines,
                    size: 17,
                    color: Color(0xFFBEBEBE),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    voiceLabel,
                    style: const TextStyle(
                      color: Color(0xFFF1F1EF),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 7),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 17,
                    color: Color(0xFFBEBEBE),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TranscriptPanel extends StatelessWidget {
  const _TranscriptPanel({
    required this.lines,
    required this.draft,
    required this.palette,
    required this.compact,
  });
  final List<_VoiceLine> lines;
  final String draft;
  final AppPalette palette;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final shown = lines.length > 4 ? lines.sublist(lines.length - 4) : lines;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 650,
        maxHeight: compact ? 180 : 220,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface.withValues(alpha: .72),
          border: Border.all(color: palette.border.withValues(alpha: .8)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          children: [
            for (final line in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Align(
                  alignment: line.fromUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 560),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: line.fromUser
                          ? palette.accent.withValues(alpha: .13)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      line.text,
                      style: TextStyle(
                        color: palette.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ),
            if (draft.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(
                  draft,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.compact,
    required this.onPressed,
    this.active = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final VoidCallback onPressed;
  final bool active;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final background = danger
        ? const Color(0xFF251617)
        : active
            ? const Color(0xFF292929)
            : const Color(0xFF101010);
    final foreground = danger
        ? const Color(0xFFEF777F)
        : const Color(0xFFF0F0EE);
    final diameter = compact ? 68.0 : 64.0;

    return Tooltip(
      message: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: background,
            shape: CircleBorder(
              side: BorderSide(
                color: danger
                    ? const Color(0xFF48292B)
                    : const Color(0xFF343434),
                width: 1,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: diameter,
                height: diameter,
                child: Icon(icon, color: foreground, size: 25),
              ),
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFA4A4A4),
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NumiOrb extends StatelessWidget {
  const _NumiOrb({
    required this.size,
    required this.phase,
    required this.progress,
    required this.soundLevel,
  });

  final double size;
  final _VoicePhase phase;
  final double progress;
  final double soundLevel;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _OrbPainter(
        phase: phase,
        progress: progress,
        soundLevel: soundLevel,
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  const _OrbPainter({
    required this.phase,
    required this.progress,
    required this.soundLevel,
  });

  final _VoicePhase phase;
  final double progress;
  final double soundLevel;

  Path _blob(Offset center, double radius, double angle, double layer) {
    const steps = 100;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * math.pi * 2;
      final waveA = math.sin(theta * 3 + progress * math.pi * 2 + layer) * .055;
      final waveB = math.cos(theta * 2 - progress * math.pi * 2 + layer * 1.6) * .035;
      final audio = phase == _VoicePhase.listening
          ? (soundLevel.clamp(0, 12) / 12) * .025 * math.sin(theta * 5 + layer)
          : 0.0;
      final r = radius * (1 + waveA + waveB + audio);
      final x = center.dx + math.cos(theta + angle) * r;
      final y = center.dy + math.sin(theta + angle) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * .405;
    final active = phase == _VoicePhase.listening ||
        phase == _VoicePhase.speaking;
    final pulse = math.sin(progress * math.pi * 2);

    final layers = <({double radius, double angle, double alpha, double phase})>[
      (radius: radius * 1.04, angle: -.24 + pulse * .025, alpha: .20, phase: .2),
      (radius: radius * 1.00, angle: .27 - pulse * .03, alpha: .32, phase: 1.4),
      (radius: radius * .95, angle: -.08 + pulse * .018, alpha: .48, phase: 2.6),
      (radius: radius * .89, angle: .12 - pulse * .015, alpha: .64, phase: 3.8),
    ];

    for (final layer in layers) {
      final paint = Paint()
        ..color = const Color(0xFFD8D8D6).withValues(
          alpha: layer.alpha + (active ? .035 : 0),
        )
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawPath(
        _blob(center, layer.radius, layer.angle, layer.phase),
        paint,
      );
    }

    final coreRect = Rect.fromCircle(center: center, radius: radius * .79);
    final corePaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-.18, -.24),
        radius: 1.05,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFF5F5F3),
          Color(0xFFEAEAE8),
        ],
        stops: [0, .58, 1],
      ).createShader(coreRect)
      ..isAntiAlias = true;
    canvas.drawCircle(center, radius * .79, corePaint);

    final highlight = Paint()
      ..color = Colors.white.withValues(alpha: .30)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13);
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(-radius * .19, -radius * .34),
        width: radius * .88,
        height: radius * .26,
      ),
      highlight,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.phase != phase ||
      oldDelegate.soundLevel != soundLevel;
}

class _VoiceLine {
  const _VoiceLine(this.text, this.fromUser);
  final String text;
  final bool fromUser;
}
