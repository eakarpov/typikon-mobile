import '../utils/commemoration_day.dart';
import 'dart:convert';
import 'commemoration.dart';
import '../store/store.dart' show appStore;
import 'session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/posledovanie.dart';
import '../dto/posledovanie.dart';
import 'v2/errors.dart';

/// Разбор последования молитвослова.
///
/// Отказы разбирает общий `throwV2Error`: ручка открытая, и её 400 («нет такого
/// ключа») — честный ответ сервера, а не поломка приложения.

Future<Posledovanie> getPosledovanie(
  String key, {
  String lang = "cu",
  String gender = "m",
}) async {
  String? notice;
  final owner = appStore?.state.auth.userId;
  if ((key == 'utrennie' || key == 'na-son') && owner != null) {
    final prefs = await SharedPreferences.getInstance();
    final moment = key == 'utrennie' ? 'morning' : 'evening';
    final cacheKey = 'commemoration.$moment.$owner.v2.$lang.$gender';
    try {
      final data = await personalBookRequest(
        '$moment?lang=$lang&gender=$gender',
      );
      if (owner != appStore?.state.auth.userId)
        throw const SessionExpiredException();
      await prefs.setString(cacheKey, jsonEncode(data));
      return Posledovanie.fromJson(data);
    } on SessionExpiredException {
      rethrow;
    } catch (_) {
      if (owner != appStore?.state.auth.userId)
        throw const SessionExpiredException();
      final raw = prefs.getString(cacheKey);
      if (raw != null) {
        try {
          final saved = Map<String, dynamic>.from(jsonDecode(raw));
          if (!currentCommemorationSnapshot(saved))
            throw const FormatException('Порция другого дня');
          return Posledovanie.fromJson({
            ...saved,
            'notice':
                'Имена не обновлены (нет сети); показан сохранённый состав.',
          });
        } catch (_) {}
      }
      notice =
          'Имена из помянника недоступны без сети. Показан книжный текст без личных имён.';
    }
  }
  final response = await fetchPosledovanie(key, lang: lang, gender: gender);
  if (response.statusCode == 200) {
    final decoded = jsonDecode(response.body);
    if (decoded is Map) {
      return Posledovanie.fromJson({
        ...Map<String, dynamic>.from(decoded),
        if (notice != null) 'notice': notice,
      });
    }
  }
  throwV2Error(response, "Не удалось открыть последование");
}
