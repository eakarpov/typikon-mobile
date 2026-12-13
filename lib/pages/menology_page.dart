import 'dart:async';

import 'package:flutter/material.dart';

import '../api/menology.dart';
import '../components/menology_day_sheet.dart';
import '../dto/menology.dart';
import '../utils/signs.dart';

class MenologyPage extends StatefulWidget {
  const MenologyPage({super.key, this.api, this.now = DateTime.now});

  final MenologyApi? api;
  final DateTime Function() now;

  @override
  State<MenologyPage> createState() => _MenologyPageState();
}

class _MenologyPageState extends State<MenologyPage> {
  late final _api = widget.api ?? MenologyApi();
  late final StreamSubscription<void> _changes;
  MenologyUstav _ustav = synodalMenology;
  MenologyStyle _style = MenologyStyle.gregorian;
  bool _churchYear = false;
  late int _year, _index;
  late List<MenologyMonth> _months;
  late Future<MenologyRange> _range;

  MenologyMonth get _month => _months[_index];
  DateTime get _today => widget.now().toUtc().add(const Duration(hours: 3));

  @override
  void initState() {
    super.initState();
    _selectYear(_today.year, focus: civilMenologyKey(_today));
    _changes = _api.versions.changes.listen((_) {
      if (mounted) setState(_loadRange);
    });
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  void _loadRange() {
    _range = _api.range(_ustav.id, _month);
  }

  void _selectYear(int year, {String? focus, bool atEnd = false}) {
    _year = year.clamp(2, 9997);
    _months = menologyYear(
      year: _year,
      churchYear: _churchYear,
      style: _style,
      churchStyle: _ustav.style,
    );
    final index = focus == null
        ? -1
        : _months.indexWhere(
            (month) => month.days.any((day) => day.civil == focus),
          );
    _index = index >= 0 ? index : (atEnd ? _months.length - 1 : 0);
    _loadRange();
  }

  void _goTo(DateTime date) => _selectYear(
    menologyYearOf(date, churchYear: _churchYear, churchStyle: _ustav.style),
    focus: civilMenologyKey(date),
  );

  void _move(int delta) {
    final target = _index + delta;
    setState(() {
      if (target < 0 || target >= _months.length) {
        _selectYear(_year + delta, atEnd: delta < 0);
      } else {
        _index = target;
        _loadRange();
      }
    });
  }

  Future<void> _settings() async {
    final result = await showModalBottomSheet<_MenologyOptions>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _Settings(
        api: _api,
        options: (
          ustav: _ustav,
          style: _style,
          churchYear: _churchYear,
          year: _year,
        ),
      ),
    );
    if (!mounted || result == null) return;
    final focus = DateTime.parse(_month.days.first.civil);
    final boundaryChanged =
        result.churchYear != _churchYear ||
        (result.churchYear && result.ustav.style != _ustav.style);
    setState(() {
      _ustav = result.ustav;
      _style = result.style;
      _churchYear = result.churchYear;
      final year = boundaryChanged && result.year == _year
          ? menologyYearOf(
              focus,
              churchYear: _churchYear,
              churchStyle: _ustav.style,
            )
          : result.year;
      _selectYear(year, focus: civilMenologyKey(focus));
    });
  }

