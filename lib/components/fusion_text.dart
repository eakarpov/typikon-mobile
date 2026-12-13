import '../fonts/reading_fonts.dart';

import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter/material.dart';

import 'package:typikon/store/models/models.dart';
import 'package:typikon/components/footlinks.dart';
import 'package:typikon/components/pinch_zoom.dart';
import 'package:typikon/dto/user_note.dart';
import 'package:typikon/utils/reading_style.dart';
import 'package:typikon/utils/text_search.dart';

class FusionTextWidgets extends StatelessWidget {
  final String text;
  final List<String> footnotes;
  final String fontFamily;
  final List<UserNote> notes;
  final void Function(UserNote)? onTapNote;

  /// Диапазоны поиска по этому абзацу и текущее совпадение листания:
  /// подсвечиваются в последнем звене цепочки строителей.
  final List<TextRange> searchMatches;
  final TextRange? activeMatch;
  // Киноварь — закрытой группой, а не жадным `(.+)`. Замерено по корпусу: меток
  // 871, и в 23 абзацах их по две; жадное выражение сливало такую пару в одну
  // красную строку, съедая текст между ними. Ещё у трёх меток в корпусе нет
  // закрывающей скобки — теперь они покажутся собой, а не проглотят абзац.
  static final regex = RegExp(r"\{k\|([^}]*)\}");

  const FusionTextWidgets({
    Key? key,
    required this.text,
    required this.footnotes,
    required this.fontFamily,
    this.notes = const [],
    this.onTapNote,
    this.searchMatches = const [],
    this.activeMatch,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final matches = regex.allMatches(text);

    final widgets = <InlineSpan>[];
    int currentIndex = 0;

    for (final match in matches) {
      final beforeText = text.substring(currentIndex, match.start);

      if (beforeText.isNotEmpty) {
        widgets.add(
          TextSpan(
            // text: beforeText,
            style: TextStyle(
              fontFamily: readingFontFamily(context, fontFamily),
              fontFamilyFallback: readingFontFallbacks,
              fontSize: StoreProvider.of<AppState>(
                context,
              ).state.settings.fontSize.toDouble(),
              height: readingLineHeight(context),
              color: readingTextColor(context),
            ),
            children: buildFootlinks(
              beforeText,
              StoreProvider.of<AppState>(
                context,
              ).state.settings.fontSize.toDouble(),
              context,
              footnotes,
              fontFamily,
              notes,
              onTapNote,
              searchMatches,
              activeMatch,
            ),
          ),
        );
      }

      if (match.group(1) != null) {
        widgets.add(
          TextSpan(
            text: match.group(1),
            style: TextStyle(
              fontFamily: readingFontFamily(context, fontFamily),
              fontFamilyFallback: readingFontFallbacks,
              fontSize: StoreProvider.of<AppState>(
                context,
              ).state.settings.fontSize.toDouble(),
              height: readingLineHeight(context),
              color: readingRubricColor(context),
            ),
            // children: buildFootlinks(
            //     match.group(1) as String,
            //     StoreProvider.of<AppState>(context).state.settings.fontSize.toDouble()
            // ),
            // children: FusionTextFootlinkWidgets(text: match.group(1) as String),
          ),
        );
      }

      currentIndex = match.end;
    }

    final remainingText = text.substring(currentIndex);
    if (remainingText.isNotEmpty) {
      widgets.add(
        TextSpan(
          // text: remainingText,
          style: TextStyle(
            fontFamily: readingFontFamily(context, fontFamily),
            fontFamilyFallback: readingFontFallbacks,
            fontSize: StoreProvider.of<AppState>(
              context,
            ).state.settings.fontSize.toDouble(),
            height: readingLineHeight(context),
            color: readingTextColor(context),
          ),
          children: buildFootlinks(
            remainingText,
            StoreProvider.of<AppState>(
              context,
            ).state.settings.fontSize.toDouble(),
            context,
            footnotes,
            fontFamily,
            notes,
            onTapNote,
            searchMatches,
            activeMatch,
          ),
        ),
      );
    }

    return RichText(
      textAlign: readingTextAlign(context),
      // Без этих двух строк текст не выделяется вовсе: голый RichText, в
      // отличие от Text, в SelectionArea себя не записывает — и до «Добавить
      // заметку» и «Сообщить об ошибке» было не добраться, как и до «Копировать».
      selectionRegistrar: SelectionContainer.maybeOf(context),
      selectionColor: DefaultSelectionStyle.of(context).selectionColor,
      // Щипок на экране чтения (см. `components/pinch_zoom.dart`).
      textScaler: ReadingZoom.scalerOf(context),
      text: TextSpan(children: widgets),
    );
  }
}
