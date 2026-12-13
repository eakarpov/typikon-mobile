import 'package:flutter/material.dart';
import '../fonts/reading_fonts.dart';

class ReadingFontsPage extends StatefulWidget {
  const ReadingFontsPage({super.key, this.fonts});
  final ReadingFonts? fonts;
  @override
  State<ReadingFontsPage> createState() => _ReadingFontsPageState();
}

class _ReadingFontsPageState extends State<ReadingFontsPage> {
  ReadingFonts get fonts => widget.fonts ?? readingFonts;
  String? _busy, _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await fonts.restoreLocal();
    await fonts.refreshCatalog();
    if (mounted) setState(() {});
  }

  Future<void> _select(ReaderFontGroup group, ReaderFont font) async {
    setState(() {
      _busy = font.id;
      _error = null;
    });
    try {
      await fonts.select(group.id, font.id);
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Не удалось загрузить шрифт. Проверьте соединение и повторите.',
        );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: fonts,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Шрифты чтения'),
        actions: [
          IconButton(
            tooltip: 'Обновить каталог',
            onPressed: _busy == null ? _load : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Дополнительный шрифт скачивается при выборе и остаётся доступен без сети. Если в нём нет нужного знака, используется встроенный шрифт.',
          ),
          if (fonts.catalogError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(fonts.catalogError!),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_error!),
            ),
          for (final group in fonts.catalog.groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: Text(
                group.label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final id in group.fontIds)
              _tile(group, fonts.catalog.font(id)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                group.id == 'church'
                    ? 'Помѧнѝ, Го́споди, є҆катері́нꙋ и҆ ніки́тꙋ. ᲂу҆поко́й дꙋ́шы ра̑бъ твои́хъ.'
                    : 'Образец текста. Съешь ещё этих мягких французских булок.',
                style: TextStyle(
                  fontFamily: fonts.resolve(group.baseFamily),
                  fontFamilyFallback: readingFontFallbacks,
                  fontSize: 24,
                  height: 1.7,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
  Widget _tile(ReaderFontGroup group, ReaderFont font) {
    final selected = fonts.selected(group).id == font.id;
    final ready = fonts.isDownloaded(font);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(font.label),
      subtitle: Text(
        font.bundled
            ? 'Встроенный'
            : '${(font.size / 1024).ceil()} КБ · ${ready ? 'Скачан' : 'Скачать при выборе'}${font.license == null ? '' : ' · ${font.license}'}',
      ),
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
      ),
      trailing: _busy == font.id
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : (!ready ? const Icon(Icons.download_outlined) : null),
      onLongPress: font.licenseText == null
          ? null
          : () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(font.label),
                content: SingleChildScrollView(
                  child: SelectableText(
                    '${font.source ?? ''}\n\n${font.licenseText}',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Закрыть'),
                  ),
                ],
              ),
            ),
      onTap: _busy != null ? null : () => _select(group, font),
    );
  }
}
