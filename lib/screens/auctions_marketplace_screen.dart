import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../models/phone_model.dart';
import '../services/auction_service.dart';
import '../utils/formatters.dart';
import 'auction_screen.dart';

class AuctionsMarketplaceScreen extends StatefulWidget {
  const AuctionsMarketplaceScreen({super.key});

  @override
  State<AuctionsMarketplaceScreen> createState() => _AuctionsMarketplaceScreenState();
}

class _AuctionsMarketplaceScreenState extends State<AuctionsMarketplaceScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> auctions = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final rows = await PhoneKAuctionService.instance.db
          .from('auctions')
          .select()
          .inFilter('status', ['ACTIVE', 'ENDED', 'RESERVED'])
          .order('created_at', ascending: false)
          .limit(100);
      if (mounted) setState(() {
        auctions = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listings = context.watch<AppState>().listings;
    final byId = <String, PhoneListing>{for (final item in listings) item.id: item};
    final visible = auctions.where((a) => byId.containsKey(a['listing_id']?.toString())).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('المزادات التنازلية'),
        actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh), tooltip: 'تحديث')],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('تعذر تحميل المزادات'),
                    const SizedBox(height: 8),
                    Text(error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
                  ]),
                ))
              : visible.isEmpty
                  ? const Center(child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.trending_down, size: 56),
                        SizedBox(height: 12),
                        Text('ما في مزادات متاحة حالياً', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 5),
                        Text('لما يتم اعتماد مزاد، حتلقاه ظاهر هنا.', textAlign: TextAlign.center),
                      ]),
                    ))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final auction = visible[index];
                          final listing = byId[auction['listing_id'].toString()]!;
                          final start = (auction['start_price'] as num).toInt();
                          final current = PhoneKAuctionService.instance.price(auction);
                          final count = (auction['participants_count'] as num?)?.toInt() ?? 0;
                          final status = auction['status'].toString();
                          return Card(
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              leading: CircleAvatar(
                                radius: 25,
                                backgroundImage: listing.imageUrls.isNotEmpty ? NetworkImage(listing.imageUrls.first) : null,
                                child: listing.imageUrls.isEmpty ? const Icon(Icons.phone_android) : null,
                              ),
                              title: Text(listing.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('السعر الحالي: ${AppFormatters.priceSDG(current)}'),
                                  Text('السعر الابتدائي: ${AppFormatters.priceSDG(start)} • المشاركات: $count'),
                                  const SizedBox(height: 5),
                                  Text(status == 'ACTIVE' ? 'المزاد شغال' : status == 'ENDED' ? 'انتهى المزاد' : 'محجوز'),
                                ]),
                              ),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AuctionScreen(listing: listing))),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
