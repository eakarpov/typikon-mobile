import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/apiMapper/priest.dart';
import 'package:typikon/store/auth_token.dart';
import 'package:typikon/utils/priest_notifications.dart';

const service = '12345678-1234-1234-1234-123456789abc';
String cookie(String owner, String nonce) =>
    'e30.${base64Url.encode(utf8.encode(jsonEncode({'userId': owner, 'nonce': nonce}))).replaceAll('=', '')}.signature';

class NoticeRepository extends PriestRepository {
  bool show = true;
  int requests = 0;
  void Function()? afterRequest;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    requests++;
    expect(method, 'GET');
    expect(path, 'notice?serviceId=$service');
    afterRequest?.call();
    return {
      'show': show,
      'serviceId': service,
      'userId': 'owner',
      'startsAt': '2026-11-18T05:00:00Z',
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    readSessionCookie = () async => cookie('owner', 'old');
  });
  tearDown(resetSessionCookieSource);
  test(
    'server condition is checked and identical notices display only once',
    () async {
      final r = NoticeRepository();
      expect(
        await checkPriestPush(service, repository: r),
        'priest:owner:$service',
      );
      expect(await checkPriestPush(service, repository: r), null);
      expect(r.requests, 2);
    },
  );
  test('no session or malformed push never requests a notice', () async {
    final r = NoticeRepository();
    expect(await checkPriestPush('../foreign', repository: r), null);
    readSessionCookie = () async => null;
    expect(await checkPriestPush(service, repository: r), null);
    expect(r.requests, 0);
  });
  test('empty queue or disabled reminder is silent', () async {
    final r = NoticeRepository()..show = false;
    expect(await checkPriestPush(service, repository: r), null);
  });
  test(
    'silent session refresh for the same owner preserves the reminder',
    () async {
      var current = cookie('owner', 'old');
      readSessionCookie = () async => current;
      final r = NoticeRepository()
        ..afterRequest = () => current = cookie('owner', 'new');
      expect(
        await checkPriestPush(service, repository: r),
        'priest:owner:$service',
      );
    },
  );
  test(
    'switching accounts during verification suppresses the old notice',
    () async {
      var current = cookie('owner', 'old');
      readSessionCookie = () async => current;
      final r = NoticeRepository()
        ..afterRequest = () => current = cookie('another', 'new');
      expect(await checkPriestPush(service, repository: r), null);
    },
  );
}
