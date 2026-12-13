import 'dart:convert';
import '../api/v2/request.dart';
import '../dto/priest.dart';
import 'session.dart';
import 'v2/errors.dart';

/// All operations use the same authenticated v2 session as the personal book.
class PriestRepository {
  const PriestRepository();
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final r = await withSession(
      () => v2Send(
        method,
        v2Uri(
          '/pomyannik/priest/${path.split('?').first}',
          path.contains('?')
              ? Uri.splitQueryString(path.split('?').last)
              : null,
        ),
        body: body,
      ),
    );
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return Map<String, dynamic>.from(jsonDecode(r.body));
    }
    throwV2Error(r, 'Не удалось обновить кабинет иерея');
  }

  Future<PriestProfile> profile() async =>
      PriestProfile.fromJson(await request('GET', 'profile'));
  Future<String?> submitClaim(Map<String, dynamic> claim) async {
    final result = await request('POST', 'claim', claim);
    return result['domain']?['note'] as String?;
  }

  Future<void> saveSettings(
    List<PriestServiceSettings> services,
    String donationDetails, {
    bool confirmReschedule = false,
  }) async {
    await request('PUT', 'settings', {
      'policyOnly': true,
      'services': services.map((s) => s.toJson()).toList(),
      'donationDetails': donationDetails,
      'confirmReschedule': confirmReschedule,
    });
  }

  Future<List<PriestServiceQueue>> queue() async {
    final result = await request('GET', 'queue?flow=two-stage');
    return [
      for (final s in result['services'] ?? [])
        PriestServiceQueue.fromJson(Map<String, dynamic>.from(s)),
    ];
  }

  Future<void> createService(
    String kind,
    DateTime startsAt,
    String timeZone,
  ) async {
    await request('POST', 'queue', {
      'action': 'create',
      'kind': kind,
      'startsAt': startsAt.toUtc().toIso8601String(),
      'timeZone': timeZone,
    });
  }

  Future<void> editService(
    String id,
    String kind,
    DateTime startsAt,
    String timeZone,
  ) async {
    await request('POST', 'queue', {
      'action': 'edit',
      'serviceId': id,
      'kind': kind,
      'startsAt': startsAt.toUtc().toIso8601String(),
      'timeZone': timeZone,
    });
  }

  Future<void> deleteService(String id) async {
    await request('POST', 'queue', {'action': 'delete', 'serviceId': id});
  }

  Future<void> startService(String id) async {
    await request('POST', 'queue', {
      'action': 'start',
      'serviceId': id,
      'twoStage': true,
    });
  }

  Future<void> finishService(String id) async {
    await request('POST', 'queue', {'action': 'finish', 'serviceId': id});
  }

  Future<List<PriestServiceQueue>> archive() async {
    final result = await request('GET', 'queue?archive=true&flow=two-stage');
    return [
      for (final s in result['services'] ?? [])
        PriestServiceQueue.fromJson(Map<String, dynamic>.from(s)),
    ];
  }

  Future<void> advancePhase(String serviceId) async {
    await request('POST', 'queue', {
      'action': 'advance',
      'serviceId': serviceId,
    });
  }

  Future<void> markPartRead(String noteId, String part) async {
    await request('POST', 'queue', {
      'action': 'read',
      'noteId': noteId,
      'part': part,
    });
  }

  Future<void> markRead(String noteId) async {
    await request('POST', 'queue', {'action': 'read', 'noteId': noteId});
  }

  Future<String?> takeExtra(String serviceId) async =>
      (await request('POST', 'queue', {
            'action': 'extra',
            'serviceId': serviceId,
          }))['noteId']
          as String?;
}
