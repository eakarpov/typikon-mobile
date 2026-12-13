import 'package:flutter/material.dart';

import '../api/full_book.dart';
import '../components/async_view.dart';
import '../dto/full_book.dart';

class FullBookCatalogButton extends StatelessWidget {
  const FullBookCatalogButton({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.menu_book_outlined),
    title: const Text('Богослужебные книги'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const FullBookCatalogPage()),
    ),
  );
}

class FullBookCatalogPage extends StatefulWidget {
  final Future<FullBookCatalog> Function() load;
  const FullBookCatalogPage({super.key, this.load = getFullBookCatalog});

  @override
  State<FullBookCatalogPage> createState() => _FullBookCatalogPageState();
}

class _FullBookCatalogPageState extends State<FullBookCatalogPage> {
  late Future<FullBookCatalog> _catalog;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _catalog = widget.load();
  }

  void _reload() => setState(() => _catalog = widget.load());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Богослужебные книги')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Найти книгу',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: AsyncView<FullBookCatalog>(
            future: _catalog,
            message: 'Не удалось загрузить каталог книг.',
            onRetry: _reload,
            onRefresh: () {
              _reload();
              return settle(_catalog);
            },
            builder: (context, catalog) {
              final books = catalog.books
                  .where(
                    (book) => '${book.title} ${book.subtitle}'
                        .toLowerCase()
                        .contains(_search),
                  )
                  .toList();
              if (books.isEmpty) {
                return const Center(child: Text('Книги не найдены.'));
              }
              return ListView.builder(
                itemCount: books.length,
                itemBuilder: (context, index) {
                  final book = books[index];
                  return ListTile(
                    title: Text(book.title),
                    subtitle:
                        book.subtitle.isEmpty || book.subtitle == book.title
                        ? null
                        : Text(book.subtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/library',
                      arguments: FullBookAddress(book.alias, title: book.title),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
