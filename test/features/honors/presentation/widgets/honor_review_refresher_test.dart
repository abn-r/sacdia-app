import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';
import 'package:sacdia_app/features/honors/presentation/widgets/honor_review_refresher.dart';

import '../../../../support/riverpod_test_support.dart';

UserHonor _honor(String status) => UserHonor(
      id: 77,
      honorId: 7,
      userId: 'user-1',
      validationStatus: status,
      date: DateTime(2026, 6, 11),
    );

/// Shows the status the way any honor screen does, below the refresher.
Widget _screen() => const HonorReviewRefresher(child: _Status());

class _Status extends ConsumerWidget {
  const _Status();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final honors = ref.watch(userHonorsProvider).value;
    return Text(
      honors == null ? 'loading' : honors.single.validationStatus,
      textDirection: TextDirection.ltr,
    );
  }
}

void main() {
  testWidgets('a reviewer decision shows when the screen opens again',
      (tester) async {
    var server = 'pending_review';
    var reads = 0;
    final container = createTestContainer(
      overrides: [
        userHonorsProvider.overrideWith((ref) async {
          reads++;
          return [_honor(server)];
        }),
      ],
    );
    // The list stays cached, as the app keeps it.
    container.listen(userHonorsProvider, (_, __) {});
    await container.read(userHonorsProvider.future);

    server = 'rejected';
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: _screen()),
    );
    expect(find.text('pending_review'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.text('rejected'), findsOneWidget);
    expect(reads, 2);
  });

  testWidgets('nothing under review asks nothing again', (tester) async {
    var reads = 0;
    final container = createTestContainer(
      overrides: [
        userHonorsProvider.overrideWith((ref) async {
          reads++;
          return [_honor('approved')];
        }),
      ],
    );
    container.listen(userHonorsProvider, (_, __) {});
    await container.read(userHonorsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: _screen()),
    );
    await tester.pumpAndSettle();

    expect(reads, 1);
  });

  test('does not start the request when nobody loaded the honors', () {
    var reads = 0;
    final container = createTestContainer(
      overrides: [
        userHonorsProvider.overrideWith((ref) async {
          reads++;
          return const <UserHonor>[];
        }),
      ],
    );

    refreshHonorsUnderReview(
      read: container.read,
      invalidate: container.invalidate,
      exists: container.exists,
    );

    expect(reads, 0);
  });
}
