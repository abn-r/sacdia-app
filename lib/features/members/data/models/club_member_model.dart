import '../../domain/entities/club_member.dart';

/// Modelo de datos de un miembro del club
class ClubMemberModel extends ClubMember {
  const ClubMemberModel({
    required super.userId,
    required super.name,
    super.paternalSurname,
    super.maternalSurname,
    super.avatar,
    super.email,
    super.phone,
    super.birthDate,
    super.gender,
    super.clubRole,
    super.clubRoleAssignmentId,
    super.clubRoles,
    super.currentClass,
    super.currentClassId,
    super.guideMajorClassName,
    super.classCounselorEligible,
    super.isEnrolled,
    super.clubSectionId,
    super.blood,
    super.address,
    super.baptism,
    super.baptismDate,
    super.releaseStatus,
    super.releaseDeadlineAt,
  });

  /// Crea un ClubMemberModel a partir de la respuesta de la API.
  ///
  /// La API devuelve objetos en el endpoint:
  /// GET /api/v1/clubs/:clubId/sections/:sectionId/members
  factory ClubMemberModel.fromJson(Map<String, dynamic> json) {
    // El campo user puede venir anidado o plano
    final user = json['user'] as Map<String, dynamic>? ??
        json['users'] as Map<String, dynamic>? ??
        json;

    // Clase actual del miembro
    final currentClassData = json['current_class'] as Map<String, dynamic>? ??
        user['current_class'] as Map<String, dynamic>?;
    final currentClassName = currentClassData?['name'] as String? ??
        json['current_class_name'] as String? ??
        user['current_class_name'] as String?;
    final currentClassIdRaw = currentClassData?['class_id'] ??
        currentClassData?['id'] ??
        json['current_class_id'] ??
        user['current_class_id'];
    final guideMajorData =
        json['guide_major_class'] ?? user['guide_major_class'];
    final guideMajorClassName = guideMajorData is Map
        ? guideMajorData['name'] as String?
        : guideMajorData as String?;
    final classCounselorEligibleRaw = json['class_counselor_eligible'] ??
        json['classCounselorEligible'] ??
        user['class_counselor_eligible'] ??
        user['classCounselorEligible'];

    // Rol asignado en el club
    final roleData = json['club_role'] as Map<String, dynamic>? ??
        json['role'] as Map<String, dynamic>? ??
        json['roles'] as Map<String, dynamic>?;
    final roleString = json['role'] is String ? json['role'] as String : null;

    // Fecha de nacimiento
    final birthdayRaw =
        user['birthday'] as String? ?? user['birth_date'] as String?;

    // Fecha de bautismo
    final baptismDateRaw =
        user['baptism_date'] as String? ?? json['baptism_date'] as String?;

    return ClubMemberModel(
      userId: user['user_id'] as String? ??
          user['id'] as String? ??
          json['user_id'] as String? ??
          '',
      name: user['name'] as String? ?? '',
      paternalSurname: user['paternal_last_name'] as String? ??
          user['p_lastname'] as String?,
      maternalSurname: user['maternal_last_name'] as String? ??
          user['m_lastname'] as String?,
      avatar: user['user_image'] as String? ?? user['avatar'] as String?,
      email: user['email'] as String?,
      phone: user['phone'] as String?,
      birthDate: birthdayRaw != null ? DateTime.tryParse(birthdayRaw) : null,
      gender: user['gender'] as String?,
      clubRole: roleData?['name'] as String? ??
          roleData?['role_name'] as String? ??
          roleData?['role'] as String? ??
          roleString ??
          json['club_role_name'] as String?,
      clubRoleAssignmentId: json['assignment_id']?.toString() ??
          json['club_role_assignment_id']?.toString() ??
          json['id']?.toString(),
      clubRoles: _clubRoles(json['club_roles']),
      currentClass: currentClassName,
      guideMajorClassName: guideMajorClassName,
      currentClassId: currentClassIdRaw is int
          ? currentClassIdRaw
          : int.tryParse(currentClassIdRaw?.toString() ?? ''),
      classCounselorEligible: classCounselorEligibleRaw is bool
          ? classCounselorEligibleRaw
          : _looksLikeGuideMajor(currentClassName),
      // Sin el campo NO se asume inscrito: `GET /users/:id` (detalle y perfil de
      // una solicitud) no lo trae y un aspirante aparecía como «Inscrito». La
      // lista del club sí lo manda siempre (`is_enrolled: member.active`).
      isEnrolled:
          json['is_enrolled'] as bool? ?? json['enrolled'] as bool? ?? false,
      clubSectionId: json['club_section_id'] is int
          ? json['club_section_id'] as int
          : int.tryParse(json['club_section_id']?.toString() ?? ''),
      blood: user['blood'] as String? ?? json['blood'] as String?,
      address: user['address'] as String? ?? json['address'] as String?,
      baptism: user['baptism'] as bool? ?? json['baptism'] as bool?,
      baptismDate:
          baptismDateRaw != null ? DateTime.tryParse(baptismDateRaw) : null,
      releaseStatus:
          (json['release_status'] ?? user['release_status'])?.toString(),
      releaseDeadlineAt: DateTime.tryParse(
        (json['release_deadline_at'] ?? user['release_deadline_at'] ?? '')
            .toString(),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'name': name,
      'paternal_last_name': paternalSurname,
      'maternal_last_name': maternalSurname,
      'user_image': avatar,
      'email': email,
      'phone': phone,
      'birth_date': birthDate?.toIso8601String(),
      'gender': gender,
      'club_role': clubRole,
      'assignment_id': clubRoleAssignmentId,
      'current_class': currentClass,
      'class_counselor_eligible': classCounselorEligible,
      'is_enrolled': isEnrolled,
    };
  }

  static List<ClubRoleHeld> _clubRoles(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw.whereType<Map>())
        if ('${item['assignment_id'] ?? ''}'.isNotEmpty &&
            '${item['role_name'] ?? ''}'.isNotEmpty)
          ClubRoleHeld(
            assignmentId: item['assignment_id'].toString(),
            roleName: item['role_name'].toString(),
          ),
    ];
  }

  static bool _looksLikeGuideMajor(String? className) {
    final normalized = (className ?? '')
        .toLowerCase()
        .replaceAll('í', 'i')
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalized.contains('guia mayor');
  }
}
