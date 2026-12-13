import 'package:flutter/material.dart';
import '../apiMapper/priest.dart';
import '../components/api_error_view.dart';
import '../dto/priest.dart';
import '../store/store.dart';
import '../utils/priest_notifications.dart';
import '../utils/notification_permission.dart';
import '../utils/push.dart';

class PriestSettingsPage extends StatefulWidget {
  const PriestSettingsPage({
    super.key,
    required this.profile,
    this.repository = const PriestRepository(),
  });
  final PriestProfile profile;
  final PriestRepository repository;
  @override
  State<PriestSettingsPage> createState() => _PriestSettingsPageState();
}

class _PriestSettingsPageState extends State<PriestSettingsPage> {
  final _form = GlobalKey<FormState>();
  late final List<PriestServiceSettings> _services;
  late final TextEditingController _donation;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _services = [
      for (final kind in priestServiceLabels.keys)
        widget.profile.services.where((s) => s.kind == kind).firstOrNull ??
            PriestServiceSettings(kind: kind),
    ];
    _donation = TextEditingController(text: widget.profile.donationDetails);
    if (widget.profile.services.isEmpty) _defaultZone();
  }

  Future<void> _defaultZone() async {
    final zone = await deviceTimeZone();
    if (mounted) {
      setState(() {
        for (var i = 0; i < _services.length; i++) {
          _services[i] = _services[i].copyWith(timeZone: zone);
        }
      });
    }
  }

  @override
  void dispose() {
    _donation.dispose();
    super.dispose();
  }

  void _update(int i, PriestServiceSettings value) =>
      setState(() => _services[i] = value);
  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final reminders = _services.any((s) => s.reminderEnabled);
      if (reminders) {
        if (!await ensureNotificationPermission() || !await enablePush()) {
          _message(
            'Не удалось включить уведомления. Проверьте разрешение и подключение.',
          );
          return;
        }
      }
      await widget.repository.saveSettings(_services, _donation.text);
      final owner = appStore?.state.auth.userId;
      if (owner != null) await setPriestPushWanted(owner, reminders);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      _message(
        failureMessage(
          e,
          'Настройки не сохранены. Обновите их перед повтором.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Настройки приёма')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Лимит считается в именах на одну службу. Записки принимаются целиком. '
            'После включения приёма очередь начнёт формироваться через несколько минут.',
          ),
          for (var i = 0; i < _services.length; i++) _card(i),
          const SizedBox(height: 16),
          TextFormField(
            controller: _donation,
            enabled: !_busy,
            maxLength: 1000,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Реквизиты для пожертвований · необязательно',
              helperText: 'Увидят подавшие закреплённые за вами записки.',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Сохраняем…' : 'Сохранить'),
          ),
        ],
      ),
    ),
  );
  Widget _card(int i) {
    final s = _services[i];
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Принимать: ${priestServiceLabels[s.kind]}'),
              value: s.enabled,
              onChanged: _busy
                  ? null
                  : (v) => _update(i, _services[i].copyWith(enabled: v)),
            ),
            TextFormField(
              key: ValueKey('limit:${s.kind}'),
              initialValue: '${s.namesLimit}',
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Лимит имён на службу',
              ),
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return n != null && n >= 1 && n <= 10000
                    ? null
                    : 'От 1 до 10000 имён';
              },
              onChanged: (v) {
                final n = int.tryParse(v);
                if (n != null) {
                  _services[i] = _services[i].copyWith(namesLimit: n);
                }
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Напомнить за час до службы'),
              subtitle: const Text(
                'Если останутся непомянутые записки. Доставка зависит от сети и системы.',
              ),
              value: s.reminderEnabled,
              onChanged: _busy
                  ? null
                  : (v) =>
                        _update(i, _services[i].copyWith(reminderEnabled: v)),
            ),
            if (s.acceptedNames > 0)
              Text(
                'Уже принято имён: ${s.acceptedNames}. Выключение приёма сохраняет принятые записки.',
              ),
          ],
        ),
      ),
    );
  }
}
