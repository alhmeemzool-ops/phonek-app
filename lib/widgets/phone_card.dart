import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../models/phone_model.dart';
import '../theme/design_tokens.dart';
import '../utils/formatters.dart';
import '../features/merchant_badges/badge_widgets.dart';
import '../features/merchant_badges/badge_model.dart';

String _optimizedListingImageUrl(String url, {int width = 700, int quality = 72}) {
  if (url.isEmpty || !url.contains('/storage/v1/object/public/')) return url;
  return '${url.replaceFirst('/storage/v1/object/public/', '/storage/v1/render/image/public/')}?width=$width&quality=$quality&resize=contain';
}

class PhoneCard extends StatelessWidget {
  final PhoneListing listing;
  final VoidCallback onTap;
  final bool isFavorite;
  final VoidCallback? onFavoriteToggle;

  const PhoneCard({
    super.key,
    required this.listing,
    required this.onTap,
    this.isFavorite = false,
    this.onFavoriteToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final dataSaver = context.watch<AppState>().dataSaverEnabled;
    final imageWidth = dataSaver ? 320 : 700;
    final imageQuality = dataSaver ? 50 : 72;
    final hasDiscount = listing.hasActiveOffer ||
        (listing.oldPrice != null && listing.oldPrice! > listing.price);
    final storedMerchantLevel = listing.seller.merchantBadgeLevel;
    final merchantLevel = listing.seller.isShop
        ? (storedMerchantLevel > 0
            ? storedMerchantLevel.clamp(1, merchantBadges.length).toInt()
            : levelForSales(listing.seller.completedSales))
        : 0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: colors.surfaceContainerHighest,
                    child: listing.imageUrls.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: _optimizedListingImageUrl(
                              listing.imageUrls.first,
                              width: imageWidth,
                              quality: imageQuality,
                            ),
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            memCacheWidth: 320,
                            memCacheHeight: 320,
                            maxWidthDiskCache: 320,
                            maxHeightDiskCache: 320,
                            fadeInDuration: const Duration(milliseconds: 140),
                            placeholder: (_, __) => const _ImagePlaceholder(),
                            errorWidget: (_, __, ___) => const _ImagePlaceholder(),
                          )
                        : const _ImagePlaceholder(),
                  ),
                  Positioned(
                    bottom: PhoneKSpacing.sm,
                    right: PhoneKSpacing.sm,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: (isDark ? PhoneKColors.darkNavy : PhoneKColors.navy).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(PhoneKRadius.sm),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        child: Text(
                          'PhoneK',
                          style: TextStyle(
                            color: isDark ? PhoneKColors.darkBackground : Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (listing.subscriptionActive)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _Badge(
                        text: 'معرض مميز',
                        color: isDark ? PhoneKColors.darkGold : PhoneKColors.gold,
                        textColor: isDark ? PhoneKColors.darkBackground : PhoneKColors.textPrimary,
                      ),
                    ),
                  if (listing.hasActiveOffer)
                    Positioned(
                      top: listing.subscriptionActive ? 38 : 8,
                      right: 8,
                      child: _Badge(
                        text: 'عرض -${listing.offerDiscountPercent}%',
                        color: isDark ? PhoneKColors.darkSuccess : PhoneKColors.success,
                        textColor: isDark ? PhoneKColors.darkBackground : Colors.white,
                      ),
                    ),
                  if (listing.isFeatured)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: _Badge(
                        text: 'مميز',
                        color: isDark ? PhoneKColors.darkTrustBlue : PhoneKColors.trustBlue,
                        textColor: isDark ? PhoneKColors.darkBackground : Colors.white,
                      ),
                    ),
                  if (listing.status == ListingStatus.sold)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: _Badge(
                        text: 'تم البيع',
                        color: isDark ? PhoneKColors.darkDanger : PhoneKColors.danger,
                        textColor: isDark ? PhoneKColors.darkBackground : Colors.white,
                      ),
                    ),
                  if (listing.condition == DeviceCondition.cracked)
                    Positioned(
                      top: 38,
                      left: 8,
                      child: _Badge(
                        text: 'به عيوب',
                        color: isDark ? PhoneKColors.darkWarning : PhoneKColors.warning,
                        textColor: isDark ? PhoneKColors.darkBackground : Colors.white,
                      ),
                    ),
                  if (onFavoriteToggle != null)
                    Positioned(
                      top: 2,
                      left: 2,
                      child: IconButton(
                        tooltip: isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
                        onPressed: onFavoriteToggle,
                        constraints: const BoxConstraints.tightFor(
                          width: PhoneKControlSize.minimumTapTarget,
                          height: PhoneKControlSize.minimumTapTarget,
                        ),
                        icon: Icon(
                          isFavorite ? Icons.favorite : Icons.favorite_border,
                          color: isFavorite ? (isDark ? PhoneKColors.darkDanger : PhoneKColors.danger) : (isDark ? PhoneKColors.darkTextPrimary : Colors.white),
                          shadows: isDark ? const [] : const [Shadow(color: Colors.black54, blurRadius: 5)],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(PhoneKSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PhoneKTypography.cardTitle.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  if (merchantLevel > 0) ...[
                    const SizedBox(height: PhoneKSpacing.xs),
                    Row(
                      children: [
                        MerchantBadgeChip(level: merchantLevel, compact: true),
                        const SizedBox(width: PhoneKSpacing.sm),
                        Flexible(
                          child: Text(
                            badgeForLevel(merchantLevel).nameAr,
                            overflow: TextOverflow.ellipsis,
                            style: PhoneKTypography.helper.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: PhoneKSpacing.xs),
                  Text(
                    listing.isIphone && listing.batteryHealthPercent != null
                        ? '${listing.storage} • بطارية ${listing.batteryHealthPercent}%'
                        : listing.storage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PhoneKTypography.helper.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: PhoneKSpacing.xs),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined,
                          size: 14, color: colors.onSurfaceVariant),
                      const SizedBox(width: PhoneKSpacing.xs),
                      Expanded(
                        child: Text(
                          listing.city,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PhoneKTypography.helper.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: PhoneKSpacing.sm),
                  if (listing.priceOnCall)
                    Text(
                      'اتصل للسعر',
                      style: PhoneKTypography.cardTitle.copyWith(
                        color: colors.primary,
                      ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppFormatters.priceSDG(listing.displayedPrice),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PhoneKTypography.cardTitle.copyWith(
                              color: colors.primary,
                            ),
                          ),
                        ),
                        if (hasDiscount) ...[
                          const SizedBox(width: PhoneKSpacing.sm),
                          Flexible(
                            child: Text(
                              AppFormatters.priceSDG(listing.struckPrice!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: PhoneKTypography.helper.copyWith(
                                color: colors.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.phone_android_rounded,
                size: 44, color: colors.onSurfaceVariant),
            const SizedBox(height: PhoneKSpacing.sm),
            Text(
              'صورة الهاتف',
              style: PhoneKTypography.helper.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;

  const _Badge({
    required this.text,
    required this.color,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(PhoneKRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          text,
          style: TextStyle(
            color: textColor,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