  void _openDay(String date) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) =>
          MenologyDaySheet(api: _api, date: date, ustav: _ustav, style: _style),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Месяцеслов'),
      actions: [
        IconButton(
          tooltip: 'Сегодня',
          onPressed: () => setState(() => _goTo(_today)),
          icon: const Icon(Icons.today_outlined),
        ),
        IconButton(
          tooltip: 'Устав и календарь',
          onPressed: _settings,
          icon: const Icon(Icons.tune),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(_ustav.label, textAlign: TextAlign.center),
        Text(
          '${_style.label} стиль · ${_churchYear ? 'Церковный' : 'Гражданский'} год',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              tooltip: 'Предыдущий месяц',
              onPressed: _year == 2 && _index == 0 ? null : () => _move(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: DropdownButton<int>(
                isExpanded: true,
                value: _index,
                items: [
                  for (var index = 0; index < _months.length; index++)
                    DropdownMenuItem(
                      value: index,
                      child: Text(
                        '${menologyMonths[_months[index].month - 1]} ${_months[index].year}',
                      ),
                    ),
                ],
                onChanged: (index) {
                  if (index == null || index == _index) return;
                  setState(() {
                    _index = index;
                    _loadRange();
                  });
                },
              ),
            ),
            IconButton(
              tooltip: 'Следующий месяц',
              onPressed: _year == 9997 && _index == _months.length - 1
                  ? null
                  : () => _move(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        FutureBuilder(
          key: ValueKey((
            _ustav.id,
            _month.days.first.civil,
            _month.days.last.civil,
          )),
          future: _range,
          builder: (context, snapshot) {
            final pending = snapshot.connectionState != ConnectionState.done;
            final data = snapshot.data;
            return Column(
              children: [
                if (pending) const LinearProgressIndicator(),
                _CalendarGrid(
                  month: _month,
                  marks: data?.marks ?? const {},
                  today: civilMenologyKey(_today),
                  open: _openDay,
                ),
                if (!pending && data?.complete != true)
                  TextButton(
                    onPressed: () => setState(_loadRange),
                    child: Text(
                      data == null
                          ? 'Отметки недоступны · Повторить'
                          : 'Отметки загружены частично · Повторить',
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        const Text('◆ Великий праздник или Пасха · Пост выделен цветом'),
      ],
    ),
  );
}

const _signIds = {
  'velikoe-bdenie': 'GREAT_VIGIL',
  'velikiy': 'GREAT_VIGIL',
  'bdenie': 'VIGIL',
  'bdenie-postnoe': 'VIGIL',
  'bdenie-pashalnoe': 'VIGIL',
  'polieley': 'POLYELEOS',
  'polieley-postnyi': 'POLYELEOS',
  'polieley-pashalnyi': 'POLYELEOS',
  'slavoslovie': 'DOXOLOGIC',
  'shesterichnaya': 'SIX_STICHERA',
  'shesterichnaya-pashalnaya': 'SIX_STICHERA',
  'bez-znaka': 'NO_SIGN',
  'alliluinaya': 'HALLELUJAH',
  'alliluynaya': 'HALLELUJAH',
  'alliluinaya-postnaya': 'HALLELUJAH',
  'lent-alleluia': 'HALLELUJAH',
  'saturday-alleluia': 'HALLELUJAH',
  'postnaya-prezhdeosvyashchennaya': 'HALLELUJAH',
};

class _CalendarGrid extends StatelessWidget {
  const _CalendarGrid({
    required this.month,
    required this.marks,
    required this.today,
    required this.open,
  });

  final MenologyMonth month;
  final Map<String, MenologyMark> marks;
  final String today;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Row(
          children: [
            for (final day in const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'])
              Expanded(child: Center(child: Text(day))),
          ],
        ),
        const SizedBox(height: 4),
        GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
            mainAxisExtent: 53,
          ),
          itemCount: month.leading + month.days.length,
          itemBuilder: (_, index) {
            if (index < month.leading) return const SizedBox.shrink();
            final day = month.days[index - month.leading];
            final mark = marks[day.civil];
            final standard = _signIds[mark?.sign] ?? mark?.sign;
            final glyph = standard == null ? null : signGlyph(standard);
            final major = mark?.majorFeasts.isNotEmpty == true;
            final label = [
              '${day.number} · ${menologyMonths[month.month - 1]} ${month.year}',
              if (major) ...mark!.majorFeasts,
              if (mark != null) menologyFasting[mark.fasting]!,
              if (mark != null)
                standard == null ? 'Знак не определён' : signLabel(standard),
            ].join(' · ');
            final background = switch (mark?.fasting) {
              'fast' => colors.secondaryContainer,
              'mixed' => colors.tertiaryContainer,
              _ => colors.surfaceContainerLow,
            };
            return Semantics(
              label: label,
              button: true,
              onTap: () => open(day.civil),
              selected: day.civil == today,
              child: ExcludeSemantics(
                child: Material(
                  color: background,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                    side: day.civil == today
                        ? BorderSide(color: colors.primary, width: 2)
                        : BorderSide.none,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => open(day.civil),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${day.number}',
                            style: TextStyle(
                              fontWeight: major || day.civil == today
                                  ? FontWeight.bold
                                  : null,
                            ),
                          ),
                          if (mark != null)
                            Text(
                              [
                                if (major) '◆',
                                glyph?.glyph ??
                                    switch (standard) {
                                      'NO_SIGN' => '□',
                                      'HALLELUJAH' => 'А',
                                      null => '?',
                                      _ => '·',
                                    },
                                if (mark.fasting == 'unknown') '⁇',
                              ].join(' '),
                              style: TextStyle(color: glyph?.color),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

typedef _MenologyOptions = ({
  MenologyUstav ustav,
  MenologyStyle style,
  bool churchYear,
  int year,
});

class _Settings extends StatefulWidget {
  const _Settings({required this.api, required this.options});
  final MenologyApi api;
  final _MenologyOptions options;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late Future<List<MenologyUstav>> _profiles = widget.api.ustavy();
  late MenologyUstav _ustav = widget.options.ustav;
  late MenologyStyle _style = widget.options.style;
  late bool _churchYear = widget.options.churchYear;
  late final _year = TextEditingController(text: '${widget.options.year}');
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Устав и календарь',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            FutureBuilder(
              future: _profiles,
              builder: (context, snapshot) {
                final profiles = <String, MenologyUstav>{
                  _ustav.id: _ustav,
                  for (final item in snapshot.data ?? const <MenologyUstav>[])
                    item.id: item,
                };
                return Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _ustav.id,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Устав'),
                      items: [
                        for (final item in profiles.values)
                          DropdownMenuItem(
                            value: item.id,
                            child: Text(
                              item.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) setState(() => _ustav = profiles[id]!);
                      },
                    ),
                    if (snapshot.hasError)
                      TextButton(
                        onPressed: () {
                          final next = widget.api.ustavy();
                          setState(() {
                            _profiles = next;
                          });
                        },
                        child: const Text(
                          'Список уставов недоступен · Повторить',
                        ),
                      ),
                  ],
                );
              },
            ),
            DropdownButtonFormField<bool>(
              initialValue: _churchYear,
              decoration: const InputDecoration(labelText: 'Границы года'),
              items: const [
                DropdownMenuItem(value: false, child: Text('Гражданский год')),
                DropdownMenuItem(value: true, child: Text('Церковный год')),
              ],
              onChanged: (value) =>
                  setState(() => _churchYear = value ?? false),
            ),
            DropdownButtonFormField<MenologyStyle>(
              initialValue: _style,
              decoration: const InputDecoration(labelText: 'Стиль дат'),
              items: [
                for (final style in MenologyStyle.values)
                  DropdownMenuItem(value: style, child: Text(style.label)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _style = value);
              },
            ),
            TextFormField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: _churchYear ? 'Год начала' : 'Год',
              ),
              validator: (value) {
                final year = int.tryParse(value?.trim() ?? '');
                return year == null || year < 2 || year > 9997
                    ? 'Укажите год от 2 до 9997'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                Navigator.pop(context, (
                  ustav: _ustav,
                  style: _style,
                  churchYear: _churchYear,
                  year: int.parse(_year.text.trim()),
                ));
              },
              child: const Text('Показать'),
            ),
          ],
        ),
      ),
    ),
  );
}
