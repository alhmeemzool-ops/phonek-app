import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../screens/wanted_screen.dart';
import '../screens/repair_directory_screen.dart';
import '../data/app_state.dart';
import '../data/catalog_data.dart' as catalog;
import '../models/phone_model.dart';
import '../theme/design_tokens.dart';
import '../widgets/phonek_components.dart';
import '../widgets/phone_card.dart';
import '../widgets/listing_form.dart';
import 'phone_details_screen.dart';
import 'add_phone_screen.dart';
import 'favorites_screen.dart';
import 'profile_screen.dart';
import 'chat_list_screen.dart';
import 'auction_screen.dart';
import 'shop_profile_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum SortOption { newest, priceLowHigh, priceHighLow }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  String _searchQuery = '';
  String? _selectedCity;
  String? _selectedBrand;
  SortOption _sortOption = SortOption.newest;
  bool _swapOnly = false;
  final TextEditingController _searchController = TextEditingController();
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _appVersion = info.version);
  }

  List<PhoneListing> _filteredListings(List<PhoneListing> source) {
    var list = source.where((p) {
      final matchesQuery = _searchQuery.isEmpty ||
          p.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          p.brand.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCity = _selectedCity == null || p.city == _selectedCity;
      final matchesBrand = _selectedBrand == null || p.brand == _selectedBrand;
      return matchesQuery && matchesCity && matchesBrand && (!_swapOnly || p.acceptsSwap) && p.status != ListingStatus.sold;
    }).toList();

    switch (_sortOption) {
      case SortOption.newest:
        list.sort((a, b) { if(a.subscriptionActive != b.subscriptionActive) return a.subscriptionActive ? -1 : 1; return b.createdAt.compareTo(a.createdAt); });
        break;
      case SortOption.priceLowHigh:
        list.sort((a, b) => a.displayedPrice.compareTo(b.displayedPrice));
        break;
      case SortOption.priceHighLow:
        list.sort((a, b) => b.displayedPrice.compareTo(a.displayedPrice));
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack يحافظ على حالة كل تبويب (مثل موضع التمرير) عند التنقل بينها
    final pages = [
      _buildHomeBody(),
      const FavoritesScreen(),
      const AddPhoneScreen(),
      const ChatListScreen(),
      const ProfileScreen(),
    ];

    return Scaffold(
      drawer: _buildNavigationDrawer(),
      body: SafeArea(child: IndexedStack(index: _currentIndex, children: pages)),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'الرئيسية'),
          BottomNavigationBarItem(icon: Icon(Icons.favorite), label: 'المفضلة'),
          BottomNavigationBarItem(icon: Icon(Icons.add_circle), label: 'إضافة هاتف'),
          BottomNavigationBarItem(icon: Icon(Icons.chat_bubble), label: 'المحادثات'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'حسابي'),
        ],
      ),
    );
  }

  Widget _buildHomeBody() {
    final appState = context.watch<AppState>();
    final listings = _filteredListings(appState.listings);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final gridColumns = PhoneKBreakpoints.listingColumns(screenWidth);
    final gridAspectRatio = screenWidth >= PhoneKBreakpoints.tablet ? PhoneKGridMetrics.homeWideAspectRatio : PhoneKGridMetrics.homeMobileAspectRatio;

    return RefreshIndicator(
      color: Theme.of(context).colorScheme.primary,
      onRefresh: appState.loadListings,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildTopHeader()),
          SliverToBoxAdapter(child: _buildHeroBanner(listings)),
          if(appState.isOffline) SliverToBoxAdapter(child: Container(padding:const EdgeInsets.all(10),color:Theme.of(context).brightness == Brightness.dark ? PhoneKColors.darkWarning : PhoneKColors.warning,child:Text('أنت غير متصل',textAlign:TextAlign.center,style:TextStyle(color:Theme.of(context).brightness == Brightness.dark ? PhoneKColors.darkBackground : Colors.black,fontWeight:FontWeight.bold)))),
          SliverToBoxAdapter(child: _buildShortcuts(context)),
          SliverToBoxAdapter(child: _buildSectionHeading('🔥 أحدث الإعلانات', '${listings.length} إعلان')),
          SliverToBoxAdapter(child: _buildBrandChips()),
          if (appState.isOffline && appState.recentOfflineListings.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Text('آخر ما شاهدته', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  SizedBox(
                    height: 230,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: appState.recentOfflineListings.length,
                      itemBuilder: (_, i) {
                        final item = appState.recentOfflineListings[i];
                        return SizedBox(
                          width: 170,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: PhoneCard(
                              listing: item,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => PhoneDetailsScreen(listing: item)),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          if (appState.isLoadingListings && listings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
            )
          else if (appState.listingsError != null && listings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _LoadErrorState(
                message: appState.listingsError!,
                onRetry: appState.loadListings,
              ),
            )
          else if (listings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(query: _searchQuery),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                PhoneKSpacing.md,
                PhoneKSpacing.sm,
                PhoneKSpacing.md,
                PhoneKSpacing.lg,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridColumns,
                  mainAxisSpacing: PhoneKSpacing.md,
                  crossAxisSpacing: PhoneKSpacing.md,
                  childAspectRatio: gridAspectRatio,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final phone = listings[index];
                    return PhoneCard(
                      listing: phone,
                      isFavorite: appState.isFavorite(phone.id),
                      onFavoriteToggle: () => appState.toggleFavorite(phone.id),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PhoneDetailsScreen(listing: phone),
                        ),
                      ),
                    );
                  },
                  childCount: listings.length,
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 18),
              child: Center(
                child: Text(
                  _appVersion.isEmpty ? 'PhoneK' : 'PhoneK v$_appVersion',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerColors = isDark
        ? [PhoneKColors.darkSurface, PhoneKColors.darkSurfaceMuted]
        : [const Color(0xFF5420CA), const Color(0xFF4212A8)];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: headerColors),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(children: [
        Row(children: [
          Builder(builder: (ctx) => IconButton(tooltip: 'القائمة', onPressed: () => Scaffold.of(ctx).openDrawer(), icon: Icon(Icons.menu_rounded, color: isDark ? PhoneKColors.darkTextPrimary : Colors.white))),
          const Spacer(),
          Text('PhoneK', style: TextStyle(color: isDark ? PhoneKColors.darkTextPrimary : Colors.white, fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: .3)),
          const Spacer(),
          IconButton(tooltip: 'الفلاتر', onPressed: _openFilterSheet, icon: Icon(Icons.tune_rounded, color: isDark ? PhoneKColors.darkTextPrimary : Colors.white)),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _searchController, textDirection: TextDirection.rtl,
          onChanged: (v) => setState(() => _searchQuery = v),
          decoration: InputDecoration(
            hintText: 'ابحث عن هاتف...', hintStyle: TextStyle(color: isDark ? PhoneKColors.darkTextMuted : const Color(0xFF85838D), fontSize: 14),
            filled: true, fillColor: isDark ? PhoneKColors.darkSurfaceMuted : Colors.white, prefixIcon: Icon(Icons.search_rounded, color: isDark ? PhoneKColors.darkNavy : const Color(0xFF5420CA)),
            suffixIcon: _searchQuery.isNotEmpty ? IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () { _searchController.clear(); setState(() => _searchQuery = ''); }) : null,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: isDark ? PhoneKColors.darkNavy : const Color(0xFFFFC928), width: 1.5)),
          ),
        ),
      ]),
    );
  }

  Widget _buildHeroBanner(List<PhoneListing> listings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final featured = listings.isEmpty ? null : listings.first;
    return Container(
      height: 154, margin: const EdgeInsets.fromLTRB(14, 16, 14, 10), padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
      decoration: BoxDecoration(gradient: LinearGradient(colors: isDark ? [PhoneKColors.darkSurface, PhoneKColors.darkSurfaceMuted] : [const Color(0xFF101C53), const Color(0xFF202F78)], begin: Alignment.centerRight, end: Alignment.bottomLeft), borderRadius: BorderRadius.circular(19)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('أحدث الهواتف', style: TextStyle(color: isDark ? PhoneKColors.darkTextPrimary : Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text('بأفضل الأسعار', style: TextStyle(color: isDark ? PhoneKColors.darkTextSecondary : const Color(0xFFE1E5FF), fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: isDark ? PhoneKColors.darkNavy : const Color(0xFFFFC928), foregroundColor: isDark ? PhoneKColors.darkBackground : const Color(0xFF17204E), padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 8), minimumSize: const Size(0, 34)),
            onPressed: () { _searchController.clear(); setState(() { _searchQuery = ''; _selectedBrand = null; _selectedCity = null; }); },
            child: const Text('تسوق الآن', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ])),
        const SizedBox(width: 8),
        SizedBox(width: 112, child: featured != null && featured.imageUrls.isNotEmpty
          ? Image.network(featured.imageUrls.first, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Icon(Icons.smartphone_rounded, size: 88, color: isDark ? PhoneKColors.darkTextSecondary : Colors.white70))
          : Icon(Icons.devices_rounded, size: 88, color: isDark ? PhoneKColors.darkTextSecondary : Colors.white70)),
      ]),
    );
  }

  Widget _buildShortcuts(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final entries = [
      ('هواتف', Icons.phone_iphone_rounded, const Color(0xFFECE5FF), const Color(0xFF5420CA), () { _searchController.clear(); setState(() { _searchQuery = ''; _selectedBrand = null; }); }),
      ('مزادات', Icons.gavel_rounded, const Color(0xFFFFF1D6), const Color(0xFFB87900), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _AuctionDirectoryScreen()))),
      ('محلات', Icons.storefront_rounded, const Color(0xFFE2F5EE), const Color(0xFF16845D), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _ShopDirectoryScreen()))),
      ('أجهزة مطلوبة', Icons.assignment_turned_in_outlined, const Color(0xFFFFE9E9), const Color(0xFFCF4444), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WantedScreen()))),
    ];
    const darkCategoryColors = [
      PhoneKColors.darkNavy,
      PhoneKColors.darkGold,
      PhoneKColors.darkSuccess,
      PhoneKColors.darkDanger,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(children: entries.asMap().entries.map((item) {
        final entry = item.value;
        final categoryColor = isDark ? darkCategoryColors[item.key] : entry.$4;
        return Expanded(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: isDark ? PhoneKColors.darkSurfaceMuted : entry.$3,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: entry.$5,
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 82,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(entry.$2, color: categoryColor, size: 25),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(entry.$1, style: TextStyle(
                        color: categoryColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      )),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
      }).toList()),
    );
  }

  Widget _buildSectionHeading(String title, String count) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
    child: Row(children: [
      Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface)),
      const Spacer(), Text(count, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
    ]),
  );

  Widget _buildNavigationDrawer() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Drawer(
    child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(height: 112, alignment: Alignment.center, decoration: BoxDecoration(gradient: LinearGradient(colors: isDark ? [PhoneKColors.darkSurface, PhoneKColors.darkSurfaceMuted] : [const Color(0xFF5420CA), const Color(0xFF4212A8)])), child: Text('PhoneK', style: TextStyle(color: isDark ? PhoneKColors.darkTextPrimary : Colors.white, fontSize: 25, fontWeight: FontWeight.w900))),
      _drawerItem(Icons.home_rounded, 'الرئيسية', () => setState(() => _currentIndex = 0)),
      _drawerItem(Icons.favorite_rounded, 'المفضلة', () => setState(() => _currentIndex = 1)),
      _drawerItem(Icons.add_circle_rounded, 'إضافة هاتف', () => setState(() => _currentIndex = 2)),
      _drawerItem(Icons.chat_rounded, 'المحادثات', () => setState(() => _currentIndex = 3)),
      _drawerItem(Icons.person_rounded, 'حسابي', () => setState(() => _currentIndex = 4)),
      const Divider(),
      _drawerItem(Icons.build_circle_outlined, 'دليل الصيانة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RepairDirectoryScreen()))),
    ])),
  );
  }

  Widget _drawerItem(IconData icon, String label, VoidCallback action) => ListTile(
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary), title: Text(label),
    onTap: () { Navigator.pop(context); action(); },
  );

  Widget _buildBrandChips() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          _brandChip(null, 'الكل'),
          ...catalog.CatalogData.brands.map((b) => _brandChip(b, b)),
        ],
      ),
    );
  }

  Widget _brandChip(String? brand, String label) {
    final selected = _selectedBrand == brand;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _selectedBrand = selected ? null : brand),
      ),
    );
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('الفلاتر', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 16),
                  Text('المدينة', style: PhoneKTypography.body.copyWith(color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showCityPicker(ctx, selectedCity: _selectedCity, includeAll: true);
                      setSheetState(() => _selectedCity = picked);
                    },
                    icon: const Icon(Icons.location_city),
                    label: Text(_selectedCity ?? 'الكل'),
                  ),
                  const SizedBox(height: 20),
                  Text('الترتيب', style: PhoneKTypography.body.copyWith(color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('الأحدث'),
                        selected: _sortOption == SortOption.newest,
                        onSelected: (_) => setSheetState(() => _sortOption = SortOption.newest),
                      ),
                      ChoiceChip(
                        label: const Text('الأقل سعراً'),
                        selected: _sortOption == SortOption.priceLowHigh,
                        onSelected: (_) => setSheetState(() => _sortOption = SortOption.priceLowHigh),
                      ),
                      ChoiceChip(
                        label: const Text('الأكثر سعراً'),
                        selected: _sortOption == SortOption.priceHighLow,
                        onSelected: (_) => setSheetState(() => _sortOption = SortOption.priceHighLow),
                      ),
                    ],
                  ),
                  SwitchListTile(value:_swapOnly,onChanged:(v)=>setSheetState(()=>_swapOnly=v),title:const Text('يقبل التبديل فقط'),contentPadding:EdgeInsets.zero),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {}); // يطبّق الفلاتر على الشاشة الرئيسية
                        Navigator.pop(ctx);
                      },
                      child: const Text('تطبيق الفلاتر'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}

