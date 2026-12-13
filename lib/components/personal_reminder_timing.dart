import 'package:flutter/material.dart';
import '../store/pomyannik_cache.dart';

class PersonalReminderTiming extends StatefulWidget {
  const PersonalReminderTiming({super.key, this.enabled = true});
  final bool enabled;
  @override
  State<PersonalReminderTiming> createState() => _PersonalReminderTimingState();
}

class _PersonalReminderTimingState extends State<PersonalReminderTiming> {
  bool? _evening;
  @override
  void initState() {
    super.initState();
    personalRemindersOnEve().then((value) {
      if (mounted) setState(() => _evening = value);
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: RadioGroup<bool>(
      groupValue: _evening,
      onChanged: (value) => _onChanged?.call(value),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Когда напоминать об именинах и днях рождения'),
          RadioListTile<bool>(
            contentPadding: EdgeInsets.zero,
            title: const Text('В сам день'),
            subtitle: const Text('С 8:00 по времени телефона'),
            value: false,
            enabled: widget.enabled && _evening != null,
          ),
          RadioListTile<bool>(
            contentPadding: EdgeInsets.zero,
            title: const Text('Накануне в 18:00'),
            subtitle: const Text('«Завтра день рождения…» / «Завтра именины…»'),
            value: true,
            enabled: widget.enabled && _evening != null,
          ),
          const Text(
            'Для людей с включённым напоминанием в карточке. '
            'Нужны общие напоминания помянника и разрешение на уведомления. '
            'Фоновая работа системы может задержать доставку.',
          ),
        ],
      ),
    ),
  );

  ValueChanged<bool?>? get _onChanged => !widget.enabled || _evening == null
      ? null
      : (value) async {
          if (value == null) return;
          await setPersonalRemindersOnEve(value);
          if (mounted) setState(() => _evening = value);
        };
}
