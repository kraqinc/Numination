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
    _VoicePhase.connecting => 'Conectando',
    _VoicePhase.ready => 'Listo para hablar',
    _VoicePhase.listening => _muted ? 'Micrófono pausado' : 'Escuchando',
    _VoicePhase.processing => 'Procesando',
    _VoicePhase.speaking => 'Hablando',
    _VoicePhase.error => 'Error',
  };

  Color _phaseColor(Color accent) => switch (_phase) {
    _VoicePhase.error => const Color(0xFFE45858),
    _VoicePhase.processing => const Color(0xFF8C74FF),
    _VoicePhase.speaking => const Color(0xFF32B6C8),
    _ => accent,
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
    final palette = ref.watch(appPaletteProvider);
    final color = _phaseColor(palette.accent);
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 600;
    final orbSize = compact ? math.min(size.width * .62, 250.0) : 300.0;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -.1),
                    radius: 1.1,
                    colors: [
                      color.withValues(alpha: palette.isDark ? .14 : .08),
                      palette.background,
                    ],
                  ),
                ),
              ),
            ),
            Column(
              children: [
                _VoiceHeader(palette: palette, compact: compact, onExit: _exit),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 20 : 48,
                        vertical: 12,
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
                                  final wave =
                                      _pulseController.value * math.pi * 2;
                                  final active =
                                      _phase == _VoicePhase.listening ||
                                      _phase == _VoicePhase.speaking;
                                  final intensity = active ? .05 : .018;
                                  final audioBoost =
                                      _phase == _VoicePhase.listening
                                      ? (_soundLevel.clamp(0, 12) / 12) * .065
                                      : 0.0;
                                  final scale =
                                      1 +
                                      math.sin(wave) * intensity +
                                      audioBoost;
                                  return Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      for (var i = 3; i >= 1; i--)
                                        Transform.scale(
                                          scale:
                                              1 +
                                              (i * .12) +
                                              (active
                                                  ? math.sin(wave - i) * .025
                                                  : 0),
                                          child: Container(
                                            width: orbSize * .58,
                                            height: orbSize * .58,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: color.withValues(
                                                  alpha: .07 / i,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      Transform.scale(
                                        scale: scale,
                                        child: _NumiOrb(
                                          size: orbSize * .62,
                                          color: color,
                                          phase: _phase,
                                          progress: _pulseController.value,
                                          dark: palette.isDark,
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
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: compact ? 24 : 28,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.4,
                                ),
                              ),
                            ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: palette.textSecondary),
                              ),
                            ],
                            const SizedBox(height: 26),
                            if (_transcript.isNotEmpty || _draft.isNotEmpty)
                              _TranscriptPanel(
                                lines: _transcript,
                                draft: _draft,
                                palette: palette,
                                compact: compact,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 20 : 36,
                    10,
                    compact ? 20 : 36,
                    compact ? 18 : 26,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _ControlButton(
                          icon: _muted ? LucideIcons.micOff : LucideIcons.mic,
                          label: _muted || _phase == _VoicePhase.ready
                              ? 'Activar micrófono'
                              : 'Silenciar',
                          palette: palette,
                          onPressed: _toggleMicrophone,
                        ),
                        const SizedBox(width: 22),
                        _ControlButton(
                          icon: LucideIcons.square,
                          label: 'Detener respuesta',
                          palette: palette,
                          onPressed: _stopResponse,
                          primary: true,
                        ),
                        const SizedBox(width: 22),
                        _ControlButton(
                          icon: LucideIcons.phoneOff,
                          label: 'Salir de Numi Voice',
                          palette: palette,
                          onPressed: _exit,
                          danger: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceHeader extends StatelessWidget {
  const _VoiceHeader({
    required this.palette,
    required this.compact,
    required this.onExit,
  });
  final AppPalette palette;
  final bool compact;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(compact ? 8 : 24, 8, compact ? 14 : 24, 8),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Volver al chat',
          onPressed: onExit,
          icon: Icon(LucideIcons.arrowLeft, color: palette.textPrimary),
        ),
        const SizedBox(width: 8),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette.accent.withValues(alpha: .13),
          ),
          child: Icon(LucideIcons.audioLines, size: 18, color: palette.accent),
        ),
        const SizedBox(width: 10),
        Text(
          'Numi Voice',
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        const Spacer(),
        Text(
          'español · Colombia',
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
      ],
    ),
  );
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
    required this.palette,
    required this.onPressed,
    this.primary = false,
    this.danger = false,
  });
  final IconData icon;
  final String label;
  final AppPalette palette;
  final VoidCallback onPressed;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? const Color(0xFFE45858) : palette.textPrimary;
    return Tooltip(
      message: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: primary ? palette.accent : palette.surface,
            shape: CircleBorder(
              side: BorderSide(
                color: primary ? palette.accent : palette.border,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: primary ? 62 : 54,
                height: primary ? 62 : 54,
                child: Icon(
                  icon,
                  size: 21,
                  color: primary ? palette.background : color,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(color: palette.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _NumiOrb extends StatelessWidget {
  const _NumiOrb({
    required this.size,
    required this.color,
    required this.phase,
    required this.progress,
    required this.dark,
    required this.soundLevel,
  });
  final double size;
  final Color color;
  final _VoicePhase phase;
  final double progress;
  final bool dark;
  final double soundLevel;

  @override
  Widget build(BuildContext context) {
    final glow =
        phase == _VoicePhase.listening || phase == _VoicePhase.speaking;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: glow ? .28 : .16),
            blurRadius: glow ? 66 : 42,
            spreadRadius: glow ? 8 : 2,
          ),
          BoxShadow(
            color: const Color(0xFF7971FF).withValues(alpha: .16),
            blurRadius: 34,
            offset: const Offset(18, -16),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _OrbPainter(
          color: color,
          phase: phase,
          progress: progress,
          dark: dark,
          soundLevel: soundLevel,
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  const _OrbPainter({
    required this.color,
    required this.phase,
    required this.progress,
    required this.dark,
    required this.soundLevel,
  });
  final Color color;
  final _VoicePhase phase;
  final double progress;
  final bool dark;
  final double soundLevel;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.34, -.38),
        radius: 1.2,
        colors: [
          Color.lerp(color, Colors.white, dark ? .3 : .52)!,
          color,
          Color.lerp(color, const Color(0xFF3426A5), .52)!,
        ],
        stops: const [0, .48, 1],
      ).createShader(rect);
    canvas.drawCircle(center, radius, base);

    final shimmer = Paint()
      ..shader = LinearGradient(
        begin: Alignment(-1 + progress * 2, -1),
        end: Alignment(1 - progress * 2, 1),
        colors: [
          Colors.white.withValues(alpha: .0),
          Colors.white.withValues(alpha: .26),
          color.withValues(alpha: .05),
        ],
        stops: const [.05, .48, 1],
      ).createShader(rect);
    canvas.drawCircle(center, radius - 1, shimmer);

    final wavePaint = Paint()
      ..color = Colors.white.withValues(
        alpha: phase == _VoicePhase.speaking ? .62 : .3,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .018
      ..strokeCap = StrokeCap.round;
    final path = Path();
    final amplitude = phase == _VoicePhase.listening
        ? .035 + (soundLevel.clamp(0, 12) / 12) * .085
        : phase == _VoicePhase.speaking
        ? .085
        : .025;
    for (var i = 0; i <= 40; i++) {
      final x = size.width * (.2 + i * .015);
      final envelope = math.sin(math.pi * i / 40);
      final y =
          center.dy +
          math.sin(i * .35 + progress * math.pi * 2) *
              size.height *
              amplitude *
              envelope;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, wavePaint);

    final highlight = Paint()..color = Colors.white.withValues(alpha: .12);
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(-radius * .23, -radius * .3),
        width: radius * .72,
        height: radius * .24,
      ),
      highlight,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.phase != phase ||
      oldDelegate.color != color ||
      oldDelegate.dark != dark ||
      oldDelegate.soundLevel != soundLevel;
}

class _VoiceLine {
  const _VoiceLine(this.text, this.fromUser);
  final String text;
  final bool fromUser;
}
