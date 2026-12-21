import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminAuctionsScreen extends StatefulWidget {
  const AdminAuctionsScreen({super.key});
  @override State<AdminAuctionsScreen> createState()=>_AdminAuctionsScreenState();
}
class _AdminAuctionsScreenState extends State<AdminAuctionsScreen>{
  bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
  Future<void> load()async{
    setState(()=>loading=true);
    try{final data=await Supabase.instance.client.from('auctions').select().order('created_at',ascending:false).limit(150);if(mounted)setState(()=>rows=data.map((e)=>Map<String,dynamic>.from(e)).toList());}
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }
  @override void initState(){super.initState();load();}
  Future<void> review(Map<String,dynamic> a,bool approve)async{
    String? reason;
    if(!approve){final c=TextEditingController();reason=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:const Text('رفض المزاد'),content:TextField(controller:c,maxLines:3,decoration:const InputDecoration(labelText:'سبب الرفض')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,c.text.trim()),child:const Text('رفض'))]));if(reason==null)return;}
    setState(()=>busy=true);
    try{await Supabase.instance.client.rpc('auction_admin_review',params:{'p_auction_id':a['id'],'p_approve':approve,'p_reason':reason});await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('فشل القرار: '+e.toString())));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> deposit(Map<String,dynamic> a,bool approve)async{
    final deposits=await Supabase.instance.client.from('auction_deposits').select().eq('auction_id',a['id']).inFilter('status',['PENDING','PENDING_VERIFICATION']).order('created_at');
    if(deposits.isEmpty){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('لا يوجد عربون ينتظر المراجعة')));return;}
    final d=Map<String,dynamic>.from(deposits.first);
    final path=d['receipt_path']?.toString()??'';
    final signed=path.isEmpty?'':await Supabase.instance.client.storage.from('auction-deposits').createSignedUrl(path,3600);
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:Text(approve?'تأكيد العربون':'رفض العربون'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('قيمة العربون: '+d['amount'].toString()+' ج.س\nرفض إثبات العربون يؤدي إلى مصادرة العربون وفق الشروط المعتمدة.'),
        if(signed.isNotEmpty) ...[const SizedBox(height:12),Image.network(signed,height:220,fit:BoxFit.contain,errorBuilder:(_,__,___)=>const Text('تعذر عرض الإيصال'))],
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأكيد القرار'))]
    ));
    if(ok!=true)return;
    try{await Supabase.instance.client.rpc('auction_admin_confirm_deposit',params:{'p_deposit_id':d['id'],'p_confirm':approve,'p_reason':approve?null:'إثبات غير مقبول'});await load();}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('إدارة المزادات'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(12),children:[
    if(rows.isEmpty)const Padding(padding:EdgeInsets.all(30),child:Text('لا توجد مزادات',textAlign:TextAlign.center)),
    ...rows.map((a){final status=a['status'].toString();return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('إعلان: '+a['listing_id'].toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
      Text('السعر الابتدائي: '+a['start_price'].toString()+' ج.س • المشاركات: '+a['participants_count'].toString()),
      Text('الحالة: '+status),
      if(status=='PENDING')Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(a,false),child:const Text('رفض'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(a,true),child:const Text('اعتماد')))]),
      if(status=='RESERVED')Row(children:[Expanded(child:OutlinedButton(onPressed:()=>deposit(a,false),child:const Text('رفض إثبات العربون'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:()=>deposit(a,true),child:const Text('تأكيد العربون')))]),
    ])));})
  ])));
}
