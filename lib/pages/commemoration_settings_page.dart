import '../utils/commemoration_day.dart';
import 'package:flutter/material.dart';
import '../apiMapper/commemoration.dart';
import '../store/store.dart' show appStore;
import '../components/api_error_view.dart';

const commemorationPlaces = {
  'psalter-1': 'Псалтирь · после первой славы',
  'psalter-2': 'Псалтирь · после второй славы',
  'psalter-3': 'Псалтирь · после третьей славы',
  'morning-living': 'Утренние молитвы · о здравии',
  'morning-departed': 'Утренние молитвы · о упокоении',
  'evening-living': 'Вечерние молитвы · о здравии',
  'evening-departed': 'Вечерние молитвы · о упокоении',
};

class CommemorationSettingsPage extends StatefulWidget {
  const CommemorationSettingsPage({super.key, this.loader, this.saver});
  final Future<Map<String, dynamic>> Function()? loader;
  final Future<Map<String, dynamic>> Function(
    String place,
    Map<String, dynamic> selection,
  )?
  saver;
  @override
  State<CommemorationSettingsPage> createState() => _State();
}

class _State extends State<CommemorationSettingsPage> {
  Map<String, dynamic>? data;
  Object? error;
  bool busy = false;
  final Map<String, int> portionSizes = {};
  @override
  void initState() {
    super.initState();
    load();
  }

  int initialPortionSize(String place) {
    final size = portionSizes[place] ?? 10;
    return size >= 1 && size <= 1000 ? size : 10;
  }

  Future<void> load() async {
    try {
      final d =
          await (widget.loader?.call() ?? personalBookRequest('commemoration'));
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> save(String place, Map<String, dynamic> selection) async {
    setState(() => busy = true);
    final owner = appStore?.state.auth.userId;
    try {
      final d = widget.saver != null
          ? await widget.saver!(place, selection)
          : await personalBookRequest(
              'commemoration',
              method: 'PUT',
              body: {
                'settings': {place: selection},
              },
            );
      await invalidateCommemorationSnapshots(owner);
      if (mounted && owner == appStore?.state.auth.userId)
        setState(() => data = {...data!, 'settings': d['settings']});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failureMessage(e, 'Настройка не сохранена'))),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Имена при чтении')),
    body: data == null
        ? (error != null
              ? ApiErrorView(
                  error: error,
                  message: 'Не удалось загрузить настройки',
                  onRetry: load,
                )
              : const Center(child: CircularProgressIndicator()))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Настройки сохраняются в аккаунте и действуют также на сайте.',
              ),
              for (final entry in commemorationPlaces.entries)
                slot(entry.key, entry.value),
            ],
          ),
  );
  Widget slot(String place, String title) {
    final selection = Map<String, dynamic>.from(data!['settings'][place]);
    final morning =
        place.startsWith('morning-') || place.startsWith('evening-');
    final kind = place.endsWith('-living') ? 'living' : 'departed';
    final daily = selection['daily'] is Map
        ? Map<String, dynamic>.from(selection['daily'])
        : null;
    final groups = <String, String>{
      for (final g in data!['groups'] as List)
        g['id'] as String: g['name'] as String,
    };
    if (selection['mode'] == 'group')
      groups.putIfAbsent(selection['group'], () => 'Группа не найдена');
    final value = selection['mode'] == 'group'
        ? 'group:${selection['group']}'
        : selection['mode'] as String;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title),
          DropdownButton<String>(
            isExpanded: true,
            value: value,
            onChanged: busy
                ? null
                : (v) {
                    if (v == null) return;
                    final next = v.startsWith('group:')
                        ? {
                            'mode': 'group',
                            'group': v.substring(6),
                            'for': morning ? kind : 'both',
                          }
                        : {'mode': v};
                    save(place, {...next, if (daily != null) 'daily': daily});
                  },
            items: [
              const DropdownMenuItem(value: 'none', child: Text('Без имён')),
              if (!morning || kind == 'living')
                const DropdownMenuItem(
                  value: 'living',
                  child: Text('Все имена о здравии'),
                ),
              if (!morning || kind == 'departed')
                const DropdownMenuItem(
                  value: 'departed',
                  child: Text('Все имена о упокоении'),
                ),
              for (final group in groups.entries)
                DropdownMenuItem(
                  value: 'group:${group.key}',
                  child: Text('Группа: ${group.value}'),
                ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Плавающий список на день'),
            subtitle: const Text(
              'Читать по N имён, продолжая со следующего имени на следующий день. В конце списка — переход к началу.',
            ),
            value: daily != null,
            onChanged: busy || selection['mode'] == 'none'
                ? null
                : (enabled) => save(place, {
                    ...selection,
                    'daily': enabled == true
                        ? {
                            'size': initialPortionSize(place),
                            'start': commemorationDay(),
                          }
                        : null,
                  }),
          ),
          if (daily != null) ...[
            TextFormField(
              key: ValueKey('$place:${daily['size']}:${daily['start']}'),
              initialValue: '${daily['size']}',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Имён в дневной порции (1–1000)',
                helperText: 'Если имён меньше — читаются все, без повторов.',
              ),
              onChanged: (value) =>
                  portionSizes[place] = int.tryParse(value) ?? 0,
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () {
                      final size = portionSizes[place] ?? daily['size'] as int;
                      if (size < 1 || size > 1000) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Укажите от 1 до 1000 имён.'),
                          ),
                        );
                        return;
                      }
                      save(place, {
                        ...selection,
                        'daily': {'size': size, 'start': commemorationDay()},
                      });
                    },
              child: const Text('Применить порцию с сегодняшнего дня'),
            ),
            Text(
              'Начало цикла: ${daily['start']}. Порция меняется в полночь по Москве.',
            ),
          ],
          if (!morning && selection['mode'] == 'group')
            DropdownButton<String>(
              isExpanded: true,
              value: selection['for'] ?? 'both',
              onChanged: busy
                  ? null
                  : (v) => save(place, {...selection, 'for': v}),
              items: const [
                DropdownMenuItem(
                  value: 'both',
                  child: Text('О здравии и о упокоении'),
                ),
                DropdownMenuItem(
                  value: 'living',
                  child: Text('Только о здравии'),
                ),
                DropdownMenuItem(
                  value: 'departed',
                  child: Text('Только о упокоении'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
