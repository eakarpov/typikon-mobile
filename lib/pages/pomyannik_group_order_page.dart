import 'package:flutter/material.dart';
import '../apiMapper/commemoration.dart';
import '../components/api_error_view.dart' show failureMessage;

class PomyannikGroupOrderPage extends StatefulWidget {
  final Map<String, String> groups;
  final Future<void> Function(List<String> ids)? saver;
  const PomyannikGroupOrderPage({super.key, required this.groups, this.saver});
  @override
  State<PomyannikGroupOrderPage> createState() => _State();
}

class _State extends State<PomyannikGroupOrderPage> {
  late final ids = widget.groups.keys.toList();
  bool busy = false;
  String? error;
  void move(int index, int delta) => setState(() {
    final id = ids.removeAt(index);
    ids.insert(index + delta, id);
  });
  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.saver != null) {
        await widget.saver!(ids);
      } else {
        await personalBookRequest('groups', method: 'PUT', body: {'ids': ids});
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          error = failureMessage(e, 'Порядок групп не сохранён');
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Порядок групп'),
      actions: [
        TextButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Сохранение…' : 'Сохранить'),
        ),
      ],
    ),
    body: Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Группы выше выводятся первыми. Если имя состоит в нескольких группах, учитывается самая высокая из них. Внутри группы сохраняется порядок имён. Имена без группы — в конце.',
          ),
        ),
        if (error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
        Expanded(
          child: ListView.builder(
            itemCount: ids.length,
            itemBuilder: (context, index) => ListTile(
              key: ValueKey(ids[index]),
              title: Text(widget.groups[ids[index]]!),
              leading: Text('${index + 1}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Выше',
                    onPressed: busy || index == 0
                        ? null
                        : () => move(index, -1),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    tooltip: 'Ниже',
                    onPressed: busy || index == ids.length - 1
                        ? null
                        : () => move(index, 1),
                    icon: const Icon(Icons.arrow_downward),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
