import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import '../api/offline_day.dart';
import '../store/models/models.dart';
import 'offline_download_button.dart';

class DayOfflineButton extends StatelessWidget {
  final String date;
  final VoidCallback? onSaved;
  const DayOfflineButton({super.key, required this.date, this.onSaved});

  @override
  Widget build(BuildContext context) => OfflineDownloadButton(
    key: ValueKey(date),
    label: 'Скачать чтения и службу',
    status: () => getDayAndOrdoReport(date),
    download: () => downloadDayAndOrdo(
      date,
      editions: StoreProvider.of<AppState>(
        context,
        listen: false,
      ).state.settings.bibleEditions,
    ),
    onSaved: onSaved,
  );
}
