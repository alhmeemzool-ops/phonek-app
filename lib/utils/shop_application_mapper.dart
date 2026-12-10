/// Normalizes the two shop-application sources used by the admin review screen.
///
/// New submissions live in shop_applications (verification_status + KYC media),
/// while older submissions may still live in shop_verification_requests.
Map<String, dynamic> mapShopApplicationRow(Map<String, dynamic> row) {
  final mapped = Map<String, dynamic>.from(row);
  mapped['status'] = row['verification_status'] ?? row['status'] ?? 'pending';
  mapped['identity_image_path'] =
      row['identity_photo_path'] ?? row['identity_image_path'];
  mapped['identity_video_path'] =
      row['liveness_video_path'] ?? row['identity_video_path'];
  mapped['_source'] = 'shop_applications';
  return mapped;
}

Map<String, dynamic> mapLegacyShopVerificationRow(Map<String, dynamic> row) {
  final mapped = Map<String, dynamic>.from(row);
  mapped['status'] = row['status'] ?? 'pending';
  mapped['_source'] = 'shop_verification_requests';
  return mapped;
}
