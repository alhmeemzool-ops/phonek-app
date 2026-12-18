import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../data/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../utils/formatters.dart';
import '../services/admin_store_provisioner.dart';
import '../services/update_service.dart';
import '../main.dart';
import 'login_screen.dart';
import 'my_listings_screen.dart';
import 'shop_account_screen.dart';
import 'admin_dashboard_screen.dart';
import 'terms_privacy_screen.dart';
import 'notification_settings_screen.dart';
import 'invite_friend_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    if (!appState.isLoggedIn) return Scaffold(appBar: AppBar(title: const Text('حسابي')), body: Center(child: ElevatedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())), child: const Text('تسجيل الدخول'))));
    final merchant = appState.isShopOwner || appState.isAdmin;
    return Scaffold(appBar: AppBar(title: const Text('حسابي')), body: ListView(children: [
      const SizedBox(height: PhoneKSpacing.lg),
      CircleAvatar(radius: 36, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, child: Text(AppFormatters.firstChar(appState.userName), style: const TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 24))),
      const SizedBox(height: PhoneKSpacing.sm), Center(child: Text(appState.userName ?? '', style: PhoneKTypography.sectionTitle)),
      if (appState.userEmail != null) ...[const SizedBox(height: PhoneKSpacing.xs), Center(child: Text(appState.userEmail!, style: const TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)))],
      const SizedBox(height: PhoneKSpacing.xl),
      SwitchListTile(
        title: const Text('الوضع الليلي'),
        subtitle: Text(appState.isDarkMode ? 'الخلفية السوداء' : 'الخلفية البيضاء'),
        value: appState.isDarkMode,
        onChanged: appState.setDarkMode,
        secondary: Icon(appState.isDarkMode ? Icons.dark_mode : Icons.light_mode, color: AppColors.gold),
      ),
      if (!merchant) _tile(context, Icons.list_alt, 'إعلاناتي', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyListingsScreen()))),
      _tile(context, Icons.storefront, 'متجري', () {
        // لا نعتمد على isShopOwner هنا؛ يتم تحميلها بشكل غير متزامن وقد تكون
        // ما زالت تخص الحساب السابق بعد تبديل الحساب. شاشة متجري تتحقق من
        // الحساب الحالي مباشرة وتعرض لوحة المتجر أو طلب فتح متجر.
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ShopAccountScreen()),
        );
        if (appState.isAdmin) {
          AdminStoreProvisioner.ensure().then((_) {
            if (context.mounted) appState.loadListings();
          }).catchError((error) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('تعذر تجهيز متجر الأدمن: $error')),
              );
            }
          });
        }
      }),
      if (merchant) ...[
      ],
      if (appState.isAdmin) _tile(context, Icons.admin_panel_settings, 'لوحة الإدارة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminDashboardScreen()))),
      _tile(context, Icons.bookmark, 'عمليات البحث المحفوظة', () => _showComingSoon(context, 'عمليات البحث المحفوظة')),
      _tile(context, Icons.system_update_outlined, 'التحقق من التحديثات', () => _checkForUpdates(context)),
      _tile(context, Icons.person_add_alt_1, 'ادعُ صديقاً', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InviteFriendScreen()))),
      SwitchListTile(title: const Text('توفير البيانات'), value: appState.dataSaverEnabled, onChanged: appState.setDataSaverEnabled, secondary: const Icon(Icons.data_saver_on, color: AppColors.gold)),
      _tile(context, Icons.notifications, 'إعدادات الإشعارات', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()))),
      _tile(context, Icons.help_outline, 'الأسئلة الشائعة', () => _showComingSoon(context, 'الأسئلة الشائعة')),
      _tile(context, Icons.description_outlined, 'الشروط والأحكام وسياسة الخصوصية', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsPrivacyScreen()))),
      const Divider(height: PhoneKSpacing.xxl),
      _tile(context, Icons.logout, 'تسجيل الخروج', () => appState.logout(), color: AppColors.textSecondary),
      const SizedBox(height: 12),
      FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (_, snapshot) => Center(
          child: Text(
            'الإصدار ${snapshot.data?.version ?? '—'}${snapshot.data?.buildNumber == null ? '' : '+${snapshot.data!.buildNumber}'}',
            style: PhoneKTypography.helper.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ),
      const SizedBox(height: 16),
    ]));
  }
  Widget _tile(BuildContext context, IconData icon, String title, VoidCallback onTap, {Color? color}) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.lg),
        minLeadingWidth: PhoneKSpacing.xl,
        leading: Icon(icon, color: color ?? Theme.of(context).colorScheme.secondary),
        title: Text(
          title,
          style: PhoneKTypography.body.copyWith(
            color: color ?? Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: Icon(Icons.chevron_left, color: Theme.of(context).colorScheme.onSurfaceVariant),
        onTap: onTap,
      );
  Future<void> _checkForUpdates(BuildContext context) async {
    final result = await PhoneKUpdateService.check();
    if (!context.mounted) return;
    switch (result.status) {
      case PhoneKUpdateCheckStatus.updateAvailable:
        await showDialog<void>(
          context: context,
          builder: (_) => PhoneKUpdateDialog(update: result.update!),
        );
      case PhoneKUpdateCheckStatus.upToDate:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('التطبيق محدّث إلى آخر إصدار متاح.')),
        );
      case PhoneKUpdateCheckStatus.failed:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.error?.userMessage ?? 'تعذر التحقق من التحديثات. حاول مرة أخرى.')),
        );
    }
  }

  void _showComingSoon(BuildContext context, String feature) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ميزة $feature لم تُربط بعد بقاعدة البيانات.')));
}
