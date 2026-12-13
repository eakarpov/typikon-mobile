import 'dart:async';
import 'package:flutter/material.dart';
import '../apiMapper/priest.dart';
import '../components/api_error_view.dart';
import '../components/priest_service_delete.dart';
import '../dto/priest.dart';
import '../utils/priest_time.dart';
import 'priest_settings_page.dart';
import '../utils/push.dart' show deviceTimeZone;

class PriestServiceCreatePage extends StatefulWidget {
  const PriestServiceCreatePage({
    super.key,
    required this.repository,
    this.profile,
    this.service,
  });
  final PriestRepository repository;
  final PriestProfile? profile;
  final PriestServiceSettings? service;
  @override
  State<PriestServiceCreatePage> createState() =>
      _PriestServiceCreatePageState();
}

class _PriestServiceCreatePageState extends State<PriestServiceCreatePage> {
  String _kind = 'proskomidia', _zone = 'Europe/Moscow';
  DateTime? _date;
  bool _busy = false;
  PriestProfile? _profile;
  Timer? _editExpiryTimer;
  bool get _locked => widget.service != null && !widget.service!.canEdit;
  @override
  void initState() {
    super.initState();
    _profile = widget.profile;
    final service = widget.service;
    if (service != null) {
      _kind = service.kind;
      _date = service.startsAt;
      _zone = service.timeZone;
      final deadline = service.editableUntil;
      if (deadline != null && deadline.isAfter(DateTime.now())) {
        _editExpiryTimer = Timer(deadline.difference(DateTime.now()), () {
          if (mounted) setState(() {});
        });
      }
    } else {
      _loadZone();
    }
    _loadProfile();
  }

  @override
  void dispose() {
    _editExpiryTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.repository.profile();
      if (mounted) setState(() => _profile = profile);
    } catch (_) {
      // Creation has its own error handling; retain the last known settings.
    }
  }

  Future<void> _settings() async {
    final profile = _profile;
    if (profile == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PriestSettingsPage(repository: widget.repository, profile: profile),
      ),
    );
    await _loadProfile();
  }

  Future<void> _loadZone() async {
    final zone = await deviceTimeZone();
    if (mounted) setState(() => _zone = zone);
  }

  Future<void> _pick() async {
    final local = priestLocalTime(_date ?? DateTime.now(), _zone);
    final now = priestLocalTime(DateTime.now(), _zone);
    final day = await showDatePicker(
      context: context,
      initialDate: local.isBefore(now) ? now : local,
      firstDate: DateUtils.dateOnly(now),
      lastDate: DateTime(now.year + 2),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(local),
    );
    if (time == null || !mounted) return;
    try {
      setState(
        () => _date = priestWallTime(day, time.hour, time.minute, _zone),
      );
    } catch (e) {
      _message(failureMessage(e, 'Проверьте время службы'));
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
  Future<void> _save() async {
    if (_locked) {
      _message('Окно редактирования истекло');
      return;
    }
    if (_date == null ||
        !_date!.isAfter(DateTime.now().add(const Duration(minutes: 2)))) {
      _message('Укажите время службы позже двухминутного окна редактирования');
      return;
    }
    setState(() => _busy = true);
    try {
      if (widget.service != null) {
        await widget.repository.editService(
          widget.service!.id!,
          _kind,
          _date!,
          _zone,
        );
      } else {
        await widget.repository.createService(_kind, _date!, _zone);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _message(failureMessage(e, 'Не удалось создать службу'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_busy || _locked || widget.service == null) return;
    setState(() => _busy = true);
    try {
      if (await confirmPriestServiceDeletion(
            context,
            widget.repository,
            widget.service!,
          ) &&
          mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) _message(failureMessage(e, 'Не удалось удалить службу'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.service == null ? 'Создать службу' : 'Редактировать службу',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: _kind,
          decoration: const InputDecoration(labelText: 'Тип службы'),
          items: [
            for (final e in priestServiceLabels.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: _busy || _locked
              ? null
              : (v) => setState(() => _kind = v!),
        ),
        if (_profile != null &&
            !_profile!.services.any((s) => s.kind == _kind && s.enabled)) ...[
          const SizedBox(height: 12),
          const Text(
            'Для этого типа службы приём записок выключен. Включите его в настройках, чтобы служба получала записки.',
          ),
          TextButton(
            onPressed: _busy || _locked ? null : _settings,
            child: const Text('Настройки приёма'),
          ),
        ],
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _busy || _locked ? null : _pick,
          icon: const Icon(Icons.event),
          label: Text(
            _date == null
                ? 'Выбрать дату и время'
                : priestDateLabel(_date, _zone),
          ),
        ),
        Text(_zone, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 24),
        Text(
          _locked
              ? 'Окно редактирования истекло. Вернитесь к списку служб.'
              : 'Через пару минут после сохранения начнётся подбор записок. До этого службу можно отредактировать.',
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy || _locked ? null : _save,
          child: Text(
            _busy
                ? 'Сохраняем…'
                : widget.service == null
                ? 'Создать службу'
                : 'Сохранить изменения',
          ),
        ),
        if (widget.service != null && !_locked && widget.service!.preparing)
          TextButton(
            onPressed: _busy ? null : _delete,
            child: const Text('Удалить службу'),
          ),
      ],
    ),
  );
}
