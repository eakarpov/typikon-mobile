import '../components/day_reading.dart';
import 'package:flutter/material.dart';

import 'package:typikon/components/async_view.dart';
import 'package:flutter_redux/flutter_redux.dart';

import 'package:typikon/apiMapper/days.dart';
import 'package:typikon/dto/day.dart';
import 'package:typikon/store/models/models.dart';
import 'package:typikon/components/table_of_contents.dart';

class DaysPage extends StatefulWidget {
  final String id;
  final Future<DayTexts> Function(String) loadDay;

  const DaysPage(context, {super.key, required this.id, this.loadDay = getDay});

  @override
  State<DaysPage> createState() => _DaysPageState();
}

class _Section {
  final String title;

  /// Только те пункты, которые есть что показать: у слота бывают заготовки без
  /// текста и без зачала, и рисовать их пустым заголовком незачем.
  final List<DayTextsPart> items;

  final int index;

  _Section(this.index, this.title, List<DayTextsPart> parts)
    : items = parts.where((item) => item.isVisible).toList();

  bool get isEmpty => items.isEmpty;
}

class _DaysPageState extends State<DaysPage> {
  late Future<DayTexts> day;

  final Map<int, GlobalKey> _sectionKeys = {};
  final Map<(int, int), GlobalKey> _itemKeys = {};

  @override
  void initState() {
    super.initState();
    day = widget.loadDay(widget.id);
  }

  /// Повторная попытка после отказа. Прежде на её месте стоял текст
  /// исключения: прочесть его нечем, а повторить — нечем тем более.
  Future<void> _refresh() {
    _retry();
    return settle(day);
  }

  void _retry() {
    setState(() {
      day = widget.loadDay(widget.id);
    });
  }

  GlobalKey _sectionKey(int index) =>
      _sectionKeys.putIfAbsent(index, GlobalKey.new);
  GlobalKey _itemKey(int section, int item) =>
      _itemKeys.putIfAbsent((section, item), GlobalKey.new);

  List<_Section> _sections(DayTexts data) => [
    for (final (index, section) in data.readings.indexed)
      _Section(index, section.title, section.items),
  ].where((section) => !section.isEmpty).toList();

  String _itemTitle(DayTextsPart item) =>
      item.details.continuous?.title ??
      (item.pericope?.label.isNotEmpty == true
          ? item.pericope!.label
          : (item.text?.name.isNotEmpty == true
                ? item.text!.name
                : (item.description.isNotEmpty ? item.description : 'Чтение')));

  List<TocEntry> _toc(List<_Section> sections) => [
    for (final section in sections)
      TocEntry(
        title: section.title,
        anchorKey: _sectionKey(section.index),
        children: [
          for (final (index, item) in section.items.indexed)
            TocEntry(
              title: _itemTitle(item),
              anchorKey: _itemKey(section.index, index),
            ),
        ],
      ),
  ];

  Widget renderItem(
    BuildContext context,
    _Section section,
    Map<String, List<Pericope>> memoryReadings,
  ) {
    const titleStyle = TextStyle(
      fontWeight: FontWeight.bold,
      color: Colors.red,
    );
    return Column(
      key: _sectionKey(section.index),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(section.title, style: titleStyle),
        for (final (index, item) in section.items.indexed)
          Column(
            key: _itemKey(section.index, index),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_itemTitle(item), style: titleStyle),
              DayReadingInfo(
                details: item.details,
                memoryReadings: memoryReadings,
                title: _itemTitle(item),
                description: item.description,
                cite: item.cite,
                content: item.text?.content ?? '',
              ),
              DayReadingBody(
                details: item.details,
                pericope: item.pericope,
                textId: item.text?.id,
                content: item.text?.content ?? '',
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // DateFormat format = DateFormat("dd.MM.yyyy");
    // String value = _selectedDate.isRegistered ? format.format(_selectedDate.value) : "Не задано";
    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<DayTexts>(
          future: day,
          builder: (context, future) {
            if (future.hasData) {
              return Text(
                "Чтение на день: ${future.data!.name}",
                style: TextStyle(fontFamily: "OldStandard"),
              );
            }
            return Text("");
          },
        ),
        actions: <Widget>[
          FutureBuilder<DayTexts>(
            future: day,
            builder: (context, future) {
              if (!future.hasData) return SizedBox.shrink();
              final sections = _sections(future.data!);
              if (sections.isEmpty) return SizedBox.shrink();
              return IconButton(
                icon: Icon(Icons.toc, color: Colors.white),
                tooltip: "Оглавление",
                onPressed: () => showTableOfContents(context, _toc(sections)),
              );
            },
          ),
        ],
      ),
      body: Container(
        color:
            StoreProvider.of<AppState>(
              context,
            ).state.settings.backgroundColor ??
            Theme.of(context).scaffoldBackgroundColor,
        child: AsyncView<DayTexts>(
          future: day,
          message: "Не удалось загрузить чтения дня.",
          onRetry: _retry,
          onRefresh: _refresh,
          isEmpty: (data) => _sections(data).isEmpty,
          emptyMessage: "На этот день чтений нет.",
          builder: (context, data) {
            final sections = _sections(data);
            final memoryReadings = data.memoryReadings;
            List<Widget> children = sections
                .map((section) => renderItem(context, section, memoryReadings))
                .expand(
                  (element) => [
                    element,
                    Image.asset("assets/images/divider.png"),
                  ],
                )
                .toList();
            if (children.isNotEmpty) {
              children.removeLast();
            }
            children.add(Image.asset("assets/images/end-ornament.png"));

            return SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(children: children),
              ),
            );
          },
        ),
      ),
    );
  }
}
