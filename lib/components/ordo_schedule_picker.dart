import 'package:flutter/material.dart';
import '../dto/ordo_selection.dart';

Future<OrdoSelection?> pickOrdoService(
  BuildContext context,
  OrdoSchedule schedule,
  OrdoSelection current,
) {
  final variants = schedule.variants
      .where((variant) => variant.standings.isNotEmpty)
      .toList();
  var variant = variants.firstWhere(
    (value) => value.key == current.variant,
    orElse: () => variants.first,
  );
  var standing = variant.standings.firstWhere(
    (value) => value.key == current.standing,
    orElse: () => variant.standings.first,
  );
  var service = standing.services.firstWhere(
    (value) => value.key == current.service,
    orElse: () => standing.services.first,
  );
  return showModalBottomSheet<OrdoSelection>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: StatefulBuilder(
        builder: (context, update) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Служба на ${current.date}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              DropdownButton<OrdoVariant>(
                isExpanded: true,
                value: variant,
                items: [
                  for (final item in variants)
                    DropdownMenuItem(
                      value: item,
                      child: Text(item.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => update(() {
                  variant = value!;
                  standing = variant.standings.first;
                  service = standing.services.first;
                }),
              ),
              const Text('Стояние'),
              DropdownButton<OrdoStanding>(
                isExpanded: true,
                value: standing,
                items: [
                  for (final item in variant.standings)
                    DropdownMenuItem(
                      value: item,
                      child: Text('${item.civil} · ${item.label}'),
                    ),
                ],
                onChanged: (value) => update(() {
                  standing = value!;
                  service = standing.services.first;
                }),
              ),
              const Text('Служба'),
              DropdownButton<OrdoAppointment>(
                isExpanded: true,
                value: service,
                items: [
                  for (final item in standing.services)
                    DropdownMenuItem(
                      value: item,
                      child: Text(item.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => update(() => service = value!),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  OrdoSelection(
                    current.date,
                    variant.key,
                    standing.key,
                    service.key,
                  ),
                ),
                child: const Text('Открыть службу'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
