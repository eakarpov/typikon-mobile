import 'package:flutter/material.dart';
import '../apiMapper/priest.dart';
import '../dto/priest.dart';
import '../utils/priest_time.dart';

Future<bool> confirmPriestServiceDeletion(
  BuildContext context,
  PriestRepository repository,
  PriestServiceSettings service,
) async {
  if (!service.canEdit || !service.preparing) return false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Удалить службу?'),
      content: Text(
        '${priestServiceLabels[service.kind]} · ${priestDateLabel(service.startsAt, service.timeZone)}\nСлужба будет удалена из списка.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Отмена'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Удалить'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  // The deadline may pass while the confirmation is open. The server also
  // enforces the window atomically with the empty reservation ledger.
  await repository.deleteService(service.id!);
  return true;
}
