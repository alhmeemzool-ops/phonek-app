import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../utils/friendly_error.dart';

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
    try {
      final rows = await Supabase.instance.client
          .from('shop_subscriptions')
          .select('*')
          .inFilter('status', ['pending', 'active'])
          .order('requested_at', ascending: false);
      if (mounted) {
        setState(() => subscriptions = List<Map<String, dynamic>>.from(rows));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e, fallback: 'تعذر تحميل طلبات الاشتراك.'))),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _review(Map<String, dynamic> row, bool approve) async {
    final active = row['status'] == 'active';
    final now = DateTime.now().toUtc();
    final data = active
        ? {'status': 'ended', 'reviewed_by': Supabase.instance.client.auth.currentUser!.id}
        : {
            'status': approve ? 'active' : 'rejected',
            'starts_at': approve ? now.toIso8601String() : null,
            'ends_at': approve ? now.add(const Duration(days: 30)).toIso8601String() : null,
            'reviewed_by': Supabase.instance.client.auth.currentUser!.id,
          };
    try {
      await Supabase.instance.client.from('shop_subscriptions').update(data).eq('id', row['id']);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _proof(String path) async {
    final url = await Supabase.instance.client.storage.from('subscription-proofs').createSignedUrl(path, 3600);
    final uri = Uri.tryParse(url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات اشتراك المعارض'), actions: [
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
          : RefreshIndicator(
              onRefresh: _load,
              child: subscriptions.isEmpty
                  ? const ListView(children: [Padding(padding: EdgeInsets.all(32), child: Text('لا توجد طلبات اشتراك حالياً', textAlign: TextAlign.center))])
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: subscriptions.length,
                      itemBuilder: (context, index) {
                        final row = subscriptions[index];
                        final active = row['status'] == 'active';
                        return Card(
                          child: ListTile(
                            title: Text('متجر ${row['shop_id']}'),
                            subtitle: Text('الحالة: ${row['status']}'),
                            trailing: Wrap(spacing: 0, children: [
                              if (row['payment_proof_path']?.toString().isNotEmpty == true)
                                IconButton(
                                  tooltip: 'عرض إثبات الدفع',
                                  onPressed: () => _proof(row['payment_proof_path'].toString()),
                                  icon: const Icon(Icons.receipt_long, color: AppColors.gold),
                                ),
                              if (!active) ...[
                                IconButton(onPressed: () => _review(row, false), icon: const Icon(Icons.close)),
                                IconButton(onPressed: () => _review(row, true), icon: const Icon(Icons.check, color: AppColors.success)),
                              ] else
                                IconButton(onPressed: () => _review(row, false), icon: const Icon(Icons.stop_circle_outlined, color: AppColors.danger)),
                            ]),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
