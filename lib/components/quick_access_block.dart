import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import '../store/models/models.dart';
import '../utils/quick_access.dart';

class QuickAccessBlock extends StatelessWidget {
  const QuickAccessBlock({super.key});

  @override
  Widget build(BuildContext context) => StoreConnector<AppState, AppState>(
    converter: (store) => store.state,
    builder: (context, state) {
      final entries = selectedQuickAccess(state.settings.quickAccess);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Быстрый доступ',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Настроить быстрый доступ',
                  icon: const Icon(Icons.tune),
                  onPressed: () =>
                      Navigator.pushNamed(context, '/settings/quick-access'),
                ),
              ],
            ),
            if (entries.isEmpty)
              TextButton(
                onPressed: () =>
                    Navigator.pushNamed(context, '/settings/quick-access'),
                child: const Text('Выберите до 6 пунктов в настройках'),
              ),
            for (var i = 0; i < entries.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _tile(
                          context,
                          entries[i],
                          state.auth.isSignedIn,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: i + 1 < entries.length
                            ? _tile(
                                context,
                                entries[i + 1],
                                state.auth.isSignedIn,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _tile(BuildContext context, QuickAccessEntry entry, bool signedIn) {
    final enabled = !entry.requiresSignIn || signedIn;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('quick-access-tile-${entry.id}'),
        onTap: enabled
            ? () => Navigator.pushNamed(
                context,
                entry.route,
                arguments: entry.arguments,
              )
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: enabled ? null : Theme.of(context).disabledColor,
                    ),
                  ),
                  if (!enabled)
                    const Text(
                      'Войдите в аккаунт',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
