import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/api_service.dart';
import '../models/site_model.dart';
import '../providers/auth_provider.dart';
import '../theme/app_colors.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'ai_chat_screen.dart';
import 'community_screen.dart';
import 'favorite_screen.dart';
import 'friend_screen.dart';
import 'my_plans_screen.dart';
import 'my_reviews_screen.dart';
import 'profile_screen.dart';
import 'search_overlay.dart';
import 'smart_plan_screen.dart';

class MainLayout extends StatefulWidget {
  final ApiService apiService;
  const MainLayout({super.key, required this.apiService});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

// ============ 单一数据源：每天持有完整的景点对象和路线 ============
class _DayData {
  int day;
  String title;
  List<SiteModel> sites = [];
  List<LatLng> routePoints = [];

  _DayData({required this.day, required this.title});
}

class _MainLayoutState extends State<MainLayout> {
  int _selectedIndex = 0;
  ApiService get _apiService => widget.apiService;

  SiteModel? _selectedSite;
  final TextEditingController _planTitleController = TextEditingController(text: "我的北京深度游");
  bool _isPublic = false;
  final ValueNotifier<int> _communityRefresh = ValueNotifier(0);
  List<Map<String, dynamic>> _nearbyRestaurants = [];
  bool _loadingRestaurants = false;
  List<_DayData> _dayGroups = []; // 单一数据源！
  bool _showSearch = false;
  int _planCanvasKey = 0;

  List<SiteModel> _allSitesCache = [];
  final MapController _mapController = MapController();

  // 评价表单状态
  int _reviewRating = 5;
  final TextEditingController _reviewContentCtrl = TextEditingController();
  bool _submittingReview = false;

  // 景点收藏状态
  bool _siteFavorited = false;

  // 详情页图片轮播索引
  int _imageIndex = 0;

  // 景点评价数据
  Map<String, dynamic>? _siteReviews;
  bool _loadingReviews = false;

  // 高亮餐厅定位（支持多选）
  final Set<int> _highlightedRestaurantIds = {};
  final Map<int, Map<String, dynamic>> _highlightedRestaurantData = {};

  // 已添加到画布的餐厅
  final Set<int> _canvasRestaurantIds = {};
  final List<Map<String, dynamic>> _canvasRestaurants = [];
  final ScrollController _restaurantChipScroll = ScrollController();

  // 首页推荐数据
  Map<String, dynamic>? _homeData;
  bool _loadingHome = false;

  // 城市筛选
  String? _selectedCity;
  List<Map<String, dynamic>> _citySites = [];
  bool _loadingCitySites = false;
  List<String> _availableCities = [];

  // ====== 便捷 getter ======
  List<SiteModel> get _allSites => _dayGroups.expand((d) => d.sites).toList();

  Future<void> _loadCities() async {
    final cities = await _apiService.getCities();
    if (mounted) setState(() => _availableCities = cities);
  }

  Future<void> _selectCity(String city) async {
    setState(() {
      _selectedCity = city;
      _loadingCitySites = true;
      _citySites = [];
    });
    final sites = await _apiService.getSitesByCity(city);
    if (mounted) setState(() { _citySites = sites; _loadingCitySites = false; });
  }

  void _clearCity() {
    setState(() { _selectedCity = null; _citySites = []; });
  }

  // ====== 首页 ======
  Future<void> _loadHomeData() async {
    if (_loadingHome) return;
    setState(() => _loadingHome = true);
    final data = await _apiService.getHomeRecommend();
    if (mounted) setState(() { _homeData = data; _loadingHome = false; });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { _loadHomeData(); _loadCities(); });
  }

