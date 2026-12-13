import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import '../store/models/models.dart';
import '../store/actions/actions.dart';
import '../utils/quick_access.dart';

class QuickAccessSettings extends StatelessWidget {
  const QuickAccessSettings({super.key});

  @override
  Widget build(BuildContext context) => StoreConnector<AppState, List<String>>(
    converter: (store) =>
        normalizeQuickAccess(store.state.settings.quickAccess),
    builder: (context, selected) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Выбрано ${selected.length} из $maxQuickAccess. '
            'Можно изменить порядок выбранных плашек ниже.',
          ),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey('settings-quick-access'),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (selected.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(
                    'Порядок плашек',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Перемещайте плашки кнопками выше и ниже. На главной они идут слева направо, затем сверху вниз.',
                  ),
                ),
                for (var index = 0; index < selected.length; index++)
                  _selectedTile(context, selected, index),
                const Divider(),
              ],
              for (final section
                  in quickAccessEntries.map((e) => e.section).toSet()) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    section,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                for (final entry in quickAccessEntries.where(
                  (e) => e.section == section,
                ))
                  CheckboxListTile(
                    key: ValueKey('quick-access-${entry.id}'),
                    title: Text(entry.title),
                    subtitle: entry.requiresSignIn
                        ? const Text('Доступно после входа')
                        : null,
                    value: selected.contains(entry.id),
                    onChanged: (enabled) {
                      final store = StoreProvider.of<AppState>(context);
                      final ids = normalizeQuickAccess(
                        store.state.settings.quickAccess,
                      ).toList();
                      if (enabled == true && !ids.contains(entry.id)) {
                        if (ids.length >= maxQuickAccess) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text(quickAccessLimitMessage),
                              ),
                            );
                          return;
                        }
                        ids.add(entry.id);
                      } else {
                        ids.remove(entry.id);
                      }
                      store.dispatch(ChangeQuickAccessAction(ids));
                    },
                  ),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _selectedTile(BuildContext context, List<String> selected, int index) {
    final entry = quickAccessEntries.firstWhere(
      (entry) => entry.id == selected[index],
    );
    return ListTile(
      key: ValueKey('quick-access-order-${entry.id}'),
      leading: Text('${index + 1}'),
      title: Text(entry.title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('quick-access-up-${entry.id}'),
            tooltip: 'Выше',
            onPressed: index == 0 ? null : () => _move(context, entry.id, -1),
            icon: const Icon(Icons.arrow_upward),
          ),
          IconButton(
            key: ValueKey('quick-access-down-${entry.id}'),
            tooltip: 'Ниже',
            onPressed: index == selected.length - 1
                ? null
                : () => _move(context, entry.id, 1),
            icon: const Icon(Icons.arrow_downward),
          ),
        ],
      ),
    );
  }

  void _move(BuildContext context, String id, int delta) {
    final store = StoreProvider.of<AppState>(context);
    final ids = normalizeQuickAccess(store.state.settings.quickAccess).toList();
    final index = ids.indexOf(id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= ids.length) return;
    ids.removeAt(index);
    ids.insert(target, id);
    store.dispatch(ChangeQuickAccessAction(ids));
  }
}
