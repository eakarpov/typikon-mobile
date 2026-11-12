import 'package:flutter/material.dart';

import '../dto/prayer_text.dart';
import '../domain/psalter.dart' show psalterDoxology;
import '../store/psalter_prayers.dart';
import '../utils/reading_style.dart';

/// Тексты плашек — одним местом: их сверяют тесты и локализация их не ждёт.
const String namedPrayersStaleNotice =
    "Имена не обновлены (нет сети); показан сохранённый состав.";
const String namedPrayersUnavailableNotice =
    "Молитвы с именами недоступны без сети.";
const String namedPrayersSignInNotice =
    "Войдите, чтобы читать с именами из помянника.";

/// Блок поминальных молитв: вставляется в чтение после славы кафизмы
/// (в «подряд» — после границы кафизмы целиком).
///
/// Три честных состояния, и ни одно не притворяется молитвой:
/// не вошли — [namedPrayersSignInNotice], кафизма читается как обычная;
/// сети нет и снимка нет — [namedPrayersUnavailableNotice]; состав протух —
/// [namedPrayersStaleNotice] над показанным снимком. На славах — молитвы
/// об усопших. Окончание кафизмы загружается отдельно из корпуса.
class NamedPrayerBlock extends StatelessWidget {
  const NamedPrayerBlock(
    this.prayers, {
    super.key,
    this.showNotice = true,
    this.onRetry,
    this.fallbackText = psalterDoxology,
  });

  final PsalterNamedPrayers prayers;
  final String fallbackText;

  /// Плашку показывает только первый блок на экране: повторять «имена не
  /// обновлены» после каждой из трёх слав — значит задушить этим самым славы.
  final bool showNotice;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (prayers.signInNeeded || prayers.unavailable || prayers.accessDenied) {
      if (!showNotice) return ReadingText(fallbackText);
      return Column(
        children: [
          ReadingText(fallbackText),
          _Notice(
            prayers.signInNeeded
                ? namedPrayersSignInNotice
                : prayers.accessDenied
                ? 'Раздел молитв с именами недоступен. Проверьте обновление приложения.'
                : namedPrayersUnavailableNotice,
          ),
          if (prayers.signInNeeded)
            TextButton(
              onPressed: () async {
                await Navigator.pushNamed(context, '/settings');
                if (context.mounted) onRetry?.call();
              },
              child: const Text('Войти'),
            ),
          if (!prayers.accessDenied && onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Обновить имена')),
        ],
      );
    }
    if (!prayers.hasPrayers) return ReadingText(fallbackText);
    final small = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (prayers.stale && showNotice)
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Text(namedPrayersStaleNotice, style: small),
            ),
          const ReadingText('Слава Отцу и Сыну и Святому Духу.'),
          _Group("О здравии:", prayers.living),
          _Group("О усопших:", prayers.departed),
          const ReadingText('И ныне и присно и во веки веков. Аминь.'),
          if (showNotice && onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Обновить имена')),
        ],
      ),
    );
  }
}

/// Один ряд блока: курсивный заголовок «О усопших:» и тексты молитв.
/// Заголовок ряда без текстов не показываем: вывеска без молитвы — хуже
/// её отсутствия.
class _Group extends StatelessWidget {
  const _Group(this.heading, this.prayers);

  final String heading;
  final List<NamedPrayer> prayers;

  @override
  Widget build(BuildContext context) {
    if (prayers.isEmpty) return const SizedBox.shrink();
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 2.0),
            child: Text(
              heading,
              style: TextStyle(
                fontFamily: "OldStandard",
                fontSize: readingFontSize(context) * 0.9,
                fontStyle: FontStyle.italic,
                color: primary,
              ),
            ),
          ),
          for (final prayer in prayers) ...<Widget>[
            if ((prayer.title ?? "").isNotEmpty)
              Text(
                prayer.title!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
              ),
            ReadingText(prayer.text, churchSlavonic: true),
          ],
        ],
      ),
    );
  }
}

/// Короткая плашка-предупреждение вместо блока молитв.
class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: "OldStandard",
            fontSize: readingFontSize(context) * 0.9,
            fontStyle: FontStyle.italic,
            color: readingTextColor(context),
          ),
        ),
      ),
    );
  }
}
