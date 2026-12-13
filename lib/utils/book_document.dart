import 'dart:convert';

import 'package:html/parser.dart' as html;

import '../api/constants.dart';
import '../dto/full_book.dart';

typedef BookEditionLink = ({FullBookAddress address, String label});

final _inlineColor = RegExp(
  r'(^|;)(\s*color\s*:\s*)(#[\da-f]{3}(?:[\da-f]{3})?|[a-z]+|rgb\([^()]*\))'
  r'(?=\s*(?:!\s*important\s*)?(?:;|$))',
  caseSensitive: false,
);
final _colorSpaces = RegExp(r'\s+');

String _themeInlineColors(String style) =>
    style.replaceAllMapped(_inlineColor, (match) {
      final original = match[3]!;
      final color = original.toLowerCase().replaceAll(_colorSpaces, '');
      final variable = switch (color) {
        'black' || '#000' || '#000000' || 'rgb(0,0,0)' => '--mobile-inline-ink',
        'red' || '#f00' || '#ff0000' || 'rgb(255,0,0)' => '--mobile-inline-red',
        _ => null,
      };
      return variable == null
          ? match[0]!
          : '${match[1]}${match[2]}var($variable, $original)';
    });

class BookDocument {
  final String html, title, version;
  final String? section, script;
  final List<BookChoice> sections;
  final List<BookEditionLink> editions;
  final Set<String> resources, anchors;
  final Map<String, String> localAssets;

  const BookDocument({
    required this.html,
    required this.title,
    required this.version,
    this.section,
    this.script,
    this.sections = const [],
    this.editions = const [],
    this.resources = const {},
    this.anchors = const {},
    this.localAssets = const {},
  });

  String htmlForTheme({required bool dark}) => html.replaceFirst(
    '<html>',
    '<html data-book-theme="${dark ? 'dark' : 'light'}">',
  );
}

void validateBookFragment(Map<String, dynamic> data) {
  if (data['alias'] is! String ||
      data['title'] is! String ||
      data['version'] is! String ||
      data['css'] is! String ||
      (data['main'] is! String && data['html'] is! String)) {
    throw const FormatException('Invalid book fragment');
  }
}

BookDocument prepareBookDocument((FullBookAddress, String) request) =>
    prepareOfflineBookDocument((request.$1, request.$2, const {}));

