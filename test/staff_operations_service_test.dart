import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gharvest/services/staff_operations_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  final service = StaffOperationsService.instance;

  test(
    'staff lessons reach the community feed and are removed together',
    () async {
      final entry = StaffContentEntry(
        id: 'staff-test-lesson',
        type: 'community',
        title: 'Safe storage',
        description: 'Keep grain dry and well ventilated.',
        author: 'GHarvest Staff',
        createdAt: DateTime(2026, 11, 29),
        imageBytes: Uint8List.fromList([1, 2, 3]),
      );

      await service.publishContent(entry);

      final content = await service.loadContent(type: 'community');
      final posts = await service.loadCommunityPosts();
      expect(content.single.title, 'Safe storage');
      expect(
        posts.single.text,
        'Safe storage\nKeep grain dry and well ventilated.',
      );
      expect(posts.single.imageBytes, [1, 2, 3]);

      await service.deleteContent(entry.id);

      expect(await service.loadContent(type: 'community'), isEmpty);
      expect(await service.loadCommunityPosts(), isEmpty);
    },
  );

  test(
    'seller assistance drafts stay unpublished and can be removed',
    () async {
      final id = 'seller-draft-${DateTime.now().microsecondsSinceEpoch}';
      await service.saveSellerDraft(
        StaffContentEntry(
          id: id,
          type: 'sellerDraft',
          title: 'Fresh tomatoes',
          description: 'Seller asked for help creating a listing.',
          author: 'Local Seller',
          createdAt: DateTime.now(),
          imageBytes: Uint8List.fromList([4, 5, 6]),
        ),
      );

      final drafts = await service.loadSellerDrafts();
      expect(drafts.single.title, 'Fresh tomatoes');
      expect(drafts.single.imageBytes, [4, 5, 6]);
      expect(await service.loadContent(), isEmpty);
      expect(await service.loadCommunityPosts(), isEmpty);

      await service.deleteSellerDraft(id);

      expect(await service.loadSellerDrafts(), isEmpty);
    },
  );

  test('transport provider verification stays session-local', () {
    final id = 'transport-test-${DateTime.now().microsecondsSinceEpoch}';
    service.submitTransportRequest(
      StaffTransportRequest(
        id: id,
        driverName: 'Test Driver',
        phone: '+233 20 000 0000',
        vehicleType: 'aboboya',
        vehicleName: 'Farm truck',
        plateNumber: 'GT 0000-26',
        plateImageBytes: null,
        vehicleImageBytes: null,
        submittedAt: DateTime.now(),
      ),
    );

    service.verifyTransportRequest(id);

    expect(
      service.transportRequests
          .singleWhere((request) => request.id == id)
          .verified,
      isTrue,
    );
  });
}
