import 'package:flutter/material.dart';
import '../store/offline_downloads.dart';

class OfflineDownloadButton extends StatefulWidget {
  final String label;
  final Future<OfflineReport> Function() download;
  final Future<OfflineReport?> Function()? status;
  final VoidCallback? onSaved;

  const OfflineDownloadButton({
    super.key,
    required this.label,
    required this.download,
    this.status,
    this.onSaved,
  });

  @override
  State<OfflineDownloadButton> createState() => _OfflineDownloadButtonState();
}

class _OfflineDownloadButtonState extends State<OfflineDownloadButton> {
  OfflineReport? _report;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.status?.call().then((report) {
      if (mounted && !_busy && _report == null)
        setState(() => _report = report);
    }, onError: (Object _) {});
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final report = await widget.download();
      if (!mounted) return;
      setState(() => _report = report);
      if (report.saved > 0) widget.onSaved?.call();
      if (report.missing.isNotEmpty) {
        final names = report.missing.take(5).join(', ');
        final others = report.missing.length - 5;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не сохранено: $names${others > 0 ? ' и ещё $others' : ''}. Можно повторить загрузку.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось сохранить данные. Повторите загрузку.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _busy || _report?.complete == true ? null : _download,
    icon: _busy
        ? const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            _report?.complete == true
                ? Icons.offline_pin
                : Icons.download_outlined,
          ),
    label: Text(
      _busy
          ? 'Скачивание…'
          : _report?.complete == true
          ? 'Сохранено офлайн'
          : _report != null && _report!.missing.isNotEmpty && _report!.saved > 0
          ? 'Сохранено частично · повторить'
          : widget.label,
    ),
  );
}
