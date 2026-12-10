import 'package:flutter_test/flutter_test.dart';
import 'package:phonek_app/models/phone_model.dart';

PhoneListing _listing(Map<String, dynamic> overrides) => PhoneListing.fromJson({
      'id': 'listing-1',
      'title': 'Test phone',
      'brand': 'Samsung',
      'price': 100000,
      'seller': {'id': 'seller-1', 'name': 'Seller'},
      ...overrides,
    });

void main() {
  group('ListingStatus values', () {
    test('uses the database snake_case value for pending review', () {
      expect(ListingStatus.pendingReview.value, 'pending_review');
    });

    test('exposes a distinct rejected value', () {
      expect(ListingStatus.rejected.value, 'rejected');
    });

    test('all persisted values are unique', () {
      final values = ListingStatus.values.map((status) => status.value).toList();
      expect(values.toSet().length, values.length);
    });
  });

  group('PhoneListing.fromJson status parsing', () {
    test('parses rejected listings', () {
      expect(_listing({'status': 'rejected'}).status, ListingStatus.rejected);
    });

    test('still parses the legacy camelCase pending value', () {
      expect(_listing({'status': 'pendingReview'}).status, ListingStatus.pendingReview);
    });

    test('parses the current snake_case pending value', () {
      expect(_listing({'status': 'pending_review'}).status, ListingStatus.pendingReview);
    });
  });
}
