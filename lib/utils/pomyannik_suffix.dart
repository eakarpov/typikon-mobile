const commemorationSuffixLabels = {
  'kinsfolk': 'Со сродниками',
  'child': 'Со чадом',
  'children': 'Со чадами',
};

const commemorationSuffixChurch = {
  'kinsfolk': 'со сро́дники',
  'child': 'со ча́домъ',
  'children': 'со ча́ды',
};

String? parseCommemorationSuffix(Object? value) =>
    value is String && commemorationSuffixLabels.containsKey(value)
    ? value
    : null;

String withCommemorationSuffix(String name, String? suffix) {
  final text = commemorationSuffixChurch[suffix];
  return text == null ? name : '$name $text';
}
