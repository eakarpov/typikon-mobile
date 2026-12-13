class PersonalProfile {
  final String userId, name, surname, email, phone;
  const PersonalProfile({
    required this.userId,
    this.name = '',
    this.surname = '',
    this.email = '',
    this.phone = '',
  });
  factory PersonalProfile.fromSession(Map<String, dynamic> json) {
    final user = json['user'];
    if (json['isAuth'] != true || json['userId'] is! String || user is! Map) {
      throw const FormatException('Не удалось загрузить данные аккаунта');
    }
    return PersonalProfile(
      userId: json['userId'],
      name: user['name'] as String? ?? '',
      surname: user['surname'] as String? ?? '',
      email: user['email'] as String? ?? '',
      phone: user['phone'] as String? ?? '',
    );
  }
  Map<String, String> toInput() => {
    'name': name.trim(),
    'surname': surname.trim(),
    'email': email.trim(),
    'phone': phone.trim(),
  };
}
