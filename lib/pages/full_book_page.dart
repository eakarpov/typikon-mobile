import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/full_book.dart';
import '../components/async_view.dart';
import '../components/book_viewport.dart';
import '../components/book_download_sheet.dart';
import '../dto/full_book.dart';
import '../store/full_book_position.dart';
import '../utils/book_document.dart';
import 'book_page.dart';

class FullBookPage extends StatefulWidget {
  final FullBookAddress address;
  final int initialOffset;
  final Future<FullBookMetadata> Function(FullBookAddress) loadMetadata;
  final Future<BookDocument> Function(FullBookAddress) loadDocument;
  final BookViewportBuilder viewport;

  const FullBookPage({
    super.key,
    required this.address,
    this.initialOffset = 0,
    this.loadMetadata = getFullBookMetadata,
    this.loadDocument = getFullBookDocument,
    this.viewport = buildBookViewport,
  });

  @override
  State<FullBookPage> createState() => _FullBookPageState();
}

class _FullBookPageState extends State<FullBookPage>
    with WidgetsBindingObserver {
  late FullBookAddress _address;
  late Future<FullBookMetadata> _metadata;
  late Future<BookDocument> _document;
  BookDocument? _loaded;
  FullBookMetadata? _outline;
  FullBookPosition? _saved;
  Timer? _saveTimer;
  int _offset = 0;
  int _openAt = 0;
  bool _legacy = false;
  final _back = <(FullBookAddress, int)>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _address = widget.address;
    _openAt = _offset = widget.initialOffset;
    _loadOutline();
    _loadText();
    if (!widget.address.records && widget.address.query.isEmpty) {
      unawaited(_findSaved());
    }
  }

  Future<void> _findSaved() async {
    final saved = await getFullBookPosition(widget.address.alias);
    if (mounted && identical(_address, widget.address) && saved != null) {
      setState(() => _saved = saved);
    }
  }

  void _loadOutline() {
    _outline = null;
    final future = _metadata = widget.loadMetadata(_address);
    unawaited(
      future.then((data) {
        if (mounted && identical(future, _metadata)) {
          setState(() => _outline = data);
        }
      }, onError: (Object _) {}),
    );
  }

  void _loadText() {
    _loaded = null;
    _legacy = false;
    final target = _address;
    final future = _document = widget.loadDocument(target);
    unawaited(
      future.then(
        (document) {
          if (mounted && identical(future, _document)) {
            setState(() => _loaded = document);
          }
        },
        onError: (Object error) {
          if (mounted &&
              identical(future, _document) &&
              error is FullBookUnavailable &&
              identical(target, widget.address) &&
              target.query.isEmpty &&
              !target.records) {
            setState(() => _legacy = true);
          }
        },
      ),
    );
  }

  void _go(FullBookAddress target, {int offset = 0, bool remember = true}) {
    if (target.uri == _address.uri && offset == _offset) return;
    _saveNow();
    if (remember) _back.add((_address, _offset));
    final newOutline =
        _address.alias != target.alias ||
        _address.query['script'] != target.query['script'] ||
        _address.query['version'] != target.query['version'];
    setState(() {
      _saved = null;
      _address = target;
      _openAt = _offset = offset;
      if (newOutline) _loadOutline();
      _loadText();
    });
  }

  void _backOne() {
    if (_back.isEmpty) return;
    final (address, offset) = _back.removeLast();
    _go(address, offset: offset, remember: false);
  }

  FullBookAddress _currentEdition(BookDocument? doc) => _address.withQuery({
    if (doc != null) 'version': doc.version,
    if (doc?.script case final script? when script.isNotEmpty) 'script': script,
  });

  void _scroll(BookDocument document, int offset) {
    if (!identical(_loaded, document)) return;
    _offset = offset.clamp(0, 100000000);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), _saveNow);
  }

  void _saveNow() {
    _saveTimer?.cancel();
    final document = _loaded;
    if (document == null ||
        _address.records ||
        _address.query.containsKey('q')) {
      return;
    }
    final section = document.section;
    if (_offset == 0 &&
        !_address.query.containsKey('section') &&
        !_address.query.containsKey('anchor')) {
      return;
    }
    final sections = document.sections.isNotEmpty
        ? document.sections
        : _outline?.sections ?? const <BookChoice>[];
    final index = sections.indexWhere((item) => item.id == section);
    final fraction = index < 0 || sections.isEmpty
        ? 0.0
        : index / sections.length;
    final address = _currentEdition(document).withQuery({'section': ?section});
    unawaited(
      saveFullBookPosition(
        FullBookPosition(
          address,
          document.title,
          _offset,
          DateTime.now().millisecondsSinceEpoch,
          fraction,
        ),
      ).catchError((Object _) {}),
    );
  }

  void _link(Uri uri) {
    var book = FullBookAddress.fromUri(uri);
    if (book != null) {
      if (book.alias == _address.alias) {
        final edition = _currentEdition(_loaded);
        book = book.withQuery({
          for (final name in ['version', 'script'])
            if (!book.query.containsKey(name)) name: edition.query[name],
        });
      }
      _go(book);
      return;
    }
    if ({
          'www.typikon.info',
          'typikon.info',
          'www.typikon.su',
          'typikon.su',
        }.contains(uri.host) &&
        !uri.hasPort &&
        uri.userInfo.isEmpty &&
        (uri.path.startsWith('/reading/') || uri.path.startsWith('/bible/'))) {
      Navigator.pushNamed(
        context,
        '${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}${uri.hasFragment ? '#${uri.fragment}' : ''}',
      );
      return;
    }
    unawaited(launchUrl(uri, mode: LaunchMode.inAppBrowserView));
  }

  Future<void> _search() async {
    var query = _address.query['q'] ?? '';
    final found = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Поиск в книге'),
        content: TextFormField(
          initialValue: query,
          autofocus: true,
          maxLength: 200,
          onChanged: (value) => query = value,
          onFieldSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, query),
            child: const Text('Найти'),
          ),
        ],
      ),
    );
    if (mounted && found != null && found.trim().isNotEmpty) {
      _go(
        _currentEdition(
          _loaded,
        ).withQuery({'q': found.trim(), 'anchor': null, 'section': null}),
      );
    }
  }

  Future<void> _contents() async {
    final document = _document;
    var metadata = _metadata;
    final selected = await showModalBottomSheet<FullBookAddress>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .78,
          child: StatefulBuilder(
            builder: (context, update) => FutureBuilder<BookDocument>(
              future: document,
              builder: (context, fragment) => FutureBuilder<FullBookMetadata>(
                future: metadata,
                builder: (context, snapshot) {
                  final knownDocument = fragment.data;
                  final data = snapshot.data;
                  final sections = knownDocument?.sections.isNotEmpty == true
                      ? knownDocument!.sections
                      : data?.sections ?? const <BookChoice>[];
                  final editions =
                      knownDocument?.editions ?? const <BookEditionLink>[];
                  return ListView(
                    children: [
                      const ListTile(title: Text('Оглавление')),
                      if (sections.isEmpty &&
                          snapshot.connectionState != ConnectionState.done)
                        const LinearProgressIndicator(),
                      if (snapshot.hasError)
                        ListTile(
                          title: const Text('Не удалось загрузить оглавление'),
                          trailing: TextButton(
                            child: const Text('Повторить'),
                            onPressed: () {
                              setState(_loadOutline);
                              update(() => metadata = _metadata);
                            },
                          ),
                        ),
                      for (final section in sections)
                        ListTile(
                          title: Text(section.label),
                          selected: section.id == knownDocument?.section,
                          onTap: () => Navigator.pop(
                            sheetContext,
                            FullBookAddress(
                              _address.alias,
                              query: _currentEdition(knownDocument).withQuery({
                                'section': section.id,
                                'anchor': null,
                                'q': null,
                                'key': null,
                                'block': null,
                              }).query,
                            ),
                          ),
                        ),
                      if (data?.scripts.isNotEmpty == true)
                        const ListTile(title: Text('Письмо')),
                      for (final script
                          in data?.scripts ?? const <BookChoice>[])
                        ListTile(
                          title: Text(script.label),
                          selected: script.id == knownDocument?.script,
                          onTap: () => Navigator.pop(
                            sheetContext,
                            _currentEdition(
                              knownDocument,
                            ).withQuery({'script': script.id}),
                          ),
                        ),
                      if (editions.isNotEmpty)
                        const ListTile(title: Text('Языки и издания')),
                      for (final edition in editions)
                        ListTile(
                          title: Text(edition.label),
                          onTap: () =>
                              Navigator.pop(sheetContext, edition.address),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted && selected != null) _go(selected);
  }

  Future<void> _offline() async {
    final address = _address;
    final document = _loaded;
    final edition = _currentEdition(document);
    final saved = await showBookDownloadSheet(
      context,
      edition,
      _metadata,
      document,
    );
    if (mounted && saved && identical(address, _address)) {
      setState(() {
        _openAt = _offset;
        _loadText();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _saveNow();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveNow();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_legacy) return BookPage(context, id: _address.alias);
    return PopScope(
      canPop: _back.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backOne();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _back.isEmpty ? null : BackButton(onPressed: _backOne),
          title: Text(
            _loaded?.title ?? _outline?.title ?? _address.title ?? 'Книга',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (_saved case final saved?)
              IconButton(
                tooltip: 'Продолжить чтение',
                icon: const Icon(Icons.bookmark),
                onPressed: () => _go(saved.address, offset: saved.offset),
              ),
            if (!_address.records)
              IconButton(
                tooltip: 'Поиск в книге',
                icon: const Icon(Icons.search),
                onPressed: _search,
              ),
            if (!_address.records)
              IconButton(
                tooltip: 'Скачать разделы книги',
                icon: const Icon(Icons.download_outlined),
                onPressed: _offline,
              ),
            IconButton(
              tooltip: 'Оглавление',
              icon: const Icon(Icons.toc),
              onPressed: _contents,
            ),
          ],
        ),
        body: AsyncView<BookDocument>(
          future: _document,
          message: 'Не удалось загрузить раздел книги.',
          onRetry: () => setState(_loadText),
          builder: (context, document) => KeyedSubtree(
            key: ObjectKey(document),
            child: widget.viewport(
              context,
              document,
              _address,
              _openAt,
              _link,
              (offset) => _scroll(document, offset),
            ),
          ),
        ),
      ),
    );
  }
}
