import 'dart:convert';

import 'package:http/http.dart' as http;

import '../tasks/http_tasks_api.dart' show ApiException, apiUrl, login;
import '../tasks/models.dart';

/// Signing in and resetting a password (v2-B42): the calls that need no
/// token. Tests pass a fake.
class AuthApi {
  const AuthApi({this.client, this.baseUrl = apiUrl});

  final http.Client? client;
  final String baseUrl;

  Future<(String, User)> logIn(String nik, String password) =>
      login(nik, password, client: client, baseUrl: baseUrl);

  /// Has a code emailed to the person with this NIK. The answer is the same
  /// for a NIK nobody has.
  Future<void> sendCode(String nik) => _post('code', {'nik': nik});

  /// Trades the emailed code for a token that [savePassword] takes once.
  /// 422: a wrong code; 410: ask for a new one.
  Future<String> checkCode(String nik, String code) async {
    final body = await _post('check', {'nik': nik, 'code': code});
    return (jsonDecode(body) as Map<String, dynamic>)['token'] as String;
  }

  Future<void> savePassword(String nik, String token, String password) =>
      _post('reset', {'nik': nik, 'token': token, 'password': password});

  Future<String> _post(String path, Map<String, String> body) async {
    final c = client ?? http.Client();
    try {
      final res = await c.post(
        Uri.parse('$baseUrl/auth/password/$path'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode(body),
      );
      if (res.statusCode >= 300) throw ApiException(res.statusCode, res.body);
      return res.body;
    } finally {
      if (client == null) c.close();
    }
  }
}
