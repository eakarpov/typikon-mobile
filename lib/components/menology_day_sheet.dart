import 'dart:async';

import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:url_launcher/url_launcher.dart';

import '../api/constants.dart';
import '../api/menology.dart';
import '../dto/menology.dart';

class MenologyDaySheet extends StatefulWidget {
  const MenologyDaySheet({
    super.key,
    required this.api,
    required this.date,
    required this.ustav,
    required this.style,
  });

  final MenologyApi api;
  final String date;
  final MenologyUstav ustav;
  final MenologyStyle style;

  @override
  State<MenologyDaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<MenologyDaySheet> {
  late Future<dom.Element> _card;
  late final StreamSubscription<void> _changes;

  void _load() {
    _card = widget.api.day(widget.ustav.id, widget.date);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _changes = widget.api.versions.changes.listen((_) {
      if (mounted) setState(_load);
    });
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .82,
    maxChildSize: .96,
    minChildSize: .4,
    builder: (context, scroll) => FutureBuilder(
      future: _card,
      builder: (context, snapshot) {
        final civil = DateTime.parse(widget.date);
        final shown = displayedMenologyDate(civil, widget.style);
        final data = snapshot.data;
        final fields = data?.children
            .where((child) => child.localName == 'dl')
            .firstOrNull;
        final weekday = data?.children
            .where((child) => child.localName == 'p')
            .firstOrNull
            ?.text
            .split(' · ')
            .first;
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            Text(
              formatMenologyDate(shown),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              [
                if (weekday != null && weekday.isNotEmpty) weekday,
                '${widget.style.label} стиль',
              ].join(' · '),
            ),
            const SizedBox(height: 8),
            if (fields != null)
              ..._renderCard(fields, context)
            else ...[
              Text(
                'Гражданская дата ${formatMenologyDate(displayedMenologyDate(civil, MenologyStyle.gregorian))}',
              ),
              Text(
                'Церковная дата ${formatMenologyDate(displayedMenologyDate(civil, widget.ustav.style))}',
              ),
            ],
            const SizedBox(height: 12),
            if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator(),
            if (data != null)
              for (final section in data.children.skip(3))
                ..._renderCard(section, context)
            else if (snapshot.hasError)
              TextButton(
                onPressed: () => setState(_load),
                child: const Text('Карточка дня недоступна · Повторить'),
              ),
          ],
        );
      },
    ),
  );
}

String _text(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

Uri? _cardUri(dom.Element link) {
  final raw = link.attributes['href'];
  final uri = raw == null ? null : Uri.tryParse(raw);
  if (uri == null) return null;
  final portal = Uri.parse(apiBaseUrl);
  final target = portal.resolveUri(uri);
  return target.scheme == 'https' &&
          target.host == portal.host &&
          target.userInfo.isEmpty &&
          !target.hasPort
      ? target
      : null;
}

void _openCardLink(BuildContext context, Uri target) {
  final parts = target.pathSegments;
  if (parts.length == 2 && parts.first == 'saints') {
    Navigator.pushNamed(context, '/saints', arguments: parts.last);
    return;
  }
  unawaited(launchUrl(target, mode: LaunchMode.inAppBrowserView));
}

List<InlineSpan> _cardSpans(Iterable<dom.Node> nodes, BuildContext context) => [
  for (final node in nodes)
    if (node is dom.Text)
      TextSpan(text: _text(node.data))
    else if (node is dom.Element)
      if ((node.localName == 'a' ? _cardUri(node) : null) case final Uri target)
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: InkWell(
            onTap: () => _openCardLink(context, target),
            child: Text(
              _text(node.text),
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        )
      else if (const [
        'a',
        'strong',
        'b',
        'span',
        'em',
        'time',
      ].contains(node.localName))
        TextSpan(
          style: const ['b', 'strong'].contains(node.localName)
              ? const TextStyle(fontWeight: FontWeight.w600)
              : null,
          children: _cardSpans(node.nodes, context),
        ),
];

List<Widget> _renderCard(dom.Element element, BuildContext context) {
  Widget lines(Iterable<dom.Node> nodes) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text.rich(TextSpan(children: _cardSpans(nodes, context))),
  );

  switch (element.localName) {
    case 'h3':
      return [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(
            element.text,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ];
    case 'dl':
      return [
        for (final div in element.children)
          lines(
            div.children.expand(
              (part) => part.localName == 'dt'
                  ? [dom.Element.tag('strong')..text = '${part.text.trim()} ']
                  : part.nodes,
            ),
          ),
      ];
    case 'ul':
      return [
        for (final item in element.children) ..._renderCard(item, context),
      ];
    case 'li':
    case 'div':
      final blocks = element.children
          .where(
            (child) => const [
              'h3',
              'div',
              'ul',
              'p',
              'details',
            ].contains(child.localName),
          )
          .toList();
      final inline = element.nodes
          .where((node) => !blocks.contains(node))
          .toList();
      return [
        if (inline.any((node) => node.text?.trim().isNotEmpty == true))
          lines(inline),
        for (final block in blocks) ..._renderCard(block, context),
        if (element.localName == 'li') const SizedBox(height: 4),
      ];
    case 'details':
      return [
        ExpansionTile(
          dense: true,
          tilePadding: EdgeInsets.zero,
          title: Text(element.querySelector('summary')?.text ?? 'Основание'),
          children: [
            for (final child in element.children)
              if (child.localName != 'summary') ..._renderCard(child, context),
          ],
        ),
      ];
    case 'p':
      return [lines(element.nodes)];
    case 'nav':
      return [
        Wrap(
          spacing: 10,
          children: [
            for (final link in element.querySelectorAll('a'))
              if (_cardUri(link) case final target?)
                TextButton(
                  onPressed: () => _openCardLink(context, target),
                  child: Text(link.text),
                ),
          ],
        ),
      ];
    default:
      return const [];
  }
}
