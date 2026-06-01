import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';
import 'community_screen.dart';

class FavoriteScreen extends StatefulWidget {
  final ApiService apiService;
  final void Function(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds])? onImportToCanvas;

  const FavoriteScreen({
    super.key,
    required this.apiService,
    this.onImportToCanvas,
  });

  @override
  State<FavoriteScreen> createState() => _FavoriteScreenState();
}

class _FavoriteScreenState extends State<FavoriteScreen> with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _planItems = [];
  List<Map<String, dynamic>> _siteItems = [];
  List<Map<String, dynamic>> _travItems = [];
  bool _loading = true;
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final items = await widget.apiService.getFavorites();
    if (mounted) {
      setState(() {
        _planItems = items.where((f) => (f['fav_type'] ?? 'plan') == 'plan').toList();
        _siteItems = items.where((f) => f['fav_type'] == 'site').toList();
        _travItems = items.where((f) => f['fav_type'] == 'travelogue').toList();
        _loading = false;
      });
    }
  }

  Future<void> _importPlan(Map<String, dynamic> item) async {
    final planId = item['plan_id'] as int;
    final detail = await widget.apiService.getPlanDetail(planId);
    if (detail != null && widget.onImportToCanvas != null && mounted) {
      final cd = detail['canvas_data'] ?? {};
      final ids = List<int>.from(cd['ordered_sites'] ?? []);
      final days = List<Map<String, dynamic>>.from(cd['day_groups'] ?? []);
      final restaurantIds = (cd['restaurant_ids'] as List?)?.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList();
      if (ids.isNotEmpty) {
        Navigator.of(context).pop();
        widget.onImportToCanvas!(ids, days, (restaurantIds != null && restaurantIds.isNotEmpty) ? restaurantIds : null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("已导入「${item['title']}」到画布")),
        );
      }
    }
  }

  Future<void> _importSite(Map<String, dynamic> item) async {
    final siteId = item['site_id'] as int;
    if (widget.onImportToCanvas != null && mounted) {
      Navigator.of(context).pop();
      widget.onImportToCanvas!([siteId]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("已导入「${item['site_name']}」到画布")),
      );
    }
  }

  void _openTravelogue(Map<String, dynamic> item) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TravelogueDetailPage(
        apiService: widget.apiService,
        travelogueId: item['travelogue_id'] as int,
        title: item['title'] ?? '',
        onImportToCanvas: widget.onImportToCanvas,
      ),
    ));
  }

  Future<void> _deletePlan(int index) async {
    final item = _planItems[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("取消收藏"),
        content: Text("确定取消收藏路线「${item['title']}」吗？"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("取消")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("删除")),
        ],
      ),
    );
    if (ok == true) {
      await widget.apiService.toggleFavorite(item['plan_id'] as int);
      _load();
    }
  }

  Future<void> _deleteSite(int index) async {
    final item = _siteItems[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("取消收藏"),
        content: Text("确定取消收藏景点「${item['site_name']}」吗？"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("取消")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("删除")),
        ],
      ),
    );
    if (ok == true) {
      await widget.apiService.toggleSiteFavorite(item['site_id'] as int);
      _load();
    }
  }

  Future<void> _deleteTrav(int index) async {
    final item = _travItems[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("取消收藏"),
        content: Text("确定取消收藏游记「${item['title']}」吗？"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("取消")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("删除")),
        ],
      ),
    );
    if (ok == true) {
      await widget.apiService.toggleTravelogueFavorite(item['travelogue_id'] as int);
      _load();
    }
  }

  Future<void> _onReorder(List<Map<String, dynamic>> list, int oldIndex, int newIndex) async {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final item = list.removeAt(oldIndex);
      list.insert(newIndex, item);
    });
    final orders = <Map<String, int>>[];
    int offset = 0;
    for (int i = 0; i < _planItems.length; i++) {
      orders.add({"fav_id": _planItems[i]['fav_id'] as int, "sort_order": offset++});
    }
    for (int i = 0; i < _siteItems.length; i++) {
      orders.add({"fav_id": _siteItems[i]['fav_id'] as int, "sort_order": offset++});
    }
    for (int i = 0; i < _travItems.length; i++) {
      orders.add({"fav_id": _travItems[i]['fav_id'] as int, "sort_order": offset++});
    }
    await widget.apiService.reorderFavorites(orders);
  }

  Widget _buildStars(double? rating) {
    if (rating == null) return const SizedBox.shrink();
    final r = rating.round();
    return Row(mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) => Icon(
        i < r ? Icons.star : Icons.star_border,
        size: 14, color: i < r ? Colors.amber : Colors.grey.shade300,
      )));
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withAlpha(26), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500)),
    );
  }

  Widget _buildPlanCard(Map<String, dynamic> item, int i) {
    return Card(
      key: ValueKey(item['fav_id']),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ReorderableDragStartListener(index: i,
          child: const Padding(padding: EdgeInsets.only(top: 8, right: 8), child: Icon(Icons.drag_handle, color: Colors.grey))),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.map, color: AppColors.primary, size: 18), const SizedBox(width: 8),
            Expanded(child: Text(item['title'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            _buildBadge('${item['day_count'] ?? 1}天', AppColors.primary),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            _buildBadge('${item['site_count'] ?? 0}景点', Colors.blue), const SizedBox(width: 8),
            Text(item['author'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ]),
          if ((item['site_names'] as List?)?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text((item['site_names'] as List).join(' → '),
                style: const TextStyle(fontSize: 12, color: AppColors.mutedFg), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 4), Text(item['created_at'] ?? '', style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ])),
        Column(children: [
          IconButton(icon: const Icon(Icons.file_download, color: AppColors.primary, size: 20), tooltip: "导入路线到画布", onPressed: () => _importPlan(item)),
          IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18), onPressed: () => _deletePlan(i)),
        ]),
      ])),
    );
  }

  Widget _buildSiteCard(Map<String, dynamic> item, int i) {
    final imageUrl = item['site_image'] as String?;
    return Card(
      key: ValueKey(item['fav_id']),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Colors.orange, width: 1.5)),
      child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ReorderableDragStartListener(index: i,
          child: const Padding(padding: EdgeInsets.only(top: 8, right: 8), child: Icon(Icons.drag_handle, color: Colors.grey))),
        ClipRRect(borderRadius: BorderRadius.circular(8),
          child: SizedBox(width: 56, height: 56,
            child: imageUrl != null && imageUrl.isNotEmpty
                ? Image.network(imageUrl, fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(color: Colors.orange.shade50, child: const Icon(Icons.location_on, color: Colors.orange, size: 24)))
                : Container(color: Colors.orange.shade50, child: const Icon(Icons.location_on, color: Colors.orange, size: 24)))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(item['site_name'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            _buildStars(item['rating']?.toDouble()),
          ]),
          const SizedBox(height: 6),
          Text(item['site_city'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          if ((item['site_desc'] as String?)?.isNotEmpty == true)
            Text(item['site_desc'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 4), Text(item['created_at'] ?? '', style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ])),
        Column(children: [
          IconButton(icon: const Icon(Icons.add_location_alt, color: AppColors.primary, size: 20), tooltip: "导入景点到画布", onPressed: () => _importSite(item)),
          IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18), onPressed: () => _deleteSite(i)),
        ]),
      ])),
    );
  }

  Widget _buildTravCard(Map<String, dynamic> item, int i) {
    return Card(
      key: ValueKey(item['fav_id']),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: AppColors.secondary, width: 1.5)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTravelogue(item),
        child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ReorderableDragStartListener(index: i,
            child: const Padding(padding: EdgeInsets.only(top: 8, right: 8), child: Icon(Icons.drag_handle, color: Colors.grey))),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.article, color: AppColors.primary, size: 18), const SizedBox(width: 8),
              Expanded(child: Text(item['title'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 6),
            Text(item['author'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            Text(item['content'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            if (item['plan_title'] != null)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text("行程: ${item['plan_title']}", style: const TextStyle(fontSize: 11, color: AppColors.primary))),
            const SizedBox(height: 2), Text(item['created_at'] ?? '', style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ])),
          Column(children: [
            IconButton(icon: const Icon(Icons.open_in_new, color: AppColors.primary, size: 20), tooltip: "查看游记", onPressed: () => _openTravelogue(item)),
            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18), onPressed: () => _deleteTrav(i)),
          ]),
        ])),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("我的收藏"),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        bottom: _loading ? null : TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: [
            Tab(text: "路线 (${_planItems.length})"),
            Tab(text: "景点 (${_siteItems.length})"),
            Tab(text: "游记 (${_travItems.length})"),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [_buildPlanTab(), _buildSiteTab(), _buildTravTab()],
            ),
    );
  }

  Widget _buildPlanTab() => _buildTabContent(_planItems, Icons.map_outlined, "暂无路线收藏", "在社区广场点击收藏按钮添加", _buildPlanCard, AppColors.primary);
  Widget _buildSiteTab() => _buildTabContent(_siteItems, Icons.location_on_outlined, "暂无景点收藏", "在景点详情页点击收藏按钮添加", _buildSiteCard, Colors.orange);
  Widget _buildTravTab() => _buildTabContent(_travItems, Icons.article_outlined, "暂无游记收藏", "在游记详情页点击收藏按钮添加", _buildTravCard, AppColors.primary);

  Widget _buildTabContent(
    List<Map<String, dynamic>> items,
    IconData emptyIcon,
    String emptyTitle,
    String emptySubtitle,
    Widget Function(Map<String, dynamic>, int) cardBuilder,
    Color proxyColor,
  ) {
    if (items.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(emptyIcon, size: 64, color: Colors.grey.shade300),
        const SizedBox(height: 16),
        Text(emptyTitle, style: const TextStyle(fontSize: 16, color: Colors.grey)),
        const SizedBox(height: 8),
        Text(emptySubtitle, style: const TextStyle(color: AppColors.mutedFg, fontSize: 13)),
      ]));
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      onReorder: (oldIndex, newIndex) => _onReorder(items, oldIndex, newIndex),
      buildDefaultDragHandles: false,
      proxyDecorator: (child, _, _2) => Material(
        elevation: 6, borderRadius: BorderRadius.circular(12),
        color: proxyColor.withAlpha(25), child: child,
      ),
      itemBuilder: (_, i) => cardBuilder(items[i], i),
    );
  }
}
