import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/coordinator_route_access.dart';
import 'package:sacdia_app/core/config/pastor_route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/config/supervision_route_access.dart';

void main() {
  final profiles = <String, bool Function(String)>{
    'coordinator': isCoordinatorAllowedPath,
    'pastor': isPastorAllowedPath,
    'supervisor': isSupervisionAllowedPath,
  };

  for (final MapEntry(key: name, value: allows) in profiles.entries) {
    group('$name without a club', () {
      test('opens the judge inbox and the score capture', () {
        expect(allows(RouteNames.camporeeJudgeAssignments), isTrue);
        expect(allows(RouteNames.camporeeJudgeScoreEntryPath(7, 12)), isTrue);
      });

      test('opens nothing else of camporees', () {
        expect(allows(RouteNames.homeCamporees), isFalse);
        expect(allows('/camporee/7'), isFalse);
        expect(allows('/camporee/7/members'), isFalse);
        expect(allows('/camporee-events/7'), isFalse);
        expect(allows('/camporee-events/7/sections/abc/score'), isFalse);
        expect(allows('/camporee-events/7/sections/12/score/x'), isFalse);
      });
    });
  }
}
