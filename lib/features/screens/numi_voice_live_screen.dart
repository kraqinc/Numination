import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:mp_audio_stream/mp_audio_stream.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class NumiVoiceLiveScreen extends StatefulWidget {
  const NumiVoiceLiveScreen({super.key, required this.chatId});

  final String chatId;

  @override
  State<NumiVoiceLiveScreen> createState() => _NumiVoiceLiveScreenState();
}

class _NumiVoiceLiveScreenState extends State<NumiVoiceLiveScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioStream _output = getAudioStream();
  final List<String> _transcript = <String>[];
  late final AnimationController _pulse;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  StreamSubscription<Uint8List>? _micSub;
  Completer<void>? _ready;
  bool _connecting = false;
  bool _active = false;
  bool _muted = false;
  bool _outputInitialized = false;
  bool _ending = false;
  Future<void>? _endCallOperation;
  String _phase = 'Inicia una llamada para hablar con Numi';
  String? _error;
  String _userTurn = '';
  String _assistantTurn = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && (_active || _connecting)) {
      unawaited(_endCall(showState: false));
    }
  }

  Future<void> _ensureOutput() async {
    if (_outputInitialized) return;
    final result = _output.init(
      channels: 1,
      sampleRate: 44100,
      bufferMilliSec: 2200,
      waitingBufferMilliSec: 90,
      fadeOnExhaust: true,
    );
    if (result != 0)
      throw StateError('No se pudo inicializar la salida de audio ($result).');
    _outputInitialized = true;
    _output.resume();
  }

  Future<void> _startCall() async {
    if (_active || _connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
      _phase = 'Solicitando micrófono';
      _transcript.clear();
    });
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed)
        throw StateError('Permite el micrófono para iniciar la llamada.');

      final session = Supabase.instance.client.auth.currentSession;
      final token = session?.accessToken ?? '';
      if (token.isEmpty)
        throw StateError('Tu sesión expiró. Inicia sesión nuevamente.');
      final restEndpoint = Uri.parse(Supabase.instance.client.rest.url);
      final base = restEndpoint.replace(
        path: restEndpoint.path.replaceFirst(RegExp(r'/rest/v1/?$'), ''),
      );
      final socketUri = base.replace(
        scheme: base.scheme == 'https' ? 'wss' : 'ws',
        path:
            '${base.path.replaceFirst(RegExp(r'/$'), '')}/functions/v1/numi-voice-live',
        queryParameters: <String, String>{'chat_id': widget.chatId},
      );

      await _ensureOutput();
      _ready = Completer<void>();
      final channel = WebSocketChannel.connect(
        socketUri,
        protocols: <String>['numi-auth', token],
      );
      _channel = channel;
      _socketSub = channel.stream.listen(
        _handleServerMessage,
        onError: (Object error) => _handleSocketError(error),
        onDone: () {
          if (mounted && !_ending)
            _handleSocketError(StateError('La llamada se desconectó.'));
        },
        cancelOnError: false,
      );
      await channel.ready.timeout(const Duration(seconds: 15));
      await _ready!.future.timeout(const Duration(seconds: 20));
      if (!mounted) return;
      await _startMicrophone();
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _active = true;
        _phase = 'Escuchando';
      });
    } catch (error) {
      await _endCall(showState: false);
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _active = false;
        _phase = 'No se pudo iniciar la llamada';
        _error = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _startMicrophone() async {
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
      ),
    );
    await _micSub?.cancel();
    _micSub = stream.listen((chunk) {
      final channel = _channel;
      if (!_active && !_connecting) return;
      if (_muted || channel == null) return;
      if (chunk.isEmpty) return;
      channel.sink.add(
        jsonEncode(<String, dynamic>{
          'realtimeInput': <String, dynamic>{
            'audio': <String, dynamic>{
              'data': base64Encode(chunk),
              'mimeType': 'audio/pcm;rate=16000',
            },
          },
        }),
      );
    }, onError: (Object error) => _handleSocketError(error));
  }

  void _handleServerMessage(dynamic event) {
    if (!mounted) return;
    try {
      final raw = event is String ? event : utf8.decode(event as List<int>);
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      if (payload['type'] == 'ready') {
        if (!(_ready?.isCompleted ?? true)) _ready!.complete();
        return;
      }
      if (payload['type'] == 'error') {
        final message = payload['message']?.toString() ?? 'Error de voz.';
        if (!(_ready?.isCompleted ?? true))
          _ready!.completeError(StateError(message));
        _handleSocketError(StateError(message));
        return;
      }

      final content = payload['serverContent'];
      if (content is! Map) return;
      final input =
          (content['inputTranscription'] as Map?)?['text']?.toString().trim() ??
          '';
      final output =
          (content['outputTranscription'] as Map?)?['text']
              ?.toString()
              .trim() ??
          '';
      if (input.isNotEmpty) _userTurn = input;
      if (output.isNotEmpty) {
        _assistantTurn = output;
        if (_phase != 'Hablando') setState(() => _phase = 'Hablando');
      }

      final modelTurn = content['modelTurn'];
      final parts = modelTurn is Map && modelTurn['parts'] is List
          ? modelTurn['parts'] as List
          : const [];
      for (final part in parts) {
        if (part is! Map) continue;
        final inline = part['inlineData'];
        if (inline is Map && inline['data'] is String) {
          _playPcm24k(inline['data'] as String);
        }
      }

      if (content['turnComplete'] == true) {
        setState(() {
          if (_userTurn.isNotEmpty) _transcript.add('Tú: $_userTurn');
          if (_assistantTurn.isNotEmpty)
            _transcript.add('Numi: $_assistantTurn');
          if (_transcript.length > 8)
            _transcript.removeRange(0, _transcript.length - 8);
          _userTurn = '';
          _assistantTurn = '';
          _phase = 'Escuchando';
        });
      } else if (content['interrupted'] == true) {
        setState(() => _phase = 'Escuchando');
      } else if (input.isNotEmpty && output.isEmpty) {
        setState(() => _phase = 'Pensando');
      }
    } catch (error) {
      _handleSocketError(error);
    }
  }

  void _playPcm24k(String encoded) {
    try {
      final bytes = base64Decode(encoded);
      final sampleCount = bytes.lengthInBytes ~/ 2;
      if (sampleCount < 2) return;
      final input = ByteData.sublistView(bytes);
      const outputRate = 44100.0;
      const inputRate = 24000.0;
      final outputCount = (sampleCount * outputRate / inputRate).floor();
      final output = Float32List(outputCount);
      for (var i = 0; i < outputCount; i++) {
        final position = i * inputRate / outputRate;
        final left = position.floor().clamp(0, sampleCount - 1).toInt();
        final right = (left + 1).clamp(0, sampleCount - 1).toInt();
        final fraction = position - left;
        final a = input.getInt16(left * 2, Endian.little) / 32768.0;
        final b = input.getInt16(right * 2, Endian.little) / 32768.0;
        output[i] = (a + (b - a) * fraction).clamp(-1.0, 1.0);
      }
      _output.push(output);
    } catch (error) {
      _handleSocketError(error);
    }
  }

  Future<void> _toggleMute() async {
    if (!_active) return;
    if (!_muted) {
      _muted = true;
      await _micSub?.cancel();
      _micSub = null;
      try {
        await _recorder.stop();
      } catch (_) {}
      if (mounted) setState(() => _phase = 'Micrófono silenciado');
    } else {
      _muted = false;
      await _startMicrophone();
      if (mounted) setState(() => _phase = 'Escuchando');
    }
    if (mounted) setState(() {});
  }

  void _handleSocketError(Object error) {
    if (!mounted || _ending) return;
    setState(() {
      _error = error.toString().replaceFirst('Bad state: ', '');
      _phase = 'Llamada interrumpida';
    });
    unawaited(_endCall(showState: false));
  }

  Future<void> _endCall({bool showState = true}) {
    final pending = _endCallOperation;
    if (pending != null) return pending;
    final operation = _performEndCall(showState: showState);
    _endCallOperation = operation;
    return operation.whenComplete(() {
      if (identical(_endCallOperation, operation)) _endCallOperation = null;
    });
  }

  Future<void> _performEndCall({required bool showState}) async {
    if (_ending) return;
    _ending = true;
    _active = false;
    _connecting = false;
    try {
      await _micSub?.cancel();
    } catch (_) {}
    _micSub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    try {
      await _socketSub?.cancel();
    } catch (_) {}
    _socketSub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    if (_outputInitialized) {
      _output.uninit();
      _outputInitialized = false;
    }
    _ending = false;
    if (mounted && showState) {
      setState(() {
        _active = false;
        _connecting = false;
        _muted = false;
        _phase = 'Llamada finalizada';
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeVoiceResources());
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _disposeVoiceResources() async {
    await _endCall(showState: false);
    try {
      await _recorder.dispose();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final orb = compact
        ? math.min(MediaQuery.sizeOf(context).width * .64, 260.0)
        : 300.0;
    final active = _active || _connecting;
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 18, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      await _endCall(showState: false);
                      if (!mounted) return;
                      navigator.pop();
                    },
                    icon: const Icon(
                      LucideIcons.arrowLeft,
                      color: Colors.white,
                    ),
                    tooltip: 'Volver al chat',
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Numi Voice',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    LucideIcons.audioLines,
                    color: Color(0xFF58A6FF),
                    size: 20,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, _) {
                          final wave = math.sin(_pulse.value * math.pi * 2);
                          final scale =
                              1 + (active ? wave * .035 : wave * .012);
                          return Transform.scale(
                            scale: scale,
                            child: Container(
                              width: orb,
                              height: orb,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const RadialGradient(
                                  colors: [
                                    Color(0xFFFFFFFF),
                                    Color(0xFFE7EEF8),
                                    Color(0xFF9AAFC9),
                                    Color(0xFF182130),
                                  ],
                                  stops: [0, .38, .72, 1],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF4D8DFF,
                                    ).withValues(alpha: active ? .22 : .09),
                                    blurRadius: active ? 72 : 38,
                                    spreadRadius: active ? 10 : 2,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Icon(
                                  LucideIcons.audioLines,
                                  color: const Color(0xFF15243A),
                                  size: orb * .25,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 30),
                      Text(
                        _phase,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF7676),
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (_transcript.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Container(
                          constraints: const BoxConstraints(maxWidth: 640),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141414),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFF292929)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _transcript
                                .take(6)
                                .map(
                                  (line) => Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      line,
                                      style: const TextStyle(
                                        color: Color(0xFFE5E7EB),
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, compact ? 24 : 30),
              child: active
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _VoiceControl(
                          icon: _muted ? LucideIcons.micOff : LucideIcons.mic,
                          label: _muted ? 'Activar micrófono' : 'Silenciar',
                          onTap: _toggleMute,
                        ),
                        const SizedBox(width: 38),
                        _VoiceControl(
                          icon: LucideIcons.phoneOff,
                          label: 'Finalizar llamada',
                          danger: true,
                          onTap: () async {
                            await _endCall();
                          },
                        ),
                      ],
                    )
                  : FilledButton.icon(
                      onPressed: _connecting ? null : _startCall,
                      icon: const Icon(LucideIcons.phone),
                      label: const Text('Iniciar llamada'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1687FF),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 17,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceControl extends StatelessWidget {
  const _VoiceControl({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Material(
        color: danger ? const Color(0xFFFF4D4D) : const Color(0xFF1A1A1A),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 60,
            height: 60,
            child: Icon(icon, color: Colors.white, size: 23),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        label,
        style: const TextStyle(color: Color(0xFFB9B9B9), fontSize: 11),
      ),
    ],
  );
}
