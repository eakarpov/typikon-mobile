import 'package:flutter/material.dart';
import '../apiMapper/commemoration.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../store/store.dart' show appStore;
import '../components/api_error_view.dart';

const commemorationPlaces = {
  'psalter-1': 'Псалтирь · после первой славы',
  'psalter-2': 'Псалтирь · после второй славы',
  'psalter-3': 'Псалтирь · после третьей славы',
  'morning-living': 'Утренние молитвы · о здравии',
  'morning-departed': 'Утренние молитвы · о упокоении',
};

class CommemorationSettingsPage extends StatefulWidget {
  const CommemorationSettingsPage({super.key});
  @override
  State<CommemorationSettingsPage> createState() => _State();
}

class _State extends State<CommemorationSettingsPage> {
  Map<String, dynamic>? data;
  Object? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final d = await personalBookRequest('commemoration');
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> save(String place, Map<String, dynamic> selection) async {
    setState(() => busy = true);
    final owner = appStore?.state.auth.userId;
    try {
      final d = await personalBookRequest(
        'commemoration',
        method: 'PUT',
        body: {
          'settings': {place: selection},
        },
      );
      final prefs = await SharedPreferences.getInstance();
      for (final key
          in prefs
              .getKeys()
              .where(
                (k) =>
                    k.startsWith('commemoration.v1.$owner.') ||
                    k.startsWith('commemoration.morning.$owner.'),
              )
              .toList()) {
        await prefs.remove(key);
      }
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
    final morning = place.startsWith('morning-');
    final kind = place == 'morning-living' ? 'living' : 'departed';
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
                    save(
                      place,
                      v.startsWith('group:')
                          ? {
                              'mode': 'group',
                              'group': v.substring(6),
                              'for': morning ? kind : 'both',
                            }
                          : {'mode': v},
                    );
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
