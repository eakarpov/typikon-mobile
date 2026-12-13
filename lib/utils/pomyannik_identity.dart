import 'dart:convert';
import '../dto/pomyannik.dart';

/// The section and the four identifying fields; empty values compare equally.
String pomyannikIdentity(Person person) => jsonEncode([
  person.kind,
  for (final value in [
    person.name,
    person.churchName,
    person.signature,
    person.relation,
  ])
    (value ?? '').trim().toLowerCase().replaceAll('ё', 'е'),
]);
