import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Explicit downloads live alongside application data, outside the HTTP cache.
class OfflineStore {
  const OfflineStore([this.directory]);
  final Directory? directory;

  Future<Directory> _folder(String bucket) async {
    final root = directory ?? await getApplicationSupportDirectory();
    return Directory('${root.path}/offline_reading/$bucket');
  }

  Future<File> _file(String bucket, String key) async {
    final folder = await _folder(bucket);
    final name = sha256.convert(utf8.encode(key));
    return File('${folder.path}/$name');
  }

  Future<Uint8List?> readBytes(String bucket, String key) async {
    try {
      return await (await _file(bucket, key)).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<bool> contains(String bucket, String key) async {
    try {
      return await (await _file(bucket, key)).exists();
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> readJson(String bucket, String key) async =>
      _decode(await readBytes(bucket, key));

  Future<List<Map<String, dynamic>>> listJson(String bucket) async {
    try {
      final files = (await (await _folder(
        bucket,
      )).list().toList()).whereType<File>();
      final values = <Map<String, dynamic>>[];
      for (final file in files) {
        final value = _decode(await file.readAsBytes());
        if (value != null) values.add(value);
      }
      return values;
    } catch (_) {
      return [];
    }
  }

  static Map<String, dynamic>? _decode(Uint8List? bytes) {
    if (bytes == null) return null;
    try {
      final value = jsonDecode(utf8.decode(bytes));
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeBytes(String bucket, String key, List<int> bytes) async {
    final target = await _file(bucket, key);
    await target.parent.create(recursive: true);
    final staging = await target.parent.createTemp('.download-');
    try {
      final pending = File('${staging.path}/content');
      await pending.writeAsBytes(bytes, flush: true);
      await pending.rename(target.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<void> writeJson(
    String bucket,
    String key,
    Map<String, dynamic> value,
  ) => writeBytes(bucket, key, utf8.encode(jsonEncode(value)));
}

const offlineStore = OfflineStore();
const offlineCalendarBucket = 'calendar_readings';
const offlineReadingBucket = 'day_texts';
const offlineBibleBucket = 'day_bible';
const offlineBibleMetadataBucket = 'day_bible_metadata';

class OfflineReport {
  final int saved;
  final List<String> missing;
  const OfflineReport(this.saved, [this.missing = const []]);

  bool get complete => saved > 0 && missing.isEmpty;

  factory OfflineReport.fromJson(Map<String, dynamic> json) => OfflineReport(
    json['saved'] as int? ?? 0,
    (json['missing'] as List? ?? const []).whereType<String>().toList(),
  );

  Map<String, dynamic> toJson() => {'saved': saved, 'missing': missing};
}
