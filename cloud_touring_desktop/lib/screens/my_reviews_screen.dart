import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';
import 'community_screen.dart';
import 'main_layout.dart';

class MyReviewsScreen extends StatefulWidget {
  final ApiService apiService;
  final void Function(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds])? onImportToCanvas;

  const MyReviewsScreen({super.key, required this.apiService, this.onImportToCanvas});

  @override
  State<MyReviewsScreen> createState() => _MyReviewsScreenState();
}

class _MyReviewsScreenState extends State<MyReviewsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  final Set<int> _selectedSiteIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await widget.apiService.getMyActivity();
    if (mounted) setState(() { _items = data?['items']?.cast<Map<String, dynamic>>() ?? []; _loading = false; });
  }

  void _toggleSite(int siteId) {
    setState(() {
      if (_selectedSiteIds.contains(siteId)) { _selectedSiteIds.remove(siteId); } else { _selectedSiteIds.add(siteId); }
    });
  }

  void _openItem(Map<String, dynamic> item) {
    final type = item['type'] ?? '';
    final targetId = item['target_id'] as int? ?? 0;
    if (targetId == 0) return;

    switch (type) {
      case 'plan_comment':
      case 'plan_like':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlanDetailPage(
          apiService: widget.apiService, planId: targetId, title: item['target_name'] ?? '')));
        break;
      case 'trav_comment':
      case 'trav_like':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => TravelogueDetailPage(
          apiService: widget.apiService, travelogueId: targetId, title: item['target_name'] ?? '', onImportToCanvas: widget.onImportToCanvas)));
        break;
      case 'site_review':
        _toggleSite(targetId);
        break;
      case 'restaurant_review':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => RestaurantDetailPage(
          data: {'id': targetId, 'name': item['target_name'] ?? ''},
          apiService: widget.apiService,
        )));
        break;
    }
  }

  Future<void> _importSelected() async {
    if (_selectedSiteIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("请先勾选要导入的景点")));
      return;
    }
    if (widget.onImportToCanvas != null && mounted) {
      Navigator.of(context).pop();
      widget.onImportToCanvas!(_selectedSiteIds.toList());
    }
  }

  IconData _typeIcon(String type) => switch (type) {
    'site_review' => Icons.rate_review, 'plan_comment' => Icons.forum, 'trav_comment' => Icons.article,
    'plan_like' => Icons.favorite, 'trav_like' => Icons.favorite_border,
    'restaurant_review' => Icons.restaurant, _ => Icons.circle,
  };
  Color _typeColor(String type) => switch (type) {
    'site_review' => Colors.amber, 'plan_comment' => AppColors.primary, 'trav_comment' => Colors.orange,
    'plan_like' => Colors.red, 'trav_like' => Colors.pink,
    'restaurant_review' => Colors.deepOrange, _ => Colors.grey,
  };
  String _typeLabel(String type) => switch (type) {
    'site_review' => '评价了景点', 'plan_comment' => '评论了行程', 'trav_comment' => '评论了游记',
    'plan_like' => '赞了行程', 'trav_like' => '赞了游记',
    'restaurant_review' => '评价了餐厅', _ => type,
  };

  @override
  Widget build(BuildContext context) {
    final siteReviewIds = _items.where((i) => i['type'] == 'site_review').map((i) => i['target_id'] as int).toSet();
    return Scaffold(
      appBar: AppBar(
        title: const Text("我的活动"),
        backgroundColor: AppColors.primary, foregroundColor: Colors.white,
        actions: [
          if (siteReviewIds.isNotEmpty)
            TextButton.icon(
              onPressed: _selectedSiteIds.isEmpty ? null : _importSelected,
              icon: const Icon(Icons.add_location_alt, color: Colors.white, size: 18),
              label: Text("导入选中${_selectedSiteIds.isEmpty ? '' : '(${_selectedSiteIds.length})'}", style: TextStyle(color: _selectedSiteIds.isEmpty ? Colors.white38 : Colors.white, fontSize: 13)),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.history, size: 72, color: Colors.grey),
                  SizedBox(height: 16), Text("暂无活动记录", style: TextStyle(fontSize: 18, color: Colors.grey)),
                  SizedBox(height: 8), Text("评价景点、评论游记后即可在此查看", style: TextStyle(color: AppColors.mutedFg, fontSize: 13)),
                ]))
              : RefreshIndicator(onRefresh: _load, child: ListView.builder(padding: const EdgeInsets.all(16), itemCount: _items.length, itemBuilder: (_, i) {
                  final item = _items[i];
                  final type = item['type'] ?? '';
                  final isSiteReview = type == 'site_review';
                  final siteId = item['target_id'] as int? ?? 0;
                  final isSelected = _selectedSiteIds.contains(siteId);

                  return Card(margin: const EdgeInsets.only(bottom: 10), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                    side: isSiteReview && isSelected ? const BorderSide(color: AppColors.primary, width: 2) : BorderSide.none),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _openItem(item),
                      child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(width: 36, height: 36, decoration: BoxDecoration(color: _typeColor(type).withAlpha(25), borderRadius: BorderRadius.circular(8)),
                          child: Icon(_typeIcon(type), size: 18, color: _typeColor(type))),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: _typeColor(type).withAlpha(25), borderRadius: BorderRadius.circular(4)),
                              child: Text(_typeLabel(type), style: TextStyle(fontSize: 10, color: _typeColor(type)))),
                            const SizedBox(width: 8),
                            Expanded(child: Text(item['target_name'] ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ]),
                          if (item['content'] != null && (item['content'] as String).isNotEmpty)
                            Padding(padding: const EdgeInsets.only(top: 4), child: Text(item['content'] as String, style: const TextStyle(fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis)),
                          if (item['rating'] != null) ...[
                            const SizedBox(height: 4),
                            Row(children: List.generate(item['rating'] as int, (_) => const Icon(Icons.star, size: 12, color: Colors.amber))),
                          ],
                          const SizedBox(height: 2),
                          Text(item['created_at'] ?? '', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                        ])),
                        if (isSiteReview)
                          Checkbox(value: isSelected, activeColor: AppColors.primary, onChanged: (_) => _toggleSite(siteId), visualDensity: VisualDensity.compact),
                      ])),
                    ));
                })),
    );
  }
}
