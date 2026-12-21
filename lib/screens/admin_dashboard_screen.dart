import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/update_policy_service.dart';
import 'admin_feature_management_screen.dart';
import '../theme/app_theme.dart';
import 'admin_operations_monitor_screen.dart';
import 'admin_shop_applications_screen.dart';
import 'admin_stores_screen.dart';
import 'admin_reports_screen.dart';
import 'admin_auctions_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _loading = true;
  bool _authorized = false;
  String? _error;
  int _totalListings = 0;
  int _totalViews = 0;
  int _featured = 0;
  int _pending = 0;
  int _pendingShopApplications = 0;
  List<Map<String, dynamic>> _pendingListings = const [];
  List<Map<String, dynamic>> _allListings = const [];
  final TextEditingController _updateCommandController = TextEditingController();
  String? _updateMode;
  bool _updateCommandBusy = false;

  @override
  void initState() { super.initState(); _load(); _loadUpdateMode(); }

  @override
  void dispose() {
    _updateCommandController.dispose();
    super.dispose();
  }

  Future<void> _loadUpdateMode() async {
    final mode = await PhoneKUpdatePolicyService.currentMode();
    if (mounted) setState(() => _updateMode = mode);
  }

  Future<void> _runUpdateCommand(String command) async {
    if (_updateCommandBusy) return;
    setState(() => _updateCommandBusy = true);
    try {
      final message = await PhoneKUpdatePolicyService.executeCommand(command);
      _updateCommandController.clear();
      await _loadUpdateMode();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تغيير سياسة التحديثات: $error')));
      }
    } finally {
      if (mounted) setState(() => _updateCommandBusy = false);
    }
  }

  Widget _updatePolicyCard() {
    final modeLabel = _updateMode == 'private'
        ? 'خاص — جهاز المالك فقط'
        : _updateMode == 'public'
            ? 'عام — جميع المستخدمين'
            : 'جارٍ قراءة السياسة…';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.system_update_alt, color: AppColors.gold),
            SizedBox(width: 8),
            Expanded(child: Text('التحكم في نشر التحديثات', style: TextStyle(fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 8),
          Text('الوضع الحالي: $modeLabel'),
          const SizedBox(height: 8),
          const Text('اكتب كلمة واحدة ثم اضغط إرسال: خاص أو عام.'),
          const SizedBox(height: 8),
          TextField(
            controller: _updateCommandController,
            textDirection: TextDirection.rtl,
            textInputAction: TextInputAction.send,
            decoration: InputDecoration(
              hintText: 'خاص / عام',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'تنفيذ الأمر',
                onPressed: _updateCommandBusy || _updateCommandController.text.trim().isEmpty
                    ? null
                    : () => _runUpdateCommand(_updateCommandController.text),
                icon: _updateCommandBusy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
              ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: _runUpdateCommand,
          ),
        ]),
      ),
    );
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) throw const AuthException('يجب تسجيل الدخول أولاً');
      final adminResult = await client.rpc('is_admin');
      if (adminResult != true) {
        if (mounted) setState(() { _authorized = false; _loading = false; });
        return;
      }
      // Keep this projection aligned with the live listings schema. A missing
      // column here used to make the screen fall through to the misleading
      // unauthorized state.
      final rows = await client.from('listings').select('id, title, brand, price, city, image_urls, seller_id, status, created_at, view_count, is_featured, description, condition, storage, ram, warranty');
      final sellerIds = (rows as List).map((r) => r['seller_id']?.toString()).whereType<String>().toSet().toList();
      final sellerNames = <String, String>{};
      if (sellerIds.isNotEmpty) {
        final profiles = await client.from('profiles').select('id,name,phone').inFilter('id', sellerIds);
        for (final profile in (profiles as List).whereType<Map<String, dynamic>>()) {
          sellerNames[profile['id'].toString()] = (profile['name']?.toString().trim().isNotEmpty == true ? profile['name'].toString() : profile['phone']?.toString()) ?? 'مستخدم';
        }
      }
      final enrichedRows = (rows as List).whereType<Map<String, dynamic>>().map((r) => <String, dynamic>{...r, 'seller_name': sellerNames[r['seller_id']?.toString()] ?? 'مستخدم'}).toList();
      var views = 0; var featured = 0; final pending = <Map<String, dynamic>>[];
      for (final raw in enrichedRows) {
        views += (raw['view_count'] as num?)?.toInt() ?? 0;
        if (raw['is_featured'] == true) featured++;
        final status = raw['status'] as String?;
        if (status == 'pendingReview' || status == 'pending_review') pending.add(raw);
      }
      var shopPending = 0;
      try {
        final apps = await client.from('shop_applications').select('id').eq('verification_status', 'pending');
        shopPending += (apps as List).length;
      } catch (_) {}
      try {
        final legacy = await client.from('shop_verification_requests').select('id').eq('status', 'pending');
        shopPending += (legacy as List).length;
      } catch (_) {}
      if (!mounted) return;
      setState(() { _authorized = true; _totalListings = rows.length; _totalViews = views; _featured = featured; _pending = pending.length; _pendingListings = pending; _allListings = enrichedRows; _pendingShopApplications = shopPending; _loading = false; });
    } on PostgrestException catch (error) { if (!mounted) return; setState(() { _error = 'تعذر تحميل لوحة الإدارة: ${error.message}'; _loading = false; }); }
    catch (error) { if (!mounted) return; setState(() { _error = error.toString(); _loading = false; }); }
  }

  Future<void> _moderate(Map<String, dynamic> listing, {required bool approve}) async {
    final id = listing['id'] as String?; if (id == null) return;
    final client = Supabase.instance.client; final user = client.auth.currentUser; if (user == null) return;
    String? reason;
    if (!approve) {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('رفض الإعلان'),
          content: TextField(controller: controller, maxLines: 3, decoration: const InputDecoration(hintText: 'سبب الرفض (اختياري)')),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('رفض'))],
        ),
      );
      if (!mounted || reason == null) return;
    }
    try {
      final updateData = <String, dynamic>{
        'status': approve ? 'active' : 'rejected',
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        'reviewed_by': user.id,
      };
      if (!approve) updateData['rejection_reason'] = reason?.isEmpty == true ? null : reason;
      await client.from('listings').update(updateData).eq('id', id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(approve ? 'تم اعتماد الإعلان.' : 'تم رفض الإعلان.')));
      await _load();
    } on PostgrestException catch (error) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تنفيذ العملية: ${error.message}'))); }
  }

  Future<void> _editListing(Map<String, dynamic> listing) async {
    final title = TextEditingController(text: listing['title']?.toString() ?? '');
    final price = TextEditingController(text: listing['price']?.toString() ?? '0');
    final city = TextEditingController(text: listing['city']?.toString() ?? '');
    final description = TextEditingController(text: listing['description']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تعديل الإعلان'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'العنوان')),
          TextField(controller: price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر')),
          TextField(controller: city, decoration: const InputDecoration(labelText: 'المدينة')),
          TextField(controller: description, maxLines: 4, decoration: const InputDecoration(labelText: 'الوصف')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ'))],
      ),
    );
    if (saved != true) return;
    try {
      await Supabase.instance.client.from('listings').update({'title': title.text.trim(), 'price': int.tryParse(price.text.trim()) ?? 0, 'city': city.text.trim(), 'description': description.text.trim()}).eq('id', listing['id']);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الإعلان.')));
      await _load();
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تعديل الإعلان: ${e.message}')));
    }
  }

  void _openPendingListings() {
    if (_pendingListings.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لا توجد إعلانات منتظرة للمراجعة حالياً.')));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            const Text('الإعلانات المنتظرة للمراجعة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ..._pendingListings.map(_pendingCard),
          ],
        ),
      ),
    );
  }

  void _openListingDetails(Map<String, dynamic> listing) {
    final images = (listing['image_urls'] as List?)?.whereType<String>().toList() ?? const [];
    final title = listing['title'] as String? ?? 'إعلان بدون عنوان';
    final brand = listing['brand'] as String? ?? '';
    final city = listing['city'] as String? ?? '';
    final description = listing['description'] as String? ?? '';
    final condition = listing['condition'] as String? ?? '';
    final storage = listing['storage']?.toString() ?? '';
    final ram = listing['ram']?.toString() ?? '';
    final warranty = listing['warranty']?.toString() ?? '';
    final price = (listing['price'] as num?)?.toInt() ?? 0;
    final publisher = listing['seller_name']?.toString() ?? 'مستخدم';
    final publishedAt = _adminTime(listing['created_at']);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        maxChildSize: 0.96,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              const Expanded(child: Text('تفاصيل الإعلان', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold))),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ]),
            if (images.isNotEmpty) ...[
              SizedBox(height: 230, child: PageView.builder(itemCount: images.length, itemBuilder: (_, i) => Padding(padding: const EdgeInsets.only(right: 8), child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(images[i], fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image, size: 50))))))),
              const SizedBox(height: 14),
            ],
            Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (brand.isNotEmpty) _detailRow('العلامة', brand),
            _detailRow('السعر', '$price ج.س'),
            if (city.isNotEmpty) _detailRow('المدينة', city),
            _detailRow('الناشر', publisher),
            _detailRow('وقت النشر', publishedAt),
            if (condition.isNotEmpty) _detailRow('الحالة', condition),
            if (storage.isNotEmpty) _detailRow('التخزين', storage),
            if (ram.isNotEmpty) _detailRow('الرام', ram),
            if (warranty.isNotEmpty) _detailRow('الضمان', warranty),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('الوصف', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 5),
              Text(description),
            ],
            const SizedBox(height: 18),
            const Text('بعد مراجعة التفاصيل والصور يمكنك اتخاذ القرار:', style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: () => _moderate(listing, approve: false), icon: const Icon(Icons.close), label: const Text('رفض'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton.icon(onPressed: () => _moderate(listing, approve: true), icon: const Icon(Icons.check), label: const Text('اعتماد'))),
            ]),
          ],
        ),
      ),
    );
  }

  String _adminTime(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (d == null) return 'غير معروف';
    return '${d.year}/${d.month.toString().padLeft(2,'0')}/${d.day.toString().padLeft(2,'0')} ${d.hour.toString().padLeft(2,'0')}:${d.minute.toString().padLeft(2,'0')}';
  }

  Widget _detailRow(String label, String value) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 90, child: Text(label, style: const TextStyle(color: AppColors.textSecondary))), Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600)))]));

  Widget _pendingCard(Map<String, dynamic> listing) {
    final images = (listing['image_urls'] as List?)?.whereType<String>().toList() ?? const [];
    final title = listing['title'] as String? ?? 'إعلان بدون عنوان';
    final brand = listing['brand'] as String? ?? '';
    final city = listing['city'] as String? ?? '';
    final price = (listing['price'] as num?)?.toInt() ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openListingDetails(listing),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: images.isEmpty
                    ? Container(width: 64, height: 64, color: AppColors.surface, child: const Icon(Icons.phone_android))
                    : Image.network(images.first, width: 64, height: 64, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 64, height: 64, color: AppColors.surface, child: const Icon(Icons.broken_image))),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                if (brand.isNotEmpty) Text(brand, style: const TextStyle(color: AppColors.textSecondary)),
                Text('$price ج.س${city.isEmpty ? '' : ' • $city'}', style: const TextStyle(color: AppColors.gold)),
                Text('الناشر: ${listing['seller_name'] ?? 'مستخدم'}', style: const TextStyle(fontSize: 12)),
                Text('وقت النشر: ${_adminTime(listing['created_at'])}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ])),
              const Icon(Icons.chevron_left, color: AppColors.gold),
            ]),
            const SizedBox(height: 6),
            const Text('اضغط على الإعلان لعرض التفاصيل والصور قبل القرار', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: () => _openListingDetails(listing), icon: const Icon(Icons.visibility_outlined), label: const Text('التفاصيل'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(onPressed: () => _moderate(listing, approve: false), icon: const Icon(Icons.close), label: const Text('رفض'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton.icon(onPressed: () => _moderate(listing, approve: true), icon: const Icon(Icons.check), label: const Text('اعتماد'))),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _managedCard(Map<String, dynamic> listing) {
    final status = listing['status']?.toString() ?? '—';
    return Card(child: ListTile(
      leading: const Icon(Icons.phone_android, color: AppColors.gold),
      title: Text(listing['title']?.toString() ?? 'إعلان بدون عنوان'),
      subtitle: Text('${listing['city'] ?? 'بدون مدينة'} • ${listing['price'] ?? 0} ج.س\nالحالة: $status'),
      isThreeLine: true,
      onTap: () => _openListingDetails(listing),
      trailing: IconButton(onPressed: () => _editListing(listing), icon: const Icon(Icons.edit_outlined), tooltip: 'تعديل الإعلان'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة تحكم الأدمن')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : !_authorized
              ? _message(Icons.lock_outline, 'ليس لديك صلاحية للوصول إلى لوحة الإدارة.')
              : _error != null
                  ? _errorView()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          Row(children: [
                            Expanded(child: _statCard('الإعلانات', '$_totalListings', Icons.list_alt)),
                            const SizedBox(width: 10),
                            Expanded(child: _statCard('المشاهدات', '$_totalViews', Icons.remove_red_eye)),
                            const SizedBox(width: 10),
                            Expanded(child: _statCard('المميزة', '$_featured', Icons.star)),
                          ]),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(child: _statCard('إعلانات تنتظر', '$_pending', Icons.pending_actions)),
                            const SizedBox(width: 10),
                            Expanded(child: _statCard('طلبات متاجر', '$_pendingShopApplications', Icons.store_mall_directory_outlined)),
                          ]),
                          Card(child: ListTile(leading: const Icon(Icons.card_membership_outlined,color:AppColors.gold),title: const Text('طلبات اشتراك المعارض'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const AdminFeatureManagementScreen(section:'subscriptions'))))),
                          Card(child: ListTile(leading: const Icon(Icons.inventory_2_outlined,color:AppColors.gold),title: const Text('إكسسوارات بانتظار المراجعة'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const AdminFeatureManagementScreen(section:'accessories'))))),
                          Card(child: ListTile(leading: const Icon(Icons.build_outlined,color:AppColors.gold),title: const Text('محلات الصيانة'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const AdminFeatureManagementScreen(section:'repairs'))))),
                          const SizedBox(height: 16),
                          Card(child: ListTile(
                            leading: const Icon(Icons.trending_down, color: AppColors.gold),
                            title: const Text('إدارة المزادات التنازلية', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: const Text('اعتماد المزادات ومراجعة إثباتات العربون.'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAuctionsScreen())),
                          )),
                          const SizedBox(height: 10),
                          Card(child: ListTile(
                            leading: const Icon(Icons.monitor_heart_outlined, color: AppColors.gold),
                            title: const Text('المراقبة التشغيلية', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: const Text('تسجيلات الدخول • الإعلانات الجديدة • المراسلات الجارية'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminOperationsMonitorScreen())),
                          )),
                          const SizedBox(height: 10),
                          Card(child: ListTile(
                            leading: const Icon(Icons.storefront, color: AppColors.gold),
                            title: const Text('طلبات فتح المتاجر', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('$_pendingShopApplications طلب بانتظار مراجعة التوثيق والتفاصيل.'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminShopApplicationsScreen())),
                          )),
                          const SizedBox(height: 10),
                          Card(child: ListTile(
                            leading: const Icon(Icons.workspace_premium_outlined, color: AppColors.gold),
                            title: const Text('إدارة المتاجر والشارات', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: const Text('كل المتاجر المفعّلة، تقييماتها، إعلاناتها، ومستويات الشارات.'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminStoresScreen())),
                          )),
                          const SizedBox(height: 10),
                          Card(child: ListTile(
                            leading: const Icon(Icons.pending_actions, color: AppColors.gold),
                            title: const Text('الإعلانات المنتظرة للمراجعة', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('$_pending إعلان يحتاج إلى مراجعة واعتماد.'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: _openPendingListings,
                          )),
                          const SizedBox(height: 12),
                          if (_pendingListings.isNotEmpty) ..._pendingListings.map(_pendingCard),
                          const SizedBox(height: 16),
                          const Text('كل الإعلانات — صلاحية تعديل الأدمن', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          ..._allListings.map(_managedCard),
                          const SizedBox(height: 16),
                          Card(child: ListTile(
                            leading: const Icon(Icons.flag_outlined, color: AppColors.danger),
                            title: const Text('البلاغات', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: const Text('مراجعة البلاغات واتخاذ الإجراء المناسب.'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminReportsScreen())),
                          )),
                        ],
                      ),
                    ),
    );
  }

  Widget _message(IconData icon, String text) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 52, color: AppColors.textSecondary), const SizedBox(height: 12), Text(text, textAlign: TextAlign.center)])));
  Widget _errorView() => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.cloud_off, size: 52, color: AppColors.textSecondary), const SizedBox(height: 12), Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة'))])));
  Widget _statusCard(IconData icon, String title, String subtitle) => Card(child: ListTile(leading: Icon(icon, color: AppColors.gold), title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(subtitle, style: const TextStyle(color: AppColors.textSecondary))));
  Widget _statCard(String label, String value, IconData icon) => Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Column(children: [Icon(icon, color: AppColors.gold), const SizedBox(height: 6), Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)), Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11))])));
}
