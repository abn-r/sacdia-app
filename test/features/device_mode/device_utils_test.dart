import 'package:flutter_test/flutter_test.dart';
import 'package:sacdia_app/core/config/route_names.dart';
import 'package:sacdia_app/core/notifications/device_push_route.dart';
import 'package:sacdia_app/features/device_mode/domain/utils/device_label.dart';

void main() {
  group('sanitizeDeviceLabel', () {
    test('keeps a normal name', () {
      expect(sanitizeDeviceLabel('Tablet de Ana'), 'Tablet de Ana');
    });

    test('drops control and bidi characters and collapses spaces', () {
      final dirty = [
        '  Tablet',
        String.fromCharCode(0),
        '\n de ',
        String.fromCharCode(0x202E),
        '  Ana',
        String.fromCharCode(0x200B),
        ' ',
      ].join();
      expect(sanitizeDeviceLabel(dirty), 'Tablet de Ana');
    });

    test('cuts to 40 characters without splitting an emoji', () {
      final label = sanitizeDeviceLabel('${'a' * 39}😀😀😀');
      expect(label.runes.length, 40);
      expect(label.endsWith('😀'), isTrue);
      expect(sanitizeDeviceLabel('x' * 500).length, 40);
    });

    test('a hostile label stays short text, never a crash', () {
      final label = sanitizeDeviceLabel('<script>alert(1)</script>' * 5);
      expect(label.length, lessThanOrEqualTo(kDeviceLabelMaxLength));
    });

    test('empty stays empty', () {
      expect(sanitizeDeviceLabel('   \n\t '), '');
    });
  });

  group('deviceRouteForPush', () {
    test('class and activity pushes open the class and activity detail', () {
      expect(deviceRouteForPush({'route': '/class/3'}),
          RouteNames.classDetailPath('3'));
      expect(deviceRouteForPush({'route': '/activity/12'}),
          RouteNames.activityDetailPath(12));
    });

    test('everything else opens the adult notifications inbox', () {
      for (final data in [
        <String, dynamic>{},
        {'route': RouteNames.family},
        {'route': '/class/abc'},
        {'route': '/class/3/extra'},
        {'route': 42},
        {'type': 'achievement_unlocked'},
        {'dependent_user_id': 'x', 'route': RouteNames.homeDashboard},
      ]) {
        expect(deviceRouteForPush(data), RouteNames.notificationsInbox,
            reason: '$data');
      }
    });
  });
}