class _AuctionDirectoryScreen extends StatefulWidget {
  const _AuctionDirectoryScreen();
  @override State<_AuctionDirectoryScreen> createState() => _AuctionDirectoryScreenState();
}
class _AuctionDirectoryScreenState extends State<_AuctionDirectoryScreen> {
  bool _loading = true; String? _error; Set<String> _listingIds = {};
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final rows = await Supabase.instance.client.from('auctions').select('listing_id').inFilter('status', ['PENDING', 'ACTIVE']);
      if (!mounted) return;
      setState(() { _listingIds = rows.map((r) => r['listing_id'].toString()).toSet(); _loading = false; });
    } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }
  @override Widget build(BuildContext context) {
    final listings = context.watch<AppState>().listings.where((p) => _listingIds.contains(p.id)).toList();
    return Scaffold(appBar: AppBar(title: const Text('المزادات')),
      body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر تحميل المزادات. $_error', textAlign: TextAlign.center)))
      : listings.isEmpty ? const Center(child: Text('لا توجد مزادات نشطة حالياً'))
      : ListView.builder(padding: const EdgeInsets.all(12), itemCount: listings.length, itemBuilder: (_, i) {
          final item = listings[i];
          return SizedBox(height: 260, child: Padding(padding: const EdgeInsets.only(bottom: 10),
            child: PhoneCard(listing: item, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AuctionScreen(listing: item))))));
        }));
  }
}

