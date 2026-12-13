import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../apiMapper/ordo_scripture.dart';
import '../apiMapper/v2/errors.dart';
import '../domain/ordo_package.dart';
import '../dto/ordo_selection.dart';
import '../dto/ordo_services.dart';
import '../store/offline_downloads.dart';
import 'cached_fetch.dart';
import 'client.dart';
import 'constants.dart';

const _schedules = 'ordo_schedules';
const _services = 'ordo_services';
const _days = 'ordo_days';
const _reports = 'ordo_reports';

Future<OrdoSchedule> getOrdoSchedule(String date) async {
  final saved = await offlineStore.readJson(_schedules, date);
  if (saved != null) return OrdoSchedule.fromJson(saved, date);
  return OrdoSchedule.fromJson(await _fetchSchedule(date), date);
}

Future<Map<String, dynamic>> _fetchSchedule(String date) => _fetchJson('day', {
  'date': date,
}, (data) => OrdoSchedule.fromJson(data, date));

Future<Map<String, dynamic>> _fetchJson(
  String path,
  Map<String, String> query,
  Object Function(Map<String, dynamic>) validate,
) async {
  final uri = Uri.parse(
    '$apiBaseUrl/api/ordo/web/$path',
  ).replace(queryParameters: query);
  final response = await cachedFetch(
    'ordo-web:$uri',
    () => apiClient.get(uri).timeout(const Duration(seconds: 45)),
    isCacheable: (body) {
      validate(jsonDecode(body) as Map<String, dynamic>);
      return true;
    },
    ttl: const Duration(hours: 2),
  );
  if (response.statusCode != 200)
    throwV2Error(response, 'Последование временно недоступно');
  return jsonDecode(response.body) as Map<String, dynamic>;
}

Map<String, dynamic> _selectedService(
  Map<String, dynamic> value,
  OrdoSelection selection,
) {
  final service = value['service'];
  if (service is! Map<String, dynamic> ||
      !_matches(service, selection) ||
      service['steps'] is! List) {
    throw const FormatException('Ответ относится к другой службе или стоянию');
  }
  return service;
}

bool _matches(Map service, OrdoSelection selection) =>
    service['key'] == selection.service &&
    service['stoyanie'] == selection.standing;

Map<String, dynamic>? _serviceFromDay(
  Map<String, dynamic>? day,
  OrdoSelection selection,
) => (day?['services'] as List? ?? const [])
    .whereType<Map<String, dynamic>>()
    .where(
      (service) => service['error'] == null && _matches(service, selection),
    )
    .firstOrNull;

Future<OrdoServices> getOrdoStanding(OrdoSelection selection) async {
  final saved = await offlineStore.readJson(_services, selection.key);
  final day = await offlineStore.readJson(
    _days,
    '${selection.date}/${selection.variant}',
  );
  final savedService = saved?['service'];
  final fromDay = _serviceFromDay(day, selection);
  if (savedService is Map<String, dynamic> &&
      (saved?['complete'] == true || fromDay == null)) {
    return OrdoServices([OrdoService.fromJson(savedService)]);
  }
  if (fromDay != null) return OrdoServices([OrdoService.fromJson(fromDay)]);
  final raw = await _fetchJson(
    'service',
    selection.query,
    (value) => _selectedService(value, selection),
  );
  return OrdoServices([OrdoService.fromJson(_selectedService(raw, selection))]);
}

Future<OrdoServices?> getSavedOrdoDay(String date, [String? variant]) async {
  final selected =
      variant ??
      (await offlineStore.readJson('ordo_day_variant', date))?['variant'];
  if (selected is! String) return null;
  final raw = await offlineStore.readJson(_days, '$date/$selected');
  return raw == null ? null : OrdoServices.fromJson(raw);
}

Future<OfflineReport?> getOrdoOfflineReport(String key) async {
  final report = await offlineStore.readJson(_reports, key);
  return report == null ? null : OfflineReport.fromJson(report);
}

Future<OfflineReport?> getOrdoDayReport(String date) async {
  final schedule = await offlineStore.readJson(_schedules, date);
  final variant = schedule == null
      ? null
      : OrdoSchedule.fromJson(schedule, date).variants.firstOrNull?.key;
  return (variant != null
          ? await getOrdoOfflineReport('$date/$variant')
          : null) ??
      await getOrdoOfflineReport('$date/');
}

