import 'package:flutter/material.dart';

import '../dto/prayer_text.dart';
import '../domain/psalter.dart' show psalterDoxology, kathismaEnd;
import '../store/psalter_prayers.dart';
import '../utils/reading_style.dart';
import '../components/script_toggle.dart';
import '../utils/script_convert.dart';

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
    this.lastSlava = false,
    this.onRetry,
    this.fallbackText = psalterDoxology,
  });

  final PsalterNamedPrayers prayers;
  final String fallbackText;
  final bool lastSlava;

  /// Плашку показывает только первый блок на экране: повторять «имена не
  /// обновлены» после каждой из трёх слав — значит задушить этим самым славы.
  final bool showNotice;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ReadingText(psalterDoxology),
      const ReadingText(kathismaEnd),
      _commemoration(context),
    ],
  );

  Widget _commemoration(BuildContext context) {
    final fallback = lastSlava
        ? const SizedBox.shrink()
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ReadingText('Слава Отцу и Сыну и Святому Духу.'),
              ReadingText('И ныне и присно и во веки веков. Аминь.'),
            ],
          );
    if (prayers.signInNeeded || prayers.unavailable || prayers.accessDenied) {
      if (!showNotice) return fallback;
      return Column(
        children: [
          fallback,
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
                await Navigator.pushNamed(context, '/account');
                if (context.mounted) onRetry?.call();
              },
              child: const Text('Войти'),
            ),
          if (!prayers.accessDenied && onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Обновить имена')),
        ],
      );
    }
    if (!prayers.hasPrayers) return fallback;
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
          _Group(lastSlava ? "" : "О здравии:", prayers.living),
          _Group(lastSlava ? "" : "О усопших:", prayers.departed),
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
    final rubric = readingRubricColor(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (heading.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 2.0),
              child: Text(
                heading,
                style: TextStyle(
                  fontFamily: "OldStandard",
                  fontSize: readingFontSize(context) * 0.9,
                  fontStyle: FontStyle.italic,
                  color: rubric,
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
            _PrayerText(prayer),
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

class _PrayerText extends StatelessWidget {
  const _PrayerText(this.prayer);
  final NamedPrayer prayer;
  @override
  Widget build(BuildContext context) {
    if (prayer.italic.isEmpty)
      return ReadingText(prayer.text, churchSlavonic: true);
    final script = readerScript(context);
    final style = readingTextStyle(context, churchSlavonic: true);
    final spans = <TextSpan>[];
    var remaining = prayer.text;
    while (remaining.isNotEmpty) {
      String? target;
      var index = remaining.length;
      for (final phrase in prayer.italic) {
        if (phrase.isEmpty) continue;
        final at = remaining.indexOf(phrase);
        if (at >= 0 && at < index) {
          index = at;
          target = phrase;
        }
      }
      if (index > 0)
        spans.add(
          TextSpan(
            text: presentScript(
              remaining.substring(0, index),
              TextScript.church,
              script,
            ),
          ),
        );
      if (target == null) break;
      spans.add(
        TextSpan(
          text: presentScript(target, TextScript.church, script),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
      remaining = remaining.substring(index + target.length);
    }
    return Text.rich(
      TextSpan(children: spans),
      textAlign: readingTextAlign(context),
      style: style.copyWith(
        fontFamily: presentFont(style.fontFamily!, TextScript.church, script),
      ),
    );
  }
}
