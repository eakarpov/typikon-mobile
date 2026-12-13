import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../dto/pomyannik.dart';
import '../utils/priest_time.dart';

class NoteSubmissionStatus extends StatelessWidget {
  const NoteSubmissionStatus({super.key, required this.note});
  final Zapiska note;
  @override
  Widget build(BuildContext context) {
    final a = note.assignment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          note.queueStatus == 'expired'
              ? note.partStatuses.any((p) => p.readAt != null)
                    ? 'Срок хранения имён истёк. Записка помянута частично.'
                    : 'Срок хранения имён истёк. Поминовение не подтверждено.'
              : !note.unread
              ? 'Записка помянута'
              : note.queueStatus == 'partially-read'
              ? 'Записка помянута частично'
              : a != null
              ? 'Записка принята на службу'
              : note.queueStatus == 'waiting'
              ? 'Записка принята в очередь на ближайшую возможную дату. Сообщим дату назначения здесь.'
              : 'Записка подана иерею',
        ),
        if (note.partStatuses.length > 1) ...[
          const SizedBox(height: 8),
          for (final part in note.partStatuses)
            Text(
              '${part.part == 'living' ? 'О здравии' : 'Об упокоении'} · ${part.readAt != null
                  ? 'помянуто'
                  : part.queueStatus == 'assigned' && part.assignment != null
                  ? priestDateLabel(part.assignment!.startsAt, part.assignment!.timeZone)
                  : part.queueStatus == 'expired'
                  ? 'срок хранения истёк'
                  : 'в очереди, дата пока не назначена'}',
            ),
        ],
        if (a != null) ...[
          const SizedBox(height: 8),
          if (note.partStatuses.length <= 1)
            Text(priestDateLabel(a.startsAt, a.timeZone)),
          Text(a.title),
          if (a.place.isNotEmpty) Text(a.place),
          if (a.donationDetails.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Поддержать пожертвованием',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(a.donationDetails),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: a.donationDetails));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Реквизиты скопированы')),
                  );
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Скопировать реквизиты'),
            ),
            const Text('Пожертвование добровольное и не влияет на очередь.'),
          ],
        ],
      ],
    );
  }
}
