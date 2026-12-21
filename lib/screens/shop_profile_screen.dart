import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../data/app_state.dart';
import '../models/phone_model.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../widgets/phone_card.dart';
import '../features/merchant_badges/badge_model.dart';
import '../features/merchant_badges/badge_widgets.dart';
import 'phone_details_screen.dart';
import 'chat_screen.dart';

class ShopProfileScreen extends StatefulWidget {
  const ShopProfileScreen({super.key, required this.shopId, this.initialSeller});
  final String shopId;
  final SellerInfo? initialSeller;
  @override State<ShopProfileScreen> createState() => _ShopProfileScreenState();
}

class _ShopProfileScreenState extends State<ShopProfileScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _profile = {};

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final row = await Supabase.instance.client.from('public_seller_cards').select('*').eq('id', widget.shopId).maybeSingle();
      if (row == null) throw StateError('المتجر غير موجود');
      if (!mounted) return;
      setState(() { _profile = row; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(body: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)));
    if (_error != null) return Scaffold(appBar: AppBar(title: const Text('المتجر')), body: Center(child: Text('تعذر تحميل المتجر:\n$_error', textAlign: TextAlign.center)));
    final state = context.watch<AppState>();
    final listings = state.listings.where((p) => p.seller.id == widget.shopId && p.status == ListingStatus.active).toList();
    final seller = listings.isNotEmpty ? listings.first.seller : widget.initialSeller ?? _sellerFromProfile();
    final sales = seller?.completedSales ?? (_profile['completed_sales'] as num?)?.toInt() ?? 0;
    final rating = seller?.rating ?? (_profile['rating'] as num?)?.toDouble() ?? 0;
    final storedLevel = (_profile['merchant_badge_level'] as num?)?.toInt() ?? seller?.merchantBadgeLevel ?? 0;
    final level = storedLevel > 0 ? storedLevel : levelForSales(sales);
    final name = _profile['name']?.toString() ?? seller?.name ?? 'المتجر';
    final bio = _profile['bio']?.toString() ?? seller?.bio ?? '';
    final address = _profile['shop_address']?.toString() ?? '';
    final location = _profile['shop_location_url']?.toString() ?? '';
    final latitude = (_profile['shop_latitude'] as num?)?.toDouble();
    final longitude = (_profile['shop_longitude'] as num?)?.toDouble();
    final payments = (_profile['payment_methods'] as List?)?.whereType<String>().toList() ?? const <String>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          IconButton(
            tooltip: 'مشاركة رابط الصفحة',
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              final kind = _profile['is_shop'] == true ? 'store' : 'profile';
              Share.share('شوف صفحة $name على PhoneK\\nphonek://$kind/${widget.shopId}');
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(PhoneKSpacing.md), children: [
          Card(child: Padding(padding: const EdgeInsets.all(PhoneKSpacing.lg), child: Column(children: [
            Row(children: [
              CircleAvatar(radius: 30, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, child: Icon(Icons.storefront, color: Theme.of(context).colorScheme.primary, size: 30)),
              const SizedBox(width: PhoneKSpacing.md),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: PhoneKTypography.pageTitle), const SizedBox(height: PhoneKSpacing.xs), Row(children: [if (level > 0) MerchantBadgeChip(level: level, compact: true), const SizedBox(width: PhoneKSpacing.sm), Text(level > 0 ? badgeForLevel(level).nameAr : 'تاجر')])])),
            ]),
            if (bio.trim().isNotEmpty) ...[const SizedBox(height: PhoneKSpacing.md), Align(alignment: Alignment.centerRight, child: Text(bio, style: PhoneKTypography.body.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)))],
            const SizedBox(height: PhoneKSpacing.md),
            Row(children: [Expanded(child: _metric('التقييم', rating > 0 ? '${rating.toStringAsFixed(1)} ★' : '—')), Expanded(child: _metric('المبيعات', '$sales')), Expanded(child: _metric('الإعلانات', '${listings.length}'))]),
          ]))),
          const SizedBox(height: PhoneKSpacing.sm),
          Card(child: Padding(padding: const EdgeInsets.all(PhoneKSpacing.md), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('تفاصيل المتجر', style: PhoneKTypography.sectionTitle),
            const SizedBox(height: 8),
            _info(Icons.location_on_outlined, 'الموقع', address.isEmpty ? (seller?.city ?? 'غير محدد') : address),
            _info(Icons.schedule, 'ساعات العمل', _hours(_profile['shop_hours'])),
            if (payments.isNotEmpty) _info(Icons.payments_outlined, 'طرق الدفع', payments.join(' • ')),
            if (location.trim().isNotEmpty || (latitude != null && longitude != null))
              ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.map_outlined, color: Theme.of(context).colorScheme.primary), title: const Text('فتح موقع المتجر'), onTap: () => _open(location, latitude: latitude, longitude: longitude)),
          ]))),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: seller == null ? null : () => _call(context, seller.id), icon: const Icon(Icons.call), label: const Text('اتصال'))),
            const SizedBox(width: 7),
            Expanded(child: OutlinedButton.icon(onPressed: seller == null ? null : () => _whatsapp(context, seller.id), icon: const Icon(Icons.chat), label: const Text('واتساب'))),
            const SizedBox(width: 7),
            Expanded(child: OutlinedButton.icon(onPressed: seller == null ? null : () => _chat(context, seller, listings), icon: const Icon(Icons.forum), label: const Text('دردشة'))),
          ]),
          const SizedBox(height: PhoneKSpacing.lg),
          Text('إعلانات المتجر', style: PhoneKTypography.sectionTitle),
          const SizedBox(height: 10),
          if (listings.isEmpty) const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('لا توجد إعلانات نشطة حالياً'))),
          ...listings.map((p) => Padding(padding: const EdgeInsets.only(bottom: 10), child: SizedBox(height: 330, child: PhoneCard(listing: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PhoneDetailsScreen(listing: p))))))),
        ]),
      ),
    );
  }

  Widget _metric(String label, String value) => Column(children: [Text(value, style: PhoneKTypography.sectionTitle.copyWith(color: Theme.of(context).colorScheme.primary)), const SizedBox(height: 3), Text(label, style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))]);
  Widget _info(IconData icon, String title, String value) => ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon, color: Theme.of(context).colorScheme.primary), title: Text(title, style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)), subtitle: Text(value, style: PhoneKTypography.body.copyWith(fontWeight: FontWeight.w600)));
  String _hours(dynamic value) {
    if (value is Map) {
      final entries = value.entries.where((e) => '${e.value}'.trim().isNotEmpty).toList();
      if (entries.isEmpty) return 'غير محددة';
      final first = '${entries.first.value}';
      final same = entries.every((e) => '${e.value}' == first);
      return same ? 'من $first' : entries.map((e) => '${e.key}: ${e.value}').join(' • ');
    }
    if (value is List) return value.join(' • ');
    return value?.toString().trim().isNotEmpty == true ? value.toString() : 'غير محددة';
  }
  Future<void> _open(String value, {double? latitude, double? longitude}) async {
    final target = latitude != null && longitude != null
        ? Uri.parse('https://www.google.com/maps/search/?api=1&query=$latitude,$longitude')
        : _locationUri(value);
    if (await canLaunchUrl(target)) await launchUrl(target, mode: LaunchMode.externalApplication);
  }

  Uri _locationUri(String value) {
    final trimmed = value.trim();
    final parsed = Uri.tryParse(trimmed);
    return parsed != null && parsed.hasScheme
        ? parsed
        : Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(trimmed)}');
  }

  SellerInfo? _sellerFromProfile() {
    if (_profile.isEmpty) return null;
    return SellerInfo(
      id: _profile['id']?.toString() ?? widget.shopId,
      name: _profile['name']?.toString() ?? 'المتجر',
      phone: '',
      whatsapp: null,
      bio: _profile['bio']?.toString(),
      avatarUrl: _profile['avatar_url']?.toString(),
      isVerifiedStore: _profile['is_verified_store'] == true,
      isShop: _profile['is_shop'] == true,
      rating: (_profile['rating'] as num?)?.toDouble() ?? 0,
      completedSales: (_profile['completed_sales'] as num?)?.toInt() ?? 0,
      city: _profile['city']?.toString() ?? '',
      replySpeedLabel: _profile['reply_speed_label']?.toString() ?? 'يرد عادة خلال ساعات',
    );
  }

  void _showContactMessage(BuildContext context, String message) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _call(BuildContext context, String sellerId) async {
    try {
      final contact = await context.read<AppState>().getSellerContact(sellerId);
      final phone = contact['phone'] ?? '';
      if (phone.trim().isEmpty) {
        _showContactMessage(context, 'رقم الاتصال غير متوفر لهذا المتجر');
        return;
      }
      final uri = Uri(scheme: 'tel', path: phone.trim());
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _showContactMessage(context, 'تعذر فتح تطبيق الاتصال');
    } catch (e) {
      _showContactMessage(context, 'تعذر الحصول على رقم الاتصال: $e');
    }
  }

  Future<void> _whatsapp(BuildContext context, String sellerId) async {
    try {
      final contact = await context.read<AppState>().getSellerContact(sellerId);
      var digits = ((contact['whatsapp']?.trim().isNotEmpty == true ? contact['whatsapp']! : contact['phone'] ?? '')).replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.startsWith('0')) digits = '249' + digits.substring(1);
      if (digits.startsWith('9') && digits.length == 9) digits = '249' + digits;
      if (digits.isEmpty) {
        _showContactMessage(context, 'رقم واتساب غير متوفر لهذا المتجر');
        return;
      }
      final uri = Uri.parse('https://wa.me/' + digits);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _showContactMessage(context, 'تعذر فتح واتساب');
    } catch (e) {
      _showContactMessage(context, 'تعذر الحصول على رقم واتساب: $e');
    }
  }
  void _chat(BuildContext context, SellerInfo seller, List<PhoneListing> listings) {
    if (context.read<AppState>().currentUser == null) {
      _showContactMessage(context, 'سجّل الدخول لبدء الدردشة مع المتجر');
      return;
    }
    if (listings.isEmpty) {
      _showContactMessage(context, 'لا يوجد إعلان نشط لبدء الدردشة');
      return;
    }
    if (context.read<AppState>().currentUser?.id == seller.id) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(listing: listings.first)));
  }
}
