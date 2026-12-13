import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../dto/full_book.dart';

const _prefix = 'full_book_position:';

class FullBookPosition {
  final FullBookAddress address;
  final String title;
  final int offset, updatedAt;
  final double fraction;

  const FullBookPosition(
    this.address,
    this.title,
    this.offset,
    this.updatedAt,
    this.fraction,
  );

  static FullBookPosition? decode(String? raw) {
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw) as Map<String, dynamic>;
      final address = FullBookAddress.fromUri(
        Uri.parse(value['url'] as String),
      );
      if (address == null || address.records) return null;
      return FullBookPosition(
        address,
        value['title'] as String,
        value['offset'] as int,
        value['updatedAt'] as int,
        (value['fraction'] as num).toDouble().clamp(0, 1),
      );
    } catch (_) {
      return null;
    }
  }
}

Future<FullBookPosition?> getFullBookPosition(String alias) async {
  final prefs = await SharedPreferences.getInstance();
  return _readPosition(prefs, '$_prefix$alias');
}

Future<List<FullBookPosition>> getFullBookPositions() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs
      .getKeys()
      .where((key) => key.startsWith(_prefix))
      .map((key) => _readPosition(prefs, key))
      .whereType<FullBookPosition>()
      .toList();
}

FullBookPosition? _readPosition(SharedPreferences prefs, String key) {
  final raw = prefs.get(key);
  return raw is String ? FullBookPosition.decode(raw) : null;
}

Future<void> saveFullBookPosition(FullBookPosition position) async {
  final prefs = await SharedPreferences.getInstance();
  final key = '$_prefix${position.address.alias}';
  await prefs.setString(
    key,
    jsonEncode({
      'url': position.address.uri.toString(),
      'title': position.title,
      'offset': position.offset,
      'updatedAt': position.updatedAt,
      'fraction': position.fraction,
    }),
  );
}