BookDocument prepareOfflineBookDocument(
  (FullBookAddress, String, Map<String, String>) request,
) {
  final (address, body, resources) = request;
  final data = jsonDecode(body) as Map<String, dynamic>;
  validateBookFragment(data);
  if (data['alias'] != address.alias) {
    throw const FormatException('Unexpected book alias');
  }
  final title = data['title'] as String;
  final version = data['version'] as String;
  final base = address.uri;
  final aside = html.parseFragment(
    data['aside'] is String ? data['aside'] as String : '',
  );
  final content = html.parseFragment(
    (data['main'] is String ? data['main'] : data['html']) as String,
  );
  final sections = <BookChoice>[];
  String? currentSection;
  for (final link in aside.querySelectorAll('details li a[href]')) {
    final target = FullBookAddress.fromUri(
      base.resolve(link.attributes['href']!),
    );
    final id = target?.query['section'];
    if (id == null || target?.alias != address.alias) continue;
    sections.add((id: id, label: link.text.trim()));
    if (link.attributes.containsKey('aria-current')) currentSection = id;
  }
  final editions = <BookEditionLink>[];
  for (final link in aside.querySelectorAll('nav.book-switch a[href]')) {
    final target = FullBookAddress.fromUri(
      base.resolve(link.attributes['href']!),
    );
    if (target != null && target.alias != address.alias) {
      editions.add((label: link.text.trim(), address: target));
    }
  }

  for (final element in content.querySelectorAll(
    'script, iframe, frame, object, embed, link, style, form, meta, base, svg, math, input, button, video, audio',
  )) {
    element.remove();
  }
  final portal = Uri.parse(apiBaseUrl);
  final discovered = <String>{};
  String? resource(String source) {
    final resolved = _safeLink(base, source);
    if (resolved == null ||
        resolved.scheme != 'https' ||
        resolved.host != portal.host ||
        resolved.hasPort ||
        resolved.userInfo.isNotEmpty)
      return null;
    final url = _bookAsset(resolved, address.alias, version).toString();
    discovered.add(url);
    return resources[url] ?? url;
  }

  String cssResources(String css) => css.replaceAllMapped(
    RegExp(
      r'''url\(\s*(?:"([^"]+)"|'([^']+)'|([^\s)]+))\s*\)''',
      caseSensitive: false,
    ),
    (match) {
      final url = resource((match[1] ?? match[2] ?? match[3])!);
      return url == null ? match[0]! : 'url("$url")';
    },
  );
  for (final element in content.querySelectorAll('*')) {
    element.attributes.removeWhere(
      (key, _) =>
          key.toString().startsWith('on') ||
          const [
            'srcset',
            'ping',
            'target',
            'formaction',
            'poster',
          ].contains(key),
    );
    final source = element.attributes['src'];
    if (source != null) {
      final url = resource(source);
      if (url == null) {
        element.attributes.remove('src');
      } else {
        element.attributes['src'] = url;
      }
    }
    if (element.attributes['style'] case final style?) {
      element.attributes['style'] = cssResources(_themeInlineColors(style));
    }
    final href = element.attributes['href'];
    if (href != null) {
      final resolved = _safeLink(base, href);
      if (resolved == null) {
        element.attributes.remove('href');
      } else {
        element.attributes['href'] = _bookAsset(
          resolved,
          address.alias,
          version,
        ).toString();
      }
    }
  }

  // Keep the corpus styles. Its text cannot close the HTML style element.
  final css = cssResources(data['css'] as String).replaceAll('<', r'\3c ');
  final markup = content.outerHtml;
  final rendered =
      '''<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'none'; img-src 'self' $apiBaseUrl data:; font-src 'self' $apiBaseUrl data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<style>$css
.full-book .mobile-book { max-width: 62rem; margin: auto; padding: 1rem; overflow-wrap: anywhere; }
.full-book .mobile-book .layout { display: block; padding: 0; }
.full-book .mobile-book table { max-width: 100%; }
.full-book .mobile-book .table-wrap { overflow-x: auto; }
.full-book .mobile-book img { max-width: 100%; height: auto; }
.full-book .mobile-book [id] { scroll-margin-top: 1rem; }
/* The app theme can differ from the system theme reported by the WebView. */
html[data-book-theme="light"] { color-scheme: only light; }
html[data-book-theme="dark"] { color-scheme: only dark; }
html[data-book-theme="light"] > body.full-book {
  color-scheme: only light;
  --paper: #fbf8f0; --ink: #302c27; --red: #a02424; --line: #d9d1c3;
}
html[data-book-theme="dark"] > body.full-book {
  color-scheme: only dark;
  --paper: #211f1b; --ink: #f5f2ea; --red: #f18b7c; --line: #514a3f;
  --mobile-inline-ink: var(--ink); --mobile-inline-red: var(--red);
}
html[data-book-theme] > body.full-book {
  background-color: var(--paper); color: var(--ink);
}
html[data-book-theme="dark"] .full-book .mobile-book :is(
  .psalter-letter, .royster-cc0000, .royster-ff6666,
  .royster-ff0000, .royster-red, .royster-990000
) { color: var(--red); }
html[data-book-theme="dark"] .full-book .mobile-book :is(
  .psalter-maroon, .royster-993366
) { color: #e9a1ae; }
/* Facsimile pages keep their printed background and rubric colors. */
html[data-book-theme] .full-book .ja-page {
  color-scheme: only light;
  --paper: white; --ink: black; --red: #a02424;
  --mobile-inline-ink: initial; --mobile-inline-red: initial;
}
</style></head><body class="full-book"><div class="mobile-book">$markup</div></body></html>''';
  return BookDocument(
    html: rendered,
    title: title,
    version: version,
    section: currentSection ?? address.query['section'],
    script: data['script'] is String ? data['script'] : null,
    sections: sections,
    editions: editions,
    resources: discovered,
    anchors: content
        .querySelectorAll('[id]')
        .map((element) => element.id)
        .toSet(),
    localAssets: {
      for (final entry in resources.entries) entry.value: entry.key,
    },
  );
}

Uri? _safeLink(Uri base, String raw) {
  final parsed = Uri.tryParse(raw);
  if (parsed == null) return null;
  final target = base.resolveUri(parsed);
  if (!['https', 'http'].contains(target.scheme) ||
      target.host.isEmpty ||
      target.userInfo.isNotEmpty) {
    return null;
  }
  return target;
}

Uri _bookAsset(Uri uri, String alias, String version) {
  if (uri.host != Uri.parse(apiBaseUrl).host ||
      !uri.queryParameters.containsKey('asset') ||
      uri.pathSegments.length < 2 ||
      uri.pathSegments[0] != 'library' ||
      uri.pathSegments[1] != alias) {
    return uri;
  }
  return uri.replace(
    pathSegments: ['library', alias],
    queryParameters: {
      'asset': uri.queryParameters['asset']!,
      'version': uri.queryParameters['version'] ?? version,
    },
  );
}
