import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/phone_model.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../widgets/phone_card.dart';
import 'phone_details_screen.dart';
import 'listing_settings_screen.dart';

class MyListingsScreen extends StatelessWidget {
  const MyListingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final userId = state.currentUser?.id;
    final listings = userId == null ? const <PhoneListing>[] : state.listings.where((listing) => listing.seller.id == userId).toList();
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 600 ? 3 : 2;
    return Scaffold(
      appBar: AppBar(title: const Text('إعلاناتي')),
      body: RefreshIndicator(
        onRefresh: state.loadListings,
        child: state.isLoadingListings && state.listings.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : state.listingsError != null && state.listings.isEmpty
                ? _error(context, state)
                : listings.isEmpty
                    ? _empty()
                    : GridView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(PhoneKSpacing.md),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: PhoneKSpacing.md, mainAxisSpacing: PhoneKSpacing.md, childAspectRatio: width >= 600 ? 0.72 : 0.62),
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

  Widget _error(BuildContext context, AppState state) => ListView(physics: const AlwaysScrollableScrollPhysics(), children: [const SizedBox(height: 140), const Icon(Icons.cloud_off, size: 48, color: AppColors.textSecondary), const SizedBox(height: PhoneKSpacing.md), const Center(child: Text('تعذر تحميل إعلاناتك')), TextButton.icon(onPressed: state.loadListings, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة'))]);

  Widget _empty() => ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [SizedBox(height: 160), Icon(Icons.inventory_2_outlined, size: 52, color: AppColors.textSecondary), SizedBox(height: 12), Center(child: Text('لا توجد لديك إعلانات نشطة حالياً')), SizedBox(height: 6), Center(child: Text('يمكنك نشر إعلان جديد من زر إضافة إعلان.', style: TextStyle(color: AppColors.textSecondary)))]);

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