Future<OfflineReport?> getOrdoStandingReport(OrdoSelection selection) async {
  final day = await offlineStore.readJson(
    _days,
    '${selection.date}/${selection.variant}',
  );
  if (day?['complete'] == true && _serviceFromDay(day, selection) != null) {
    return const OfflineReport(1);
  }
  return getOrdoOfflineReport(selection.key);
}

final _downloads = <String, Future<OfflineReport>>{};

Future<OfflineReport> downloadOrdo(
  String date, {
  String? variant,
  OrdoSelection? selection,
}) {
  final key = selection?.key ?? '$date/${variant ?? ''}';
  return _downloads.putIfAbsent(
    key,
    () => _download(
      date,
      variant,
      selection,
    ).whenComplete(() => _downloads.remove(key)),
  );
}

Future<OfflineReport> _download(
  String date,
  String? variant,
  OrdoSelection? selection,
) async {
  final missing = <String>[];
  final savedSchedule = await offlineStore.readJson(_schedules, date);
  var chosen = selection?.variant ?? variant;
  try {
    final schedule = await _fetchSchedule(date);
    chosen ??= OrdoSchedule.fromJson(schedule, date).variants.firstOrNull?.key;
    await offlineStore.writeJson(_schedules, date, schedule);
  } catch (_) {
    if (savedSchedule == null) {
      missing.add('Расписание стояний');
    } else {
      chosen ??= OrdoSchedule.fromJson(
        savedSchedule,
        date,
      ).variants.firstOrNull?.key;
    }
  }

  final key = selection?.key ?? '$date/${chosen ?? ''}';
  final previous = await getOrdoOfflineReport(key);
  var saved = 0;
  try {
    final query =
        selection?.query ??
        {'date': date, if (chosen != null) 'variant': chosen};
    final uri = Uri.parse(
      '$apiBaseUrl/api/ordo/package',
    ).replace(queryParameters: query);
    final response = await apiClient
        .get(uri)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200)
      throwV2Error(response, 'Не удалось скачать последование');
    final package = await compute(OrdoPackage.decode, response.bodyBytes);
    if (package.date != date || (chosen != null && package.variant != chosen)) {
      throw const FormatException('Пакет относится к другому дню или варианту');
    }
    await resolveOrdoScripture(package);
    final services = package.structuredServices;
    final complete =
        services.isNotEmpty &&
        services.every((service) => service['error'] == null);
    if (package.missingScripture > 0)
      missing.add('Отрывков Писания: ${package.missingScripture}');
    if (!complete) missing.add('Часть служб не собрана');
    if (selection != null) {
      final service = services
          .where((service) => _matches(service, selection))
          .single;
      if (service['error'] != null)
        throw const FormatException('Служба не собрана');
      if (previous?.complete != true || missing.isEmpty) {
        await offlineStore.writeJson(_services, key, {
          'service': service,
          'complete': missing.isEmpty,
        });
      }
      saved = 1;
    } else {
      final dayVariant = chosen ?? package.variant ?? '';
      if (services.isEmpty) throw const FormatException('В пакете нет служб');
      final dayKey = '$date/$dayVariant';
      final oldDay = await offlineStore.readJson(_days, dayKey);
      if (oldDay?['complete'] != true || missing.isEmpty) {
        await offlineStore.writeJson(_days, dayKey, {
          'services': services,
          'complete': missing.isEmpty,
        });
      }
      if (variant == null) {
        await offlineStore.writeJson('ordo_day_variant', date, {
          'variant': dayVariant,
        });
      }
      saved = services.where((service) => service['error'] == null).length;
    }
  } catch (_) {
    if (previous != null && previous.saved > 0) return previous;
    missing.add('Последование');
  }
  if (previous?.complete == true && missing.isNotEmpty) return previous!;
  final report = OfflineReport(saved, missing);
  await offlineStore.writeJson(_reports, key, report.toJson());
  if (selection == null && variant == null && key != '$date/') {
    await offlineStore.writeJson(_reports, '$date/', report.toJson());
  }
  return report;
}
