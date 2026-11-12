import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import 'package:typikon/api/constants.dart';
import 'package:typikon/dto/version.dart';
import 'package:typikon/version.dart';

const fallbackInstalledVersion = '$majorVersion.$minorVersion.$patchVersion';

/// Android metadata comes from pubspec.yaml, including --build-name overrides.
Future<String> installedVersionLabel() async {
  try {
    final version = await const MethodChannel(
      'su.typikon.typikon/utils',
    ).invokeMethod<String>('getAppVersion');
    if (version != null && version.isNotEmpty) return version;
  } on MissingPluginException {
    // Other platforms retain the source version, checked against pubspec.
  } on PlatformException {
    // The drawer remains available if package metadata cannot be read.
  }
  return fallbackInstalledVersion;
}

/// Есть ли на сервере версия новее установленной.
///
/// Прежнее условие `remote.major > local.major || remote.minor > local.minor`
/// сравнивало числа независимо друг от друга, поэтому сразу после смены мажора
/// версия 2.0 против установленной 1.9 давала верный ответ, а вот 1.9 против
/// установленной 2.0 — ложное "появилось обновление": минор 9 больше нуля.
/// Номер версии — не набор чисел, а последовательность, и сравнивается она по
/// порядку: старшее число решает, и только при равенстве смотрим следующее.
///
/// Проверка живёт в одном месте: раньше это же условие было продублировано в
/// main.dart (фоновое уведомление) и в main_page.dart (диалог при запуске), и
/// разъехаться они могли независимо.
bool isUpdateAvailable(Version remote) {
  if (remote.major != majorVersion) return remote.major > majorVersion;
  if (remote.minor != minorVersion) return remote.minor > minorVersion;
  return remote.patch > patchVersion;
}

/// Откуда брать выпуск.
///
/// Адрес называет сервер; свой прежний остаётся на случай, когда не назвал —
/// так отвечала первая версия API, и так ответит она же старым копиям. Это же
/// переживёт переезд домена: адрес выпуска приедет новым, а не будет склеен из
/// прежнего корня.
String updateUrl(Version remote) =>
    remote.download.isEmpty ? '$apiBaseUrl/app/app.apk' : remote.download;

/// О какой версии уведомление уже показывали.
const String updateNotifiedVersionKey = "update_notified_version";

/// Говорить ли об этой версии уведомлением — и запомнить, что сказали.
///
/// Фоновая проверка идёт раз в час, и без этой памяти человек на старой версии
/// получал уведомление каждый час, пока не обновится. От такого отключают
/// уведомления приложению целиком — вместе с чтениями дня и помянником. Об
/// одной версии говорим один раз; выйдет следующая — скажем снова. Диалог при
/// запуске этим не задет: он про «сейчас», а не про «напомнить».
Future<bool> claimUpdateNotification(Version remote) async {
  if (!isUpdateAvailable(remote)) return false;

  final prefs = await SharedPreferences.getInstance();
  final version = remote.toString();
  if (prefs.getString(updateNotifiedVersionKey) == version) return false;

  await prefs.setString(updateNotifiedVersionKey, version);
  return true;
}
