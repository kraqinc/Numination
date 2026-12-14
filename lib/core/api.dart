import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'env.dart';
import 'error_messages.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? code;

  const ApiException(this.statusCode, this.message, {this.code});

  @override
  String toString() => message;
}

class ApiRequestCancelled implements Exception {
  const ApiRequestCancelled();

  @override
  String toString() => 'ApiRequestCancelled';
}

/// Token para cancelar UNA solicitud concreta.
/// No cancela accidentalmente las solicitudes de otras pantallas.
class ApiCancelToken {
  bool _cancelled = false;
  http.Client? _client;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;

    _cancelled = true;
    _client?.close();
    _client = null;
  }

  void _attach(http.Client client) {
    if (_cancelled) {
      client.close();
      return;
    }

    _client = client;
  }

  void _detach(http.Client client) {
    if (identical(_client, client)) {
      _client = null;
    }
  }
}

class _CachedModuleGet {
  _CachedModuleGet(this.future);

  final Future<http.Response> future;
  DateTime? expiresAt;
}

class ApiClient {
  static const _delays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  static String? _token;
  static String? _timezone;
  static Future<void> Function()? _accountSuspensionHandler;

  static void setAccountSuspensionHandler(Future<void> Function()? handler) {
    _accountSuspensionHandler = handler;
  }

  static void setTimezone(String? timezone) {
    final normalized = timezone?.trim();
    _timezone = normalized == null || normalized.isEmpty ? null : normalized;
    _clearModuleGetCache();
  }

  static const Duration _moduleGetCacheTtl = Duration(seconds: 30);

  static const Set<String> _moduleGetCacheablePaths = <String>{
    '/credits',
    '/modes',
    '/projects',
    '/chats',
    '/memory',
    '/notifications',
    '/integrations',
    '/artifacts',
  };

  static final Map<String, _CachedModuleGet> _moduleGetCache = {};

  static void _clearModuleGetCache() => _moduleGetCache.clear();

  static void _invalidateModuleGetCacheForMutation(String path) {
    final normalized = path.split('?').first;

    if (normalized.startsWith('/ai/chat') ||
        normalized.startsWith('/ai/coder')) {
      _moduleGetCache.remove('/credits');
      _moduleGetCache.remove('/chats');
    } else if (normalized.startsWith('/projects') ||
        normalized.startsWith('/chats')) {
      _moduleGetCache.remove('/projects');
      _moduleGetCache.remove('/chats');
    } else if (normalized.startsWith('/memory')) {
      _moduleGetCache.remove('/memory');
    } else if (normalized.startsWith('/notifications')) {
      _moduleGetCache.remove('/notifications');
    } else if (normalized.startsWith('/integrations')) {
      _moduleGetCache.remove('/integrations');
    } else if (normalized.startsWith('/artifacts')) {
      _moduleGetCache.remove('/artifacts');
    } else if (normalized.startsWith('/credits') ||
        normalized.startsWith('/billing') ||
        normalized.startsWith('/payments') ||
        normalized.startsWith('/paypal')) {
      _moduleGetCache.remove('/credits');
    } else if (normalized.startsWith('/auth')) {
      _clearModuleGetCache();
    }
  }

