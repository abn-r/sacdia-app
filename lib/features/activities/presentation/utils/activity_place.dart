import '../views/location_picker_view.dart';

/// Platform value of a virtual activity (0 = in person, 1 = virtual,
/// 2 = hybrid).
const int kActivityPlatformVirtual = 1;

/// The backend requires a place and coordinates for every activity. A virtual
/// one has neither, so it stores this word and (0, 0), the same as the admin
/// panel (`VIRTUAL_PLACE` in `sacdia-admin/src/lib/activities/form.ts`).
const String kVirtualActivityPlace = 'Virtual';

/// Whether [lat]/[long] are a real pin: inside the valid ranges and not the
/// (0, 0) point a virtual activity stores.
bool hasRealCoordinates(double? lat, double? long) {
  if (lat == null || long == null) return false;
  if (!lat.isFinite || !long.isFinite) return false;
  if (lat < -90 || lat > 90 || long < -180 || long > 180) return false;
  return !(lat == 0 && long == 0);
}

/// Place, latitude and longitude to send for an activity.
typedef ActivityPlaceFields = ({String place, double lat, double long});

/// What to send as the place of an activity. A virtual one needs no place on
/// the map; any other needs [location], and gets `null` without it.
ActivityPlaceFields? activityPlaceFields({
  required int platform,
  required LocationPickerResult? location,
}) {
  if (platform == kActivityPlatformVirtual) {
    return (place: kVirtualActivityPlace, lat: 0, long: 0);
  }
  if (location == null) return null;
  return (place: location.name, lat: location.lat, long: location.long);
}
