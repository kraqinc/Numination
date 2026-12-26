import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'env.dart';

class HomeServerException implements Exception {
  const HomeServerException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Cliente de solo lectura para el servidor físico del Redmi A3.
/// No reemplaza ApiClient ni la API principal de Supabase.
class HomeServerClient {
  static const Duration _timeout = Duration(seconds: 6);

  static Uri _uri(String path) {
    final raw = Env.homeServerBaseUrl.trim().replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    final base = Uri.tryParse(raw);

    if (base == null ||
        base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const HomeServerException(
        -1,
        'NUMINATION_HOME_SERVER_URL debe ser una URL HTTPS válida.',
      );
    }

    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return base.replace(
      path: '$basePath$normalizedPath',
      query: null,
      fragment: null,
    );
  }

  static Future<Map<String, dynamic>> _get(String path) async {
    try {
      final response = await http
          .get(
            _uri(path),
            headers: const <String, String>{
              'Accept': 'application/json',
            },
          )
          .timeout(_timeout);

      dynamic decoded;
      try {
        decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      } catch (_) {
        throw HomeServerException(
          response.statusCode,
          'El servidor doméstico devolvió una respuesta JSON no válida.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HomeServerException(
          response.statusCode,
          'El servidor doméstico respondió HTTP ${response.statusCode}.',
        );
      }

      if (decoded is! Map) {
        throw HomeServerException(
          502,
          'El servidor doméstico devolvió un formato inesperado.',
        );
      }

      return Map<String, dynamic>.from(decoded);
    } on HomeServerException {
      rethrow;
    } on TimeoutException {
      throw const HomeServerException(
        504,
        'El servidor doméstico no respondió dentro del tiempo límite.',
      );
    } catch (_) {
      throw const HomeServerException(
        -1,
        'No se pudo conectar con el servidor doméstico del Redmi A3.',
      );
    }
  }

  static Future<Map<String, dynamic>> health() => _get('/health');

  static Future<Map<String, dynamic>> info() => _get('/api/v1/info');

  static Future<Map<String, dynamic>> network() => _get('/api/v1/network');
}
