import 'dart:async';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../apiMapper/ordo.dart';
import '../api/ordo_selection.dart';
import '../apiMapper/ordo_scripture.dart';
import '../components/async_view.dart';
import '../components/offline_download_button.dart';
import '../components/ordo_schedule_picker.dart';
import '../components/pinch_zoom.dart';
import '../components/selection_menu.dart';
import '../dto/ordo_services.dart';
import '../dto/ordo_selection.dart';
import '../domain/ordo_package.dart';
import '../utils/reading_style.dart';
import '../utils/selected_day.dart';

class OrdoPage extends StatefulWidget {
  final Future<OrdoServices> Function(DateTime)? loader;
  final Future<XFile?> Function()? pickPackage;
  final Future<OrdoSchedule> Function(String) loadSchedule;
  final Future<OrdoServices> Function(OrdoSelection) loadStanding;
  const OrdoPage({
    super.key,
    this.loader,
    this.pickPackage,
    this.loadSchedule = getOrdoSchedule,
    this.loadStanding = getOrdoStanding,
  });

  @override
  State<OrdoPage> createState() => _OrdoPageState();
}

class _OrdoPageState extends State<OrdoPage>
    with WidgetsBindingObserver, SelectedDay<OrdoPage> {
  Future<OrdoServices>? _data;
  OrdoSchedule? _schedule;
  OrdoSelection? _selection;
  int _revision = 0;
  String? _openedFile;
  OrdoPackage? _importedPackage;

  Future<void> _openPackage() async {
    try {
      final file =
          await (widget.pickPackage?.call() ??
              openFile(
                acceptedTypeGroups: const [
                  XTypeGroup(
                    label: 'Последование .ordo',
                    extensions: ['ordo', 'zip'],
                    mimeTypes: ['application/vnd.ordo+zip', 'application/zip'],
                    uniformTypeIdentifiers: ['public.data'],
                  ),
                ],
              ));
      if (file == null) return;
      if (await file.length() > OrdoPackage.maxBytes) {
        throw const FormatException('Пакет .ordo слишком большой');
      }
      final package = OrdoPackage.decode(await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _revision++;
        _importedPackage = package;
        _openedFile =
            '${file.name}${package.date == null ? '' : ' · ${package.date}'}';
        _data = Future.value(package.reading);
      });
      unawaited(_resolveImported(package));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось прочитать файл .ordo. Проверьте формат пакета.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _resolveImported(OrdoPackage package) async {
    await resolveOrdoScripture(package);
    if (mounted && identical(_importedPackage, package)) {
      setState(() {
        _data = Future.value(package.reading);
      });
    }
  }

  @override
  void loadDay(DateTime day) {
    final revision = ++_revision;
    final date = SelectedDay.keyOf(day);
    final previous = _selection?.date == date ? _selection : null;
    _openedFile = null;
    _importedPackage = null;
    _schedule = null;
    _selection = null;
    _data = widget.loader?.call(day);
    if (_data != null) return;
    unawaited(
      widget
          .loadSchedule(date)
          .then(
            (schedule) {
              if (!mounted || revision != _revision) return;
              final variants = schedule.variants
                  .where((variant) => variant.standings.isNotEmpty)
                  .toList();
              if (variants.isEmpty) {
                setState(() => _data = Future.value(const OrdoServices([])));
                return;
              }
              final variant =
                  variants
                      .where((item) => item.key == previous?.variant)
                      .firstOrNull ??
                  variants.first;
              final standing =
                  variant.standings
                      .where((item) => item.key == previous?.standing)
                      .firstOrNull ??
                  variant.standings.first;
              final service =
                  standing.services
                      .where((item) => item.key == previous?.service)
                      .firstOrNull ??
                  standing.services.first;
              setState(() {
                _schedule = schedule;
                _loadSelection(
                  OrdoSelection(date, variant.key, standing.key, service.key),
                );
              });
            },
            onError: (Object _) {
              if (mounted && revision == _revision)
                setState(() => _data = getOrdoServices(day));
            },
          ),
    );
  }

  void _loadSelection(OrdoSelection selection) {
    _selection = selection;
    _data = widget.loadStanding(selection);
  }

  Future<void> _pickService() async {
    final current = _selection;
    final schedule = _schedule;
    if (current == null || schedule == null) return;
    final selected = await pickOrdoService(context, schedule, current);
    if (mounted && selected != null && identical(_selection, current)) {
      setState(() => _loadSelection(selected));
    }
  }

  void _retry() {
    final selected = _selection;
    if (selected == null || _openedFile != null) {
      reloadSelectedDay();
    } else {
      setState(() => _loadSelection(selected));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Row(
        children: [
          Flexible(child: Text('Служба дня')),
          SizedBox(width: 8),
          Chip(label: Text('Бета'), visualDensity: VisualDensity.compact),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Открыть .ordo',
          onPressed: _openPackage,
          icon: const Icon(Icons.file_open_outlined),
        ),
        IconButton(
          tooltip: 'Выбрать дату',
          onPressed: pickDay,
          icon: const Icon(Icons.calendar_month),
        ),
      ],
    ),
    body: Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'Бета-версия. Сборка последования ещё проверяется: '
            'возможны пропуски текстов и ошибки в порядке службы. '
            'Сверяйте последование с богослужебными книгами.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(_openedFile ?? SelectedDay.keyOf(selectedDay)),
        ),
        if (_selection case final selection? when _openedFile == null) ...[
          TextButton.icon(
            onPressed: _pickService,
            icon: const Icon(Icons.tune),
            label: const Text('Выбрать службу и стояние'),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              OfflineDownloadButton(
                key: ValueKey(selection.key),
                label: 'Скачать эту службу',
                status: () => getOrdoStandingReport(selection),
                download: () =>
                    downloadOrdo(selection.date, selection: selection),
                onSaved: _retry,
              ),
              OfflineDownloadButton(
                key: ValueKey('${selection.date}/${selection.variant}'),
                label: 'Скачать все службы варианта',
                status: () => getOrdoOfflineReport(
                  '${selection.date}/${selection.variant}',
                ),
                download: () =>
                    downloadOrdo(selection.date, variant: selection.variant),
                onSaved: _retry,
              ),
            ],
          ),
        ],
        Expanded(
          child: ColoredBox(
            color: readingBackgroundColor(context),
            child: PinchZoom(
              child: _data == null
                  ? const Center(child: CircularProgressIndicator())
                  : AsyncView<OrdoServices>(
                      future: _data!,
                      message: 'Не удалось открыть службу дня.',
                      onRetry: _retry,
                      onRefresh: _openedFile != null
                          ? null
                          : () {
                              _retry();
                              final data = _data;
                              return data == null
                                  ? Future.value()
                                  : settle(data);
                            },
                      isEmpty: (data) => data.services.isEmpty,
                      emptyMessage: 'На эту дату службы не собраны.',
                      builder: (context, data) => SingleChildScrollView(
                        key: ValueKey(
                          _openedFile ??
                              _selection?.key ??
                              SelectedDay.keyOf(selectedDay),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                        child: SelectionMenu.wordsOnly(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final service in data.services) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  child: Text(
                                    service.title,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                ),
                                if (service.civil != null)
                                  Text(
                                    [
                                      service.civil!,
                                      if (service.partLabel != null)
                                        service.partLabel!,
                                    ].join(' · '),
                                  ),
                                TextButton(
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    '/companion',
                                    arguments: {
                                      'mode': 'day',
                                      'date': SelectedDay.keyOf(selectedDay),
                                      if (service.key != null)
                                        'service': service.key,
                                      if (_selection case final selection?) ...{
                                        'part': selection.standing,
                                        'variant': selection.variant,
                                      },
                                    },
                                  ),
                                  child: const Text('Понять эту службу'),
                                ),
                                if (service.error != null)
                                  Text('Служба не собрана: ${service.error}'),
                                if (service.error == null &&
                                    service.sections.isEmpty)
                                  const Text('Тексты этой службы не собраны.'),
                                for (final section in service.sections) ...[
                                  if (section.title.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        section.title,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                    ),
                                  for (final text in section.texts)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: ReadingText(
                                        text,
                                        churchSlavonic: true,
                                      ),
                                    ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    ),
  );
}
