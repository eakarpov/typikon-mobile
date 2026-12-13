import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/constants.dart';

final readingFonts = ReadingFonts();
const readingFontFallbacks = ['Monomakh', 'OldStandard'];
const _maxFontBytes = 8 * 1024 * 1024;
final _id = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
final _hash = RegExp(r'^[a-f0-9]{64}$');
final _portal = Uri.https(siteHostFull, '/resources/reading-fonts/');

class ReaderFont {
  final String id, label, family;
  final String? path, digest, license, source, licenseText;
  final int size;
  final bool bundled;
  const ReaderFont({
    required this.id,
    required this.label,
    required this.family,
    this.path,
    this.digest,
    this.license,
    this.source,
    this.licenseText,
    this.size = 0,
    this.bundled = false,
  });

  factory ReaderFont.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    if (!_id.hasMatch(id))
      throw const FormatException('Некорректный ID шрифта');
    if (id == 'monomakh') return builtInFonts[0];
    if (id == 'old-standard') return builtInFonts[1];
    final digest = json['sha256'] as String;
    final path = json['path'] as String;
    final size = json['size'] as int;
    if (!_hash.hasMatch(digest) ||
        size < 12 ||
        size > _maxFontBytes ||
        !RegExp(r'^[a-zA-Z0-9_-]+\.(otf|ttf)$').hasMatch(path)) {
      throw const FormatException('Некорректный файл шрифта');
    }
    return ReaderFont(
      id: id,
      label: json['label'] as String,
      family: 'Typikon_${id}_$digest',
      path: path,
      digest: digest,
      size: size,
      license: json['license'] as String?,
      source: json['source'] as String?,
      licenseText: json['licenseText'] as String?,
    );
  }
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'path': path,
    'sha256': digest,
    'size': size,
    'license': license,
    'source': source,
    'licenseText': licenseText,
  };
}

const builtInFonts = [
  ReaderFont(
    id: 'monomakh',
    label: 'Monomakh',
    family: 'Monomakh',
    bundled: true,
  ),
  ReaderFont(
    id: 'old-standard',
    label: 'Old Standard',
    family: 'OldStandard',
    bundled: true,
  ),
];

class ReaderFontGroup {
  final String id, label, defaultId, baseFamily;
  final List<String> languages, fontIds;
  const ReaderFontGroup({
    required this.id,
    required this.label,
    required this.defaultId,
    required this.baseFamily,
    required this.fontIds,
    this.languages = const [],
  });
  factory ReaderFontGroup.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    if (!_id.hasMatch(id))
      throw const FormatException('Некорректная группа шрифтов');
    return ReaderFontGroup(
      id: id,
      label: json['label'] as String,
      defaultId: json['defaultFont'] as String,
      baseFamily: json['baseFamily'] as String,
      fontIds: List<String>.from(json['fonts']),
      languages: List<String>.from(json['languages'] ?? const []),
    );
  }
}

class ReaderFontCatalog {
  final List<ReaderFontGroup> groups;
  final List<ReaderFont> fonts;
  const ReaderFontCatalog({required this.groups, required this.fonts});
  factory ReaderFontCatalog.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1)
      throw const FormatException('Неизвестная версия каталога шрифтов');
    final fonts = (json['fonts'] as List)
        .map((e) => ReaderFont.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final groups = (json['groups'] as List)
        .map((e) => ReaderFontGroup.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (fonts.length > 100 ||
        groups.length > 30 ||
        fonts.map((f) => f.id).toSet().length != fonts.length ||
        groups.map((g) => g.id).toSet().length != groups.length ||
        groups.any(
          (g) =>
              !g.fontIds.contains(g.defaultId) ||
              g.fontIds.any((id) => !fonts.any((f) => f.id == id)),
        )) {
      throw const FormatException('Неполный каталог шрифтов');
    }
    return ReaderFontCatalog(groups: groups, fonts: fonts);
  }
  ReaderFont font(String id) => fonts.firstWhere((f) => f.id == id);
}

