import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PhoneKAuctionService {
  PhoneKAuctionService._();
  static final instance = PhoneKAuctionService._();
  SupabaseClient get db => Supabase.instance.client;

  Future<Map<String,dynamic>?> forListing(String id) async {
    final row = await db.from('auctions').select().eq('listing_id',id)
      .inFilter('status',['PENDING','ACTIVE','ENDED','RESERVED','SOLD','COMPLETED','NO_SALE'])
      .order('created_at',ascending:false).limit(1).maybeSingle();
    return row == null ? null : Map<String,dynamic>.from(row);
  }
  int price(Map<String,dynamic> a) {
    final start=(a['start_price'] as num).toInt();
    final count=(a['participants_count'] as num?)?.toInt()??0;
    final size=(a['step_size'] as num?)?.toInt()??20;
    final step=(a['step_amount'] as num?)?.toInt()??5000;
    return (start-(count~/size)*step).clamp(0,start).toInt();
  }
  Future<String> create(String listingId,int price,int hours) async =>
    (await db.rpc('auction_create',params:{'p_listing_id':listingId,'p_start_price':price,'p_duration_hours':hours})).toString();
  Future<void> participate(String id) async { await db.rpc('auction_participate',params:{'p_auction_id':id}); }
  Future<DateTime> reserve(String id) async => DateTime.parse((await db.rpc('auction_reserve',params:{'p_auction_id':id})).toString()).toLocal();
  Future<void> uploadDepositReceipt({required String auctionId,required String userId,required XFile file}) async {
    final lower=file.name.toLowerCase();
    final ext=lower.endsWith('.png')?'png':lower.endsWith('.webp')?'webp':'jpg';
    final path=userId+'/'+auctionId+'/'+DateTime.now().microsecondsSinceEpoch.toString()+'.'+ext;
    await db.storage.from('auction-deposits').uploadBinary(
      path,await file.readAsBytes(),
      fileOptions:FileOptions(contentType:ext=='png'?'image/png':ext=='webp'?'image/webp':'image/jpeg'),
    );
    await db.rpc('auction_submit_manual_deposit',params:{
      'p_auction_id':auctionId,'p_receipt_path':path,
      'p_idempotency_key':userId+'-'+auctionId+'-'+DateTime.now().microsecondsSinceEpoch.toString(),
      'p_terms_version':'phonek-auction-deposit-v1.1','p_terms_accepted':true,
    });
  }
}
