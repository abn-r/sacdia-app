import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sacdia_app/core/providers/riverpod_aliases.dart';
import 'package:sacdia_app/core/utils/extensions.dart'
    show AsyncValueExtensions;

import '../../domain/entities/user_honor.dart';
import '../providers/honors_providers.dart';

/// Asks the server again for the member's honors when one is under review: a
/// reviewer may have decided since the list was cached. It does nothing when
/// nobody is waiting for a decision.
void refreshHonorsUnderReview({
  required T Function<T>(ProviderListenable<T> provider) read,
  required void Function(ProviderOrFamily provider) invalidate,
  required bool Function(ProviderBase<Object?> provider) exists,
}) {
  // Reading a provider nobody loaded yet would start the request.
  if (!exists(userHonorsProvider)) return;
  final current = read(userHonorsProvider);
  final honors = current.currentValue ?? const <UserHonor>[];
  if (current.isLoading || !honors.any((honor) => honor.isUnderReview)) return;
  invalidate(userHonorsProvider);
}

/// Runs [refreshHonorsUnderReview] once each time a screen is opened. The
/// screen keeps showing the cached honor while the answer arrives.
class HonorReviewRefresher extends ConsumerStatefulWidget {
  const HonorReviewRefresher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<HonorReviewRefresher> createState() =>
      _HonorReviewRefresherState();
}

class _HonorReviewRefresherState extends ConsumerState<HonorReviewRefresher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      refreshHonorsUnderReview(
        read: ref.read,
        invalidate: ref.invalidate,
        exists: ref.exists,
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
