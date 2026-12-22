import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/* The names are historical and misleading, and are kept because they are the
storage keys already written on devices:
  accessToken    → AccessToken (merchant email/password login)
  refreshToken    → RefreshToken used for refresh the accessToken with /auth/refresh
  user    → ProfileToken of the cashier logged in with a PIN
  license → store_id of the selected shop (not a token) */
enum TokenType { accessToken, refreshToken, user, license }

class TokensResponse {
  final String accessToken;
  final String refreshToken;

  TokensResponse({
    required this.accessToken,
    required this.refreshToken,
  });

  factory TokensResponse.fromJson(Map<String, dynamic> json) {
    return TokensResponse(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
    );
  }

  @override
  String toString() =>
      'TokensResponse(accessToken: $accessToken, refreshToken: $refreshToken)';
}

class TokenService {
  static FlutterSecureStorage _storage = const FlutterSecureStorage();

  @visibleForTesting
  static set storage(FlutterSecureStorage s) => _storage = s;

  static const _keys = {
    TokenType.accessToken: 'accessToken',
    TokenType.refreshToken: 'refreshToken',
    TokenType.user: 'userToken',
    TokenType.license: 'licenseToken',
  };

  static Future<void> saveToken(TokenType type, String token) =>
      _storage.write(key: _keys[type]!, value: token);

  static Future<String?> getToken(TokenType type) => _storage.read(key: _keys[type]!);

  static Future<void> deleteToken(TokenType type) => _storage.delete(key: _keys[type]!);

  static Future<void> clearAll() async {
    for (final type in TokenType.values) {
      await deleteToken(type);
    }
  }
}
