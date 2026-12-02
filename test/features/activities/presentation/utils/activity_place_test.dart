import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/features/activities/presentation/utils/activity_place.dart';
import 'package:sacdia_app/features/activities/presentation/views/location_picker_view.dart';

void main() {
  const zocalo = LocationPickerResult(
    name: 'El Zócalo',
    lat: 19.4326,
    long: -99.1332,
  );

  group('activityPlaceFields', () {
    test('a virtual activity sends the virtual place and (0, 0)', () {
      expect(
        activityPlaceFields(platform: 1, location: null),
        (place: kVirtualActivityPlace, lat: 0.0, long: 0.0),
      );
      // A place chosen before switching to virtual is not sent.
      expect(
        activityPlaceFields(platform: 1, location: zocalo),
        (place: kVirtualActivityPlace, lat: 0.0, long: 0.0),
      );
    });

    test('in person and hybrid need a place on the map', () {
      expect(activityPlaceFields(platform: 0, location: null), isNull);
      expect(activityPlaceFields(platform: 2, location: null), isNull);
      expect(
        activityPlaceFields(platform: 0, location: zocalo),
        (place: 'El Zócalo', lat: 19.4326, long: -99.1332),
      );
    });
  });

  group('hasRealCoordinates', () {
    test('a real pin counts', () {
      expect(hasRealCoordinates(19.4326, -99.1332), isTrue);
    });

    test('(0, 0), missing or out of range values do not', () {
      expect(hasRealCoordinates(0, 0), isFalse);
      expect(hasRealCoordinates(null, -99.1), isFalse);
      expect(hasRealCoordinates(19.4, null), isFalse);
      expect(hasRealCoordinates(91, 10), isFalse);
      expect(hasRealCoordinates(10, 181), isFalse);
      expect(hasRealCoordinates(double.nan, 10), isFalse);
    });
  });
}
