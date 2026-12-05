import 'package:flutter/cupertino.dart';

import 'api_client.dart';
import 'api_exception.dart';
import "token_service.dart";


/* Merchant account operations (AccountToken). */
class AccountService {
  static Future<TokensResponse> register(String name, String email, String password) async {
    final data = await ApiClient.request(
      'POST',
      tokenType:  AuthTokenType.none,
      '/auth/register',
      body: {'name': name, 'email': email, 'password': password},
      errorMessage: 'Impossible de créer le compte',
    );
    if (data is! Map<String, dynamic>) {
      throw ApiException('Unexpected server response');
    }
    debugPrint(data.toString());

    return TokensResponse.fromJson(data);
  }

  static Future<TokensResponse> login(String email, String password) async {
    final data = await ApiClient.request(
      'POST',
      tokenType:  AuthTokenType.none,
      '/auth/login',
      body: {'email': email, 'password': password},
      errorMessage: 'Échec de la connexion. Vérifiez vos identifiants.',
    );
    if (data is! Map<String, dynamic>) {
      throw ApiException('Unexpected server response');
    }
    debugPrint(data.toString());

    return TokensResponse.fromJson(data);
  }

  static Future<Map<String, dynamic>> getAccount(String token) async {
    final data = await ApiClient.request(
      'GET',
      tokenType:  AuthTokenType.access,
      '/account',
      token: token,
      errorMessage: 'Impossible de récupérer le compte',
    );
    return (data as Map).cast<String, dynamic>();
  }

  // The backend binds `email` as required on update, so both fields are always sent.
  static Future<void> updateAccount(String token, {required String name, required String email}) async {
    await ApiClient.request(
      'PUT',
      tokenType:  AuthTokenType.access,
      '/account',
      token: token,
      body: {'name': name, 'email': email},
      errorMessage: 'Impossible de modifier le compte',
    );
  }

  static Future<void> forgotPassword(String email) async {
    await ApiClient.request(
      'POST',
      tokenType:  AuthTokenType.none,
      '/account/forgot-password',
      body: {'email': email.trim().toLowerCase()},
      errorMessage: "Échec lors de l'envoi de l'email",
    );
  }

  static Future<TokensResponse> changePassword(String token, String oldPassword, String newPassword) async {
    final data = await ApiClient.request(
      'POST',
      tokenType:  AuthTokenType.access,
      '/account/update-password',
      token: token,
      body: {'old_password': oldPassword, 'new_password': newPassword},
      errorMessage: 'Impossible de modifier le mot de passe',
    );
    return TokensResponse.fromJson(data);
  }

  static Future<void> deleteAccount(String token) async {
    await ApiClient.request(
      'DELETE',
      tokenType:  AuthTokenType.access,
      '/account',
      token: token,
      errorMessage: 'Impossible de supprimer le compte',
    );
  }
}
