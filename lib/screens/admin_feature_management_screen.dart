import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../utils/friendly_error.dart';

/// إدارة اشتراكات المتاجر فقط. لا يحتوي على أي إدارة للإكسسوارات أو الصيانة.
class AdminFeatureManagementScreen extends StatefulWidget {
  const AdminFeatureManagementScreen({super.key, this.section});
  final String? section;

  @override
  State<AdminFeatureManagementScreen> createState() => _AdminFeatureManagementScreenState();
}

class _AdminFeatureManagementScreenState extends State<AdminFeatureManagementScreen> {
  List<Map<String, dynamic>> subscriptions = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => loading = true);
    try {
      final rows = await Supabase.instance.client
          .from('shop_subscriptions')
          .select('*')
          .inFilter('status', ['pending', 'active'])
          .order('requested_at', ascending: false);
      if (mounted) {
        setState(() => subscriptions = List<Map<String, dynamic>>.from(rows));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error, fallback: 'تعذر تحميل اشتراكات المتاجر.'))),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _review(Map<String, dynamic> item, {required bool approve}) async {
    final active = item['status'] == 'active';
    final now = DateTime.now().toUtc();
    final data = active
        ? <String, dynamic>{
            'status': 'ended',
            'reviewed_by': Supabase.instance.client.auth.currentUser!.id,
          }
        : <String, dynamic>{
            'status': approve ? 'active' : 'rejected',
            'starts_at': approve ? now.toIso8601String() : null,
            'ends_at': approve ? now.add(const Duration(days: 30)).toIso8601String() : null,
            'reviewed_by': Supabase.instance.client.auth.currentUser!.id,
          };
    try {
      await Supabase.instance.client.from('shop_subscriptions').update(data).eq('id', item['id']);
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error, fallback: 'تعذر تحديث الاشتراك.'))),
        );
      }
    }
  }

  Future<void> _openProof(String path) async {
    try {
      final url = await Supabase.instance.client.storage
          .from('subscription-proofs').createSignedUrl(path, 3600);
      final uri = Uri.tryParse(url);
      if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح إثبات الدفع: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اشتراكات المتاجر')),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : subscriptions.isEmpty
              ? const Center(child: Text('ما في طلبات اشتراك حالياً'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: subscriptions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final item = subscriptions[index];
                      final status = item['status']?.toString() ?? '—';
                      final actions = <Widget>[];
                      final proof = item['payment_proof_path']?.toString();
                      if (proof != null && proof.isNotEmpty) {
                        actions.add(IconButton(
                          tooltip: 'إثبات الدفع',
                          onPressed: () => _openProof(proof),
                          icon: const Icon(Icons.receipt_long, color: AppColors.gold),
                        ));
                      }
                      if (status == 'pending') {
                        actions.add(IconButton(
                          tooltip: 'رفض',
                          onPressed: () => _review(item, approve: false),
                          icon: const Icon(Icons.close, color: AppColors.danger),
                        ));
                        actions.add(IconButton(
                          tooltip: 'اعتماد',
                          onPressed: () => _review(item, approve: true),
                          icon: const Icon(Icons.check, color: AppColors.success),
                        ));
                      } else if (status == 'active') {
                        actions.add(IconButton(
                          tooltip: 'إنهاء الاشتراك',
                          onPressed: () => _review(item, approve: false),
                          icon: const Icon(Icons.stop_circle_outlined, color: AppColors.danger),
                        ));
                      }
                      return Card(
                        child: ListTile(
                          title: Text('متجر ${item['shop_id'] ?? '—'}'),
                          subtitle: Text('الحالة: $status'),
                          trailing: Wrap(spacing: 0, children: actions),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
