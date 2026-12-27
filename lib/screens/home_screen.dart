import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../screens/accessories_screen.dart';
import '../screens/repair_directory_screen.dart';
import '../data/app_state.dart';
import '../data/catalog_data.dart' as catalog;
import '../models/phone_model.dart';
import '../theme/design_tokens.dart';
import '../widgets/phonek_components.dart';
import '../widgets/phone_card.dart';
import '../widgets/home/home_components.dart';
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
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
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
      key: _scaffoldKey,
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

    return RefreshIndicator(
      color: Theme.of(context).colorScheme.primary,
      onRefresh: appState.loadListings,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildTopHeader()),
          SliverToBoxAdapter(
            child: PhoneKHomeHeroBanner(
              onShopNow: () {
                _searchController.clear();
                setState(() {
                  _searchQuery = '';
                  _selectedBrand = null;
                  _selectedCity = null;
                });
              },
            ),
          ),
          if (appState.isOffline)
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.all(10),
                color: PhoneKColors.warning,
                child: const Text(
                  'أنت غير متصل',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PhoneKColors.textPrimary, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          SliverToBoxAdapter(child: _buildShortcuts(context)),
          SliverToBoxAdapter(
            child: _buildSectionHeading('🔥 أحدث الإعلانات', '${listings.length} إعلان'),
          ),
          SliverToBoxAdapter(child: _buildBrandChips()),
          if (appState.isOffline && appState.recentOfflineListings.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Text('آخر ما شاهدته',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
                                MaterialPageRoute(
                                  builder: (_) => PhoneDetailsScreen(listing: item)),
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
              child: Center(
                child: CircularProgressIndicator(
                  color: Theme.of(context).colorScheme.primary),
              ),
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
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final phone = listings[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PhoneKHomeListingCard(
                        listing: phone,
                        isFavorite: appState.isFavorite(phone.id),
                        onFavoriteToggle: () => appState.toggleFavorite(phone.id),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PhoneDetailsScreen(listing: phone)),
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
    return PhoneKHomeHeader(
      controller: _searchController,
      query: _searchQuery,
      onMenu: () => _scaffoldKey.currentState?.openDrawer(),
      onChanged: (value) => setState(() => _searchQuery = value),
      onClear: () {
        _searchController.clear();
        setState(() => _searchQuery = '');
      },
    );
  }

  Widget _buildShortcuts(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      child: Row(
        children: [
          PhoneKHomeCategory(
            label: 'مزادات',
            icon: Icons.gavel_rounded,
            color: PhoneKColors.auctions,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _AuctionDirectoryScreen()),
            ),
          ),
          PhoneKHomeCategory(
            label: 'محلات',
            icon: Icons.storefront_rounded,
            color: PhoneKColors.shops,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _ShopDirectoryScreen()),
            ),
          ),
          PhoneKHomeCategory(
            label: 'إكسسوارات',
            icon: Icons.headphones_rounded,
            color: PhoneKColors.accessories,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AccessoriesScreen()),
            ),
          ),
          PhoneKHomeCategory(
            label: 'هواتف',
            icon: Icons.phone_iphone_rounded,
            color: PhoneKColors.phones,
            onTap: () {
              _searchController.clear();
              setState(() {
                _searchQuery = '';
                _selectedBrand = null;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeading(String title, String count) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
    child: Row(children: [
      Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: PhoneKColors.textPrimary))),
      Text(count, style: const TextStyle(fontSize: 11, color: PhoneKColors.textSecondary, fontWeight: FontWeight.w600)),
    ]),
  );

  Widget _buildNavigationDrawer() => Drawer(
    child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(height: 112, alignment: Alignment.center, color: PhoneKColors.primary, child: const Text('PhoneK', style: TextStyle(color: PhoneKColors.surface, fontSize: 25, fontWeight: FontWeight.w900))),
      _drawerItem(Icons.home_rounded, 'الرئيسية', () => setState(() => _currentIndex = 0)),
      _drawerItem(Icons.favorite_rounded, 'المفضلة', () => setState(() => _currentIndex = 1)),
      _drawerItem(Icons.add_circle_rounded, 'إضافة هاتف', () => setState(() => _currentIndex = 2)),
      _drawerItem(Icons.chat_rounded, 'المحادثات', () => setState(() => _currentIndex = 3)),
      _drawerItem(Icons.person_rounded, 'حسابي', () => setState(() => _currentIndex = 4)),
      const Divider(),
      _drawerItem(Icons.tune_rounded, 'الفلاتر', _openFilterSheet),
      _drawerItem(Icons.build_circle_outlined, 'دليل الصيانة', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RepairDirectoryScreen()))),
    ])),
  );

  Widget _drawerItem(IconData icon, String label, VoidCallback action) => ListTile(
    leading: Icon(icon, color: PhoneKColors.primary), title: Text(label),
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
