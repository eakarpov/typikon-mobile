import '../api/constants.dart';

final _aliasPattern = RegExp(r'^[a-z0-9][a-z0-9-]{0,159}$');

class FullBookAddress {
  static const parameters = [
    'section',
    'anchor',
    'version',
    'script',
    'q',
    'key',
    'block',
  ];
  final String alias;
  final Map<String, String> query;
  final bool records;
  final String? title;

  const FullBookAddress(
    this.alias, {
    this.query = const {},
    this.records = false,
    this.title,
  });

  static FullBookAddress? fromUri(Uri uri) {
    if (uri.hasAuthority &&
        (!['https', 'http'].contains(uri.scheme) ||
            !{
              'www.typikon.info',
              'typikon.info',
              'www.typikon.su',
              'typikon.su',
            }.contains(uri.host) ||
            uri.hasPort ||
            uri.userInfo.isNotEmpty)) {
      return null;
    }
    if (uri.hasScheme && !uri.hasAuthority) return null;
    final path = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (path.length < 2 ||
        path.length > 3 ||
        path.first != 'library' ||
        !isBookAlias(path[1]) ||
        uri.queryParameters.containsKey('asset') ||
        (path.length == 3 && path[2] != 'records')) {
      return null;
    }
    final query = <String, String>{
      for (final name in parameters)
        if (uri.queryParameters[name] case final value?
            when value.isNotEmpty && value.length <= 512)
          name: value,
    };
    if (path.length == 2 &&
        uri.fragment.isNotEmpty &&
        uri.fragment.length <= 512) {
      query['anchor'] = uri.fragment;
    }
    return FullBookAddress(path[1], query: query, records: path.length == 3);
  }

  static bool isBookAlias(String value) =>
      value != 'catalog' && _aliasPattern.hasMatch(value);

  Uri get uri => Uri.parse(apiBaseUrl).replace(
    pathSegments: ['library', alias, if (records) 'records'],
    queryParameters: query.isEmpty ? null : query,
  );

  FullBookAddress withQuery(Map<String, String?> changes) {
    final next = {
      for (final name in parameters)
        if ((changes.containsKey(name) ? changes[name] : query[name])
            case final value? when value.isNotEmpty)
          name: value,
    };
    return FullBookAddress(alias, query: next, records: records, title: title);
  }
}

class FullBookEdition {
  final String alias, title, subtitle;
  final String? language;
  const FullBookEdition(this.alias, this.title, this.subtitle, {this.language});
}

class FullBookCatalog {
  final List<FullBookEdition> books;
  const FullBookCatalog(this.books);

  factory FullBookCatalog.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1 || json['books'] is! List) {
      throw const FormatException('Unknown book catalog format');
    }
    return FullBookCatalog([
      for (final item in (json['books'] as List).whereType<Map>())
        if (item['available'] == true &&
            item['alias'] is String &&
            FullBookAddress.isBookAlias(item['alias']) &&
            item['label'] is String)
          FullBookEdition(
            item['alias'],
            item['label'],
            '${item['switch_label'] ?? ''}',
            language: item['language'] is String ? item['language'] : null,
          ),
    ]);
  }
}

typedef BookChoice = ({String id, String label});

class FullBookMetadata {
  final String title;
  final List<BookChoice> sections, scripts;

  const FullBookMetadata(this.title, this.sections, this.scripts);

  factory FullBookMetadata.fromJson(Map<String, dynamic> json, String alias) {
    if (json['alias'] != alias ||
        json['title'] is! String ||
        json['sections'] is! List) {
      throw const FormatException('Invalid book metadata');
    }
    return FullBookMetadata(
      json['title'],
      _choices(json['sections']),
      _choices(json['scripts']),
    );
  }

  static List<BookChoice> _choices(dynamic value) => value is List
      ? [
          for (final item in value.whereType<Map>())
            if (item['id'] case final String id when id.isNotEmpty)
              (
                id: id,
                label: item['label'] is String ? item['label'] as String : id,
              ),
        ]
      : const [];
}

class FullBookOpen {
  final FullBookAddress address;
  final int offset;
  const FullBookOpen(this.address, this.offset);
}
