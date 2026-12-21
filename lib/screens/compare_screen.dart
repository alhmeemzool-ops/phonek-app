import 'package:flutter/material.dart';
import '../models/phone_model.dart';
import '../theme/app_theme.dart';

class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key, required this.first, required this.candidates});
  final PhoneListing first;
  final List<PhoneListing> candidates;
  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  PhoneListing? second;
  String query = '';

  @override
  Widget build(BuildContext context) {
    if (second == null) {
      final list = widget.candidates.where((x) =>
        x.id != widget.first.id &&
        ('${x.title} ${x.brand}'.toLowerCase().contains(query.toLowerCase()))
      ).toList();
      return Scaffold(
        appBar: AppBar(title: const Text('اختر هاتفاً للمقارنة')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث باسم الهاتف أو الماركة'),
              onChanged: (v) => setState(() => query = v),
            ),
          ),
          Expanded(child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final item = list[i];
              return ListTile(
                leading: const Icon(Icons.phone_android),
                title: Text(item.title),
                subtitle: Text(item.priceOnCall ? 'اتصل للسعر' : '${item.price} ج.س'),
                onTap: () => setState(() => second = item),
              );
            },
          )),
        ]),
      );
    }

    final a = widget.first;
    final b = second!;
    final rows = <(String, String, String)>[
      ('السعر', a.priceOnCall ? 'اتصل للسعر' : '${a.price} ج.س', b.priceOnCall ? 'اتصل للسعر' : '${b.price} ج.س'),
      ('التخزين', a.storage, b.storage),
      ('الرام', a.ram, b.ram),
      ('صحة البطارية', a.isIphone ? (a.batteryHealthPercent == null ? 'غير محدد' : '${a.batteryHealthPercent}%') : 'لا ينطبق', b.isIphone ? (b.batteryHealthPercent == null ? 'غير محدد' : '${b.batteryHealthPercent}%') : 'لا ينطبق'),
      ('حالة الجهاز', a.condition.labelAr, b.condition.labelAr),
      ('الضمان', _warranty(a.warranty), _warranty(b.warranty)),
      ('قابل للتفاوض', a.priceIsNegotiable ? 'نعم' : 'لا', b.priceIsNegotiable ? 'نعم' : 'لا'),
      ('يقبل المقايضة', a.acceptsSwap ? 'نعم' : 'لا', b.acceptsSwap ? 'نعم' : 'لا'),
      ('الكرتونة', a.hasBox ? 'متوفرة' : 'غير متوفرة', b.hasBox ? 'متوفرة' : 'غير متوفرة'),
      ('الشاحن الأصلي', a.hasCharger ? 'متوفر' : 'غير متوفر', b.hasCharger ? 'متوفر' : 'غير متوفر'),
      ('الفاتورة', a.hasInvoice ? 'متوفرة' : 'غير متوفرة', b.hasInvoice ? 'متوفرة' : 'غير متوفرة'),
      ('السماعة', a.hasEarphones ? 'متوفرة' : 'غير متوفرة', b.hasEarphones ? 'متوفرة' : 'غير متوفرة'),
      ('المدينة', a.city, b.city),
      ('البائع', a.seller.name, b.seller.name),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('مقارنة الهاتفين'),
        actions: [IconButton(tooltip: 'تغيير الهاتف الثاني', icon: const Icon(Icons.swap_horiz), onPressed: () => setState(() => second = null))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _phoneHeader(a)),
            const SizedBox(width: 8),
            Expanded(child: _phoneHeader(b)),
          ]),
          const SizedBox(height: 14),
          ...rows.map((row) => _comparisonRow(row.$1, row.$2, row.$3)),
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: Text('المقارنة هنا مبنية على بيانات الإعلان المدخلة من البائع، وليست مواصفات فنية موثقة من الشركة المصنّعة.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }

  String _warranty(WarrantyType value) => switch (value) {
    WarrantyType.none => 'بدون ضمان',
    WarrantyType.storeWarranty => 'ضمان متجر',
    WarrantyType.agentWarranty => 'ضمان وكيل رسمي',
  };

  Widget _phoneHeader(PhoneListing item) => Card(
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(children: [
        SizedBox(
          height: 104,
          width: double.infinity,
          child: item.imageUrls.isEmpty
            ? const Icon(Icons.phone_android, size: 48, color: AppColors.gold)
            : Image.network(item.imageUrls.first, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(Icons.phone_android, size: 48)),
        ),
        const SizedBox(height: 6),
        Text(item.brand, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.gold)),
        Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
      ]),
    ),
  );

  Widget _comparisonRow(String label, String left, String right) => Card(
    margin: const EdgeInsets.only(bottom: 6),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Column(children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
        const SizedBox(height: 7),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(left, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
          Container(width: 1, height: 20, color: AppColors.textSecondary.withValues(alpha: .25)),
          Expanded(child: Text(right, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
        ]),
      ]),
    ),
  );
}
