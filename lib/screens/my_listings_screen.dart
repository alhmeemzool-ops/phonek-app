import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/phone_model.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../widgets/phone_card.dart';
import 'phone_details_screen.dart';
import 'listing_settings_screen.dart';
import '../widgets/phonek_components.dart';

class MyListingsScreen extends StatelessWidget {
  const MyListingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final userId = state.currentUser?.id;
    final listings = userId == null ? const <PhoneListing>[] : state.listings.where((listing) => listing.seller.id == userId).toList();
    final width = MediaQuery.sizeOf(context).width;
    final columns = PhoneKBreakpoints.listingColumns(width);
    return Scaffold(
      appBar: AppBar(title: const Text('إعلاناتي')),
      body: RefreshIndicator(
        onRefresh: state.loadListings,
        child: state.isLoadingListings && state.listings.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : state.listingsError != null && state.listings.isEmpty
                ? _error(context, state)
                : listings.isEmpty
                    ? _empty(context)
                    : GridView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(PhoneKSpacing.md),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: PhoneKSpacing.md, mainAxisSpacing: PhoneKSpacing.md, childAspectRatio: width >= PhoneKBreakpoints.tablet ? PhoneKGridMetrics.myListingsWideAspectRatio : PhoneKGridMetrics.myListingsMobileAspectRatio),
                        itemCount: listings.length,
                        itemBuilder: (context, index) {
                          final listing = listings[index];
                          return Column(children: [
                            Expanded(child: PhoneCard(listing: listing, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PhoneDetailsScreen(listing: listing))))),
                            Row(children: [Expanded(child: OutlinedButton.icon(onPressed: () => _edit(context, listing), icon: const Icon(Icons.edit_outlined, size: 16), label: const Text('تعديل', style: TextStyle(fontSize: 11)))), const SizedBox(width: PhoneKSpacing.xs), Expanded(child: OutlinedButton.icon(onPressed: () => _delete(context, listing), icon: const Icon(Icons.delete_outline, size: 16), label: const Text('حذف', style: TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis)))]),
                          ]);
                        },
                      ),
      ),
    );
  }

  Widget _error(BuildContext context, AppState state) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          PhoneKEmptyState(
            icon: Icons.cloud_off,
            title: 'تعذر تحميل إعلاناتك',
            message: 'تحقق من الاتصال وحاول مرة أخرى.',
            actionLabel: 'إعادة المحاولة',
            onAction: () => state.loadListings(),
          ),
        ],
      );

  Widget _empty(BuildContext context) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 140),
          PhoneKEmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'لا توجد لديك إعلانات نشطة حالياً',
            message: 'يمكنك نشر إعلان جديد من زر إضافة إعلان.',
          ),
        ],
      );

  Future<void> _edit(BuildContext context, PhoneListing listing) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ListingSettingsScreen(listing: listing)),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ تعديلات الإعلان وسيُراجع قبل النشر')),
      );
    }
  }

  Future<void> _delete(BuildContext context, PhoneListing listing) async {
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(title: const Text('حذف الإعلان؟'), content: const Text('سيختفي الإعلان من السوق، ويمكن للإدارة الاحتفاظ بسجله للمراجعة.'), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف'))]));
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<AppState>().deleteListing(listing.id);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حذف الإعلان من السوق.')));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف الإعلان: $error')));
    }
  }
}
