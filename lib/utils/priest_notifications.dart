import 'reading_plan_notifications.dart' show readingPlanSessionOwner;
import 'package:shared_preferences/shared_preferences.dart';
import '../apiMapper/priest.dart';
import '../store/auth_token.dart';
import '../store/store.dart';

const _ownerKey = 'priestPushOwner';
Future<bool> priestPushWanted() async {
  final auth = appStore?.state.auth;
  return auth?.isSignedIn == true &&
      auth?.userId != null &&
      (await SharedPreferences.getInstance()).getString(_ownerKey) ==
          auth!.userId;
}

Future<void> setPriestPushWanted(String owner, bool enabled) async {
  final p = await SharedPreferences.getInstance();
  if (enabled) {
    await p.setString(_ownerKey, owner);
  } else if (p.getString(_ownerKey) == owner) {
    await p.remove(_ownerKey);
  }
}

/// A push contains only an opaque service ID. Verify current owner, time,
/// settings and unread queue using the authenticated API before displaying it.
Future<String?> checkPriestPush(
  String serviceId, {
  PriestRepository repository = const PriestRepository(),
}) async {
  if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(serviceId)) return null;
  final cookie = await getSessionCookie();
  if (cookie == null) return null;
  final notice = await repository.request('GET', 'notice?serviceId=$serviceId');
  if (notice['show'] != true ||
      notice['serviceId'] != serviceId ||
      notice['userId'] is! String ||
      notice['startsAt'] is! String ||
      (await getSessionCookie() != cookie &&
          (readingPlanSessionOwner(cookie) != notice['userId'] ||
              readingPlanSessionOwner(await getSessionCookie()) !=
                  notice['userId']))) {
    return null;
  }
  final prefs = await SharedPreferences.getInstance();
  final key = 'priestLastNotice:${notice['userId']}:$serviceId';
  if (prefs.getString(key) == notice['startsAt']) return null;
  await prefs.setString(key, notice['startsAt']);
  return 'priest:${notice['userId']}:$serviceId';
}
