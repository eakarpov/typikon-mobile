import 'pomyannik.dart';

const priestServiceLabels = <String, String>{
  'proskomidia': 'Литургия',
  'panihida': 'Панихида',
  'moleben': 'Молебен',
};

class PriestClaim {
  final String title, dioceseUrl, email, evidence, status;
  final String? decisionNote;
  const PriestClaim({
    required this.title,
    required this.dioceseUrl,
    required this.email,
    required this.status,
    this.evidence = '',
    this.decisionNote,
  });
  factory PriestClaim.fromJson(Map<String, dynamic> j) => PriestClaim(
    title: j['title'] ?? '',
    dioceseUrl: j['dioceseUrl'] ?? '',
    email: j['email'] ?? '',
    evidence: j['evidence'] ?? '',
    status: j['status'] ?? '',
    decisionNote: j['decisionNote'],
  );
  String get statusText => switch (status) {
    'pending' =>
      'Заявка рассматривается. Модератор отправит письмо на указанную почту.',
    'letter-sent' =>
      'Письмо отправлено. Ответьте на него, сохранив код подтверждения в тексте.',
    'verified' => 'Ответ получен. Ожидаем решения администрации.',
    'approved' => 'Заявка одобрена. Обновите данные, чтобы открыть кабинет.',
    'rejected' =>
      'Заявка отклонена. Вы можете дополнить данные и подать её снова.',
    _ => 'Статус заявки уточняется. Обновите данные позже.',
  };
}

class PriestServiceSettings {
  final String? id;
  final String kind, timeZone, status, readingMode;
  final String? readingPhase;
  final int flowVersion;
  final bool enabled, reminderEnabled;
  final int namesLimit, acceptedNames;
  final DateTime? startsAt,
      readyAt,
      startedAt,
      expiresAt,
      finishedAt,
      editableUntil;
  const PriestServiceSettings({
    required this.kind,
    this.id,
    this.timeZone = 'Europe/Moscow',
    this.status = 'scheduled',
    this.readingPhase,
    this.readingMode = 'batch',
    this.flowVersion = 1,
    this.startedAt,
    this.expiresAt,
    this.finishedAt,
    this.enabled = false,
    this.reminderEnabled = false,
    this.namesLimit = 30,
    this.acceptedNames = 0,
    this.startsAt,
    this.readyAt,
    this.editableUntil,
  });
  factory PriestServiceSettings.fromJson(Map<String, dynamic> j) =>
      PriestServiceSettings(
        id: j['id'],
        status: j['status'] ?? 'scheduled',
        readingPhase: j['readingPhase'],
        readingMode: j['readingMode'] ?? 'batch',
        flowVersion: j['flowVersion'] ?? 1,
        startedAt: DateTime.tryParse(j['startedAt'] ?? ''),
        expiresAt: DateTime.tryParse(j['expiresAt'] ?? ''),
        finishedAt: DateTime.tryParse(j['finishedAt'] ?? ''),
        kind: j['kind'] ?? '',
        timeZone: j['timeZone'] ?? 'Europe/Moscow',
        enabled: j['enabled'] == true,
        reminderEnabled: j['reminderEnabled'] == true,
        namesLimit: j['namesLimit'] is int ? j['namesLimit'] : 30,
        acceptedNames: j['acceptedNames'] is int ? j['acceptedNames'] : 0,
        startsAt: DateTime.tryParse(j['startsAt'] ?? ''),
        readyAt: DateTime.tryParse(j['readyAt'] ?? ''),
        editableUntil: DateTime.tryParse(j['editableUntil'] ?? ''),
      );
  PriestServiceSettings copyWith({
    bool? enabled,
    bool? reminderEnabled,
    int? namesLimit,
    DateTime? startsAt,
    String? timeZone,
  }) => PriestServiceSettings(
    kind: kind,
    status: status,
    readingPhase: readingPhase,
    readingMode: readingMode,
    flowVersion: flowVersion,
    startedAt: startedAt,
    expiresAt: expiresAt,
    finishedAt: finishedAt,
    id: id,
    enabled: enabled ?? this.enabled,
    reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    namesLimit: namesLimit ?? this.namesLimit,
    startsAt: startsAt ?? this.startsAt,
    timeZone: timeZone ?? this.timeZone,
    acceptedNames: acceptedNames,
    readyAt: readyAt,
    editableUntil: editableUntil,
  );
  bool get canEdit =>
      status == 'scheduled' &&
      acceptedNames == 0 &&
      editableUntil != null &&
      DateTime.now().isBefore(editableUntil!);
  bool get preparing =>
      status == 'scheduled' &&
      readyAt != null &&
      DateTime.now().isBefore(readyAt!);
  Map<String, dynamic> toJson() => {
    'kind': kind,
    'enabled': enabled,
    'reminderEnabled': reminderEnabled,
    'namesLimit': namesLimit,
    'startsAt': startsAt?.toUtc().toIso8601String(),
    'timeZone': timeZone,
  };
}