  // ====== 路线优化 ======
  Future<void> _optimizeRoute() async {
    final allSites = _allSites;
    if (allSites.length < 2) return;

    showDialog(
      context: context, barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(), SizedBox(height: 16),
          Text("AI 算法正在优化路线..."),
          Text("DFS + 遗传 + 模拟退火", style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
      ),
    );

    final ids = allSites.map((s) => s.id!).toList();
    final hasDays = _dayGroups.length > 1;
    final result = await _apiService.optimizeRoute(ids,
        splitByDay: hasDays, days: hasDays ? _dayGroups.length : 1);
    if (!mounted) return;
    Navigator.of(context).pop();

    if (result != null) {
      final optimizedIds = List<int>.from(result['optimized']['order'] ?? []);
      final improvement = result['optimized']['improvement'] ?? '0%';
      final algorithm = result['algorithm'] ?? '';

      // 构建 ID→Site 映射
      final idToSite = <int, SiteModel>{};
      for (final d in _dayGroups) {
        for (final s in d.sites) {
          idToSite[s.id!] = s;
        }
      }

      final daySplit = result['day_split'] as Map<String, dynamic>?;
      final newGroups = <_DayData>[];

      if (daySplit != null) {
        final schedule = daySplit['schedule'] as List? ?? [];
        final oldTitles = _dayGroups.map((d) => d.title).toList();
        for (var i = 0; i < schedule.length; i++) {
          final s = schedule[i] as Map<String, dynamic>;
          final g = _DayData(day: i + 1, title: (i < oldTitles.length && oldTitles[i].isNotEmpty)
              ? oldTitles[i] : '第${i + 1}天');
          for (final id in (s['site_ids'] as List? ?? [])) {
            final site = idToSite[id as int];
            if (site != null) g.sites.add(site);
          }
          newGroups.add(g);
        }
      } else if (_dayGroups.isNotEmpty) {
        // 保留原有天数框架，按优化顺序重分配
        var offset = 0;
        for (final oldDay in _dayGroups) {
          final g = _DayData(day: oldDay.day, title: oldDay.title);
          for (var i = 0; i < oldDay.sites.length && offset < optimizedIds.length; i++) {
            final site = idToSite[optimizedIds[offset]];
            if (site != null) g.sites.add(site);
            offset++;
          }
          newGroups.add(g);
        }
      } else {
        // 不分天
        final g = _DayData(day: 1, title: '行程');
        for (final id in optimizedIds) {
          final site = idToSite[id];
          if (site != null) g.sites.add(site);
        }
        newGroups.add(g);
      }

      setState(() => _dayGroups = newGroups);
      _updateRealRoute();
      _loadNearbyRestaurants();

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text("优化完成！算法: $algorithm, 节省: $improvement"),
      ));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("优化失败，请检查网络")),
      );
    }
  }

  // ====== 天数调整 ======
  Widget _buildDayStepper() {
    final currentDays = _dayGroups.isNotEmpty ? _dayGroups.length : 1;
    return Row(children: [
      IconButton(
        icon: const Icon(Icons.remove_circle_outline, size: 18, color: AppColors.primary),
        onPressed: currentDays > 1 ? () => _setDays(currentDays - 1) : null,
        padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      ),
      Text('$currentDays', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      IconButton(
        icon: const Icon(Icons.add_circle_outline, size: 18, color: AppColors.primary),
        onPressed: currentDays < 10 ? () => _setDays(currentDays + 1) : null,
        padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      ),
    ]);
  }

  void _editDayTitle(int dayIndex) {
    final ctrl = TextEditingController(text: _dayGroups[dayIndex].title);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("修改第${_dayGroups[dayIndex].day}天标题"),
        content: TextField(controller: ctrl, autofocus: true,
          decoration: const InputDecoration(hintText: "如：故宫文化探索"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消")),
          ElevatedButton(onPressed: () {
            setState(() => _dayGroups[dayIndex].title = ctrl.text.isNotEmpty ? ctrl.text : _dayGroups[dayIndex].title);
            Navigator.pop(ctx);
          }, child: const Text("确定")),
        ],
      ),
    );
  }

  void _setDays(int days) {
    final allSites = _allSites;
    if (days < 1 || allSites.isEmpty) return;
    final perDay = (allSites.length / days).ceil();
    final newGroups = <_DayData>[];
    var idx = 0;
    for (var d = 0; d < days; d++) {
      final g = _DayData(day: d + 1, title: '第${d + 1}天');
      for (var i = 0; i < perDay && idx < allSites.length; i++) {
        g.sites.add(allSites[idx]);
        idx++;
      }
      if (g.sites.isNotEmpty) newGroups.add(g);
    }
    setState(() => _dayGroups = newGroups);
  }

  // ====== 餐厅 & 路线 ======
  Future<void> _loadNearbyRestaurants() async {
    final allSites = _allSites;
    if (allSites.length < 2) return;
    setState(() => _loadingRestaurants = true);
    final ids = allSites.map((s) => s.id!).toList();
    final rests = await _apiService.getNearbyRestaurants(ids);
    if (mounted) {
      setState(() { _nearbyRestaurants = rests; _loadingRestaurants = false; });
    }
  }

  bool _updatingRoute = false;

  Future<void> _updateRealRoute() async {
    if (_updatingRoute || _dayGroups.isEmpty) return;
    _updatingRoute = true;

    final days = _dayGroups.toList();
    for (final day in days) {
      if (day.sites.length >= 2) {
        final ids = day.sites.map((s) => s.id!).toList();
        day.routePoints = await _apiService.getRealRoute(ids);
      } else {
        day.routePoints = [];
      }
    }
    _updatingRoute = false;
    if (mounted) setState(() {});
  }

  // ====== 导入 / 合并 ======
  void _importSitesToCanvas(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds]) {
    _confirmImport(title: '收到的行程', orderedIds: siteIds, days: dayGroups ?? [], restaurantIds: restaurantIds);
  }

  Future<List<SiteModel>> _resolveSitesFromIds(List<int> ids) async {
    final sites = await _apiService.getSitesByIds(ids);
    final siteMap = {for (final s in sites) s.id: s};
    return ids.map((id) => siteMap[id] ?? SiteModel(id: id, name: '景点($id)')).toList();
  }

  void _addSitesToDayGroup(List<SiteModel> sites, {required bool append}) {
    if (append && _dayGroups.isNotEmpty) {
      // 追加到最后一天
      _dayGroups.last.sites.addAll(sites);
    } else {
      _dayGroups = [_DayData(day: 1, title: '行程')..sites.addAll(sites)];
    }
  }

  Future<void> _confirmImport({
    required String title,
    required List<int> orderedIds,
    required List<Map<String, dynamic>> days,
    List<int>? restaurantIds,
  }) async {
    final currentAll = _allSites;
    if (currentAll.isNotEmpty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text("导入行程"),
          content: Text("当前画布有 ${currentAll.length} 个景点。\n\n「$title」包含 ${orderedIds.length} 个景点${days.isNotEmpty ? '，${days.length}天行程' : ''}。"),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text("取消")),
            TextButton(onPressed: () => Navigator.pop(ctx, 'merge'), child: const Text("合并到当前画布")),
            ElevatedButton(
              onPressed: () async {
                if (currentAll.isNotEmpty) {
                  await _saveCurrentPlan('${_planTitleController.text}_自动备份');
                }
                Navigator.pop(ctx, 'replace');
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              child: const Text("替换（自动保存当前）"),
            ),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return;
      if (choice == 'merge') {
        final existingIds = currentAll.map((s) => s.id).whereType<int>().toSet();
        final dedupedDays = <Map<String, dynamic>>[];
        final dedupedIds = <int>[];
        for (final d in days) {
          final raw = d['site_ids'] as List? ?? [];
          final dayIds = raw.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList();
          final newDayIds = <int>[];
          for (final id in dayIds) {
            if (!existingIds.contains(id)) { newDayIds.add(id); dedupedIds.add(id); }
          }
          if (newDayIds.isNotEmpty) {
            dedupedDays.add({"day": d["day"], "title": d["title"] ?? '', "site_ids": newDayIds});
          }
        }
        if (dedupedIds.isEmpty) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("新行程景点已全部在画布中")),
          );
          return;
        }
        final newSites = await _resolveSitesFromIds(dedupedIds);
        final offset = _dayGroups.length;
        for (var i = 0; i < dedupedDays.length; i++) {
          final dd = dedupedDays[i];
          final g = _DayData(day: offset + i + 1, title: dd['title']?.toString() ?? '');
          final ddIds = List<int>.from(dd['site_ids'] ?? []);
          for (final id in ddIds) {
            final s = newSites.cast<SiteModel?>().firstWhere((s) => s?.id == id, orElse: () => null);
            if (s != null) g.sites.add(s);
          }
          _dayGroups.add(g);
        }
        _planTitleController.text = '${_planTitleController.text}+$title';
        // 合并餐厅
        if (restaurantIds != null && restaurantIds.isNotEmpty) {
          await _loadRestaurantsByIds(restaurantIds, merge: true);
        }
        setState(() { _selectedIndex = 1; _planCanvasKey++; });
        _updateRealRoute(); _loadNearbyRestaurants();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("合并完成：+${dedupedIds.length}景点，+${dedupedDays.length}天")),
        );
        return;
      }
    }

    // 替换
    final sites = await _resolveSitesFromIds(orderedIds);
    setState(() {
      _planTitleController.text = title;
      _dayGroups = [];
      _canvasRestaurantIds.clear();
      _canvasRestaurants.clear();
      if (days.isNotEmpty) {
        for (final d in days) {
          final g = _DayData(day: (d['day'] as int?) ?? _dayGroups.length + 1,
            title: d['title']?.toString() ?? '');
          for (final id in (d['site_ids'] as List? ?? [])) {
            final s = sites.cast<SiteModel?>().firstWhere((s) => s?.id == id, orElse: () => null);
            if (s != null) g.sites.add(s);
          }
          if (g.sites.isNotEmpty) _dayGroups.add(g);
        }
      }
      if (_dayGroups.isEmpty) {
        _dayGroups.add(_DayData(day: 1, title: '行程')..sites.addAll(sites));
      }
      _selectedIndex = 1;
    });
    if (restaurantIds != null && restaurantIds.isNotEmpty) {
      _loadRestaurantsByIds(restaurantIds, merge: false);
    }
    Future.delayed(const Duration(milliseconds: 100), () {
      _updateRealRoute(); _loadNearbyRestaurants();
    });
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("已导入 ${_allSites.length} 个景点${_dayGroups.length > 1 ? '，${_dayGroups.length}天行程' : ''}")),
    );
  }

  Future<void> _loadRestaurantsByIds(List<int> ids, {required bool merge}) async {
    try {
      final rests = await _apiService.getRestaurantsByIds(ids);
      if (!mounted) return;
      setState(() {
        if (!merge) {
          _canvasRestaurantIds.clear();
          _canvasRestaurants.clear();
        }
        for (final r in rests) {
          final id = r['id'] as int?;
          if (id != null && !_canvasRestaurantIds.contains(id)) {
            _canvasRestaurantIds.add(id);
            _canvasRestaurants.add(r);
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _saveCurrentPlan(String title) async {
    final ids = _allSites.map((s) => s.id!).toList();
    final dayData = _dayGroups.map((d) => {
      'day': d.day, 'title': d.title, 'site_ids': d.sites.map((s) => s.id!).toList(),
    }).toList();
    await _apiService.saveTravelPlan(title, ids,
        dayGroups: dayData.isNotEmpty ? dayData : null,
        restaurantIds: _canvasRestaurantIds.toList());
  }

  // ====== 主页 ======
  Widget _buildMainContent() {
    return IndexedStack(
      sizing: StackFit.expand,
      index: _selectedIndex,
      children: [
        _buildHomePage(),
        KeyedSubtree(key: ValueKey(_planCanvasKey), child: _buildPlanCanvasView()),
        CommunityScreen(apiService: _apiService,
          onImportToCanvas: (siteIds, [dayGroups, restaurantIds]) => _importSitesToCanvas(siteIds, dayGroups, restaurantIds),
          refreshSignal: _communityRefresh),
        FriendScreen(apiService: _apiService,
          onImportToCanvas: (siteIds, [dayGroups, restaurantIds]) => _importSitesToCanvas(siteIds, dayGroups, restaurantIds)),
        AiChatScreen(apiService: _apiService),
      ],
    );
  }

  Widget _buildHomePage() {
    if (_selectedSite != null) return _buildFullDetailView();
    return _buildRecommendationGrid();
  }

  // ====== 首页推荐 UI ======
  Widget _buildRecommendationGrid() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('探索·景胜云游', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold))),
          _quickButton("AI 智能规划", Icons.auto_awesome, AppColors.primary, () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => SmartPlanScreen(apiService: _apiService,
                onImportToCanvas: (title, ids, days, [restaurantIds]) => _confirmImport(title: title, orderedIds: ids, days: days, restaurantIds: restaurantIds))));
          }),
          const SizedBox(width: 8),
          _quickButton("我的行程", Icons.list_alt, AppColors.mutedFg, () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => MyPlansScreen(apiService: _apiService,
                onLoadToCanvas: (title, ids, days, [restaurantIds]) => _confirmImport(title: title, orderedIds: ids, days: days, restaurantIds: restaurantIds))));
          }),
          const SizedBox(width: 8),
          _quickButton("我的活动", Icons.history, Colors.orange, () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => MyReviewsScreen(apiService: _apiService,
                onImportToCanvas: (siteIds, [dayGroups, restaurantIds]) => _importSitesToCanvas(siteIds, dayGroups, restaurantIds))));
          }),
          const SizedBox(width: 8),
          _quickButton("我的收藏", Icons.bookmark, Colors.redAccent, () {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => FavoriteScreen(apiService: _apiService,
                onImportToCanvas: (siteIds, [dayGroups, restaurantIds]) => _importSitesToCanvas(siteIds, dayGroups, restaurantIds))));
          }),
        ]),
        const SizedBox(height: 16),
        // 城市选择栏
        _buildCityBar(),
        const SizedBox(height: 20),
        Expanded(child: _homeData == null
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // 选中城市时显示城市景点
              if (_selectedCity != null) ...[
                _buildSectionTitle("$_selectedCity · 景点", Icons.location_city, AppColors.primary),
                if (_loadingCitySites)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
                else
                  _buildHorizontalSiteList(_citySites),
                const SizedBox(height: 28),
              ],
              _buildSectionTitle("猜你喜欢", Icons.psychology, Colors.purple),
              _buildHorizontalSiteList((_homeData!['for_you'] as List?)?.cast<Map<String, dynamic>>() ?? []),
              const SizedBox(height: 28),
              _buildSectionTitle("当季热门", Icons.local_fire_department, Colors.orange),
              _buildHorizontalSiteList((_homeData!['popular_sites'] as List?)?.cast<Map<String, dynamic>>() ?? []),
              const SizedBox(height: 28),
              _buildSectionTitle("优质路线", Icons.route, AppColors.primary),
              _buildHorizontalRouteList((_homeData!['quality_routes'] as List?)?.cast<Map<String, dynamic>>() ?? []),
              const SizedBox(height: 28),
              _buildSectionTitle("精选游记", Icons.article, Colors.blue),
              _buildHorizontalTravelogueList((_homeData!['featured_travelogues'] as List?)?.cast<Map<String, dynamic>>() ?? []),
            ]))),
      ]),
    );
  }

  Widget _buildCityBar() {
    if (_availableCities.isEmpty) return const SizedBox.shrink();
    final cities = _availableCities.length > 12 ? _availableCities.sublist(0, 12) : _availableCities;
    return Row(children: [
      const Icon(Icons.location_city, size: 18, color: AppColors.primary),
      const SizedBox(width: 8),
      const Text("选择城市：", style: TextStyle(fontSize: 13, color: AppColors.mutedFg)),
      const SizedBox(width: 8),
      if (_selectedCity != null)
        Padding(padding: const EdgeInsets.only(right: 8), child: ActionChip(
          avatar: const Icon(Icons.close, size: 14), label: const Text("全部"),
          onPressed: _clearCity, visualDensity: VisualDensity.compact)),
      Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: cities.map((c) {
        final active = _selectedCity == c;
        return Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(
          label: Text(c, style: const TextStyle(fontSize: 12)),
          selected: active,
          onSelected: (_) => active ? _clearCity() : _selectCity(c),
          selectedColor: const Color(0xFFB2DFDB),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ));
      }).toList()))),
    ]);
  }

  Widget _quickButton(String label, IconData icon, Color color, VoidCallback onPressed) {
    return ElevatedButton.icon(
      onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: color, foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Icon(icon, color: color, size: 22), const SizedBox(width: 8),
        Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
      ]),
    );
  }

  // ====== 首页水平卡片（带滚动箭头）======
  final Map<String, ScrollController> _scrollControllers = {};

  Widget _buildHorizontalSiteList(List<Map<String, dynamic>> sites) {
    if (sites.isEmpty) return const Text("暂无推荐", style: TextStyle(color: Colors.grey));
    final tag = 'sites_${identityHashCode(sites)}';
    final ctrl = _scrollControllers.putIfAbsent(tag, () => ScrollController());
    return SizedBox(height: 200, child: Row(children: [
      _scrollArrow(Icons.chevron_left, () {
        ctrl.animateTo((ctrl.offset - 200).clamp(0, ctrl.position.maxScrollExtent), duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }),
      Expanded(child: ListView.builder(
        controller: ctrl,
        scrollDirection: Axis.horizontal,
        itemCount: sites.length,
        itemBuilder: (ctx, i) {
          final s = sites[i];
          return GestureDetector(
            onTap: () {
              final siteId = s['id'] as int;
              final loc = s['location'] as Map<String, dynamic>?;
              final preview = SiteModel(
                id: siteId, name: s['name'] as String? ?? '', city: s['city'] as String? ?? '',
                description: s['description'] as String? ?? '',
                latitude: (loc?['latitude'] as num?)?.toDouble() ?? 0,
                longitude: (loc?['longitude'] as num?)?.toDouble() ?? 0,
                picture: s['image_url'] as String?,
                images: _parseImages(s),
                rating: (s['rating'] as num?)?.toDouble(),
                recommend: s['recommend'] as int?,
                openTime: s['open_time'] as String?,
                tel: s['tel'] as String?,
                cost: s['cost'] as String?,
              );
              setState(() { _selectedSite = preview; _imageIndex = 0; _siteFavorited = false; });
              _loadSiteReviews(siteId);
              _checkSiteFavorited(preview);
              // 异步拉取完整详情
              _apiService.getSiteDetail(siteId).then((full) {
                if (full != null && mounted && _selectedSite?.id == siteId) {
                  setState(() { _selectedSite = full; });
                }
              });
            },
            child: Container(width: 180, margin: const EdgeInsets.only(right: 16),
              child: Card(clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 2, child: _buildCardImage(_parseImages(s))),
                  Expanded(flex: 2, child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2), Text(s['city'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    const Spacer(), Row(children: [
                      const Icon(Icons.star, size: 14, color: Colors.amber),
                      Text(" ${s['rating'] ?? '-'}", style: const TextStyle(fontSize: 12)),
                    ]),
                  ]))),
                ])),
            ),
          );
        },
      )),
      _scrollArrow(Icons.chevron_right, () {
        ctrl.animateTo((ctrl.offset + 200).clamp(0, ctrl.position.maxScrollExtent), duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }),
    ]));
  }

  Widget _scrollArrow(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(width: 32, height: 32,
        decoration: BoxDecoration(color: Colors.grey.shade200, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: Colors.grey.shade600)),
    );
  }

  Widget _buildHorizontalRouteList(List<Map<String, dynamic>> routes) {
    if (routes.isEmpty) return const Text("暂无路线", style: TextStyle(color: Colors.grey));
    final tag = 'routes_${identityHashCode(routes)}';
    final ctrl = _scrollControllers.putIfAbsent(tag, () => ScrollController());
    return SizedBox(height: 120, child: Row(children: [
      _scrollArrow(Icons.chevron_left, () {
        if (ctrl.hasClients) ctrl.animateTo((ctrl.offset - 260).clamp(0, ctrl.position.maxScrollExtent), duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }),
      Expanded(child: ListView.builder(controller: ctrl, scrollDirection: Axis.horizontal, itemCount: routes.length, itemBuilder: (ctx, i) {
        final p = routes[i];
        return GestureDetector(
          onTap: () async {
            final result = await Navigator.of(context).push<Map<String, dynamic>>(
              MaterialPageRoute(builder: (_) => PlanDetailPage(
                apiService: _apiService, planId: p['plan_id'] as int, title: p['title'] ?? '')));
            if (result != null && mounted) {
              final siteIds = List<int>.from(result['ordered_sites'] ?? []);
              final dayGroups = result['day_groups'] as List?;
              _importSitesToCanvas(siteIds, dayGroups is List<Map<String, dynamic>>? ? dayGroups : null);
            }
          },
          child: Container(width: 240, margin: const EdgeInsets.only(right: 16),
            child: Card(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Row(children: [
                  Icon(Icons.person, size: 14, color: Colors.grey.shade500), const SizedBox(width: 4),
                  Text(p['author'] ?? '', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)), const Spacer(),
                  Icon(Icons.favorite, size: 14, color: Colors.red.shade300), const SizedBox(width: 2),
                  Text("${p['like_count'] ?? 0}", style: const TextStyle(fontSize: 12)), const SizedBox(width: 8),
                  Icon(Icons.place, size: 14, color: AppColors.secondary), const SizedBox(width: 2),
                  Text("${p['site_count'] ?? 0}个景点", style: const TextStyle(fontSize: 12)),
                ]),
              ]))),
        ));
      })),
      _scrollArrow(Icons.chevron_right, () {
        if (ctrl.hasClients) ctrl.animateTo((ctrl.offset + 260).clamp(0, ctrl.position.maxScrollExtent), duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }),
    ]));
  }

  Widget _buildHorizontalTravelogueList(List<Map<String, dynamic>> travelogues) {
    if (travelogues.isEmpty) return const Text("暂无游记", style: TextStyle(color: Colors.grey));
    final tag = 'trave_${identityHashCode(travelogues)}';
    final ctrl = _scrollControllers.putIfAbsent(tag, () => ScrollController());
    return SizedBox(height: 120, child: Row(children: [
      _scrollArrow(Icons.chevron_left, () {
        if (ctrl.hasClients) ctrl.animateTo((ctrl.offset - 260).clamp(0, ctrl.position.maxScrollExtent), duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }),
      Expanded(child: ListView.builder(controller: ctrl, scrollDirection: Axis.horizontal, itemCount: travelogues.length, itemBuilder: (ctx, i) {
        final t = travelogues[i];
        return GestureDetector(
          onTap: () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => TravelogueDetailPage(
              apiService: _apiService, travelogueId: t['id'] as int, title: t['title'] ?? '',
              onImportToCanvas: (siteIds, [dayGroups, restaurantIds]) => _importSitesToCanvas(siteIds, dayGroups, restaurantIds))));
          },
          child: Container(width: 260, margin: const EdgeInsets.only(right: 16),
            child: Card(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Expanded(child: Text(t['content'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis)),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.person, size: 13, color: Colors.grey.shade500), const SizedBox(width: 3),
                  Text(t['author'] ?? '', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)), const Spacer(),
                  Text(t['created_at'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 11)),
                ]),
              ]))),
        ));
      })),
      _scrollArrow(Icons.chevron_right, () {
        if (ctrl.hasClients) ctrl.animateTo((ctrl.offset + 260).clamp(0, ctrl.position.maxScrollExtent), duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }),
    ]));
  }

  List<String> _parseImages(Map<String, dynamic> data) {
    final raw = data['images'];
    if (raw is String && raw.isNotEmpty) {
      try { return List<String>.from(jsonDecode(raw)); } catch (_) {}
    } else if (raw is List) {
      return List<String>.from(raw);
    }
    final fallback = data['image_url'] as String?;
    return fallback != null && fallback.isNotEmpty ? [fallback] : [];
  }

  Widget _buildCardImage(List<String> imageUrls, {double? height, double iconSize = 40}) {
    final url = imageUrls.isNotEmpty ? imageUrls.first : null;
    final child = url != null && url.isNotEmpty
        ? Image.network(url, fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _imagePlaceholder(iconSize))
        : _imagePlaceholder(iconSize);
    if (height != null) return SizedBox(height: height, child: child);
    return child;
  }

  Widget _buildMiniMap(double lat, double lng, String name) {
    return FlutterMap(
      options: MapOptions(initialCenter: LatLng(lat, lng), initialZoom: 14.0, interactionOptions: const InteractionOptions(flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom)),
      children: [
        TileLayer(
          urlTemplate: 'https://webrd01.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}',
          userAgentPackageName: 'com.example.cloudtouring',
        ),
        MarkerLayer(markers: [
          Marker(point: LatLng(lat, lng), width: 36, height: 48,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.location_on, color: AppColors.primary, size: 28),
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: AppColors.foreground, fontWeight: FontWeight.bold, backgroundColor: Color(0xCCFFFFFF)))),
            ])),
        ]),
      ],
    );
  }

  Widget _imagePlaceholder(double size) => Container(
    color: const Color(0xFFB2DFDB),
    child: Center(child: Icon(Icons.landscape, size: size, color: AppColors.secondary)));

  Widget _buildImageCarousel(List<String> imageUrls) {
    if (imageUrls.isEmpty) return _imagePlaceholder(100);
    if (imageUrls.length == 1) {
      return ClipRRect(borderRadius: BorderRadius.circular(20),
        child: SizedBox(height: 300, child: _buildCardImage(imageUrls, iconSize: 100)));
    }
    if (_imageIndex >= imageUrls.length) _imageIndex = 0;
    return Column(children: [
      ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SizedBox(height: 300, child: _buildCardImage([imageUrls[_imageIndex]], iconSize: 100))),
      Container(decoration: BoxDecoration(color: Colors.grey.shade100,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20))),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: _imageIndex > 0 ? () => setState(() => _imageIndex--) : null),
          Text('${_imageIndex + 1} / ${imageUrls.length}', style: const TextStyle(fontSize: 13, color: AppColors.mutedFg)),
          IconButton(icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: _imageIndex < imageUrls.length - 1 ? () => setState(() => _imageIndex++) : null),
          const SizedBox(width: 8),
          ...List.generate(imageUrls.length, (i) => Container(
            width: 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(shape: BoxShape.circle,
              color: i == _imageIndex ? AppColors.primary : Colors.grey.shade300))),
        ])),
    ]);
  }

  Future<void> _loadSiteReviews(int siteId) async {
    setState(() { _loadingReviews = true; _siteReviews = null; });
    final data = await _apiService.getSiteReviews(siteId);
    if (mounted) setState(() { _siteReviews = data; _loadingReviews = false; });
  }

  // ====== 详情页 ======
  Widget _buildFullDetailView() {
    final site = _selectedSite!;
    final isAdded = _dayGroups.any((d) => d.sites.any((s) => s.id == site.id));

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // 返回按钮
      Padding(padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _selectedSite = null)),
          const SizedBox(width: 8),
          Expanded(child: Text(site.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
        ])),
        _buildImageCarousel(site.allImages),
        const SizedBox(height: 30),
        // 标题 + 评分
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(site.name, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold))),
          if (site.rating != null) ...[
            const Icon(Icons.star, color: Colors.amber, size: 22),
            const SizedBox(width: 4),
            Text('${site.rating!.toStringAsFixed(1)} 分', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.amber)),
          ],
        ]),
        const SizedBox(height: 6),
        Text('城市：${site.city}', style: const TextStyle(fontSize: 15, color: AppColors.mutedFg)),
        if (site.latitude != null && site.longitude != null) ...[
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(12),
            child: SizedBox(height: 180, child: _buildMiniMap(site.latitude!, site.longitude!, site.name))),
        ],
        const SizedBox(height: 24),

        // 实用信息卡片
        _buildInfoCard(site),
        const SizedBox(height: 24),

        // 景点介绍
        const Text('景点详情', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Text(site.description ?? '暂无介绍', style: const TextStyle(fontSize: 16, height: 1.8)),
        const SizedBox(height: 24),

        // 操作按钮
        Row(children: [
          Expanded(child: ElevatedButton.icon(
            onPressed: () {
              setState(() {
                if (isAdded) {
                  for (final d in _dayGroups) { d.sites.removeWhere((s) => s.id == site.id); }
                  _dayGroups.removeWhere((d) => d.sites.isEmpty);
                  if (_dayGroups.isEmpty) _dayGroups.add(_DayData(day: 1, title: '行程'));
                } else {
                  if (_dayGroups.isEmpty) _dayGroups.add(_DayData(day: 1, title: '行程'));
                  _dayGroups.last.sites.add(site);
                }
              });
            },
            icon: Icon(isAdded ? Icons.check_circle : Icons.add, size: 18),
            label: Text(isAdded ? '已加入行程' : '加入行程规划', style: const TextStyle(fontSize: 14)),
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: isAdded ? Colors.green : Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white),
          )),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () => _toggleSiteFavorite(context),
            icon: Icon(_siteFavorited ? Icons.bookmark : Icons.bookmark_border, size: 18),
            label: Text(_siteFavorited ? '已收藏' : '收藏', style: const TextStyle(fontSize: 14)),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14),
              foregroundColor: _siteFavorited ? Colors.orange : AppColors.mutedFg),
          ),
        ]),
        const SizedBox(height: 32), const Divider(), const SizedBox(height: 16),

        // 现有评价
        const Text('景点评价', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        _buildReviewsSection(),

        // 写评价
        const SizedBox(height: 24),
        const Text('写下你的评价', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(children: [
          const Text('评分：', style: TextStyle(fontSize: 14)),
          ...List.generate(5, (i) => IconButton(
            icon: Icon(i < _reviewRating ? Icons.star : Icons.star_border,
              color: i < _reviewRating ? Colors.amber : Colors.grey, size: 28),
            onPressed: () => setState(() => _reviewRating = i + 1))),
        ]),
        TextField(controller: _reviewContentCtrl, maxLines: 3,
          decoration: const InputDecoration(hintText: '写下你对这个景点的评价（至少5个字）',
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
            prefixIcon: Icon(Icons.edit_note))),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          onPressed: _submittingReview ? null : () => _submitReview(context),
          icon: _submittingReview ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send, size: 16),
          label: Text(_submittingReview ? '发布中...' : '发布评价'),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
        const SizedBox(height: 40),
    ]));
  }

  Widget _buildInfoCard(SiteModel site) {
    final items = <Widget>[];
    if (site.rating != null) {
      items.add(_infoRow(Icons.star, '评分', '${site.rating!.toStringAsFixed(1)} / 5.0', Colors.amber));
    }
    if (site.recommend != null && site.recommend! > 0) {
      items.add(_infoRow(Icons.trending_up, '热度', '${site.recommend}', Colors.red));
    }
    if (site.openTime != null && site.openTime!.isNotEmpty) {
      items.add(_infoRow(Icons.access_time, '营业时间', site.openTime!, Colors.blue));
    }
    if (site.tel != null && site.tel!.isNotEmpty) {
      items.add(_infoRow(Icons.phone, '电话', site.tel!, AppColors.mutedFg));
    }
    if (site.cost != null && site.cost!.isNotEmpty) {
      items.add(_infoRow(Icons.confirmation_number, '门票', site.cost!, Colors.green));
    }
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('实用信息', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.mutedFg)),
        const SizedBox(height: 8),
        ...items,
      ]));
  }

  Widget _infoRow(IconData icon, String label, String value, Color color) {
    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 16, color: color), const SizedBox(width: 8),
      SizedBox(width: 60, child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.mutedFg))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 13, color: AppColors.foreground))),
    ]));
  }

  Widget _buildReviewsSection() {
    if (_loadingReviews) {
      return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
    }
    final reviews = (_siteReviews?['reviews'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    if (reviews.isEmpty) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('暂无评价，来做第一个评价的人吧！', style: TextStyle(color: AppColors.mutedFg, fontSize: 14)));
    }

    final avg = _siteReviews?['avg_rating'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (avg != null)
        Row(children: [
          const Icon(Icons.star, color: Colors.amber, size: 18), const SizedBox(width: 4),
          Text('共 ${_siteReviews!['total']} 条评价 · 均分 $avg', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        ]),
      const SizedBox(height: 8),
      ...reviews.map((r) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(radius: 14, backgroundColor: Colors.grey.shade300,
          child: Text((r['author'] ?? '?')[0].toUpperCase(), style: const TextStyle(fontSize: 11))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(r['author'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            ...List.generate((r['rating'] ?? 5) as int, (_) => const Icon(Icons.star, size: 12, color: Colors.amber)),
            const Spacer(),
            Text(r['created_at'] ?? '', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
          const SizedBox(height: 4),
          Text(r['content'] ?? '', style: const TextStyle(fontSize: 14)),
        ])),
      ]))),
    ]);
  }

  // ====== 行程画布 ======
  Widget _buildSiteTile(SiteModel site, int index) {
    return Card(key: ValueKey(site.id), margin: const EdgeInsets.only(bottom: 12), elevation: 1,
      child: ListTile(
        leading: CircleAvatar(backgroundColor: AppColors.primary, radius: 14,
          child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontSize: 12))),
        title: Text(site.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), tooltip: "移出行程",
            onPressed: () {
              final siteId = site.id;
              setState(() {
                for (final d in _dayGroups) { d.sites.removeWhere((s) => s.id == siteId); }
                _dayGroups.removeWhere((d) => d.sites.isEmpty);
              });
              _updateRealRoute(); _loadNearbyRestaurants();
            }),
          const Icon(Icons.drag_handle, color: Colors.grey),
        ]),
      ),
    );
  }

  // ====== 分天拖拽列表 ======
  Widget _buildDayGroupedList() {
    final flatItems = <Map<String, dynamic>>[];
    for (var d = 0; d < _dayGroups.length; d++) {
      flatItems.add({"type": "header", "dayIndex": d});
      for (final site in _dayGroups[d].sites) {
        flatItems.add({"type": "site", "site": site, "dayIndex": d});
      }
    }

    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      itemCount: flatItems.length,
      onReorder: (oldIdx, newIdx) {
        setState(() {
          if (oldIdx < newIdx) newIdx -= 1;
          final item = flatItems.removeAt(oldIdx);
          flatItems.insert(newIdx, item);

          // 从 flatItems 重建 dayGroups
          final newGroups = <_DayData>[];
          _DayData? currentGroup;
          for (final fi in flatItems) {
            if (fi["type"] == "header") {
              if (currentGroup != null) newGroups.add(currentGroup);
              final origDay = _dayGroups[fi["dayIndex"] as int];
              currentGroup = _DayData(day: newGroups.length + 1, title: origDay.title);
            } else if (fi["type"] == "site" && currentGroup != null) {
              currentGroup.sites.add(fi["site"] as SiteModel);
            }
          }
          if (currentGroup != null) newGroups.add(currentGroup);
          _dayGroups = newGroups;
          _updateRealRoute(); _loadNearbyRestaurants();
        });
      },
      itemBuilder: (context, index) {
        final fi = flatItems[index];
        if (fi["type"] == "header") {
          final dIdx = fi["dayIndex"] as int;
          final day = _dayGroups.isNotEmpty && dIdx < _dayGroups.length ? _dayGroups[dIdx] : null;
          final dayColor = _colorForDay(dIdx);
          return Container(
            key: ValueKey("header_$dIdx"),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(color: dayColor.withAlpha(20), borderRadius: BorderRadius.circular(8),
              border: Border(left: BorderSide(color: dayColor, width: 4))),
            child: Row(children: [
              Container(width: 12, height: 12, decoration: BoxDecoration(color: dayColor, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(child: GestureDetector(
                onTap: () => _editDayTitle(dIdx),
                child: Text('第${day?.day ?? dIdx+1}天：${day?.title ?? ''}',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: dayColor)))),
              Icon(Icons.edit, size: 12, color: dayColor.withAlpha(120)),
              const SizedBox(width: 8),
              Text('${day?.sites.length ?? 0}个', style: TextStyle(fontSize: 11, color: dayColor.withAlpha(150))),
            ]));
        }
        final site = fi["site"] as SiteModel;
        // 计算每天内序号
        var daySiteIndex = 0;
        for (var j = 0; j <= index; j++) {
          if (flatItems[j]["type"] == "site" && flatItems[j]["dayIndex"] == fi["dayIndex"]) daySiteIndex++;
        }
        return ReorderableDragStartListener(
          key: ValueKey(site.id), index: index,
          child: _buildSiteTile(site, daySiteIndex - 1),
        );
      },
    );
  }

  // ====== 已选餐厅 ======
  Widget _buildCanvasRestaurantSection() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primary.withAlpha(12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.primary.withAlpha(60)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        const Icon(Icons.restaurant_menu, size: 14, color: AppColors.primary),
        const SizedBox(width: 4),
        Text('x${_canvasRestaurants.length}',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary)),
        const SizedBox(width: 4),
        InkWell(onTap: () => _restaurantChipScroll.animateTo(
          (_restaurantChipScroll.offset - 120).clamp(0, _restaurantChipScroll.position.maxScrollExtent),
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut),
          child: const Icon(Icons.arrow_left, size: 16, color: Colors.grey)),
        Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, controller: _restaurantChipScroll,
          child: Row(children: _canvasRestaurants.map((r) => Padding(padding: const EdgeInsets.only(right: 4),
            child: Chip(
              avatar: CircleAvatar(radius: 7, backgroundColor: _ratingColor((r['rating'] ?? 0).toDouble()),
                child: Text(((r['rating'] ?? 0).toDouble()).toStringAsFixed(1),
                  style: const TextStyle(color: Colors.white, fontSize: 6))),
              label: Text(r['name'] ?? '', style: const TextStyle(fontSize: 10)),
              deleteIcon: const Icon(Icons.close, size: 10),
              onDeleted: () => _toggleRestaurantOnCanvas(r),
              backgroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            ))).toList()))),
        InkWell(onTap: () => _restaurantChipScroll.animateTo(
          (_restaurantChipScroll.offset + 120).clamp(0, _restaurantChipScroll.position.maxScrollExtent),
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut),
          child: const Icon(Icons.arrow_right, size: 16, color: Colors.grey)),
        GestureDetector(
          onTap: () => setState(() { _canvasRestaurantIds.clear(); _canvasRestaurants.clear(); }),
          child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.clear_all, size: 14, color: Colors.grey)),
        ),
      ]));
  }

  // ====== 餐厅面板 ======
  Widget _buildRestaurantPanel() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200)),
      child: ExpansionTile(
        initiallyExpanded: false,
        leading: const Icon(Icons.restaurant, color: Colors.orange),
        title: Text('周边美食${_loadingRestaurants ? "" : " (${_nearbyRestaurants.length})"}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        subtitle: _loadingRestaurants ? const Text("正在搜索...", style: TextStyle(fontSize: 11)) : null,
        children: [
          if (_loadingRestaurants)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else if (_nearbyRestaurants.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text("该城市暂无餐厅数据", style: TextStyle(color: Colors.grey)))
          else
            SizedBox(height: 240, child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              itemCount: _nearbyRestaurants.length.clamp(0, 20),
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final r = _nearbyRestaurants[i];
                final rating = (r['rating'] ?? 0).toDouble();
                final nearSite = (r['near_site'] ?? '').toString();
                final distance = r['distance'];
                final hasCoord = r['latitude'] != null && r['longitude'] != null;

                return ListTile(
                  dense: true,
                  onTap: () => _showRestaurantDetail(r),
                  leading: CircleAvatar(radius: 14, backgroundColor: _ratingColor(rating),
                    child: Text(rating > 0 ? rating.toStringAsFixed(1) : '--',
                      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold))),
                  title: Text(r['name'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Row(children: [
                    if (nearSite.isNotEmpty) ...[
                      Icon(Icons.near_me, size: 10, color: AppColors.primary),
                      const SizedBox(width: 2),
                      Flexible(child: Text(nearSite, style: TextStyle(fontSize: 10, color: AppColors.primary),
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                    if (distance != null && distance != -1.0)
                      Text('  ${distance}km', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                  ]),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    InkWell(
                      onTap: () => _toggleRestaurantOnCanvas(r),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _isRestaurantOnCanvas(r['id'] as int? ?? 0)
                              ? AppColors.primary.withAlpha(30)
                              : Colors.grey.withAlpha(20),
                          borderRadius: BorderRadius.circular(6)),
                        child: Icon(
                          _isRestaurantOnCanvas(r['id'] as int? ?? 0) ? Icons.check : Icons.add,
                          size: 16,
                          color: _isRestaurantOnCanvas(r['id'] as int? ?? 0) ? AppColors.primary : Colors.grey)),
                    ),
                    const SizedBox(width: 2),
                    if (hasCoord)
                      InkWell(
                        onTap: () => _showRestaurantOnMap(r),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: Colors.deepOrange.withAlpha(25), borderRadius: BorderRadius.circular(6)),
                          child: const Icon(Icons.location_on, size: 16, color: Colors.deepOrange)),
                      ),
                    const SizedBox(width: 2),
                    InkWell(
                      onTap: () => _showRestaurantDetail(r),
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.chevron_right, size: 16, color: Colors.grey)),
                    ),
                  ]),
                );
              })),
        ]));
  }

  void _clearCanvas() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("清空画布"),
        content: const Text("将清除所有景点、分天和已选餐厅，确定继续？"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消")),
          TextButton(onPressed: () {
            Navigator.pop(ctx);
            setState(() {
              _dayGroups.clear();
              _canvasRestaurantIds.clear();
              _canvasRestaurants.clear();
              _highlightedRestaurantIds.clear();
              _highlightedRestaurantData.clear();
              _selectedSite = null;
            });
          }, child: const Text("清空", style: TextStyle(color: Colors.red))),
        ],
      ),
    );
  }

  void _showRestaurantDetail(Map<String, dynamic> r) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RestaurantDetailPage(data: r, apiService: _apiService)));
  }

  Color _ratingColor(double rating) {
    if (rating >= 4.5) return Colors.red.shade600;
    if (rating >= 4.0) return Colors.orange;
    if (rating >= 3.5) return Colors.amber.shade700;
    return Colors.grey;
  }

  // ====== 地图 Polyline & Marker ======
  static const _dayColors = [
    Color(0xFF2196F3), Color(0xFF4CAF50), Color(0xFF9C27B0),
    Color(0xFFF44336), Color(0xFF009688), Color(0xFFFFC107),
    Color(0xFF3F51B5), Color(0xFFE91E63), Color(0xFF00BCD4),
  ];
  Color _colorForDay(int dayIdx) => _dayColors[dayIdx % _dayColors.length];

  List<Polyline<Object>> _buildDayPolylines() {
    final polylines = <Polyline<Object>>[];
    for (var d = 0; d < _dayGroups.length; d++) {
      final day = _dayGroups[d];
      if (day.routePoints.length >= 2) {
        polylines.add(Polyline(points: day.routePoints, strokeWidth: 5.0, color: _colorForDay(d)));
      }
    }
    return polylines;
  }

  List<Marker> _buildDayMarkers() {
    final markers = <Marker>[];
    for (var d = 0; d < _dayGroups.length; d++) {
      final color = _colorForDay(d);
      for (var i = 0; i < _dayGroups[d].sites.length; i++) {
        final site = _dayGroups[d].sites[i];
        if (site.latitude == null || site.longitude == null) continue;
        markers.add(Marker(
          point: LatLng(site.latitude!, site.longitude!), width: 40, height: 40,
          child: Container(
            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle,
              border: Border.all(color: color, width: 3),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))]),
            child: Center(child: Text('${i + 1}',
              style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12))),
          )));
      }
    }
    return markers;
  }

  void _toggleRestaurantOnCanvas(Map<String, dynamic> r) {
    final id = r['id'] as int?;
    if (id == null) return;
    setState(() {
      if (_canvasRestaurantIds.contains(id)) {
        _canvasRestaurantIds.remove(id);
        _canvasRestaurants.removeWhere((e) => e['id'] == id);
      } else {
        _canvasRestaurantIds.add(id);
        _canvasRestaurants.add(r);
      }
    });
  }

  bool _isRestaurantOnCanvas(int id) => _canvasRestaurantIds.contains(id);

  void _showRestaurantOnMap(Map<String, dynamic> r) {
    final id = r['id'] as int?;
    if (id == null) return;

    if (_highlightedRestaurantIds.contains(id)) {
      setState(() {
        _highlightedRestaurantIds.remove(id);
        _highlightedRestaurantData.remove(id);
      });
      return;
    }

    final lat = r['latitude'];
    final lng = r['longitude'];
    if (lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("该餐厅暂无坐标数据"), duration: Duration(seconds: 2)));
      return;
    }
    setState(() {
      _highlightedRestaurantIds.add(id);
      _highlightedRestaurantData[id] = r;
    });
    _mapController.move(LatLng(lat.toDouble(), lng.toDouble()), 15.0);
  }

  void _clearAllHighlights() => setState(() {
    _highlightedRestaurantIds.clear();
    _highlightedRestaurantData.clear();
  });

  List<Marker> _buildRestaurantMarkers() {
    // 合并高亮 + 已选画布餐厅，去重
    final all = <int, Map<String, dynamic>>{};
    for (final r in _canvasRestaurants) {
      all[r['id']] = r;
    }
    for (final r in _highlightedRestaurantData.values) {
      all[r['id']] = r;
    }

    final markers = <Marker>[];
    for (final r in all.values) {
      final lat = r['latitude'];
      final lng = r['longitude'];
      if (lat == null || lng == null) continue;
      final isCanvas = _canvasRestaurantIds.contains(r['id']);
      markers.add(Marker(
        point: LatLng(lat.toDouble(), lng.toDouble()),
        width: 48, height: 48,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3),
              border: isCanvas ? Border.all(color: AppColors.primary, width: 1.5) : null,
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 2)]),
            child: Text(r['name'] ?? '', style: TextStyle(fontSize: 8, fontWeight: isCanvas ? FontWeight.bold : FontWeight.normal,
              color: isCanvas ? AppColors.primary : Colors.black87),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(height: 2),
          Icon(Icons.restaurant, color: isCanvas ? AppColors.primary : Colors.deepOrange, size: 28,
            shadows: const [Shadow(color: Colors.white, blurRadius: 4)]),
        ])));
    }
    return markers;
  }

  // ====== 画布主视图 ======
  Widget _buildPlanCanvasView() {
    final allSites = _allSites;
    if (allSites.isEmpty) {
      return const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.map_outlined, size: 100, color: Colors.grey), SizedBox(height: 16),
        Text('画布空空如也', style: TextStyle(fontSize: 24, color: Colors.grey)), SizedBox(height: 8),
        Text('快去首页挑选心仪的景点加入行程吧！', style: TextStyle(color: AppColors.mutedFg)),
      ]));
    }

    List<LatLng> routePoints = allSites
        .where((s) => s.latitude != null && s.longitude != null)
        .map((s) => LatLng(s.latitude!, s.longitude!))
        .toList();

    return Row(children: [
      // 左侧控制区
      Expanded(flex: 1, child: Padding(padding: const EdgeInsets.all(16), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(controller: _planTitleController,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          decoration: const InputDecoration(border: InputBorder.none, hintText: "输入行程名称...")),
        const SizedBox(height: 8),
        Row(children: [
          const Text("行程天数：", style: TextStyle(fontSize: 13)),
          _buildDayStepper(), const Spacer(),
          if (_dayGroups.isNotEmpty)
            TextButton(onPressed: () => setState(() {
              _dayGroups = [_DayData(day: 1, title: '行程')..sites.addAll(allSites)];
            }), child: const Text("清除分天", style: TextStyle(fontSize: 11))),
        ]),
        const Divider(),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: allSites.length >= 2 ? _optimizeRoute : null,
            icon: const Icon(Icons.route, size: 16),
            label: const Text("智能优化", style: TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.primary, side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6)))),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: () async {
              final ids = allSites.map((e) => e.id!).toList();
              final dayData = _dayGroups.length <= 1 ? null : _dayGroups.map((d) => {
                'day': d.day, 'title': d.title, 'site_ids': d.sites.map((s) => s.id!).toList()
              }).toList();
              final success = await _apiService.saveTravelPlan(_planTitleController.text, ids,
                isPublic: _isPublic, dayGroups: dayData,
                restaurantIds: _canvasRestaurantIds.toList());
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(success ? "行程已保存" : "保存失败")));
            },
            icon: const Icon(Icons.save_outlined, size: 16),
            label: const Text("保存", style: TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.blue,
              side: const BorderSide(color: Colors.blue), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6))),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: () { _updateRealRoute(); _loadNearbyRestaurants();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("路线和美食已刷新"), duration: Duration(seconds: 1))); },
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text("刷新", style: TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.deepOrange,
              side: const BorderSide(color: Colors.deepOrange), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6))),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: _allSites.isEmpty && _canvasRestaurants.isEmpty ? null : _clearCanvas,
            icon: const Icon(Icons.delete_outline, size: 16),
            label: const Text("清空", style: TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red,
              side: BorderSide(color: Colors.red.shade300), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Checkbox(value: _isPublic, onChanged: (v) => setState(() => _isPublic = v ?? false)),
          const Text("发布到社区", style: TextStyle(fontSize: 12)),
        ]),
        if (_canvasRestaurants.isNotEmpty) ...[
          const SizedBox(height: 6),
          _buildCanvasRestaurantSection(),
        ],
        const SizedBox(height: 6),
        Expanded(child: _dayGroups.length <= 1
            ? _buildFlatList()
            : _buildDayGroupedList()),
        _buildRestaurantPanel(),
      ]))),
      // 右侧地图
      Expanded(flex: 2,
        child: Container(color: Colors.grey.shade200,
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: routePoints.isNotEmpty ? routePoints.first : const LatLng(39.9163, 116.3971),
              initialZoom: 12.0, minZoom: 3.0, maxZoom: 18.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://webrd01.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}',
                userAgentPackageName: 'com.example.cloudtouring',
              ),
              PolylineLayer(polylines: _buildDayPolylines()),
              MarkerLayer(markers: _buildDayMarkers()..addAll(_buildRestaurantMarkers())),
            ],
          ))),
    ]);
  }

  Widget _buildFlatList() {
    final allSites = _allSites;
    return ReorderableListView.builder(
      itemCount: allSites.length,
      onReorder: (oldIndex, newIndex) {
        setState(() {
          if (oldIndex < newIndex) newIndex -= 1;
          final item = allSites.removeAt(oldIndex);
          allSites.insert(newIndex, item);
        });
        _updateRealRoute(); _loadNearbyRestaurants();
      },
      itemBuilder: (context, index) => _buildSiteTile(allSites[index], index),
    );
  }

  // ====== 其他辅助方法 ======
  void _testConnection() async {
    setState(() {});
    await _apiService.pingBackend();
    setState(() {});
  }

  Future<void> _checkSiteFavorited(SiteModel site) async {
    _siteFavorited = false;
    if (site.id == null) return;
    final favs = await _apiService.getFavorites();
    final isFav = favs.any((f) => f['fav_type'] == 'site' && f['site_id'] == site.id);
    if (mounted) setState(() => _siteFavorited = isFav);
  }

  Future<void> _toggleSiteFavorite(BuildContext context) async {
    final site = _selectedSite;
    if (site == null || site.id == null) return;
    await _apiService.toggleSiteFavorite(site.id!);
    if (mounted) {
      setState(() => _siteFavorited = !_siteFavorited);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_siteFavorited ? "已收藏「${site.name}」" : "已取消收藏「${site.name}」")));
    }
  }

  Future<void> _submitReview(BuildContext context) async {
    final site = _selectedSite;
    if (site == null) return;
    final content = _reviewContentCtrl.text.trim();
    if (content.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("评价内容至少5个字"), backgroundColor: Colors.red));
      return;
    }
    setState(() => _submittingReview = true);
    final result = await _apiService.createReview(siteId: site.id!, content: content, rating: _reviewRating);
    if (mounted) {
      setState(() => _submittingReview = false);
      if (result != null) {
        _reviewContentCtrl.clear(); setState(() => _reviewRating = 5);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("评价发布成功")));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("评价发布失败，请检查网络"), backgroundColor: Colors.red));
      }
    }
  }

  @override
  void dispose() {
    for (final c in _scrollControllers.values) { c.dispose(); }
    _restaurantChipScroll.dispose();
    _communityRefresh.dispose();
    _planTitleController.dispose();
    _reviewContentCtrl.dispose();
    super.dispose();
  }

  void _onSearchSelect(int siteId, Map<String, dynamic> data) {
    setState(() { _showSearch = false; _selectedIndex = 0; });
    final loc = data['location'] as Map<String, dynamic>?;
    final site = SiteModel(
      id: siteId,
      name: data['name'] ?? '',
      city: data['city'] ?? '',
      description: data['description'] ?? '',
      picture: data['image_url'] as String?,
      images: _parseImages(data),
      latitude: (loc?['latitude'] as num?)?.toDouble(),
      longitude: (loc?['longitude'] as num?)?.toDouble(),
      rating: (data['rating'] as num?)?.toDouble(),
      recommend: data['recommend'] as int?,
      openTime: data['open_time'] as String?,
      tel: data['tel'] as String?,
      cost: data['cost'] as String?,
    );
    _selectedSite = site;
    _imageIndex = 0;
    _checkSiteFavorited(site);
    _loadSiteReviews(siteId);
    if (mounted) setState(() {});
    // 异步拉取完整详情
    _apiService.getSiteDetail(siteId).then((full) {
      if (full != null && mounted && _selectedSite?.id == siteId) {
        setState(() { _selectedSite = full; });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showSearch) {
      return Scaffold(
        appBar: AppBar(backgroundColor: AppColors.primary,
          leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => setState(() => _showSearch = false)),
          title: const Text("搜索景点", style: TextStyle(color: Colors.white))),
        body: Center(child: SizedBox(width: 600, child: SearchOverlay(apiService: _apiService, onSelectSite: _onSearchSelect))));
    }
    return Scaffold(body: Row(children: [
      NavigationRail(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (int index) {
          setState(() { _selectedIndex = index; });
          if (index == 0) _loadHomeData();
          else if (index == 1) { _planCanvasKey++; _updateRealRoute(); _loadNearbyRestaurants(); }
          if (index == 2) _communityRefresh.value++;
        },
        labelType: NavigationRailLabelType.all,
        destinations: const [
          NavigationRailDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: Text('首页')),
          NavigationRailDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: Text('行程')),
          NavigationRailDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: Text('广场')),
          NavigationRailDestination(icon: Icon(Icons.people_outlined), selectedIcon: Icon(Icons.people), label: Text('好友')),
          NavigationRailDestination(icon: Icon(Icons.smart_toy_outlined), selectedIcon: Icon(Icons.smart_toy), label: Text('AI伴游')),
        ]),
      const VerticalDivider(thickness: 1, width: 1),
      Expanded(child: Column(children: [
        _buildUserHeader(), const Divider(height: 1),
        Expanded(child: _buildMainContent()),
      ])),
    ]));
  }

  void _openProfile() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(apiService: _apiService)));
  }

  Widget _buildUserHeader() {
    final auth = context.watch<AuthProvider>();
    return Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), color: Colors.white,
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        IconButton(icon: const Icon(Icons.search, size: 20, color: AppColors.primary), tooltip: "搜索景点 (Ctrl+F)",
          onPressed: () => setState(() => _showSearch = true)),
        const SizedBox(width: 4),
        InkWell(onTap: _openProfile, borderRadius: BorderRadius.circular(20), child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.account_circle, size: 22, color: AppColors.primary), const SizedBox(width: 6),
            Text(auth.username ?? '', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w500)),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down, size: 18, color: AppColors.secondary),
          ]))),
        const SizedBox(width: 12),
        InkWell(onTap: () => auth.logout(), child: const Text('退出登录', style: TextStyle(fontSize: 12, color: Colors.grey))),
      ]));
  }
}

