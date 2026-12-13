import 'package:flutter/material.dart';
import '../domain/psalter_period.dart';
import '../store/psalter_period.dart';
import '../utils/psalter_period_notifications.dart';
import '../utils/notification_permission.dart';
import 'kathisma_page.dart';
import 'commemoration_settings_page.dart';

class PsalterPeriodPage extends StatefulWidget {
  const PsalterPeriodPage({super.key});
  @override
  State<PsalterPeriodPage> createState() => _State();
}

class _State extends State<PsalterPeriodPage> {
  PsalterPeriod? period;
  bool loading = true, saving = false;
  DateTime start = psalterDate(DateTime.now());
  late DateTime end = start.add(const Duration(days: 39));
  int first = 1;
  bool prayers = true, reminders = false;
  TimeOfDay time = const TimeOfDay(hour: 20, minute: 0);
  String? error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await loadPsalterPeriod();
    if (!mounted) return;
    setState(() {
      period = p;
      loading = false;
      if (p != null) {
        start = p.start;
        end = p.end;
        first = p.firstKathisma;
        prayers = p.withPrayers;
        reminders = p.reminderMinutes != null;
        if (reminders)
          time = TimeOfDay(
            hour: p.reminderMinutes! ~/ 60,
            minute: p.reminderMinutes! % 60,
          );
      }
    });
  }

  String date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  Future<void> _pick(bool from) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? start : end,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted)
      setState(() {
        if (from)
          start = psalterDate(picked);
        else
          end = psalterDate(picked);
      });
  }

  Future<void> _save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final p = PsalterPeriod(
        start: start,
        end: end,
        firstKathisma: first,
        withPrayers: prayers,
        reminderMinutes: reminders ? time.hour * 60 + time.minute : null,
        completed:
            period != null &&
                period!.start == start &&
                period!.end == end &&
                period!.firstKathisma == first
            ? period!.completed
            : {},
      );
      if (reminders && !await ensureNotificationPermission())
        throw const FormatException(
          'Разрешите уведомления в настройках телефона или выключите напоминание.',
        );
      await savePsalterPeriod(p);
      if (mounted) setState(() => period = p);
      try {
        await schedulePsalterPeriodReminder(p);
      } catch (_) {
        throw const FormatException(
          'Период сохранён, но напоминания не удалось запланировать. Повторите сохранение.',
        );
      }
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Период чтения сохранён')));
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is FormatException
              ? e.message
              : 'Не удалось сохранить период.',
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _mark(PsalterPeriod p, DateTime day, bool done) async {
    setState(() => saving = true);
    try {
      final next = p.mark(day, done);
      await savePsalterPeriod(next);
      if (mounted) setState(() => period = next);
      await schedulePsalterPeriodReminder(next);
    } catch (_) {
      if (mounted)
        setState(() => error = 'Не удалось обновить отметку или напоминания.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _remove() async {
    setState(() => saving = true);
    try {
      await savePsalterPeriod(null);
      await schedulePsalterPeriodReminder(null);
      if (mounted) setState(() => period = null);
    } catch (_) {
      if (mounted)
        setState(() => error = 'Не удалось удалить период или напоминания.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _day(PsalterPeriod p, DateTime day, {bool today = false}) {
    final index = p.indexOn(day)!;
    final done = p.isComplete(day);
    return ListTile(
      title: Text('${today ? 'Сегодня · ' : ''}${p.kathismaOn(day)}-я кафизма'),
      subtitle: Text(
        '${date(day)} · день ${index + 1} · круг ${index ~/ 20 + 1}${p.opensCycle(day) ? '\nМолитвы перед чтением Псалтири' : ''}${p.closesCycle(day) ? '\nПсалом 151 и молитвы после чтения Псалтири' : ''}',
      ),
      leading: Icon(done ? Icons.check_circle_outline : Icons.menu_book),
      trailing: Checkbox(
        value: done,
        onChanged: saving ? null : (v) => _mark(p, day, v == true),
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => KathismaPage(
            number: p.kathismaOn(day)!,
            departed: p.withPrayers,
            openingPrayer: p.opensCycle(day),
            closingPrayer: p.closesCycle(day),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = period;
    final today = DateTime.now();
    final days = end.difference(start).inDays + 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Псалтирь за период')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Одна кафизма в день по кругу. Выберите свою стартовую кафизму для чтения по соглашению. Начальная и конечная даты входят в период; число дней должно быть кратно 20.',
                ),
                if (p != null && p.indexOn(today) != null)
                  _day(p, today, today: true),
                ListTile(
                  title: const Text('Имена на славах'),
                  subtitle: const Text('Группы и списки поминовений'),
                  leading: const Icon(Icons.people_outline),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CommemorationSettingsPage(),
                    ),
                  ),
                ),
                ListTile(
                  title: const Text('Начало периода'),
                  subtitle: Text(date(start)),
                  onTap: saving ? null : () => _pick(true),
                ),
                ListTile(
                  title: const Text('Конец периода'),
                  subtitle: Text(date(end)),
                  onTap: saving ? null : () => _pick(false),
                ),
                Text(
                  '$days дней${days > 0 && days % 20 == 0 ? ' · ${days ~/ 20} круг(а)' : ' · нужно кратное 20 число дней'}',
                ),
                DropdownButtonFormField<int>(
                  initialValue: first,
                  decoration: const InputDecoration(
                    labelText: 'Стартовая кафизма',
                  ),
                  items: [
                    for (var i = 1; i <= 20; i++)
                      DropdownMenuItem(value: i, child: Text('$i-я кафизма')),
                  ],
                  onChanged: saving ? null : (v) => setState(() => first = v!),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('С тропарями и молитвами'),
                  value: prayers,
                  onChanged: saving ? null : (v) => setState(() => prayers = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Напоминать о чтении'),
                  value: reminders,
                  onChanged: saving
                      ? null
                      : (v) => setState(() => reminders = v),
                ),
                if (reminders)
                  ListTile(
                    title: const Text('Время напоминания'),
                    subtitle: Text(time.format(context)),
                    onTap: saving
                        ? null
                        : () async {
                            final v = await showTimePicker(
                              context: context,
                              initialTime: time,
                            );
                            if (v != null && mounted) setState(() => time = v);
                          },
                  ),
                if (reminders)
                  const Text(
                    'Время местное. Телефон может доставить уведомление с задержкой в режиме энергосбережения.',
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: saving ? null : _save,
                  child: Text(saving ? 'Сохранение…' : 'Сохранить период'),
                ),
                if (p != null) ...[
                  TextButton(
                    onPressed: saving ? null : _remove,
                    child: const Text('Удалить период'),
                  ),
                  const Divider(),
                  Text(
                    'Расписание · ${p.days ~/ 20} круг(а)',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (var i = 0; i < p.days; i++)
                    _day(p, p.start.add(Duration(days: i))),
                ],
              ],
            ),
    );
  }
}
