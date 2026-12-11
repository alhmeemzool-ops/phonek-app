import 'package:flutter_test/flutter_test.dart';
import 'package:phonek_app/utils/shop_application_mapper.dart';

void main() {
  test('maps shop_applications verification and media fields', () {
    final mapped = mapShopApplicationRow({
      'id': '1',
      'verification_status': 'approved',
      'identity_photo_path': 'user/identity.jpg',
      'liveness_video_path': 'user/liveness.mp4',
      'reviewed_by': 'admin',
    });

    expect(mapped['status'], 'approved');
    expect(mapped['identity_image_path'], 'user/identity.jpg');
    expect(mapped['identity_video_path'], 'user/liveness.mp4');
    expect(mapped['_source'], 'shop_applications');
  });

  test('keeps legacy shop verification fields', () {
    final mapped = mapLegacyShopVerificationRow({
      'id': '2',
      'status': 'rejected',
      'identity_image_path': 'user/identity.jpg',
      'identity_video_path': 'user/liveness.mp4',
    });

    expect(mapped['status'], 'rejected');
    expect(mapped['identity_image_path'], 'user/identity.jpg');
    expect(mapped['_source'], 'shop_verification_requests');
  });
}
