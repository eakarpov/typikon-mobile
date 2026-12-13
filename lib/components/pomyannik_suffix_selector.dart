import 'package:flutter/material.dart';
import '../utils/pomyannik_suffix.dart';

class PomyannikSuffixSelector extends StatelessWidget {
  const PomyannikSuffixSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => RadioGroup<String>(
    groupValue: value ?? '',
    onChanged: (next) => onChanged(next == '' ? null : next),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('После имени при чтении'),
        for (final entry in {'': 'Нет', ...commemorationSuffixLabels}.entries)
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            title: Text(entry.value),
            value: entry.key,
            enabled: enabled,
          ),
      ],
    ),
  );
}
