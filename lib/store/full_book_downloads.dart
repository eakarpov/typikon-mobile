import '../dto/full_book.dart';

const offlineBookIndexes = 'book_download_indexes';
const offlineBookFragments = 'book_download_fragments';
const offlineBookAssets = 'book_download_assets';

List<Map<String, dynamic>> savedBookSections(Map<String, dynamic>? index) =>
    (index?['sections'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

String bookFragmentKey(
  String alias,
  String version,
  String script,
  String section,
) => '$alias/$version/$script/$section';

Map<String, dynamic>? findSavedBookSection(
  FullBookAddress address,
  Map<String, dynamic>? index,
) {
  if (address.records || address.query.containsKey('q')) return null;
  final version = address.query['version'];
  final script = address.query['script'];
  final section = address.query['section'];
  final anchor = address.query['anchor'];
  final matches = savedBookSections(index)
      .where(
        (saved) =>
            (version == null || version == saved['version']) &&
            (script == null || script == saved['script']) &&
            (anchor != null
                ? (saved['anchors'] as List? ?? const []).contains(anchor)
                : section == null || section == saved['section']),
      )
      .toList();
  if (matches.isEmpty) return null;
  if (section == null && anchor == null) {
    final order =
        (index?['metadata'] as Map?)?['sections'] as List? ?? const [];
    for (final item in order.whereType<Map>()) {
      final found = matches
          .where((saved) => saved['section'] == item['id'])
          .lastOrNull;
      if (found != null) return found;
    }
  }
  return matches.last;
}