  static Future<void> _markModuleGetCacheReady(
    String path,
    _CachedModuleGet entry,
  ) async {
    try {
      final response = await entry.future;
      if (!identical(_moduleGetCache[path], entry)) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        entry.expiresAt = DateTime.now().add(_moduleGetCacheTtl);
      } else {
        _moduleGetCache.remove(path);
      }
    } catch (_) {
      if (identical(_moduleGetCache[path], entry)) {
        _moduleGetCache.remove(path);
      }
    }
  }

  static void setLanguageCode(String languageCode) =>
      AppErrorMessages.setLanguageCode(languageCode);

  static String friendlyMessage(
    int statusCode,
    String? message, {
    String? code,
  }) => AppErrorMessages.fromServer(
    statusCode: statusCode,
    rawMessage: message,
    code: code,
  );

  static void setToken(String? token) {
    _clearModuleGetCache();
    final normalized = token?.trim();
    _token = normalized == null || normalized.isEmpty ? null : normalized;
  }

  static Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (Env.supabasePublishableKey.trim().isNotEmpty)
      'apikey': Env.supabasePublishableKey.trim(),
    if (_token != null) 'Authorization': 'Bearer $_token',
    'X-Numination-Timezone': ?_timezone,
  };

  static Uri _uri(String path) {
    final base = Env.apiBaseUrl.trim();
    final parsedBase = Uri.tryParse(base);

    if (parsedBase == null ||
        parsedBase.scheme != 'https' ||
        parsedBase.host.isEmpty ||
        parsedBase.userInfo.isNotEmpty ||
        parsedBase.hasQuery ||
        parsedBase.hasFragment) {
      throw ApiException(-1, AppErrorMessages.configurationError);
    }

    final normalizedBase = parsedBase.toString().replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    final normalizedPath = path.startsWith('/') ? path : '/$path';

    return Uri.parse('$normalizedBase$normalizedPath');
  }

  static Future<http.Response> _send(
    Future<http.Response> Function(http.Client client) request, {
    required bool retryable,
    ApiCancelToken? cancelToken,
    Duration timeout = const Duration(seconds: 35),
  }) async {
    Object? lastError;
    final maxAttempts = retryable ? 4 : 1;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (cancelToken?.isCancelled ?? false) {
        throw const ApiRequestCancelled();
      }

      final client = http.Client();
      cancelToken?._attach(client);

      try {
        if (cancelToken?.isCancelled ?? false) {
          throw const ApiRequestCancelled();
        }

        return await request(client).timeout(timeout);
      } on ApiRequestCancelled {
        rethrow;
      } catch (error) {
        if (cancelToken?.isCancelled ?? false) {
          throw const ApiRequestCancelled();
        }

        lastError = error;
      } finally {
        cancelToken?._detach(client);
        client.close();
      }

      if (cancelToken?.isCancelled ?? false) {
        throw const ApiRequestCancelled();
      }

      if (retryable && attempt < maxAttempts - 1) {
        await Future<void>.delayed(_delays[attempt]);

        if (cancelToken?.isCancelled ?? false) {
          throw const ApiRequestCancelled();
        }
      }
    }

    final timedOut = lastError is TimeoutException;
    throw ApiException(
      timedOut ? 504 : -1,
      timedOut
          ? AppErrorMessages.requestTimedOut
          : AppErrorMessages.connectionFailure,
    );
  }

  static Uri _functionUri(String functionName) {
    if (!RegExp(r'^[a-z0-9-]{1,64}$').hasMatch(functionName)) {
      throw const ApiException(-1, 'Nombre de función no válido.');
    }

    final base = Uri.tryParse(Env.supabaseUrl.trim());
    if (base == null ||
        base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw ApiException(-1, AppErrorMessages.configurationError);
    }

    return base.replace(
      path: '/functions/v1/$functionName',
      query: null,
      fragment: null,
    );
  }

  /// Invoca una Edge Function Supabase independiente del router /api.
  /// No reintenta porque la operación puede crear o modificar recursos.
  static Future<http.Response> postFunction(
    String functionName,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 120),
  }) {
    final publishableKey = Env.supabasePublishableKey.trim();
    if (publishableKey.isEmpty) {
      throw ApiException(-1, AppErrorMessages.configurationError);
    }

    final uri = _functionUri(functionName);
    final headers = <String, String>{..._headers, 'apikey': publishableKey};

    return _send(
      (client) => client.post(uri, headers: headers, body: jsonEncode(body)),
      retryable: false,
      timeout: timeout,
    );
  }

  static Future<http.Response> get(String path) {
    if (!_moduleGetCacheablePaths.contains(path)) {
      return _send(
        (client) => client.get(_uri(path), headers: _headers),
        retryable: true,
      );
    }

    final now = DateTime.now();
    final cached = _moduleGetCache[path];

    if (cached != null) {
      final expiresAt = cached.expiresAt;

      // Si ya se está cargando, las pantallas comparten la misma petición.
      if (expiresAt == null || now.isBefore(expiresAt)) {
        return cached.future;
      }

      _moduleGetCache.remove(path);
    }

    final future = _send(
      (client) => client.get(_uri(path), headers: _headers),
      retryable: true,
    );

    final entry = _CachedModuleGet(future);
    _moduleGetCache[path] = entry;
    unawaited(_markModuleGetCacheReady(path, entry));
    return future;
  }

  static Future<http.Response> post(String path, [Map<String, dynamic>? body]) {
    _invalidateModuleGetCacheForMutation(path);
    return _send(
      (client) => client.post(
        _uri(path),
        headers: _headers,
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
      retryable: false,
    );
  }

  /// POST cancelable para generación del modelo, tanto Chat como Coder.
  static Future<http.Response> postCancelable(
    String path,
    Map<String, dynamic> body,
    ApiCancelToken token, {
    Duration timeout = const Duration(seconds: 35),
  }) {
    _invalidateModuleGetCacheForMutation(path);
    return _send(
      (client) =>
          client.post(_uri(path), headers: _headers, body: jsonEncode(body)),
      retryable: false,
      cancelToken: token,
      timeout: timeout,
    );
  }

  static String _newIdempotencyKey() {
    final random = Random.secure();
    return List<int>.generate(
      16,
      (_) => random.nextInt(256),
    ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<Map<String, dynamic>> _createQueuedJob(
    String path,
    Map<String, dynamic> body,
    ApiCancelToken? token,
  ) async {
    final idempotencyKey = _newIdempotencyKey();
    final response = await _send(
      (client) => client.post(
        _uri(path),
        headers: <String, String>{
          ..._headers,
          'Idempotency-Key': idempotencyKey,
        },
        body: jsonEncode(body),
      ),
      // Repetir con la misma clave no crea otro trabajo si se pierde
      // la respuesta HTTP de aceptación.
      retryable: true,
      cancelToken: token,
      timeout: const Duration(seconds: 35),
    );

    final decoded = decode(response);
    if (decoded is! Map) {
      throw ApiException(502, AppErrorMessages.invalidResponse);
    }

    final accepted = Map<String, dynamic>.from(decoded);
    final jobId = accepted['jobId']?.toString() ?? '';
    if (response.statusCode != 202 || jobId.isEmpty) {
      throw ApiException(502, AppErrorMessages.invalidResponse);
    }
    return accepted;
  }

  static Future<Map<String, dynamic>> _waitForQueuedJob(
    String jobId,
    ApiCancelToken? token, {
    Duration maxWait = const Duration(minutes: 10),
    int initialPollMs = 1500,
  }) async {
    final deadline = DateTime.now().add(maxWait);
    final pollDelay = Duration(
      milliseconds: initialPollMs.clamp(750, 5000).toInt(),
    );

    while (DateTime.now().isBefore(deadline)) {
      if (token?.isCancelled ?? false) {
        throw const ApiRequestCancelled();
      }

      await Future<void>.delayed(pollDelay);
      if (token?.isCancelled ?? false) {
        throw const ApiRequestCancelled();
      }

      final response = await _send(
        (client) => client.get(
          _uri('/ai/jobs/${Uri.encodeComponent(jobId)}'),
          headers: _headers,
        ),
        retryable: true,
        cancelToken: token,
        timeout: const Duration(seconds: 20),
      );
      final decoded = decode(response);
      if (decoded is! Map) {
        throw ApiException(502, AppErrorMessages.invalidResponse);
      }

      final snapshot = Map<String, dynamic>.from(decoded);
      final status = snapshot['status']?.toString();

      if (status == 'completed') {
        final result = snapshot['result'];
        if (result is! Map) {
          throw ApiException(502, AppErrorMessages.invalidResponse);
        }
        return Map<String, dynamic>.from(result);
      }

      if (status == 'failed' || status == 'cancelled') {
        final failure = snapshot['error'];
        final details = failure is Map
            ? Map<String, dynamic>.from(failure)
            : <String, dynamic>{};
        throw ApiException(
          503,
          AppErrorMessages.fromServer(
            statusCode: 503,
            rawMessage: details['message']?.toString(),
            code: details['code']?.toString(),
          ),
        );
      }

      if (status != 'queued' && status != 'processing') {
        throw ApiException(502, AppErrorMessages.invalidResponse);
      }
    }

    throw const ApiException(
      504,
      'El trabajo sigue en cola. No vuelvas a enviarlo inmediatamente: puede continuar ejecutándose.',
    );
  }

  static Future<http.Response> _postQueued(
    String path,
    Map<String, dynamic> body, {
    ApiCancelToken? token,
    Duration maxWait = const Duration(minutes: 10),
  }) async {
    _invalidateModuleGetCacheForMutation(path);
    final accepted = await _createQueuedJob(path, body, token);
    final jobId = accepted['jobId']!.toString();
    final pollAfterMs = (accepted['pollAfterMs'] as num?)?.toInt() ?? 1500;
    final result = await _waitForQueuedJob(
      jobId,
      token,
      maxWait: maxWait,
      initialPollMs: pollAfterMs,
    );

    return http.Response(
      jsonEncode(result),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  }

  /// Encola una solicitud y espera el resultado durable desde /ai/jobs/:id.
  static Future<http.Response> postQueued(
    String path,
    Map<String, dynamic> body, {
    Duration maxWait = const Duration(minutes: 10),
  }) {
    return _postQueued(path, body, maxWait: maxWait);
  }

  /// Igual que postQueued, con cancelación del seguimiento desde la pantalla.
  /// Detener el polling no cancela un trabajo que el worker ya esté ejecutando.
  static Future<http.Response> postQueuedCancelable(
    String path,
    Map<String, dynamic> body,
    ApiCancelToken token, {
    Duration maxWait = const Duration(minutes: 10),
  }) {
    return _postQueued(path, body, token: token, maxWait: maxWait);
  }

  /// Encola Coder y entrega el texto parcial real que publica la API mientras el worker genera.
  static Stream<Map<String, dynamic>> postQueuedProgress(
    String path,
    Map<String, dynamic> body,
    ApiCancelToken token, {
    Duration maxWait = const Duration(minutes: 10),
    Duration pollInterval = const Duration(milliseconds: 800),
  }) async* {
    _invalidateModuleGetCacheForMutation(path);
    if (token.isCancelled) throw const ApiRequestCancelled();

    final accepted = await _createQueuedJob(path, body, token);
    final jobId = accepted['jobId']?.toString() ?? '';
    if (jobId.isEmpty) {
      throw ApiException(502, AppErrorMessages.invalidResponse);
    }
    yield {
      'event': 'status',
      'data': <String, dynamic>{'stage': 'queued'},
    };

    final deadline = DateTime.now().add(maxWait);
    var delivered = '';
    final delay = pollInterval < const Duration(milliseconds: 500)
        ? const Duration(milliseconds: 500)
        : pollInterval;

    while (DateTime.now().isBefore(deadline)) {
      if (token.isCancelled) throw const ApiRequestCancelled();
      await Future<void>.delayed(delay);
      if (token.isCancelled) throw const ApiRequestCancelled();

      final response = await _send(
        (client) => client.get(
          _uri('/ai/jobs/${Uri.encodeComponent(jobId)}'),
          headers: _headers,
        ),
        retryable: true,
        cancelToken: token,
        timeout: const Duration(seconds: 20),
      );
      final decoded = decode(response);
      if (decoded is! Map) {
        throw ApiException(502, AppErrorMessages.invalidResponse);
      }
      final snapshot = Map<String, dynamic>.from(decoded);
      final status = snapshot['status']?.toString();
      final partial = snapshot['streamText']?.toString() ?? '';

      if (partial.isNotEmpty) {
        if (!partial.startsWith(delivered)) {
          throw ApiException(
            502,
            'El flujo de Coder se reinició inesperadamente.',
          );
        }
        if (partial.length > delivered.length) {
          final delta = partial.substring(delivered.length);
          delivered = partial;
          yield {
            'event': 'delta',
            'data': <String, dynamic>{'text': delta},
          };
        }
      }

      if (status == 'completed') {
        final result = snapshot['result'];
        if (result is! Map) {
          throw ApiException(502, AppErrorMessages.invalidResponse);
        }
        final finalResult = Map<String, dynamic>.from(result);
        final finalText = finalResult['response']?.toString() ?? '';
        if (finalText.isNotEmpty &&
            finalText.startsWith(delivered) &&
            finalText.length > delivered.length) {
          final delta = finalText.substring(delivered.length);
          delivered = finalText;
          yield {
            'event': 'delta',
            'data': <String, dynamic>{'text': delta},
          };
        }
        yield {'event': 'done', 'data': finalResult};
        return;
      }

      if (status == 'failed' || status == 'cancelled') {
        final failure = snapshot['error'];
        final details = failure is Map
            ? Map<String, dynamic>.from(failure)
            : <String, dynamic>{};
        throw ApiException(
          503,
          AppErrorMessages.fromServer(
            statusCode: 503,
            rawMessage: details['message']?.toString(),
            code: details['code']?.toString(),
          ),
        );
      }
      if (status != 'queued' && status != 'processing') {
        throw ApiException(502, AppErrorMessages.invalidResponse);
      }
    }

    throw const ApiException(
      504,
      'Coder sigue procesando la solicitud. El trabajo continúa en segundo plano.',
    );
  }

  /// Conserva el contrato de eventos de Chat: status y un evento done final.
  static Stream<Map<String, dynamic>> postQueuedSse(
    String path,
    Map<String, dynamic> body,
    ApiCancelToken token, {
    Duration maxWait = const Duration(minutes: 10),
  }) async* {
    _invalidateModuleGetCacheForMutation(path);
    final accepted = await _createQueuedJob(path, body, token);
    yield {
      'event': 'status',
      'data': <String, dynamic>{'stage': 'queued'},
    };

    final result = await _waitForQueuedJob(
      accepted['jobId']!.toString(),
      token,
      maxWait: maxWait,
      initialPollMs: (accepted['pollAfterMs'] as num?)?.toInt() ?? 1500,
    );
    yield {'event': 'done', 'data': result};
  }

  /// POST que consume Server-Sent Events para renderizar las respuestas sin esperar al JSON completo.
  /// Cada elemento contiene `event` (nombre SSE) y `data` (JSON del evento).
  static Stream<Map<String, dynamic>> postSse(
    String path,
    Map<String, dynamic> body,
    ApiCancelToken token,
  ) async* {
    _invalidateModuleGetCacheForMutation(path);
    if (token.isCancelled) throw const ApiRequestCancelled();

    final client = http.Client();
    token._attach(client);

    try {
      final request = http.Request('POST', _uri(path))
        ..headers.addAll(_headers)
        ..headers['Accept'] = 'text/event-stream'
        ..body = jsonEncode(body);

      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 35));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final bodyText = await response.stream.bytesToString();
        dynamic decoded;
        try {
          decoded = bodyText.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(bodyText);
        } catch (_) {
          decoded = <String, dynamic>{};
        }
        final rawMessage = decoded is Map
            ? '${decoded['error'] ?? decoded['message'] ?? ''}'
            : '';
        final code = decoded is Map ? decoded['code']?.toString() : null;
        throw ApiException(
          response.statusCode,
          AppErrorMessages.fromServer(
            statusCode: response.statusCode,
            rawMessage: rawMessage,
            code: code,
          ),
        );
      }

      final contentType = response.headers['content-type'] ?? '';
      if (!contentType.toLowerCase().contains('text/event-stream')) {
        final bodyText = await response.stream.bytesToString();
        dynamic decoded;
        try {
          decoded = jsonDecode(bodyText);
        } catch (_) {
          throw ApiException(502, AppErrorMessages.invalidResponse);
        }
        if (decoded is! Map) {
          throw ApiException(502, AppErrorMessages.invalidResponse);
        }
        yield {'event': 'done', 'data': Map<String, dynamic>.from(decoded)};
        return;
      }

      var eventName = 'message';
      final dataLines = <String>[];

      await for (final line
          in response.stream
              .timeout(const Duration(seconds: 45))
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        if (token.isCancelled) throw const ApiRequestCancelled();

        if (line.isEmpty) {
          if (dataLines.isNotEmpty) {
            final rawData = dataLines.join('\n');
            dynamic payload;
            try {
              payload = jsonDecode(rawData);
            } catch (_) {
              payload = <String, dynamic>{'raw': rawData};
            }
            yield {
              'event': eventName,
              'data': payload is Map
                  ? Map<String, dynamic>.from(payload)
                  : <String, dynamic>{'value': payload},
            };
          }
          eventName = 'message';
          dataLines.clear();
          continue;
        }

        if (line.startsWith('event:')) {
          eventName = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          dataLines.add(line.substring(5).replaceFirst(RegExp(r'^ '), ''));
        }
      }

      if (dataLines.isNotEmpty) {
        final rawData = dataLines.join('\n');
        dynamic payload;
        try {
          payload = jsonDecode(rawData);
        } catch (_) {
          payload = <String, dynamic>{'raw': rawData};
        }
        yield {
          'event': eventName,
          'data': payload is Map
              ? Map<String, dynamic>.from(payload)
              : <String, dynamic>{'value': payload},
        };
      }
    } on ApiRequestCancelled {
      rethrow;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      if (token.isCancelled) throw const ApiRequestCancelled();
      throw ApiException(504, AppErrorMessages.requestTimedOut);
    } catch (_) {
      if (token.isCancelled) throw const ApiRequestCancelled();
      throw ApiException(-1, AppErrorMessages.connectionFailure);
    } finally {
      token._detach(client);
      client.close();
    }
  }

  static Future<http.Response> put(String path, [Map<String, dynamic>? body]) {
    _invalidateModuleGetCacheForMutation(path);
    return _send(
      (client) => client.put(
        _uri(path),
        headers: _headers,
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
      retryable: false,
    );
  }

  static Future<http.Response> patch(
    String path, [
    Map<String, dynamic>? body,
  ]) {
    _invalidateModuleGetCacheForMutation(path);
    return _send(
      (client) => client.patch(
        _uri(path),
        headers: _headers,
        body: jsonEncode(body ?? <String, dynamic>{}),
      ),
      retryable: false,
    );
  }

  static Future<http.Response> delete(String path) {
    _invalidateModuleGetCacheForMutation(path);
    return _send(
      (client) => client.delete(_uri(path), headers: _headers),
      retryable: false,
    );
  }

  static dynamic decode(http.Response response) {
    dynamic data;
    var invalidJson = false;

    try {
      data = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } catch (_) {
      data = <String, dynamic>{};
      invalidJson = response.body.trim().isNotEmpty;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final rawMessage = data is Map
          ? '${data['error'] ?? data['message'] ?? ''}'
          : '';
      final code = data is Map ? data['code']?.toString() : null;
      if (code == 'ACCOUNT_SUSPENDED') {
        final handler = _accountSuspensionHandler;
        if (handler != null) unawaited(handler());
      }
      throw ApiException(
        response.statusCode,
        AppErrorMessages.fromServer(
          statusCode: response.statusCode,
          rawMessage: rawMessage,
          code: code,
        ),
        code: code,
      );
    }

    if (invalidJson) {
      throw ApiException(502, AppErrorMessages.invalidResponse);
    }

    return data;
  }
}
