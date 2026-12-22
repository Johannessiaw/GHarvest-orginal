import 'package:flutter_test/flutter_test.dart';
import 'package:gharvest/services/offline_queue_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('location updates remain queued until explicitly removed', () async {
    SharedPreferences.setMockInitialValues({});
    final queue = OfflineQueueService.instance;

    await queue.enqueueLocationUpdate(
      payload: {'is_online': true, 'latitude': 6.6885, 'longitude': -1.6244},
    );
    final pending = await queue.getLocationUpdates();
    expect(pending, hasLength(1));
    expect(pending.first['latitude'], 6.6885);

    await queue.removeLocationUpdate(pending.first);
    expect(await queue.getLocationUpdates(), isEmpty);
  });
}
