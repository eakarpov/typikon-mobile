/// Server-owned weekly allowance, shared across note kinds and recipients.
class NoteQuota {
  const NoteQuota({
    required this.namesLimit,
    required this.used,
    required this.resetsAt,
  });
  final int namesLimit;
  final int used;
  final DateTime resetsAt;

  factory NoteQuota.fromJson(Map<String, dynamic> json) => NoteQuota(
    namesLimit: (json['namesLimit'] as num).toInt(),
    used: (json['used'] as num).toInt(),
    resetsAt: DateTime.parse(json['resetsAt'] as String),
  );

  int get remaining => (namesLimit - used).clamp(0, namesLimit);
  bool exceeds(int count) => used + count > namesLimit;

  String get resetLabel {
    final moscow = resetsAt.toUtc().add(const Duration(hours: 3));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(moscow.day)}.${two(moscow.month)}.${moscow.year} '
        'в ${two(moscow.hour)}:${two(moscow.minute)} МСК';
  }
}
