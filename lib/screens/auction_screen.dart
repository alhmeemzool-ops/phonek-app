import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../models/phone_model.dart';
import '../services/auction_service.dart';
import '../utils/formatters.dart';
import '../widgets/auction_money_tear_effect.dart';

class AuctionScreen extends StatefulWidget {
  const AuctionScreen({super.key,required this.listing});
  final PhoneListing listing;
  @override State<AuctionScreen> createState()=>_AuctionScreenState();
}
class _AuctionScreenState extends State<AuctionScreen> {
  final api=PhoneKAuctionService.instance;
  Map<String,dynamic>? auction;
  bool loading=true,busy=false;
  String? error;
  Timer? _refreshTimer;
  bool _showTear = false;
  @override void initState(){
    super.initState();
    load();
    _refreshTimer=Timer.periodic(const Duration(seconds:12),(_) async {
      if(!mounted||busy||loading)return;
      try{
        final latest=await api.forListing(widget.listing.id);
        if(mounted)setState(()=>auction=latest);
      }catch(_){}
    });
  }
  @override void dispose(){_refreshTimer?.cancel();super.dispose();}
  void _participateWithTear(String auctionId) {
    if (busy || _showTear) return;
    // Never show a success animation until the server accepts participation.
    // Refresh without replacing the screen with a loading scaffold, so the
    // effect starts immediately and remains visible during the data refresh.
    run(() async {
      await api.participate(auctionId);
      if (!mounted) return;
      setState(() => _showTear = true);
      try {
        final latest = await api.forListing(widget.listing.id);
        if (mounted) setState(() => auction = latest);
      } catch (_) {
        // Keep the last snapshot; the periodic refresh will retry.
      }
    }, refresh: false);
  }
  Future<void> load() async {
    setState(()=>loading=true);
    try{final x=await api.forListing(widget.listing.id);if(mounted)setState(()=>auction=x);}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> run(Future<void> Function() action, {bool refresh = true}) async {
    if(busy)return;setState(()=>busy=true);
    try{await action();if(refresh)await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر التنفيذ: '+e.toString())));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> uploadReceipt(String auctionId) async {
    final user=context.read<AppState>().currentUser;
    if(user==null)return;
    final accepted=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(
      title:const Text('شروط العربون'),
      content:const Text('العربون 5% من السعر النهائي. العربون غير مسترد في جميع الحالات بعد إرساله، بما فيها التراجع عن الشراء أو عدم إكماله. تأكد من بيانات التحويل قبل رفع الإيصال.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('أوافق وأتابع'))],
    ));
    if(accepted!=true)return;
    final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85);
    if(picked==null)return;
    await run(() async {
      await api.uploadDepositReceipt(auctionId:auctionId,userId:user.id,file:picked);
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم رفع إثبات العربون وإرساله للمراجعة')));
    });
  }
  Future<void> create() async {
    final price=TextEditingController(text:widget.listing.displayedPrice.toString());
    int hours=24;
    final ok=await showDialog<bool>(context:context,builder:(d)=>StatefulBuilder(builder:(d,ss)=>AlertDialog(
      title:const Text('إنشاء مزاد تنازلي'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'السعر الابتدائي بالجنيه السوداني')),
        const SizedBox(height:12),
        DropdownButtonFormField<int>(value:hours,decoration:const InputDecoration(labelText:'مدة المزاد'),
          items:const [DropdownMenuItem(value:1,child:Text('ساعة')),DropdownMenuItem(value:6,child:Text('6 ساعات')),DropdownMenuItem(value:12,child:Text('12 ساعة')),DropdownMenuItem(value:24,child:Text('يوم')),DropdownMenuItem(value:48,child:Text('يومان')),DropdownMenuItem(value:72,child:Text('3 أيام')),DropdownMenuItem(value:168,child:Text('7 أيام'))],
          onChanged:(v)=>ss(()=>hours=v??24)),
        const SizedBox(height:8),const Text('ينخفض السعر 5,000 ج.س بعد كل 20 مشاركة فريدة.',style:TextStyle(fontSize:12))
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('إرسال للمراجعة'))]
    )));
    if(ok!=true){price.dispose();return;}
    final amount=int.tryParse(price.text.trim())??0;
    if(amount<=0){price.dispose();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أدخل سعراً صحيحاً أكبر من صفر')));return;}
    await run(() async {await api.create(widget.listing.id,amount,hours);if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم إرسال المزاد للمراجعة')));});
    price.dispose();
  }
  @override Widget build(BuildContext context){
    final me=context.watch<AppState>().currentUser;
    final owner=me?.id==widget.listing.seller.id;
    final a=auction;
    if(loading)return Scaffold(appBar:AppBar(title:const Text('مزاد PhoneK')),body:const Center(child:CircularProgressIndicator()));
    if(error!=null)return Scaffold(appBar:AppBar(title:const Text('مزاد PhoneK')),body:Center(child:Text(error!)));
    if(a==null)return Scaffold(appBar:AppBar(title:const Text('مزاد PhoneK')),body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.trending_down,size:60),const SizedBox(height:12),const Text('لا يوجد مزاد لهذا الإعلان حالياً'),
      if(owner)FilledButton.icon(onPressed:busy?null:create,icon:const Icon(Icons.add),label:const Text('إنشاء مزاد'))
    ])));
    final status=a['status'].toString();
    final count=(a['participants_count'] as num?)?.toInt()??0;
    final start=(a['start_price'] as num).toInt();
    final nowPrice=api.price(a);
    final discount=start==0?0:((start-nowPrice)*100/start).round();
    final end=DateTime.tryParse(a['ends_at'].toString())?.toLocal();
    final active=status=='ACTIVE'&&end!=null&&end.isAfter(DateTime.now());
    final ended=['ENDED','RESERVED','SOLD','COMPLETED'].contains(status);
    return Scaffold(appBar:AppBar(title:const Text('مزاد PhoneK'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      body:Stack(children:[
        ListView(padding:const EdgeInsets.all(16),children:[
        Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
          Text(widget.listing.title,style:Theme.of(context).textTheme.titleLarge,textAlign:TextAlign.center),
          const SizedBox(height:18),const Text('السعر الحالي'),
          Text(AppFormatters.priceSDG(nowPrice),style:TextStyle(fontSize:32,fontWeight:FontWeight.w900,color:Theme.of(context).colorScheme.primary)),
          const SizedBox(height:12),
          Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
            Column(children:[const Text('السعر الأصلي'),Text(AppFormatters.priceSDG(start),style:const TextStyle(fontWeight:FontWeight.bold))]),
            Column(children:[const Text('إجمالي التخفيض'),Text(discount.toString()+'%',style:const TextStyle(fontWeight:FontWeight.bold))])
          ]),
          const SizedBox(height:14),ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:(discount/100).clamp(0.0,1.0),minHeight:12)),
          const SizedBox(height:8),Text(count.toString()+' مشارك • التخفيض 5,000 ج.س كل 20 مشاركة'),
          Chip(label:Text(status=='PENDING'?'بانتظار المراجعة':status=='ACTIVE'?'المزاد شغال':status=='ENDED'?'انتهى المزاد':status=='RESERVED'?'محجوز':status=='SOLD'?'تم البيع':status=='COMPLETED'?'اكتمل البيع':'غير متاح')),
          if(end!=null)Text('موعد الإغلاق: '+end.toString())
        ]))),
        if(status=='PENDING')const Card(child:ListTile(leading:Icon(Icons.hourglass_top),title:Text('المزاد قيد مراجعة الإدارة'))),
        if(active&&!owner)FilledButton.icon(onPressed:busy?null:()=>_participateWithTear(a['id'].toString()),icon:const Icon(Icons.bolt),label:const Text('شارك في تخفيض السعر')),
        if(ended&&!owner&&status!='SOLD'&&status!='COMPLETED')FilledButton.icon(onPressed:busy?null:()=>run(() async {final until=await api.reserve(a['id'].toString());if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تم الحجز حتى '+until.toString())));}),icon:const Icon(Icons.lock_clock),label:const Text('احجز الشراء بالسعر النهائي')),
        if(status=='RESERVED') ...[
          const Text('تم حجز الشراء. ارفع إثبات تحويل العربون خلال ساعة واحدة. العربون غير مسترد.'),
          if(a['reserved_by']==me?.id)FilledButton.icon(onPressed:busy?null:()=>uploadReceipt(a['id'].toString()),icon:const Icon(Icons.upload_file),label:const Text('رفع إثبات العربون 5%')),
        ],
        if(status=='SOLD'||status=='COMPLETED')const Text('تم تأكيد البيع.'),
        const SizedBox(height:12),const Text('المشاركة مرة واحدة لكل حساب في المزاد الواحد. السعر لا يرتفع ولا توجد عروض شراء. أول مشترٍ يكمل الحجز والعربون بعد الإغلاق تكون له الأولوية.',style:TextStyle(height:1.5)),
        if(busy)const Center(child:CircularProgressIndicator())
      ]),
      if(_showTear) Positioned.fill(child: AuctionMoneyTearEffect(
        onFinished: () { if (mounted && _showTear) setState(() => _showTear = false); },
      )),
      ]));
  }
}