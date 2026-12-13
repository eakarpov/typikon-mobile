import '../components/day_reading.dart';
import '../components/day_offline_button.dart';
import 'package:flutter/material.dart';

import 'package:intl/intl.dart';

import 'package:typikon/apiMapper/calendar.dart';
import 'package:typikon/dto/calendar.dart';
import 'package:typikon/components/async_view.dart';
import 'package:typikon/components/table_of_contents.dart';
import 'package:typikon/components/day_memories.dart';
import 'package:typikon/components/trapeza_line.dart';
import 'package:typikon/utils/selected_day.dart';

class CalculatorPage extends StatefulWidget {
  const CalculatorPage(context, {super.key});

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _Section {
  final String title;
  final List<CalendarDayPartItem> items;

  final int index;

  _Section(this.index, this.title, this.items);
}

class _CalculatorPageState extends State<CalculatorPage>
    with WidgetsBindingObserver, SelectedDay {
  late Future<CalendarDay> currentDay;

  final Map<int, GlobalKey> _sectionKeys = {};
  final Map<(int, int), GlobalKey> _itemKeys = {};

  Future<void> _refresh() {
    reloadSelectedDay();
    return settle(currentDay);
  }

  /// Как калькулятор грузит свой день; когда — знает примесь SelectedDay.
  @override
  void loadDay(DateTime day) {
    currentDay = getCalendarDay(SelectedDay.keyOf(day));
  }

  GlobalKey _sectionKey(int index) =>
      _sectionKeys.putIfAbsent(index, GlobalKey.new);
  GlobalKey _itemKey(int section, int item) =>
      _itemKeys.putIfAbsent((section, item), GlobalKey.new);

  List<_Section> _sections(CalendarDay data) => [
    for (final (index, section) in data.readings.indexed)
      _Section(
        index,
        section.title,
        section.items.where((item) => item.isVisible).toList(),
      ),
  ].where((section) => section.items.isNotEmpty).toList();

  List<TocEntry> _toc(List<_Section> sections) => [
    for (final section in sections)
      TocEntry(
        title: section.title,
        anchorKey: _sectionKey(section.index),
        children: [
          for (final (index, item) in section.items.indexed)
            TocEntry(
              title: item.title,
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
              Text(item.title, style: titleStyle),
              DayReadingInfo(
                details: item.details,
                memoryReadings: memoryReadings,
                title: item.title,
                description: item.description,
                cite: item.cite,
                content: item.content,
              ),
              DayReadingBody(
                details: item.details,
                pericope: item.pericope,
                textId: item.id,
                content: item.content,
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    DateFormat format = DateFormat("dd.MM.yyyy");
    // String value = _selectedDate.isRegistered ? format.format(_selectedDate.value) : "Не задано";
    String value = format.format(selectedDay);
    return Scaffold(
      appBar: AppBar(
        title: Text(value, style: TextStyle(fontFamily: "OldStandard")),
        actions: <Widget>[
          FutureBuilder<CalendarDay>(
            future: currentDay,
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
          IconButton(
            tooltip: "Выбрать дату",
            icon: Icon(Icons.calendar_today, color: Colors.white),
            onPressed: pickDay,
          ),
        ],
      ),
      body: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: AsyncView<CalendarDay>(
          future: currentDay,
          // Прежде здесь на всякий отказ стояло «Для этой даты формирование
          // выдачи недоступно» — в том числе когда просто не было сети.
          message: "Не удалось составить чтения на этот день.",
          onRetry: reloadSelectedDay,
          onRefresh: _refresh,
          builder: (context, data) {
            final sections = _sections(data);
            final memoryReadings = data.memoryReadings;
            return SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Своим запросом: служба устава отвечает до восьми
                    // секунд, и чтения ждать её не должны.
                    TrapezaLine(date: selectedDay),
                    DayMemoriesView(memories: data.memories),
                    TextButton(
                      onPressed: () => Navigator.pushNamed(context, '/ordo'),
                      child: const Text('Служба дня →'),
                    ),
                    DayOfflineButton(date: SelectedDay.keyOf(selectedDay), onSaved: reloadSelectedDay),
                    ...sections.map(
                      (section) => renderItem(context, section, memoryReadings),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