class _ShopDirectoryScreen extends StatefulWidget {
  const _ShopDirectoryScreen();
  @override State<_ShopDirectoryScreen> createState() => _ShopDirectoryScreenState();
}
class _ShopDirectoryScreenState extends State<_ShopDirectoryScreen> {
  bool _loading = true; String? _error; List<Map<String, dynamic>> _shops = [];
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final rows = await Supabase.instance.client.from('public_seller_cards').select('id,name,city,avatar_url,completed_sales,rating,merchant_badge_level').eq('is_shop', true).order('completed_sales', ascending: false);
      if (!mounted) return;
      setState(() { _shops = List<Map<String, dynamic>>.from(rows); _loading = false; });
    } catch (e) { if (mounted) setState(() { _error = e.toString(); _loading = false; }); }
  }
  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('المحلات')),
    body: _loading ? const Center(child: CircularProgressIndicator())
    : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر تحميل المحلات. $_error', textAlign: TextAlign.center)))
    : _shops.isEmpty ? const Center(child: Text('لا توجد محلات متاحة حالياً'))
    : RefreshIndicator(onRefresh: _load, child: ListView.builder(padding: const EdgeInsets.all(12), itemCount: _shops.length, itemBuilder: (_, i) {
        final shop = _shops[i]; final avatar = shop['avatar_url']?.toString();
        return Card(child: ListTile(
          leading: CircleAvatar(backgroundImage: avatar != null && avatar.isNotEmpty ? NetworkImage(avatar) : null, child: avatar == null || avatar.isEmpty ? const Icon(Icons.storefront) : null),
          title: Text(shop['name']?.toString() ?? 'متجر', maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${shop['city'] ?? 'السودان'} • ${shop['completed_sales'] ?? 0} عملية بيع'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShopProfileScreen(shopId: shop['id'].toString()))),
        ));
      })));
}

class _LoadErrorState extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const _LoadErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 56, color: PhoneKColors.warning),
            const SizedBox(height: 12),
            const Text('تعذر تحميل الإعلانات', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: PhoneKTypography.body.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String query;
  const _EmptyState({required this.query});

  @override
  Widget build(BuildContext context) {
    final hasQuery = query.trim().isNotEmpty;
    return PhoneKEmptyState(
      icon: Icons.search_off,
      title: hasQuery ? 'لم نجد نتائج لهذا البحث' : 'لا توجد إعلانات متاحة حالياً',
      message: hasQuery
          ? 'جرّب اسماً آخر أو غيّر الفلاتر.'
          : 'ارجع لاحقاً أو غيّر الفلاتر لعرض هواتف أخرى.',
    );
  }
}
