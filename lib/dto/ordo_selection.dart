class OrdoSchedule {
  final List<OrdoVariant> variants;
  const OrdoSchedule(this.variants);

  factory OrdoSchedule.fromJson(Map<String, dynamic> json, String date) {
    final day = json['day'];
    if (day is! Map || day['date'] != date || day['variants'] is! List) {
      throw const FormatException('Некорректное расписание служб');
    }
    return OrdoSchedule([
      for (final variant in (day['variants'] as List).whereType<Map>())
        if (variant['key'] is String && variant['label'] is String)
          OrdoVariant.fromJson(variant),
    ]);
  }
}

class OrdoVariant {
  final String key, label;
  final List<OrdoStanding> standings;
  const OrdoVariant(this.key, this.label, this.standings);

  factory OrdoVariant.fromJson(Map json) => OrdoVariant(
    json['key'],
    json['label'],
    [
      for (final part
          in (json['stoyaniya'] as List? ?? const []).whereType<Map>())
        if (part['key'] is String && part['civil'] is String)
          OrdoStanding(
            part['key'],
            part['civil'],
            '${part['partLabel'] ?? part['part_label'] ?? ''}',
            [
              for (final service
                  in (part['services'] as List? ?? const []).whereType<Map>())
                if (service['key'] is String &&
                    service['label'] is String &&
                    service['replacedBy'] == null &&
                    service['replaced_by'] == null)
                  OrdoAppointment(service['key'], service['label']),
            ],
          ),
    ].where((part) => part.services.isNotEmpty).toList(),
  );
}

class OrdoStanding {
  final String key, civil, label;
  final List<OrdoAppointment> services;
  const OrdoStanding(this.key, this.civil, this.label, this.services);
}

class OrdoAppointment {
  final String key, label;
  const OrdoAppointment(this.key, this.label);
}

class OrdoSelection {
  final String date, variant, standing, service;
  const OrdoSelection(this.date, this.variant, this.standing, this.service);

  String get key => '$date/$variant/$standing/$service';
  Map<String, String> get query => {
    'date': date,
    'variant': variant,
    'part': standing,
    'service': service,
  };
}
