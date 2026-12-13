import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _secureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(
    storageNamespace: 'confession_private',
    resetOnError: false,
  ),
  iOptions: IOSOptions(
    accountName: 'confession_private',
    accessibility: KeychainAccessibility.unlocked_this_device,
    synchronizable: false,
  ),
);

Future<void> _persistOnAndroid() async {
  if (Platform.isAndroid) {
    await const MethodChannel(
      'su.typikon.typikon/utils',
    ).invokeMethod<void>('persistConfessionStorage');
  }
}

class ConfessionNote {
  final String id;
  final DateTime createdAt;
  final String text;

  const ConfessionNote(this.id, this.createdAt, this.text);

  ConfessionNote withText(String value) => ConfessionNote(id, createdAt, value);
}

class ConfessionHistory {
  final bool enabled;
  final List<String> dates;

  const ConfessionHistory({this.enabled = false, this.dates = const []});
}

class ConfessionStore {
  ConfessionStore({
    FlutterSecureStorage storage = _secureStorage,
    Future<void> Function() persist = _persistOnAndroid,
    DateTime Function() now = DateTime.now,
  }) : _storage = storage,
       _persist = persist,
       _now = now;

  static const _notePrefix = 'note:';
  static const _historyKey = 'history';

  // All screens, including two open routes, use the same local namespace.
  static Future<void>? _pending;

  final FlutterSecureStorage _storage;
  final Future<void> Function() _persist;
  final DateTime Function() _now;

  Future<T> _serialize<T>(Future<T> Function() work) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      if (previous != null) await previous;
      return await work();
    } finally {
      done.complete();
      if (identical(_pending, done.future)) _pending = null;
    }
  }

  ConfessionNote newDraft() {
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return ConfessionNote(id, _now(), '');
  }

  Future<({List<ConfessionNote> notes, ConfessionHistory history})> load() =>
      _serialize(() async {
        final records = await _storage.readAll();
        final notes = <ConfessionNote>[];
        for (final entry in records.entries) {
          if (!entry.key.startsWith(_notePrefix)) continue;
          final value = jsonDecode(entry.value) as Map<String, dynamic>;
          notes.add(
            ConfessionNote(
              entry.key.substring(_notePrefix.length),
              DateTime.parse(value['createdAt'] as String),
              value['text'] as String,
            ),
          );
        }
        notes.sort((a, b) {
          final byDate = b.createdAt.compareTo(a.createdAt);
          return byDate == 0 ? b.id.compareTo(a.id) : byDate;
        });
        return (notes: notes, history: _decodeHistory(records[_historyKey]));
      });

  Future<void> saveNote(ConfessionNote note, {required bool isNew}) =>
      _serialize(() async {
        final text = note.text.trim();
        if (text.isEmpty) throw ArgumentError('Empty confession note');
        final key = '$_notePrefix${note.id}';
        if (!isNew && await _storage.read(key: key) == null) {
          throw StateError('Confession note no longer exists');
        }
        await _storage.write(
          key: key,
          value: jsonEncode({
            'createdAt': note.createdAt.toIso8601String(),
            'text': text,
          }),
        );
        await _persist();
      });

  Future<void> markRead(String id) => _serialize(() async {
    await _storage.delete(key: '$_notePrefix$id');
    await _persist();
  });

  Future<ConfessionHistory> history() => _serialize(
    () async => _decodeHistory(await _storage.read(key: _historyKey)),
  );

  Future<ConfessionHistory> setHistoryEnabled(bool enabled) =>
      _serialize(() async {
        if (!enabled) {
          await _storage.delete(key: _historyKey);
          await _persist();
          return const ConfessionHistory();
        }
        final history = _decodeHistory(await _storage.read(key: _historyKey));
        if (history.enabled) {
          await _persist();
          return history;
        }
        await _writeDates(const []);
        return const ConfessionHistory(enabled: true);
      });

  Future<bool> finishConfession() => _serialize(() async {
    final history = _decodeHistory(await _storage.read(key: _historyKey));
    if (!history.enabled) return false;
    final today = _now().toLocal().toIso8601String().split('T').first;
    if (history.dates.contains(today)) {
      await _persist();
      return true;
    }
    final dates = [today, ...history.dates]..sort((a, b) => b.compareTo(a));
    await _writeDates(dates);
    return true;
  });

  ConfessionHistory _decodeHistory(String? value) {
    if (value == null) return const ConfessionHistory();
    final dates = List<String>.from(jsonDecode(value) as List);
    if (dates.any((date) => DateTime.tryParse(date) == null)) {
      throw const FormatException('Invalid confession date');
    }
    return ConfessionHistory(enabled: true, dates: dates);
  }

  Future<void> _writeDates(List<String> dates) async {
    await _storage.write(key: _historyKey, value: jsonEncode(dates));
    await _persist();
  }
}
