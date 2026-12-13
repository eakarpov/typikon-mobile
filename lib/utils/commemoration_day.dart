import 'package:shared_preferences/shared_preferences.dart';

String commemorationDay([DateTime? now]) => (now ?? DateTime.now())
    .toUtc()
    .add(const Duration(hours: 3))
    .toIso8601String()
    .substring(0, 10);
bool currentCommemorationSnapshot(Map data, {DateTime? now}) {
  final daily =
      data['rotating'] == true ||
      data['selection'] is Map && data['selection']['daily'] != null;
  return !daily || data['day'] == commemorationDay(now);
}

Future<void> invalidateCommemorationSnapshots(String? owner) async {
  if (owner == null) return;
  final prefs = await SharedPreferences.getInstance();
  for (final key
      in prefs
          .getKeys()
          .where(
            (key) =>
                key.startsWith('commemoration.v2.$owner.') ||
                key.startsWith('commemoration.morning.$owner.') ||
                key.startsWith('commemoration.evening.$owner.'),
          )
          .toList()) {
    await prefs.remove(key);
  }
}
