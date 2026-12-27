import '../../domain/entities/supervision_request.dart';

/// Tolerant parsers for `GET /requests/transfers` items and the review
/// responses. Never throw: missing or malformed fields become null/''.
class SupervisionRequestModel extends SupervisionRequest {
  const SupervisionRequestModel({
    required super.id,
    required super.status,
    required super.personName,
    required super.personId,
    super.createdAt,
    super.reviewedAt,
    super.reviewerName,
    super.reviewComment,
    super.fromClubName,
    super.fromSectionLabel,
    super.toClubName,
    super.toSectionLabel,
    super.toSectionId,
    super.reason,
    super.fromRoles,
  });

  factory SupervisionRequestModel.fromTransferJson(Object? raw) {
    final json = _map(raw) ?? const <String, dynamic>{};
    final from = _map(json['from_section']);
    final to = _map(json['to_section']);
    final user = _map(json['user']);
    return SupervisionRequestModel(
      id: _str(json['transfer_request_id']) ?? '',
      status: SupervisionRequestStatus.parse(json['status']),
      personName: _personName(user),
      personId: _str(json['user_id']) ?? _str(user?['user_id']) ?? '',
      createdAt: _date(json['created_at']),
      reviewedAt: _date(json['reviewed_at']),
      reviewerName: _nullableName(_map(json['reviewer'])),
      reviewComment: _str(json['review_comment']),
      fromClubName: _clubName(from),
      fromSectionLabel: _sectionLabel(from),
      toClubName: _clubName(to),
      toSectionLabel: _sectionLabel(to),
      toSectionId: int.tryParse(_str(json['to_section_id']) ?? ''),
      reason: _str(json['reason']),
      fromRoles: _strings(json['from_roles']),
    );
  }

  static Map<String, dynamic>? _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : null;

  static String? _str(Object? v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static List<String> _strings(Object? v) => v is List
      ? v.map(_str).whereType<String>().toList(growable: false)
      : const [];

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v)?.toLocal() : null;

  static String _personName(Map<String, dynamic>? user) =>
      _nullableName(user) ?? '';

  static String? _nullableName(Map<String, dynamic>? user) {
    if (user == null) return null;
    final name = [_str(user['name']), _str(user['paternal_last_name'])]
        .whereType<String>()
        .join(' ')
        .trim();
    return name.isEmpty ? null : name;
  }

  static String? _clubName(Map<String, dynamic>? section) =>
      _str(_map(section?['clubs'])?['name']);

  static String? _sectionLabel(Map<String, dynamic>? section) =>
      _str(_map(section?['club_types'])?['name']);
}
