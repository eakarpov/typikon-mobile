import 'package:flutter/material.dart';
import '../apiMapper/pomyannik.dart';
import '../apiMapper/session.dart';
import '../components/api_error_view.dart';
import '../components/note_submission_status.dart';
import '../components/sign_in_needed.dart';
import '../dto/paged.dart';
import '../dto/pomyannik.dart';
import '../dto/priest.dart';

class PomyannikSentPage extends StatefulWidget {
  const PomyannikSentPage({super.key});
  @override
  State<PomyannikSentPage> createState() => _PomyannikSentPageState();
}

class _PomyannikSentPageState extends State<PomyannikSentPage> {
  late Future<Paged<Zapiska>> _notes;
  @override
  void initState() {
    super.initState();
    _notes = getSentNotes();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Мои поданные записки'),
      actions: [
        IconButton(
          onPressed: () => setState(() => _notes = getSentNotes()),
          icon: const Icon(Icons.refresh),
          tooltip: 'Обновить',
        ),
      ],
    ),
    body: FutureBuilder<Paged<Zapiska>>(
      future: _notes,
      builder: (context, f) {
        if (f.error is SessionExpiredException)
          return const SignInNeeded(
            message: 'Войдите, чтобы увидеть свои записки.',
          );
        if (f.hasError)
          return ApiErrorView(
            error: f.error,
            message: 'Не удалось открыть поданные записки',
            onRetry: () => setState(() => _notes = getSentNotes()),
          );
        if (!f.hasData) return const Center(child: CircularProgressIndicator());
        if (f.data!.items.isEmpty)
          return const Center(child: Text('Вы пока не подавали записок.'));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final n in f.data!.items)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${priestServiceLabels[n.kind] ?? n.kind} · ${n.namesCount} имён',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      NoteSubmissionStatus(note: n),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