// ====== 餐厅详情页 ======
class RestaurantDetailPage extends StatefulWidget {
  final Map<String, dynamic> data;
  final ApiService apiService;
  const RestaurantDetailPage({super.key, required this.data, required this.apiService});

  @override
  State<RestaurantDetailPage> createState() => _RestaurantDetailPageState();
}

class _RestaurantDetailPageState extends State<RestaurantDetailPage> {
  late Map<String, dynamic> _data;
  List<Map<String, dynamic>> _reviews = [];
  bool _loadingReviews = true;
  bool _loadingData = false;
  int _reviewRating = 5;
  final _reviewCtrl = TextEditingController();
  bool _submitting = false;

  static String _s(dynamic v) => (v ?? '').toString();

  int get _restaurantId => _data['id'] as int;

  @override
  void initState() {
    super.initState();
    _data = widget.data;
    _loadReviews();
    _ensureFullData();
  }

  Future<void> _ensureFullData() async {
    if (_data['address'] != null && (_data['address'] as String).isNotEmpty) return;
    setState(() => _loadingData = true);
    final detail = await widget.apiService.getRestaurantDetail(_restaurantId);
    if (detail != null && mounted) {
      setState(() {
        _data = {
          'id': detail.id, 'name': detail.name, 'rating': detail.rating,
          'address': detail.address, 'distance': detail.distance, 'near_site': detail.nearSite,
          'cost': detail.cost, 'tag': detail.tag, 'open_time': detail.openTime,
          'tel': detail.tel, 'photos': detail.photos, 'business_area': detail.businessArea,
          'latitude': detail.latitude, 'longitude': detail.longitude,
        };
        _loadingData = false;
      });
    }
  }

