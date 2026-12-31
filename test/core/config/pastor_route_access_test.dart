import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/pastor_route_access.dart';
import 'package:sacdia_app/core/config/route_names.dart';

void main() {
  group('isPastorAllowedPath clubs', () {
    test('allows the clubs list and a numeric club detail', () {
      expect(isPastorAllowedPath(RouteNames.pastorClubs), isTrue);
      expect(isPastorAllowedPath('${RouteNames.pastorClubs}/'), isTrue);
      expect(isPastorAllowedPath(RouteNames.pastorClubDetail('42')), isTrue);
    });

    test('rejects non-numeric ids, nested paths and the supervision clubs', () {
      expect(isPastorAllowedPath('/pastor/clubs/abc'), isFalse);
      expect(isPastorAllowedPath('/pastor/clubs/42/members'), isFalse);
      expect(isPastorAllowedPath('/pastor/clubs-x'), isFalse);
      expect(isPastorAllowedPath(RouteNames.supervisionClubs), isFalse);
      expect(
          isPastorAllowedPath(RouteNames.supervisionClubDetail('42')), isFalse);
    });
  });
}
