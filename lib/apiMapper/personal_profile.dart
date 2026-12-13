import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/client.dart';
import '../api/constants.dart';
import '../dto/personal_profile.dart';
import '../store/auth_token.dart';
import '../utils/reading_plan_notifications.dart' show readingPlanSessionOwner;
import 'session.dart';

class PersonalProfileRepository {
  const PersonalProfileRepository({this.client});
  final http.Client? client;
  Future<http.Response> _request(
    String method,
    String path,
    String userId, [
    Object? body,
  ]) => withSession(() async {
    final cookie = await getSessionCookie();
    // Capture the cookie once, including across asynchronous account changes.
    if (cookie != null && readingPlanSessionOwner(cookie) != userId) {
      throw Exception('Аккаунт изменился. Откройте профиль заново.');
    }
    final transport = client ?? apiClient;
    final request = http.Request(method, Uri.parse('$apiBaseUrl$path'));
    if (cookie != null) request.headers['Cookie'] = 'session=$cookie';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final response = await http.Response.fromStream(
      await transport.send(request).timeout(apiTimeout),
    );
    // The web session endpoint expresses an expired session as HTTP 200.
    // Normalize it for the same silent renewal used by other personal APIs.
    if (path == '/api/session' &&
        response.statusCode == 200 &&
        jsonDecode(response.body)['isAuth'] == false) {
      return http.Response('{"error":{"code":"session_required"}}', 401);
    }
    return response;
  });
  Future<PersonalProfile> load(String userId) async {
    final response = await _request('GET', '/api/session', userId);
    if (response.statusCode != 200) {
      throw Exception('Не удалось загрузить профиль');
    }
    final profile = PersonalProfile.fromSession(
      Map<String, dynamic>.from(jsonDecode(response.body)),
    );
    if (profile.userId != userId) {
      throw Exception('Аккаунт изменился. Откройте профиль заново.');
    }
    return profile;
  }

  Future<void> save(PersonalProfile profile) async {
    final response = await _request('POST', '/api/profile', profile.userId, {
      'data': profile.toInput(),
    });
    if (response.statusCode == 409) {
      throw Exception('Эта почта уже указана в другой учётной записи.');
    }
    if (response.statusCode != 200) {
      throw Exception(
        'Профиль не сохранён. Проверьте поля и попробуйте ещё раз.',
      );
    }
  }
}
