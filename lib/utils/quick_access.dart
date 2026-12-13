/// Stable identifiers are persisted; titles may change without losing a choice.
class QuickAccessEntry {
  final String id, title, section, route;
  final Object? arguments;
  final bool requiresSignIn;
  const QuickAccessEntry(
    this.id,
    this.title,
    this.section,
    this.route, {
    this.arguments,
    this.requiresSignIn = false,
  });
}

const maxQuickAccess = 6;
const quickAccessLimitMessage =
    'Можно выбрать не больше 6 пунктов. Сначала отключите один из выбранных.';
const quickAccessEntries = <QuickAccessEntry>[
  QuickAccessEntry('rule', 'Мой круг', 'Правило', '/rule'),
  QuickAccessEntry(
    'morning',
    'Утренние молитвы',
    'Правило',
    '/posledovanie',
    arguments: 'utrennie|cu|m|Молитвы утренние',
  ),
  QuickAccessEntry(
    'evening',
    'Молитвы на сон грядущим',
    'Правило',
    '/posledovanie',
    arguments: 'na-son|cu|m|Молитвы на сон грядущим',
  ),
  QuickAccessEntry('psalter', 'Псалтирь', 'Правило', '/psalter'),
  QuickAccessEntry(
    'psalter-period',
    'Псалтирь за период',
    'Правило',
    '/psalter/period',
  ),
  QuickAccessEntry(
    'communion',
    'Подготовка к Причащению',
    'Правило',
    '/communion',
  ),
  QuickAccessEntry(
    'companion',
    'Спутник богослужения',
    'Правило',
    '/companion',
  ),
  QuickAccessEntry('ordo', 'Служба дня', 'Правило', '/ordo'),
  QuickAccessEntry('bible', 'Библия', 'Собрание', '/bible'),
  QuickAccessEntry('pericopes', 'Зачала', 'Собрание', '/pericopes'),
  QuickAccessEntry('canons', 'Каноны', 'Собрание', '/canons'),
  QuickAccessEntry('akathists', 'Акафисты', 'Собрание', '/akathists'),
  QuickAccessEntry('prayers', 'Молитвы', 'Собрание', '/prayers'),
  QuickAccessEntry('library', 'Библиотека', 'Собрание', '/library'),
  QuickAccessEntry('dictionary', 'Словарь', 'Пособия', '/dictionary'),
  QuickAccessEntry('imeniny', 'Именины', 'Пособия', '/imeniny'),
  QuickAccessEntry('signs', 'Знаки Типикона', 'Пособия', '/signs'),
  QuickAccessEntry('chronology', 'Хронология', 'Пособия', '/chronology'),
  QuickAccessEntry(
    'upcoming',
    'Предстоящие поминовения',
    'Помянник',
    '/pomyannik/upcoming',
    requiresSignIn: true,
  ),
  QuickAccessEntry(
    'commemoration',
    'Имена при чтении',
    'Помянник',
    '/settings/commemoration',
    requiresSignIn: true,
  ),
];

List<String> normalizeQuickAccess(Object? value) {
  if (value is! List) return const [];
  final allowed = quickAccessEntries.map((entry) => entry.id).toSet();
  return List.unmodifiable(
    value
        .whereType<String>()
        .where(allowed.contains)
        .toSet()
        .take(maxQuickAccess),
  );
}

List<QuickAccessEntry> selectedQuickAccess(List<String> ids) => [
  for (final id in normalizeQuickAccess(ids))
    quickAccessEntries.firstWhere((entry) => entry.id == id),
];
