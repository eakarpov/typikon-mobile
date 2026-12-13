import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../api/constants.dart';
import '../dto/full_book.dart';
import '../utils/book_document.dart';
import '../utils/offline_book_server.dart';

typedef BookViewportBuilder =
    Widget Function(
      BuildContext context,
      BookDocument document,
      FullBookAddress address,
      int offset,
      ValueChanged<Uri> onLink,
      ValueChanged<int> onScroll,
    );

Widget buildBookViewport(
  BuildContext context,
  BookDocument document,
  FullBookAddress address,
  int offset,
  ValueChanged<Uri> onLink,
  ValueChanged<int> onScroll,
) => BookViewport(
  document: document,
  address: address,
  offset: offset,
  onLink: onLink,
  onScroll: onScroll,
);

class BookViewport extends StatefulWidget {
  final BookDocument document;
  final FullBookAddress address;
  final int offset;
  final ValueChanged<Uri> onLink;
  final ValueChanged<int> onScroll;

  const BookViewport({
    super.key,
    required this.document,
    required this.address,
    required this.offset,
    required this.onLink,
    required this.onScroll,
  });

  @override
  State<BookViewport> createState() => _BookViewportState();
}

class _BookViewportState extends State<BookViewport> {
  late final WebViewController _controller;
  bool _loaded = false;
  bool _started = false;
  bool _restored = false;
  bool _failed = false;
  bool? _dark;
  OfflineBookServer? _offline;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final old = _dark;
    _dark = Theme.of(context).brightness == Brightness.dark;
    if (old == null) {
      unawaited(_open());
    } else if (old != _dark && _loaded) {
      unawaited(_applyTheme());
    }
  }

  Future<void> _open() async {
    try {
      await _offline?.close();
      _offline = null;
      if (widget.document.localAssets.isNotEmpty) {
        final server = await OfflineBookServer.open(
          widget.document,
          dark: _dark == true,
        );
        if (!mounted) {
          await server.close();
          return;
        }
        _offline = server;
      }
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final url = Uri.tryParse(request.url);
            if (request.isMainFrame && url != null) {
              // loadHtmlString may emit a main-frame request before the first paint.
              if (!_loaded &&
                  (url.scheme == 'about' ||
                      url.toString() == apiBaseUrl ||
                      url.toString() == '$apiBaseUrl/' ||
                      url == _offline?.url)) {
                return NavigationDecision.navigate;
              }
              if (['https', 'http'].contains(url.scheme)) widget.onLink(url);
            }
            return NavigationDecision.prevent;
          },
          onPageFinished: (url) => unawaited(_restore(url)),
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _failed = true);
            }
          },
        ),
      );
      await _controller.setOnScrollPositionChange((position) {
        if (_restored && mounted) widget.onScroll(position.y.round());
      });
      if (!mounted) return;
      _started = true;
      final local = _offline;
      if (local == null) {
        await _controller.loadHtmlString(
          widget.document.htmlForTheme(dark: _dark == true),
          baseUrl: '$apiBaseUrl/',
        );
      } else {
        await _controller.loadRequest(local.url);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    unawaited(_offline?.close());
    super.dispose();
  }

  Future<void> _restore(String url) async {
    if (!mounted || _loaded || !_started || url == 'about:blank') return;
    _loaded = true;
    await _applyTheme();
    if (!mounted) return;
    try {
      final anchor = widget.address.query['anchor'];
      if (widget.offset > 0) {
        await _controller.scrollTo(0, widget.offset);
      } else if (anchor != null) {
        await _controller.runJavaScript(
          'var block = document.getElementById(${jsonEncode(anchor)});'
          'if (block) { block.scrollIntoView(); }',
        );
      }
      if (!mounted) return;
      final position = await _controller.getScrollPosition();
      if (mounted) widget.onScroll(position.dy.round());
    } catch (_) {
      // A platform view can be detached while jumping to a block or reading its offset.
    } finally {
      _restored = true;
    }
  }

  Future<void> _applyTheme() async {
    final theme = _dark == true ? 'dark' : 'light';
    try {
      await _controller.runJavaScript(
        'document.documentElement.dataset.bookTheme = "$theme";',
      );
    } catch (_) {
      // The WebView may be detached while the application switches themes.
    }
  }

  @override
  Widget build(BuildContext context) => _failed
      ? Center(
          child: TextButton.icon(
            icon: const Icon(Icons.refresh),
            label: const Text('Повторить отображение'),
            onPressed: () {
              setState(() {
                _failed = false;
                _loaded = false;
                _restored = false;
                _started = false;
              });
              unawaited(_open());
            },
          ),
        )
      : WebViewWidget(controller: _controller);
}
