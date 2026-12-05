import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'api_exception.dart';
import 'token_service.dart';

enum AuthTokenType { access, profile, none }

class RefreshedSessionTokens {
  final String accessToken;
  final String? refreshToken;

  const RefreshedSessionTokens({
    required this.accessToken,
    this.refreshToken,
  });
}

class ApiClient {
  static String get baseUrl {
    try {
      final env = dotenv.env['BACKEND_URL'];
      if (env != null && env.isNotEmpty) return env;
    } catch (_) {}
    return Platform.isAndroid ? 'http://10.0.2.2:8000' : 'http://127.0.0.1:8000';
  }

  static http.Client client = http.Client();

  static final Map<String, Future<RefreshedSessionTokens?>> _inflightRefreshes =
  {};

  static String _refreshLockKey(String refreshToken, String? sessionKey) {
    return sessionKey != null ? '$sessionKey:$refreshToken' : refreshToken;
  }

  static Future<RefreshedSessionTokens?> _performRefresh(
      String refreshToken,
      ) async {
    try {
      final response = await client
          .post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'refresh_token': refreshToken}),
      )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = _tryDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;

      final newAccessToken = decoded['accessToken'];
      if (newAccessToken is! String || newAccessToken.isEmpty) {
        return null;
      }

      final newRefreshToken = decoded['refreshToken'];
      return RefreshedSessionTokens(
        accessToken: newAccessToken,
        refreshToken: newRefreshToken is String ? newRefreshToken : null,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<RefreshedSessionTokens?> _runRefreshAndPersist({
    required String refreshToken,
    required bool persistTokens,
    Future<void> Function(RefreshedSessionTokens tokens)? onTokensRefreshed,
    Future<void> Function()? onSessionCleared,
  }) async {
    final result = await _performRefresh(refreshToken);

    if (result == null) {
      if (persistTokens) {
        try {
          await TokenService.deleteToken(TokenType.accessToken);
          await TokenService.deleteToken(TokenType.refreshToken);
        } catch (_) {}
      }
      if (onSessionCleared != null) {
        await onSessionCleared();
      }
      return null;
    }

    if (persistTokens) {
      try {
        await TokenService.saveToken(TokenType.accessToken, result.accessToken);
        if (result.refreshToken != null && result.refreshToken!.isNotEmpty) {
          await TokenService.saveToken(
            TokenType.refreshToken,
            result.refreshToken!,
          );
        }
      } catch (_) {}
    }

    if (onTokensRefreshed != null) {
      await onTokensRefreshed(result);
    }

    return result;
  }

  static Future<RefreshedSessionTokens?> refreshAccessTokenForSession({
    String? refreshToken,
    String? sessionKey,
    bool persistTokens = true,
    Future<void> Function(RefreshedSessionTokens tokens)? onTokensRefreshed,
    Future<void> Function()? onSessionCleared,
  }) async {
    final effectiveRefreshToken =
        refreshToken ?? await TokenService.getToken(TokenType.refreshToken);

    if (effectiveRefreshToken == null || effectiveRefreshToken.isEmpty) {
      if (persistTokens) {
        try {
          await TokenService.deleteToken(TokenType.accessToken);
          await TokenService.deleteToken(TokenType.refreshToken);
        } catch (_) {}
      }
      if (onSessionCleared != null) {
        await onSessionCleared();
      }
      return null;
    }

    final lockKey = _refreshLockKey(effectiveRefreshToken, sessionKey);
    var future = _inflightRefreshes[lockKey];

    if (future == null) {
      future = _runRefreshAndPersist(
        refreshToken: effectiveRefreshToken,
        persistTokens: persistTokens,
        onTokensRefreshed: onTokensRefreshed,
        onSessionCleared: onSessionCleared,
      ).whenComplete(() {
        _inflightRefreshes.remove(lockKey);
      });
      _inflightRefreshes[lockKey] = future;
    }

    return future;
  }

  static Future<dynamic> request(
      String method,
      String path, {
        String? token,
        String? refreshToken,
        String? sessionKey,
        Object? body,
        String errorMessage = 'Une erreur est survenue',
        AuthTokenType tokenType = AuthTokenType.access,
        bool retryOnUnauthorized = true,
        bool isRetry = false,
        bool persistTokens = true,
        Future<void> Function(RefreshedSessionTokens tokens)? onTokensRefreshed,
        Future<void> Function()? onSessionCleared,
      }) async {
    String? activeToken = token;

    if (tokenType == AuthTokenType.access && !isRetry) {
      activeToken ??= await TokenService.getToken(TokenType.accessToken);

      if (activeToken == null || activeToken.isEmpty) {
        final refreshed = await refreshAccessTokenForSession(
          refreshToken: refreshToken,
          sessionKey: sessionKey,
          persistTokens: persistTokens,
          onTokensRefreshed: onTokensRefreshed,
          onSessionCleared: onSessionCleared,
        );
        if (refreshed == null) {
          throw ApiException(
            'Session expirée. Reconnectez-vous.',
            statusCode: 401,
          );
        }
        activeToken = refreshed.accessToken;
      }
    }

    if (tokenType == AuthTokenType.profile &&
        (activeToken == null || activeToken.isEmpty)) {
      throw ApiException(
        'Session boutique expirée. Reconnectez-vous avec votre PIN.',
        statusCode: 401,
      );
    }

    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    if (activeToken != null && activeToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $activeToken';
    }

    final req = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers.addAll(headers);
    if (body != null) req.body = jsonEncode(body);

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await client.send(req).timeout(const Duration(seconds: 15)),
      );
    } on TimeoutException {
      throw ApiException('Le serveur ne répond pas');
    } on SocketException {
      throw ApiException('Impossible de joindre le serveur');
    }

    if (tokenType == AuthTokenType.access &&
        response.statusCode == 401 &&
        retryOnUnauthorized &&
        !isRetry &&
        path != '/auth/refresh') {
      final refreshed = await refreshAccessTokenForSession(
        refreshToken: refreshToken,
        sessionKey: sessionKey,
        persistTokens: persistTokens,
        onTokensRefreshed: onTokensRefreshed,
        onSessionCleared: onSessionCleared,
      );

      if (refreshed != null) {
        return request(
          method,
          path,
          token: refreshed.accessToken,
          refreshToken: refreshed.refreshToken ?? refreshToken,
          sessionKey: sessionKey,
          body: body,
          errorMessage: errorMessage,
          tokenType: tokenType,
          retryOnUnauthorized: retryOnUnauthorized,
          isRetry: true,
          persistTokens: persistTokens,
          onTokensRefreshed: onTokensRefreshed,
          onSessionCleared: onSessionCleared,
        );
      }
    }

    final decoded = _tryDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (tokenType == AuthTokenType.profile && response.statusCode == 401) {
        throw ApiException(
          'Session boutique expirée. Reconnectez-vous avec votre PIN.',
          statusCode: 401,
        );
      }
      final message = decoded is Map && decoded['error'] is String
          ? decoded['error'] as String
          : errorMessage;
      throw ApiException(message, statusCode: response.statusCode);
    }
    return decoded;
  }

  static dynamic _tryDecode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static List<dynamic> asList(dynamic data) => data is List ? data : <dynamic>[];
}