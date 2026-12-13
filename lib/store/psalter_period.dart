import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/psalter_period.dart';

const _key = 'psalter_period.v1';
Future<PsalterPeriod?> loadPsalterPeriod() async {
  final raw = (await SharedPreferences.getInstance()).getString(_key);
  if (raw == null) return null;
  try {
    return PsalterPeriod.fromJson(Map<String, dynamic>.from(jsonDecode(raw)));
  } catch (_) {
    return null;
  }
}

Future<void> savePsalterPeriod(PsalterPeriod? value) async {
  final prefs = await SharedPreferences.getInstance();
  final saved = value == null
      ? await prefs.remove(_key)
      : await prefs.setString(_key, jsonEncode(value.toJson()));
  if (!saved)
    throw const FormatException('Не удалось сохранить период чтения.');
}
