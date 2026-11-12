import 'dart:convert';
import '../api/v2/request.dart';
import 'session.dart';
import 'v2/errors.dart';

Future<Map<String, dynamic>> personalBookRequest(
  String path, {
  String method = 'GET',
  Map<String, dynamic>? body,
}) async {
  final response = await withSession(
    () => v2Send(
      method,
      v2Uri(
        '/pomyannik/${path.split('?').first}',
        path.contains('?') ? Uri.splitQueryString(path.split('?').last) : null,
      ),
      body: body,
    ),
  );
  if (response.statusCode >= 200 && response.statusCode < 300)
    return Map<String, dynamic>.from(jsonDecode(response.body));
  throwV2Error(response, 'Не удалось обновить помянник');
}

Future<Map<String, dynamic>> getPlacePrayers(
  String place,
  String gender,
) async {
  final response = await withSession(
    () => v2Send(
      'GET',
      v2Uri('/prayer-text', {'place': place, 'gender': gender, 'lang': 'cu'}),
    ),
  );
  if (response.statusCode == 200) {
    final data = Map<String, dynamic>.from(jsonDecode(response.body));
    if (data['place'] != place || data['prayers'] is! List)
      throw const FormatException('Неверное место поминовения');
    return data;
  }
  throwV2Error(response, 'Не удалось загрузить имена');
}