const _defaultCatalog = ReaderFontCatalog(
  fonts: builtInFonts,
  groups: [
    ReaderFontGroup(
      id: 'church',
      label: 'Церковнославянский',
      defaultId: 'monomakh',
      baseFamily: 'Monomakh',
      fontIds: ['monomakh'],
      languages: ['cu', 'ro_cyr'],
    ),
    ReaderFontGroup(
      id: 'civil',
      label: 'Гражданский',
      defaultId: 'old-standard',
      baseFamily: 'OldStandard',
      fontIds: ['old-standard'],
    ),
  ],
);

Future<void> _registerFont(String family, Uint8List bytes) async {
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

class ReadingFonts extends ChangeNotifier {
  ReadingFonts({
    http.Client? client,
    Future<Directory> Function()? directory,
    Future<void> Function(String, Uint8List)? register,
    Future<SharedPreferences> Function()? preferences,
  }) : _client = client ?? http.Client(),
       _directory = directory ?? getApplicationSupportDirectory,
       _register = register ?? _registerFont,
       _preferences = preferences ?? SharedPreferences.getInstance;
  final http.Client _client;
  final Future<Directory> Function() _directory;
  final Future<void> Function(String, Uint8List) _register;
  final Future<SharedPreferences> Function() _preferences;
  ReaderFontCatalog catalog = _defaultCatalog;
  final Map<String, ReaderFont> _selected = {};
  final Map<String, String> _familyGroups = {};
  final Set<String> _loaded = {};
  final Set<String> _cached = {};
  final Map<String, Future<void>> _pending = {};
  String? catalogError;
  Future<void>? _restoration;

  ReaderFont selected(ReaderFontGroup group) =>
      _selected[group.id] ?? catalog.font(group.defaultId);
  bool isReady(ReaderFont font) =>
      font.bundled || _loaded.contains(font.family);

  bool isDownloaded(ReaderFont font) =>
      font.bundled || _cached.contains(font.family);

  Future<void> _scanCache() async {
    for (final font in catalog.fonts.where((f) => !f.bundled)) {
      try {
        final file = await _file(font);
        if (await file.exists() && await file.length() == font.size) {
          _cached.add(font.family);
        } else {
          _cached.remove(font.family);
        }
      } catch (_) {
        _cached.remove(font.family);
      }
    }
  }

  String resolve(String baseFamily, {String? language}) {
    ReaderFontGroup? group;
    if (language != null) {
      for (final g in catalog.groups) {
        if (g.languages.contains(language)) {
          group = g;
          break;
        }
      }
    }
    group ??= catalog.groups
        .where(
          (g) =>
              g.baseFamily == baseFamily || _familyGroups[baseFamily] == g.id,
        )
        .firstOrNull;
    if (group == null) return baseFamily;
    final font = selected(group);
    return isReady(font) ? font.family : baseFamily;
  }

  Future<Directory> _folder() async {
    final dir = Directory('${(await _directory()).path}/reading_fonts');
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> _file(ReaderFont font) async =>
      File('${(await _folder()).path}/${font.id}-${font.digest}.font');
  bool _valid(ReaderFont font, Uint8List bytes) =>
      bytes.length == font.size &&
      sha256.convert(bytes).toString() == font.digest &&
      bytes.length >= 4 &&
      (bytes[0] == 0 && bytes[1] == 1 && bytes[2] == 0 && bytes[3] == 0 ||
          ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'OTTO');

  Future<void> restoreLocal() => _restoration ??= _restore();
  Future<void> _restore() async {
    try {
      final dir = await _folder();
      final file = File('${dir.path}/catalog.json');
      if (await file.exists()) {
        try {
          catalog = ReaderFontCatalog.fromJson(
            Map<String, dynamic>.from(jsonDecode(await file.readAsString())),
          );
        } catch (_) {
          /* Built-in fonts remain available. */
        }
      }
      await _scanCache();
      final prefs = await _preferences();
      final raw =
          jsonDecode(prefs.getString('reading_fonts.v1') ?? '{}') as Map;
      for (final entry in raw.entries) {
        try {
          final font = ReaderFont.fromJson(
            Map<String, dynamic>.from(entry.value),
          );
          _selected[entry.key as String] = font;
          _familyGroups[font.family] = entry.key as String;
          await _ensure(font, download: false);
        } catch (_) {
          /* Preserve the selection, render with the bundled fallback. */
        }
      }
    } catch (_) {
      /* Storage failures must not prevent reading. */
    }
    notifyListeners();
  }

  Future<void> refreshCatalog() async {
    try {
      final response = await _client
          .get(_portal.resolve('catalog.json'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || response.bodyBytes.length > 256 * 1024)
        throw const FormatException('Каталог шрифтов недоступен');
      final next = ReaderFontCatalog.fromJson(
        Map<String, dynamic>.from(jsonDecode(utf8.decode(response.bodyBytes))),
      );
      final dir = await _folder();
      final temporary = File('${dir.path}/catalog.json.part');
      await temporary.writeAsBytes(response.bodyBytes, flush: true);
      await temporary.rename('${dir.path}/catalog.json');
      catalog = next;
      await _scanCache();
      catalogError = null;
    } catch (_) {
      catalogError =
          'Не удалось обновить каталог. Скачанные и встроенные шрифты доступны.';
    }
    notifyListeners();
  }

  Future<void> select(String groupId, String fontId) async {
    final group = catalog.groups.firstWhere((g) => g.id == groupId);
    if (!group.fontIds.contains(fontId))
      throw const FormatException('Шрифт не подходит для этого языка');
    final font = catalog.font(fontId);
    await _ensure(font, download: true);
    final previous = _selected[groupId];
    _selected[groupId] = font;
    try {
      final prefs = await _preferences();
      final saved = await prefs.setString(
        'reading_fonts.v1',
        jsonEncode(_selected.map((key, font) => MapEntry(key, font.toJson()))),
      );
      if (!saved)
        throw const FileSystemException('Не удалось сохранить выбор шрифта');
    } catch (_) {
      if (previous == null) {
        _selected.remove(groupId);
      } else {
        _selected[groupId] = previous;
      }
      rethrow;
    }
    _familyGroups[font.family] = groupId;
    notifyListeners();
  }

  Future<void> _ensure(ReaderFont font, {required bool download}) async {
    if (isReady(font)) return;
    final existing = _pending[font.family];
    if (existing != null) return existing;
    final pending = _load(font, download: download);
    _pending[font.family] = pending;
    try {
      await pending;
    } finally {
      _pending.remove(font.family);
    }
  }

  Future<void> _load(ReaderFont font, {required bool download}) async {
    final file = await _file(font);
    Uint8List? bytes;
    if (await file.exists()) {
      final cached = await file.readAsBytes();
      if (_valid(font, cached)) {
        bytes = cached;
      } else {
        await file.delete();
        _cached.remove(font.family);
      }
    }
    if (bytes == null) {
      if (!download) return;
      final response = await _client
          .send(http.Request('GET', _portal.resolve(font.path!)))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200)
        throw const HttpException('Не удалось скачать шрифт');
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        if (builder.length + chunk.length > font.size)
          throw const FormatException('Неверный размер шрифта');
        builder.add(chunk);
      }
      bytes = builder.takeBytes();
      if (!_valid(font, bytes))
        throw const FormatException(
          'Файл шрифта повреждён. Повторите загрузку.',
        );
      final temporary = File('${file.path}.part');
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(file.path);
    }
    try {
      await _register(font.family, bytes);
    } catch (_) {
      if (await file.exists()) await file.delete();
      _cached.remove(font.family);
      rethrow;
    }
    _loaded.add(font.family);
    _cached.add(font.family);
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<Uint8List?> selectedBytes(String groupId) async {
    final font = _selected[groupId];
    if (font == null || font.bundled || !isReady(font)) return null;
    final file = await _file(font);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return _valid(font, bytes) ? bytes : null;
  }
}

class ReadingFontsScope extends InheritedNotifier<ReadingFonts> {
  const ReadingFontsScope({
    super.key,
    required ReadingFonts fonts,
    required super.child,
  }) : super(notifier: fonts);
  static ReadingFonts of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ReadingFontsScope>()
          ?.notifier ??
      readingFonts;
}

String churchReadingFont(BuildContext context) =>
    ReadingFontsScope.of(context).resolve('Monomakh');
String readingFontFamily(
  BuildContext context,
  String baseFamily, {
  String? language,
}) => ReadingFontsScope.of(context).resolve(baseFamily, language: language);
