import '../models/models.dart';
import '../l10n/tr.dart';

String get headhunterProtectedCandidateName => tr('Talento confidencial');
String get headhunterProtectedMessageText =>
    tr('Contenido oculto para proteger la identidad.');

bool isConfidentialAccountType(String? accountType) {
  final type = accountType?.toLowerCase() ?? '';
  return type == 'stealth' ||
      type.startsWith('confidencial') ||
      type.startsWith('confidential');
}

bool isConfidentialCandidate(NexUser candidate) {
  return isConfidentialAccountType(candidate.accountType);
}

bool shouldProtectCandidateForHeadhunter(
  NexUser candidate,
  String? viewerAccountType,
) {
  return viewerAccountType?.toLowerCase() == 'headhunter' &&
      isConfidentialCandidate(candidate);
}

NexUser protectCandidateForHeadhunter(
  NexUser candidate,
  String? viewerAccountType,
) {
  if (!shouldProtectCandidateForHeadhunter(candidate, viewerAccountType)) {
    return candidate;
  }

  // 26/11/2026 (Pedro): el headhunter ve al confidencial IGUAL que una
  // empresa — video, puesto, experiencia, estudios y habilidades a la vista;
  // lo que lo identifica (nombre, foto, portada, empresa actual) queda oculto
  // hasta que lo desbloquea pagando, como la empresa. Antes se borraba casi
  // todo, video incluido, y la tarjeta del feed quedaba vacía.
  final protected = Map<String, dynamic>.from(candidate.toJson())
    ..['name'] = headhunterProtectedCandidateName
    ..['company'] = null
    ..['avatar_url'] = null
    ..['banner_url'] = null
    ..['latitude'] = null
    ..['longitude'] = null;

  return NexUser.fromJson(protected);
}

Map<String, dynamic> protectCandidateRowForHeadhunter(
  Map<String, dynamic> row,
  String? viewerAccountType,
) {
  final candidate = NexUser.fromJson(Map<String, dynamic>.from(row));
  if (!shouldProtectCandidateForHeadhunter(candidate, viewerAccountType)) {
    return row;
  }

  return <String, dynamic>{
    ...row,
    ...protectCandidateForHeadhunter(candidate, viewerAccountType).toJson(),
  };
}