  @override
  void dispose() {
    _reviewCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadReviews() async {
    final reviews = await widget.apiService.getRestaurantReviews(_restaurantId);
    if (mounted) setState(() { _reviews = reviews; _loadingReviews = false; });
  }

  Future<void> _submitReview() async {
    final text = _reviewCtrl.text.trim();
    if (text.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("评价至少3个字")),
      );
      return;
    }
    setState(() => _submitting = true);
    final result = await widget.apiService.addRestaurantReview(_restaurantId, text, _reviewRating);
    if (mounted) {
      setState(() => _submitting = false);
      if (result != null) {
        _reviewCtrl.clear();
        _reviewRating = 5;
        _reviews.insert(0, {
          "id": result['id'],
          "author": "我",
          "content": text,
          "rating": _reviewRating,
          "created_at": "刚刚",
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("评价发布成功")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final name = _s(data['name']);
    final rating = data['rating'];
    final cost = _s(data['cost']);
    final addr = _s(data['address']);
    final openTime = _s(data['open_time']);
    final tel = _s(data['tel']);
    final bizArea = _s(data['business_area']);
    final nearSite = _s(data['near_site']);
    final distance = data['distance'];
    final tagStr = _s(data['tag']);
    final tags = tagStr.split(';').where((t) => t.trim().isNotEmpty).toList();

    final photos = <String>[];
    final p = data['photos'];
    if (p is List) photos.addAll(p.map((e) => e.toString()));

    return Scaffold(
      appBar: AppBar(
        title: Text(name.isNotEmpty ? name : '餐厅详情'),
        backgroundColor: Colors.deepOrange, foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(child: SizedBox(width: 480, child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            // 照片轮播
            if (photos.isNotEmpty)
              SizedBox(height: 240, child: PageView.builder(
                itemCount: photos.length,
                itemBuilder: (_, i) => ClipRRect(borderRadius: BorderRadius.circular(12),
                  child: Image.network(photos[i], fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade200,
                      child: const Icon(Icons.restaurant, size: 72, color: Colors.grey)))),
              )),
            const SizedBox(height: 20),
            // 评分 + 人均 + 商圈
            Row(children: [
              if (rating != null)
                _InfoChip(Icons.star, '$rating 分', Colors.amber.shade700),
              if (rating != null) const SizedBox(width: 12),
              if (cost.isNotEmpty)
                _InfoChip(Icons.attach_money, cost, Colors.red.shade700),
              if (cost.isNotEmpty) const SizedBox(width: 12),
              if (bizArea.isNotEmpty)
                _InfoChip(Icons.location_city, bizArea, Colors.blue.shade700),
            ]),
            // 标签
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 4, children: tags.map((t) =>
                Chip(label: Text(t, style: const TextStyle(fontSize: 12)),
                  backgroundColor: Colors.orange.shade50,
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: Colors.orange.shade200))).toList()),
            ],
            const SizedBox(height: 24),
            const Text('详细信息', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (addr.isNotEmpty) _DetailRow(Icons.location_on, '地址', addr),
            if (openTime.isNotEmpty) _DetailRow(Icons.access_time, '营业时间', openTime),
            if (tel.isNotEmpty) _DetailRow(Icons.phone, '电话', tel),
            if (nearSite.isNotEmpty)
              _DetailRow(Icons.near_me, '临近景点', '$nearSite · ${distance ?? '?'}km'),

            // ====== 评价区域 ======
            const SizedBox(height: 32), const Divider(), const SizedBox(height: 16),
            const Text('餐厅评价', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            // 写评价
            const Text('写下你的评价', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Row(children: [
              const Text('评分：', style: TextStyle(fontSize: 14)),
              ...List.generate(5, (i) => IconButton(
                icon: Icon(i < _reviewRating ? Icons.star : Icons.star_border,
                  color: i < _reviewRating ? Colors.amber : Colors.grey, size: 26),
                onPressed: () => setState(() => _reviewRating = i + 1))),
            ]),
            TextField(controller: _reviewCtrl, maxLines: 3,
              decoration: const InputDecoration(
                hintText: '写下你对这家餐厅的评价（至少3个字）',
                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                prefixIcon: Icon(Icons.edit_note))),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _submitting ? null : _submitReview,
              icon: _submitting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send, size: 16),
              label: Text(_submitting ? '发布中...' : '发布评价'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            ),
            // 已有评价
            const SizedBox(height: 24),
            if (_loadingReviews)
              const Center(child: CircularProgressIndicator())
            else if (_reviews.isEmpty)
              const Center(child: Text("暂无评价，来做第一个评价的人吧！", style: TextStyle(color: Colors.grey)))
            else
              ...List.generate(_reviews.length, (i) {
                final r = _reviews[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(padding: const EdgeInsets.all(14), child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          CircleAvatar(radius: 14, backgroundColor: Colors.orange.shade100,
                            child: Text((r['author'] ?? '?')[0].toUpperCase(),
                              style: TextStyle(fontSize: 12, color: Colors.orange.shade700, fontWeight: FontWeight.bold))),
                          const SizedBox(width: 8),
                          Text(r['author'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          const Spacer(),
                          ...List.generate(r['rating'] ?? 5, (_) => const Icon(Icons.star, size: 14, color: Colors.amber)),
                          const SizedBox(width: 8),
                          Text(r['created_at'] ?? '', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        ]),
                        const SizedBox(height: 8),
                        Text(r['content'] ?? '', style: const TextStyle(fontSize: 14)),
                      ],
                    )),
                  ),
                );
              }),
            const SizedBox(height: 20),
          ]))),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _InfoChip(this.icon, this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w500)),
      ]));
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _DetailRow(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: Colors.grey.shade600),
        const SizedBox(width: 10),
        Text('$label  ', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ]));
  }
}
