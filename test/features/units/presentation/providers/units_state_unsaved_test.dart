import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/units/presentation/providers/units_providers.dart';

void main() {
  const base = UnitsState(units: []);

  test('an untouched sheet of zeros has nothing to save', () {
    final state = base.copyWith(pendingScores: {
      'ana': {1: 0, 2: 0},
    });
    expect(state.hasUnsavedPoints, isFalse);
  });

  test('points already saved do not count as unsaved', () {
    final scores = {
      'ana': {1: 5, 2: 0},
    };
    final state = base.copyWith(pendingScores: scores, savedScores: scores);
    expect(state.hasUnsavedPoints, isFalse);
  });

  test('clearing a saved point is a change', () {
    final state = base.copyWith(
      pendingScores: {
        'ana': {1: 0},
      },
      savedScores: {
        'ana': {1: 5},
      },
    );
    expect(state.hasUnsavedPoints, isTrue);
  });

  test('a new point is a change', () {
    final state = base.copyWith(pendingScores: {
      'ana': {1: 1},
    });
    expect(state.hasUnsavedPoints, isTrue);
  });
}
