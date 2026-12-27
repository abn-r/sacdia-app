import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/honors/domain/entities/honor_requirement.dart';
import 'package:sacdia_app/features/honors/domain/entities/user_honor_requirement_progress.dart';
import 'package:sacdia_app/features/honors/presentation/providers/honors_providers.dart';

import '../../../../support/riverpod_test_support.dart';

HonorRequirement _req(
  int id, {
  bool choice = false,
  int? choiceMin,
  List<HonorRequirement> children = const [],
}) =>
    HonorRequirement(
      id: id,
      honorId: 7,
      requirementNumber: id,
      text: 'R$id',
      isChoiceGroup: choice,
      choiceMin: choiceMin,
      hasSubItems: children.isNotEmpty,
      children: children,
    );

UserHonorRequirementProgress _row(int id, {required bool completed}) =>
    UserHonorRequirementProgress(
      requirementId: id,
      requirementNumber: id,
      text: 'R$id',
      completed: completed,
    );

void main() {
  test('a complete «choose 3 of 5» group counts as complete on the card',
      () async {
    final tree = [
      _req(1),
      _req(2, choice: true, choiceMin: 3, children: [
        for (var i = 21; i <= 25; i++) _req(i),
      ]),
    ];
    final container = createTestContainer(
      overrides: [
        honorRequirementsProvider(7).overrideWith((ref) async => tree),
        userHonorProgressProvider(7).overrideWith((ref) async => [
              _row(1, completed: true),
              _row(2, completed: false),
              for (var i = 21; i <= 25; i++) _row(i, completed: i <= 23),
            ]),
      ],
    );
    container.listen(honorProgressStatsProvider(7), (_, __) {});
    await container.read(honorRequirementsProvider(7).future);
    await container.read(userHonorProgressProvider(7).future);

    final stats = container.read(honorProgressStatsProvider(7));

    expect(stats.completed, stats.total);
    expect(stats.total, 2);
    expect(stats.percentage, 1.0);
  });
}