class PriestProfile {
  final bool approved;
  final PriestClaim? claim;
  final String title, place, donationDetails, inviteCode;
  final List<PriestServiceSettings> services;
  const PriestProfile({
    this.approved = false,
    this.claim,
    this.title = '',
    this.place = '',
    this.donationDetails = '',
    this.inviteCode = '',
    this.services = const [],
  });
  factory PriestProfile.fromJson(Map<String, dynamic> j) {
    final p = j['priest'] is Map ? j['priest'] as Map : const {};
    return PriestProfile(
      approved: j['approved'] == true,
      claim: j['claim'] is Map
          ? PriestClaim.fromJson(Map<String, dynamic>.from(j['claim']))
          : null,
      title: p['title'] ?? '',
      place: p['place'] ?? '',
      donationDetails: p['donationDetails'] ?? '',
      inviteCode: p['inviteCode'] ?? '',
      services: [
        for (final s in j['services'] ?? [])
          PriestServiceSettings.fromJson(Map<String, dynamic>.from(s)),
      ],
    );
  }
}

class PriestServiceQueue {
  final PriestServiceSettings settings;
  final List<Zapiska> notes;
  final Set<String> extraIds;
  final int waitingNotes, waitingNames;
  final Map<String, int> waitingNotesByPhase, waitingNamesByPhase;
  const PriestServiceQueue({
    required this.settings,
    this.notes = const [],
    this.extraIds = const {},
    this.waitingNotes = 0,
    this.waitingNames = 0,
    this.waitingNotesByPhase = const {},
    this.waitingNamesByPhase = const {},
  });
  factory PriestServiceQueue.fromJson(Map<String, dynamic> j) =>
      PriestServiceQueue(
        settings: PriestServiceSettings.fromJson(j),
        notes: [
          for (final n in j['items'] ?? [])
            Zapiska.fromJson(Map<String, dynamic>.from(n)),
        ],
        extraIds: {
          for (final n in j['items'] ?? [])
            if (n['extra'] == true) n['id'] as String,
        },
        waitingNotesByPhase: {
          for (final phase in ['living', 'departed'])
            phase: j['waitingByPhase']?[phase]?['notes'] ?? 0,
        },
        waitingNamesByPhase: {
          for (final phase in ['living', 'departed'])
            phase: j['waitingByPhase']?[phase]?['names'] ?? 0,
        },
        waitingNotes: j['waitingNotes'] ?? 0,
        waitingNames: j['waitingNames'] ?? 0,
      );
  bool get twoStage => settings.flowVersion == 2;
  String get phase =>
      settings.readingPhase ??
      (settings.kind == 'panihida' ? 'departed' : 'living');
  bool get hasNextPhase =>
      twoStage && settings.kind == 'proskomidia' && phase == 'living';
  int get phaseWaitingNotes =>
      twoStage ? waitingNotesByPhase[phase] ?? 0 : waitingNotes;
  int get phaseWaitingNames =>
      twoStage ? waitingNamesByPhase[phase] ?? 0 : waitingNames;
  List<Zapiska> get unread => notes.where((n) => n.unread).toList();
  List<Zapiska> get mainUnread =>
      unread.where((n) => !extraIds.contains(n.id)).toList();
}
