import 'package:flutter/material.dart';
import '../api/full_book.dart';
import '../dto/full_book.dart';
import '../utils/book_document.dart';
import 'offline_download_button.dart';

Future<bool> showBookDownloadSheet(
  BuildContext context,
  FullBookAddress address,
  Future<FullBookMetadata> metadata,
  BookDocument? document,
) async {
  var changed = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        _BookDownloadSheet(address, metadata, document, () => changed = true),
  );
  return changed;
}

class _BookDownloadSheet extends StatefulWidget {
  final FullBookAddress address;
  final Future<FullBookMetadata> metadata;
  final BookDocument? document;
  final VoidCallback onSaved;
  const _BookDownloadSheet(
    this.address,
    this.metadata,
    this.document,
    this.onSaved,
  );

  @override
  State<_BookDownloadSheet> createState() => _BookDownloadSheetState();
}

class _BookDownloadSheetState extends State<_BookDownloadSheet> {
  late final _selected = <String>{
    if (widget.document?.section case final section?) section,
  };
  Map<String, bool> _saved = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reloadStatus();
  }

  Future<void> _reloadStatus() async {
    final status = await savedFullBookSections(widget.address);
    if (mounted) setState(() => _saved = status);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: FractionallySizedBox(
      heightFactor: .8,
      child: FutureBuilder<FullBookMetadata>(
        future: widget.metadata,
        builder: (context, snapshot) {
          var sections = widget.document?.sections ?? const <BookChoice>[];
          if (sections.isEmpty)
            sections = snapshot.data?.sections ?? const <BookChoice>[];
          final pending = {
            for (final section in sections)
              if (_selected.contains(section.id)) section.id: section.label,
          };
          return Column(
            children: [
              const ListTile(title: Text('Разделы для чтения офлайн')),
              Expanded(
                child: sections.isEmpty
                    ? Center(
                        child: snapshot.hasError
                            ? const Text(
                                'Не удалось получить список разделов. Закройте окно и повторите загрузку оглавления.',
                              )
                            : const CircularProgressIndicator(),
                      )
                    : ListView.builder(
                        itemCount: sections.length,
                        itemBuilder: (context, index) {
                          final section = sections[index];
                          final status = _saved[section.id];
                          return CheckboxListTile(
                            value: _selected.contains(section.id),
                            title: Text(section.label),
                            subtitle: status == null
                                ? null
                                : Text(
                                    status
                                        ? 'Сохранён офлайн'
                                        : 'Сохранён частично',
                                  ),
                            onChanged: _busy
                                ? null
                                : (selected) => setState(() {
                                    if (selected == true) {
                                      _selected.add(section.id);
                                    } else {
                                      _selected.remove(section.id);
                                    }
                                  }),
                          );
                        },
                      ),
              ),
              if (pending.isNotEmpty)
                OfflineDownloadButton(
                  key: ValueKey(pending.keys.join('|')),
                  label: 'Скачать выбранные разделы (${pending.length})',
                  download: () async {
                    setState(() => _busy = true);
                    try {
                      final result = await downloadFullBookSections(
                        widget.address,
                        pending,
                      );
                      if (result.saved > 0) widget.onSaved();
                      await _reloadStatus();
                      return result;
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
                ),
            ],
          );
        },
      ),
    ),
  );
}
