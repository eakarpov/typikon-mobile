import 'package:flutter_redux/flutter_redux.dart';
import '../store/models/models.dart';
import '../utils/script_convert.dart';
import 'package:flutter/material.dart';
import '../apiMapper/posledovanie.dart';
import '../dto/posledovanie.dart';
import '../pages/posledovanie_page.dart' show PosledovanieRowView;
import '../store/rule_marks.dart' show ruleGender;
import 'api_error_view.dart';

const psalterBeforeTitle = 'Молитвы перед чтением Псалтири';
const psalterAfterTitle = 'Молитвы после чтения Псалтири';

class PsalterBookPrayers extends StatefulWidget {
  final bool before;
  final Future<Posledovanie> Function(String key)? loader;
  const PsalterBookPrayers({super.key, required this.before, this.loader});
  @override
  State<PsalterBookPrayers> createState() => _State();
}

class _State extends State<PsalterBookPrayers> {
  late Future<Posledovanie> future;
  String? _lang;
  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(covariant PsalterBookPrayers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.before != widget.before || oldWidget.loader != widget.loader)
      _load();
  }

  void _load({String? lang}) {
    _lang = lang ?? _lang ?? "cu";
    future = () async {
      final key = widget.before ? 'psaltir-before' : 'psaltir-after';
      return widget.loader != null
          ? widget.loader!(key)
          : getPosledovanie(key, lang: _lang!, gender: await ruleGender());
    }();
  }

  @override
  Widget build(BuildContext context) => StoreConnector<AppState, String>(
    converter: (store) =>
        store.state.settings.script == scriptCivil ? "cu_gr" : "cu",
    distinct: true,
    builder: (context, lang) {
      if (_lang != lang) _load(lang: lang);
      return FutureBuilder<Posledovanie>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return errorViewFor(
              context,
              snapshot.error,
              'Не удалось загрузить молитвы Псалтири.',
              () => setState(() => _load()),
            );
          if (!snapshot.hasData)
            return const Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            );
          if (snapshot.data!.rows.isEmpty)
            return const Text('В корпусе пока нет этого чина.');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  widget.before ? psalterBeforeTitle : psalterAfterTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final row in snapshot.data!.rows)
                PosledovanieRowView(
                  row: row,
                  churchSlavonic: snapshot.data!.lang != "cu_gr",
                  readingNotes: true,
                ),
            ],
          );
        },
      );
    },
  );
}
