import 'package:equatable/equatable.dart';

enum SupervisionRequestStatus {
  pending,
  approved,
  rejected,
  unknown;

  static SupervisionRequestStatus parse(Object? value) {
    switch (value?.toString().trim().toLowerCase()) {
      case 'pending':
        return SupervisionRequestStatus.pending;
      case 'approved':
        return SupervisionRequestStatus.approved;
      case 'rejected':
        return SupervisionRequestStatus.rejected;
      default:
        return SupervisionRequestStatus.unknown;
    }
  }

  /// Value sent to the API; null for [unknown].
  String? get apiValue {
    switch (this) {
      case SupervisionRequestStatus.pending:
        return 'pending';
      case SupervisionRequestStatus.approved:
        return 'approved';
      case SupervisionRequestStatus.rejected:
        return 'rejected';
      case SupervisionRequestStatus.unknown:
        return null;
    }
  }
}

/// A transfer request seen by a territorial supervisor.
class SupervisionRequest extends Equatable {
  const SupervisionRequest({
    required this.id,
    required this.status,
    required this.personName,
    required this.personId,
    this.createdAt,
    this.reviewedAt,
    this.reviewerName,
    this.reviewComment,
    this.fromClubName,
    this.fromSectionLabel,
    this.toClubName,
    this.toSectionLabel,
    this.toSectionId,
    this.reason,
    this.fromRoles = const [],
  });

  final String id;
  final SupervisionRequestStatus status;
  final String personName;
  final String personId;
  final DateTime? createdAt;
  final DateTime? reviewedAt;
  final String? reviewerName;
  final String? reviewComment;

  final String? fromClubName;
  final String? fromSectionLabel;
  final String? toClubName;
  final String? toSectionLabel;

  /// Destination section: the one whose director decides.
  final int? toSectionId;
  final String? reason;

  /// Raw names of the board roles the person holds in the section they leave.
  /// They move with the person when the transfer is approved.
  final List<String> fromRoles;

  /// Keeps names this instance lacks from [previous] (review responses omit
  /// `clubs`, so a name the list already had must not be blanked).
  SupervisionRequest fillMissingFrom(SupervisionRequest previous) {
    return SupervisionRequest(
      id: id,
      status: status,
      personName: personName.isEmpty ? previous.personName : personName,
      personId: personId.isEmpty ? previous.personId : personId,
      createdAt: createdAt ?? previous.createdAt,
      reviewedAt: reviewedAt,
      reviewerName: reviewerName,
      reviewComment: reviewComment,
      fromClubName: fromClubName ?? previous.fromClubName,
      fromSectionLabel: fromSectionLabel ?? previous.fromSectionLabel,
      toClubName: toClubName ?? previous.toClubName,
      toSectionLabel: toSectionLabel ?? previous.toSectionLabel,
      toSectionId: toSectionId ?? previous.toSectionId,
      reason: reason ?? previous.reason,
      fromRoles: fromRoles.isEmpty ? previous.fromRoles : fromRoles,
    );
  }

  @override
  List<Object?> get props => [
        id,
        status,
        personName,
        personId,
        createdAt,
        reviewedAt,
        reviewerName,
        reviewComment,
        fromClubName,
        fromSectionLabel,
        toClubName,
        toSectionLabel,
        toSectionId,
        reason,
        fromRoles,
      ];
}
