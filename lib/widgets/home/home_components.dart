// Reusable, data-backed home screen presentation widgets.
import 'package:flutter/material.dart';
import '../../models/phone_model.dart';
import '../../theme/design_tokens.dart';
import '../../utils/formatters.dart';

class PhoneKHomeHeader extends StatelessWidget {
  const PhoneKHomeHeader({
    super.key,
    required this.controller,
    required this.query,
    required this.onMenu,
    required this.onChanged,
    required this.onClear,
  });
  final TextEditingController controller;
  final String query;
  final VoidCallback onMenu;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
    decoration: const BoxDecoration(
      color: PhoneKColors.primary,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
    ),
    child: Column(children: [
      Row(children: [
        IconButton(tooltip: 'القائمة', onPressed: onMenu,
          icon: const Icon(Icons.menu_rounded, color: PhoneKColors.surface)),
        const Spacer(),
        RichText(text: const TextSpan(
          style: TextStyle(color: PhoneKColors.surface, fontSize: 25,
            fontWeight: FontWeight.w900, letterSpacing: -0.6),
          children: [
            TextSpan(text: 'Phone'),
            TextSpan(text: 'K', style: TextStyle(color: PhoneKColors.yellow)),
          ],
        )),
        const Spacer(),
        IconButton(tooltip: 'الإشعارات غير متاحة حالياً', onPressed: null,
          icon: const Icon(Icons.notifications_none_rounded, color: PhoneKColors.surface)),
      ]),
      const SizedBox(height: PhoneKSpacing.sm),
      TextField(
        controller: controller,
        textDirection: TextDirection.rtl,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: 'ابحث عن هاتف...',
          filled: true,
          fillColor: PhoneKColors.surface,
          suffixIcon: query.isNotEmpty ? IconButton(
            tooltip: 'مسح البحث', onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ) : const Icon(Icons.search_rounded, color: PhoneKColors.primary),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: PhoneKSpacing.lg, vertical: PhoneKSpacing.md),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: PhoneKColors.yellow, width: 1.5)),
        ),
      ),
    ]),
  );
}

class PhoneKHomeHeroBanner extends StatefulWidget {
  const PhoneKHomeHeroBanner({super.key, required this.onShopNow});
  final VoidCallback onShopNow;
  @override
  State<PhoneKHomeHeroBanner> createState() => _PhoneKHomeHeroBannerState();
}

class _PhoneKHomeHeroBannerState extends State<PhoneKHomeHeroBanner> {
  final PageController _controller = PageController();
  int _page = 0;
  static const _slides = [
    ('أحدث الهواتف', 'بأفضل الأسعار'),
    ('اختار هاتفك', 'خيارات متنوعة في مكان واحد'),
    ('عروض مميزة', 'اكتشف أحدث الإعلانات'),
  ];
  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Container(
    height: 174 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
    margin: const EdgeInsets.fromLTRB(12, 14, 12, 8),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: PhoneKColors.bannerNavy,
      borderRadius: BorderRadius.circular(PhoneKRadius.lg)),
    child: Stack(children: [
      PageView.builder(
        controller: _controller,
        itemCount: _slides.length,
        onPageChanged: (value) => setState(() => _page = value),
        itemBuilder: (context, index) {
          final slide = _slides[index];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(slide.$1, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: PhoneKColors.surface, fontSize: 19,
                      fontWeight: FontWeight.w900)),
                  const SizedBox(height: 5),
                  Text(slide.$2, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: PhoneKColors.surface.withValues(alpha: 0.7), fontSize: 13)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: widget.onShopNow,
                    style: FilledButton.styleFrom(
                      backgroundColor: PhoneKColors.yellow,
                      foregroundColor: PhoneKColors.textPrimary,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 8)),
                    child: const Text('تسوق الآن',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              )),
              const SizedBox(width: 8),
              const SizedBox(width: 112, child: Icon(Icons.phone_iphone_rounded,
                size: 92, color: PhoneKColors.surface)),
            ]),
          );
        },
      ),
      Positioned(bottom: 8, left: 0, right: 0, child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_slides.length, (index) => AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: _page == index ? 9 : 7,
          height: _page == index ? 9 : 7,
          decoration: BoxDecoration(
            color: _page == index ? PhoneKColors.yellow : PhoneKColors.surface.withValues(alpha: 0.7),
            shape: BoxShape.circle),
        )),
      )),
    ]),
  );
}

class PhoneKHomeCategory extends StatelessWidget {
  const PhoneKHomeCategory({
    super.key, required this.label, required this.icon,
    required this.color, required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PhoneKRadius.lg),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 58, height: 58,
            decoration: BoxDecoration(color: color,
              borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: PhoneKColors.surface, size: 27),
          ),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1,
            style: const TextStyle(color: PhoneKColors.textPrimary,
              fontSize: 11, fontWeight: FontWeight.w700))),
        ]),
      ),
    ),
  );
}

class PhoneKHomeListingCard extends StatelessWidget {
  const PhoneKHomeListingCard({
    super.key, required this.listing, required this.onTap,
    required this.isFavorite, required this.onFavoriteToggle,
  });
  final PhoneListing listing;
  final VoidCallback onTap;
  final bool isFavorite;
  final VoidCallback onFavoriteToggle;

  @override
  Widget build(BuildContext context) {
    final imageUrl = listing.imageUrls.isNotEmpty ? listing.imageUrls.first : null;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 132 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
          child: Row(children: [
          SizedBox(width: 116, child: Stack(fit: StackFit.expand, children: [
            ColoredBox(
              color: PhoneKColors.surfaceMuted,
              child: imageUrl == null
                ? const Icon(Icons.phone_android_rounded, size: 48,
                    color: PhoneKColors.textSecondary)
                : Image.network(imageUrl, fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.phone_android_rounded, size: 48,
                      color: PhoneKColors.textSecondary)),
            ),
            Positioned(top: 7, right: 7, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: PhoneKColors.accessories,
                borderRadius: BorderRadius.circular(20)),
              child: const Text('جديد', style: TextStyle(color: PhoneKColors.surface,
                fontSize: 10, fontWeight: FontWeight.w800)),
            )),
            Positioned(top: 0, left: 0, child: IconButton(
              tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
              onPressed: onFavoriteToggle,
              icon: Icon(isFavorite ? Icons.favorite : Icons.favorite_border,
                color: isFavorite ? PhoneKColors.danger : PhoneKColors.textSecondary,
                size: 20),
            )),
          ])),
          Expanded(child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(listing.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: PhoneKColors.textPrimary,
                    fontSize: 14, fontWeight: FontWeight.w800)),
                Text(listing.city, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: PhoneKColors.textSecondary, fontSize: 11)),
                Text(listing.priceOnCall ? 'اتصل للسعر'
                  : AppFormatters.priceSDG(listing.displayedPrice),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: PhoneKColors.price,
                    fontSize: 15, fontWeight: FontWeight.w900)),
              ],
            ),
          )),
        ])),
      ),
    );
  }
}

// Run Flutter analyze and widget tests for this revision.
