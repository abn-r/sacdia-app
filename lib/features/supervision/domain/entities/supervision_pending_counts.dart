import 'package:equatable/equatable.dart';

/// Pending work counts for the supervision hub.
///
/// A `null` count means the actor lacks that function; it is never 0.
class SupervisionPendingCounts extends Equatable {
  final String territoryLevel;
  final int? clubEnrollments;
  final int? annualFolders;
  final int? unionCamporeeRegistrations;
  final int? transfers;

  const SupervisionPendingCounts({
    required this.territoryLevel,
    this.clubEnrollments,
    this.annualFolders,
    this.unionCamporeeRegistrations,
    this.transfers,
  });

  /// Requests that wait in the hub: transfers only. Role requests are hidden
  /// because no client creates them.
  int? get requests => transfers;

  /// Sum of the non-null counts (0 when all are null).
  int get total =>
      (clubEnrollments ?? 0) +
      (annualFolders ?? 0) +
      (unionCamporeeRegistrations ?? 0) +
      (transfers ?? 0);

  @override
  List<Object?> get props => [
        territoryLevel,
        clubEnrollments,
        annualFolders,
        unionCamporeeRegistrations,
        transfers,
      ];
}
