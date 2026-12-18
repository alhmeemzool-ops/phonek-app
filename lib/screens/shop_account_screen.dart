import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/app_state.dart';
import '../features/merchant_badges/merchant_badges_screen.dart';
import '../features/merchant_store/merchant_catalog_screen.dart';
import '../features/merchant_store/visitor_preview_button.dart';
import '../models/phone_model.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import 'shop_application_screen.dart';
import 'shop_profile_screen.dart';
import 'merchant_stats_screen.dart';
import 'shop_offers_screen.dart';
import 'shop_subscription_screen.dart';

class ShopAccountScreen extends StatefulWidget {
  const ShopAccountScreen({super.key});

  @override
  State<ShopAccountScreen> createState() => _ShopAccountScreenState();
}

class _ShopAccountScreenState extends State<ShopAccountScreen> {
  bool _loadingShop = true;
  bool _isShop = false;
  String? _shopName;
  String? _error;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadShopStatus();
  }

  Future<void> _loadShopStatus() async {
    final generation = ++_loadGeneration;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loadingShop = false;
          _isShop = false;
          _shopName = null;
          _error = 'يجب تسجيل الدخول لفتح متجري.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loadingShop = true;
        _error = null;
      });
    }
    try {
      // Use the same profile source as AppState. The old
      // public_shop_profiles view can fail under RLS even when the account
      // profile itself is available, which incorrectly leaves "متجري" on
      // the error screen.
      final row = await Supabase.instance.client
          .from('public_seller_cards')
          .select('id, name, is_shop')
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 12));
      if (!mounted || generation != _loadGeneration) return;
      if (Supabase.instance.client.auth.currentUser?.id != userId) return;
      setState(() {
        _isShop = row?['is_shop'] == true;
        _shopName = row?['name']?.toString();
        _loadingShop = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadingShop = false;
        _error = error is TimeoutException
            ? 'انتهت مهلة الاتصال بالخادم. اسحب لإعادة المحاولة.'
            : 'تعذر التحقق من حالة المتجر. اسحب لإعادة المحاولة.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingShop) {
      return Scaffold(
        appBar: AppBar(title: const Text('متجري')),
        body: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('متجري')),
        body: RefreshIndicator(
          onRefresh: _loadShopStatus,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 180),
              Center(child: Text(_error!, textAlign: TextAlign.center)),
            ],
          ),
        ),
      );
    }
    return _isShop ? _buildMerchantDashboard(context) : _buildApplicationPrompt(context);
  }

  Widget _buildMerchantDashboard(BuildContext context) {
    final state = context.watch<AppState>();
    final userId = state.currentUser?.id ?? Supabase.instance.client.auth.currentUser?.id;
    final myListings = userId == null
        ? <dynamic>[]
        : state.listings.where((listing) => listing.seller.id == userId).toList();
    final totalViews = myListings.fold<int>(
      0,
      (sum, item) => sum + (int.tryParse('${item.viewCount}') ?? 0),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('متجري'),
        actions: [
          MerchantVisitorPreviewButton(
            onPressed: userId == null
                ? () {}
                : () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ShopProfileScreen(shopId: userId)),
                    ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadShopStatus();
          await state.loadListings();
        },
        child: ListView(
          padding: const EdgeInsets.all(PhoneKSpacing.lg),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(PhoneKSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 28,
                          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                          child: Icon(Icons.storefront, color: Theme.of(context).colorScheme.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _shopName ?? state.shopName ?? 'متجري',
                                style: PhoneKTypography.pageTitle,
                              ),
                              Text('متجر مفعّل', style: PhoneKTypography.helper.copyWith(color: PhoneKColors.success, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                        Icon(Icons.storefront_outlined, color: Theme.of(context).colorScheme.primary),
                      ],
                    ),
                    const SizedBox(height: PhoneKSpacing.lg),
                    Row(
                      children: [
                        Expanded(child: _metric(context, 'كتلوجي', '${myListings.length}')),
                        Expanded(child: _metric(context, 'مشاهدات', '$totalViews')),
                        Expanded(
                          child: _metric(
                            context,
                            'إعلانات نشطة',
                            '${myListings.where((item) => item.status == ListingStatus.active).length}',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: PhoneKSpacing.md),
            Text('أدوات المتجر', style: PhoneKTypography.sectionTitle),
            const SizedBox(height: PhoneKSpacing.sm),
            _tool(
              context,
              Icons.inventory_2_outlined,
              'كتلوجي وإعلاناتي',
              'تعديل أو تجميد أو حذف إعلاناتك',
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MerchantCatalogScreen()),
              ),
            ),
            _tool(
              context,
              Icons.workspace_premium_outlined,
              'شارات المتجر',
              'المستوى والتقدم وشروط كل شارة',
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MerchantBadgesScreen()),
              ),
            ),
            _tool(context,Icons.insights_outlined,'إحصائيات المتجر','مشاهدات ومفضلة وتواصل',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const MerchantStatsScreen()))),
            _tool(context,Icons.local_offer_outlined,'عروض المعرض','إنشاء وإدارة العروض',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ShopOffersScreen()))),
            _tool(context,Icons.card_membership_outlined,'اشتراك المعرض','طلب الاشتراك وإثبات الدفع',()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ShopSubscriptionScreen()))),
            _tool(
              context,
              Icons.storefront_outlined,
              'صفحة المتجر العامة',
              'المعلومات والموقع والكتلوج',
              () {
                if (userId != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ShopProfileScreen(shopId: userId)),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApplicationPrompt(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حساب التاجر')),
      body: ListView(
        padding: const EdgeInsets.all(PhoneKSpacing.xl),
        children: [
          Icon(Icons.storefront, size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          const Text(
            'أنشئ صفحة متجرك',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'قدّم طلب المتجر ثم أكمل بيانات المتجر والتحقق والمراجعة.',
            textAlign: TextAlign.center,
            style: PhoneKTypography.body.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ShopApplicationScreen()),
            ),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('ابدأ التقديم للمتجر'),
          ),
        ],
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value) => Column(
        children: [
          Text(value, style: PhoneKTypography.sectionTitle.copyWith(color: Theme.of(context).colorScheme.primary)),
          const SizedBox(height: 3),
          Text(label, style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      );

  Widget _tool(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) => Card(
        child: ListTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.secondary),
          title: Text(title, style: PhoneKTypography.body.copyWith(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle, style: PhoneKTypography.body.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          trailing: const Icon(Icons.chevron_left),
          onTap: onTap,
        ),
      );
}
