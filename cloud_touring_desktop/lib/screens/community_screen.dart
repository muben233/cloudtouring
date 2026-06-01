import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';
import 'publish_screen.dart';

class CommunityScreen extends StatefulWidget {
  final ApiService apiService;
  final void Function(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds])? onImportToCanvas;
  final ValueNotifier<int> refreshSignal;

  const CommunityScreen({
    super.key,
    required this.apiService,
    this.onImportToCanvas,
    required this.refreshSignal,
  });

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  int _page = 1;
  int _total = 0;
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadFeed();
    _loadFavorites();
    _scrollCtrl.addListener(_onScroll);
    widget.refreshSignal.addListener(_onRefreshSignal);
  }

  @override
  void dispose() {
    widget.refreshSignal.removeListener(_onRefreshSignal);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onRefreshSignal() {
    _page = 1;
    _loadFeed();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 200) {
      if (!_loading && _items.length < _total) {
        _page++;
        _loadFeed();
      }
    }
  }

  Future<void> _loadFeed() async {
    setState(() => _loading = true);
    final data = await widget.apiService.getCommunityFeed(page: _page);
    if (data != null && mounted) {
      setState(() {
        final newItems = List<Map<String, dynamic>>.from(data['items'] ?? []);
        if (_page == 1) {
          _items = newItems;
        } else {
          _items.addAll(newItems);
        }
        _total = data['total'] ?? 0;
        _loading = false;
      });
    }
  }

  final Set<int> _favoritedIds = {};

  Future<void> _loadFavorites() async {
    final favs = await widget.apiService.getFavorites();
    if (!mounted) return;
    final ids = <int>{};
    for (final f in favs) {
      if (f['fav_type'] == 'plan') {
        ids.add(f['plan_id'] as int);
      }
    }
    if (mounted) setState(() => _favoritedIds.addAll(ids));
  }

  Future<void> _toggleFav(int index) async {
    final item = _items[index];
    if (item['item_type'] != 'plan') return;
    final planId = item['plan_id'] as int;
    final ok = await widget.apiService.toggleFavorite(planId);
    if (ok && mounted) {
      setState(() {
        if (_favoritedIds.contains(planId)) {
          _favoritedIds.remove(planId);
        } else {
          _favoritedIds.add(planId);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_favoritedIds.contains(planId) ? "已收藏" : "已取消收藏")),
      );
    }
  }

  Future<void> _toggleLike(int index) async {
    final item = _items[index];
    if (item['item_type'] != 'plan') return;
    final planId = item['plan_id'] as int;
    final ok = await widget.apiService.toggleLike(planId);
    if (ok && mounted) {
      setState(() {
        item['liked'] = !(item['liked'] ?? false);
        item['like_count'] = (item['like_count'] ?? 0) + (item['liked'] ? 1 : -1);
      });
    }
  }

  void _openDetail(Map<String, dynamic> item) async {
    if (item['item_type'] == 'travelogue') {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TravelogueDetailPage(
          apiService: widget.apiService,
          travelogueId: item['id'] as int,
          title: item['title'] ?? '',
          onImportToCanvas: widget.onImportToCanvas,
        ),
      ));
      return;
    }

    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => PlanDetailPage(
          apiService: widget.apiService,
          planId: item['plan_id'],
          title: item['title'] ?? '',
        ),
      ),
    );
    if (result != null && widget.onImportToCanvas != null) {
      final siteIds = (result['ordered_sites'] as List?)?.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList() ?? [];
      final dayGroups = result['day_groups'] as List?;
      final restaurantIds = (result['restaurant_ids'] as List?)?.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList();
      widget.onImportToCanvas!(siteIds,
          dayGroups != null && dayGroups.isNotEmpty
              ? List<Map<String, dynamic>>.from(dayGroups)
              : null,
          (restaurantIds != null && restaurantIds.isNotEmpty) ? restaurantIds : null);
    }
  }

  Future<void> _publishPlan() async {
    final plans = await widget.apiService.getMyPlans();
    if (!mounted) return;
    if (plans.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("暂无保存的行程")),
      );
      return;
    }
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("选择要发布的行程"),
        content: SizedBox(
          width: 300, height: 400,
          child: ListView.builder(
            itemCount: plans.length,
            itemBuilder: (_, i) {
              final p = plans[i];
              return ListTile(
                leading: const Icon(Icons.map, color: AppColors.primary),
                title: Text(p['title'] ?? ''),
                subtitle: Text(p['created_at'] ?? ''),
                onTap: () => Navigator.pop(ctx, p),
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消"))],
      ),
    );
    if (selected != null) {
      final planId = selected['plan_id'] as int;
      final ok = await widget.apiService.publishPlan(planId);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("行程已发布到社区")),
        );
        _page = 1;
        _loadFeed();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle(
      style: const TextStyle(color: AppColors.foreground),
      child: Stack(
        children: [
          Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              child: const Text("社区广场",
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.foreground)),
            ),
            Expanded(
              child: _loading && _items.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? const Center(
                          child: Text("暂无公开游记，快去分享你的行程吧！",
                              style: TextStyle(color: Colors.grey, fontSize: 16)))
                      : RefreshIndicator(
                          onRefresh: () async {
                            _page = 1;
                            await _loadFeed();
                          },
                          child: ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            itemCount: _items.length + (_loading ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i >= _items.length) {
                                return const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: Center(child: CircularProgressIndicator()),
                                );
                              }
                              return _buildFeedCard(_items[i], i);
                            },
                          ),
                        ),
            ),
          ],
        ),
        Positioned(
          right: 20,
          bottom: 20,
          child: FloatingActionButton(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            onPressed: () => _showPublishSheet(context),
            child: const Icon(Icons.add),
          ),
        ),
        ],
      ),
    );
  }

  void _showPublishSheet(BuildContext ctx) {
    showModalBottomSheet(
      context: ctx,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("发布", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ListTile(
                leading: const CircleAvatar(backgroundColor: AppColors.primary, child: Icon(Icons.edit, color: Colors.white)),
                title: const Text("发布游记"),
                subtitle: const Text("写下你的旅行故事，支持语音输入"),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(this.context).push(
                    MaterialPageRoute(builder: (_) => PublishScreen(apiService: widget.apiService)),
                  ).then((v) {
                    if (v == true) { _page = 1; _loadFeed(); }
                  });
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Colors.blue, child: Icon(Icons.map, color: Colors.white)),
                title: const Text("发布行程"),
                subtitle: const Text("从我的行程中选择并公开"),
                onTap: () {
                  Navigator.pop(ctx);
                  _publishPlan();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeedCard(Map<String, dynamic> item, int index) {
    final isTravelogue = item['item_type'] == 'travelogue';

    if (isTravelogue) {
      return _buildTravelogueCard(item);
    }

    final sites = List<String>.from(item['site_names'] ?? []);
    final liked = item['liked'] ?? false;
    final likeCount = item['like_count'] ?? 0;
    final commentCount = item['comment_count'] ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题行
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: Color(0xFFB2DFDB),
                    child: Text(
                      (item['author'] ?? '?')[0].toUpperCase(),
                      style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['title'] ?? '',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.foreground)),
                        Text(item['author'] ?? '',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                  Text(item['created_at'] ?? '',
                      style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
              const SizedBox(height: 12),
              // 路线预览标签
              if (sites.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: sites.map((s) {
                    return Chip(
                      label: Text(s, style: const TextStyle(fontSize: 11, color: AppColors.foreground)),
                      backgroundColor: AppColors.background,
                      side: BorderSide(color: Color(0xFFB2DFDB)),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: EdgeInsets.zero,
                    );
                  }).toList(),
                ),
              if (sites.isEmpty)
                Text("${item['site_count'] ?? 0} 个景点",
                    style: const TextStyle(color: AppColors.mutedFg, fontSize: 13)),
              if ((item['day_count'] ?? 0) > 1)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text("${item['day_count']}天行程",
                      style: TextStyle(fontSize: 11, color: AppColors.primary)),
                ),
              const SizedBox(height: 14),
              // 底部操作栏
              Row(
                children: [
                  InkWell(
                    onTap: () => _toggleLike(index),
                    child: Row(
                      children: [
                        Icon(
                          liked ? Icons.favorite : Icons.favorite_border,
                          size: 18,
                          color: liked ? Colors.red : Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text('$likeCount',
                            style: TextStyle(
                                fontSize: 13,
                                color: liked ? Colors.red : Colors.grey)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Icon(Icons.chat_bubble_outline,
                      size: 18, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Text('$commentCount',
                      style:
                          TextStyle(fontSize: 13, color: Colors.grey.shade500)),
                  const SizedBox(width: 24),
                  InkWell(
                    onTap: () => _toggleFav(index),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _favoritedIds.contains(item['plan_id'])
                              ? Icons.bookmark
                              : Icons.bookmark_border,
                          size: 20,
                          color: _favoritedIds.contains(item['plan_id'])
                              ? Colors.orange
                              : Colors.grey.shade500,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '收藏',
                          style: TextStyle(
                            fontSize: 13,
                            color: _favoritedIds.contains(item['plan_id'])
                                ? Colors.orange
                                : Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () => _openDetail(item),
                    child: const Text("查看详情 →",
                        style: TextStyle(fontSize: 13, color: AppColors.primary)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTravelogueCard(Map<String, dynamic> item) {
    final content = item['content'] ?? '';
    final planTitle = item['plan_title'] as String?;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.orange.shade100,
                    child: Text(
                      (item['author'] ?? '?')[0].toUpperCase(),
                      style: TextStyle(color: Colors.orange.shade700, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.article, size: 16, color: Colors.orange),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(item['title'] ?? '',
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.foreground)),
                            ),
                          ],
                        ),
                        Text(item['author'] ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                  Text(item['created_at'] ?? '', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
              const SizedBox(height: 12),
              Text(content, maxLines: 4, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.5)),
              if (planTitle != null) ...[
                const SizedBox(height: 8),
                Chip(
                  avatar: const Icon(Icons.map, size: 14),
                  label: Text("行程: $planTitle", style: const TextStyle(fontSize: 11)),
                  backgroundColor: AppColors.background,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== 游记详情页 ====================

class PlanDetailPage extends StatefulWidget {
  final ApiService apiService;
  final int planId;
  final String title;

  const PlanDetailPage({
    super.key,
    required this.apiService,
    required this.planId,
    required this.title,
  });

  @override
  State<PlanDetailPage> createState() => _PlanDetailPageState();
}

class _PlanDetailPageState extends State<PlanDetailPage> {
  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _comments = [];
  final _commentCtrl = TextEditingController();
  bool _loading = true;
  bool _sending = false;
  bool _importing = false;
  bool _favorited = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final detail = await widget.apiService.getPlanDetail(widget.planId);
    final comments = await widget.apiService.getComments(widget.planId);
    // 检查是否已收藏
    final favs = await widget.apiService.getFavorites();
    final isFav = favs.any((f) => f['fav_type'] == 'plan' && f['plan_id'] == widget.planId);
    if (mounted) {
      setState(() {
        _detail = detail;
        _comments = comments;
        _favorited = isFav;
        _loading = false;
      });
    }
  }

  Future<void> _toggleFav() async {
    final ok = await widget.apiService.toggleFavorite(widget.planId);
    if (ok && mounted) {
      setState(() => _favorited = !_favorited);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_favorited ? "已收藏" : "已取消收藏")),
      );
    }
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    final result = await widget.apiService.addComment(widget.planId, text);
    if (result != null && mounted) {
      _commentCtrl.clear();
      _comments.add({
        "author": "我",
        "content": text,
        "created_at": "刚刚",
      });
    }
    setState(() => _sending = false);
  }

  List<Widget> _buildPlanDays(Map<String, dynamic> detail) {
    final dayGroups = detail['day_groups'] as List?;
    if (dayGroups == null || dayGroups.isEmpty) return [];

    final siteMap = <int, String>{};
    if (detail['sites'] != null) {
      for (final s in (detail['sites'] as List)) {
        siteMap[s['id']] = s['name'] ?? '';
      }
    }

    return dayGroups.asMap().entries.map((de) {
      final day = de.value as Map<String, dynamic>;
      final siteIds = List<int>.from(day['site_ids'] ?? []);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '第${day['day']}天：${day['title'] ?? ''}',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primary),
            ),
          ),
          ...siteIds.asMap().entries.map((se) {
            return Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: AppColors.primary,
                    child: Text('${se.key + 1}',
                        style: const TextStyle(color: Colors.white, fontSize: 10)),
                  ),
                  const SizedBox(width: 8),
                  Text(siteMap[se.value] ?? '景点${se.value}',
                      style: const TextStyle(fontSize: 14)),
                ],
              ),
            );
          }),
        ],
      );
    }).toList();
  }

  Future<void> _importPlan() async {
    setState(() => _importing = true);
    final result = await widget.apiService.importPlan(widget.planId);
    if (!mounted) return;
    setState(() => _importing = false);
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("路线已导入到你的行程画布")),
      );
      Navigator.of(context).pop({
        'ordered_sites': result['ordered_sites'] ?? [],
        'day_groups': result['day_groups'] ?? [],
        'restaurant_ids': result['restaurant_ids'] ?? [],
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("导入失败，请检查网络")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_favorited ? Icons.bookmark : Icons.bookmark_border, color: Colors.white),
            onPressed: _toggleFav,
            tooltip: _favorited ? "取消收藏" : "收藏",
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // 作者信息
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        (_detail?['author'] ?? '?')[0].toUpperCase(),
                        style: const TextStyle(
                            fontSize: 20,
                            color: Colors.white,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_detail?['author'] ?? '',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        Text(_detail?['created_at'] ?? '',
                            style:
                                const TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                    const Spacer(),
                    _importing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : OutlinedButton.icon(
                            onPressed: _importPlan,
                            icon: const Icon(Icons.file_download, size: 16),
                            label: const Text("导入行程"),
                            style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(color: AppColors.primary)),
                          ),
                  ],
                ),
                const SizedBox(height: 24),
                // 路线
                Row(
                  children: [
                    const Text("行程路线",
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    if (_detail?['day_groups'] != null && (_detail!['day_groups'] as List).isNotEmpty)
                      Text("${(_detail!['day_groups'] as List).length}天",
                          style: const TextStyle(fontSize: 14, color: AppColors.primary)),
                  ],
                ),
                const SizedBox(height: 12),
                if (_detail != null)
                  ..._buildPlanDays(_detail!),
                if (_detail != null && (_detail!['day_groups'] == null || (_detail!['day_groups'] as List).isEmpty) && _detail!['sites'] != null)
                  ...(_detail!['sites'] as List).asMap().entries.map((e) {
                    final i = e.key;
                    final site = e.value as Map<String, dynamic>;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: AppColors.primary,
                            child: Text('${i + 1}',
                                style: const TextStyle(color: Colors.white, fontSize: 12)),
                          ),
                          const SizedBox(width: 10),
                          Text(site['name'] ?? '', style: const TextStyle(fontSize: 15)),
                        ],
                      ),
                    );
                  }),
                const Divider(height: 32),
                // 评论
                Row(
                  children: [
                    Text("评论 (${_comments.length})",
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {});
                        _load();
                      },
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text("刷新"),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ..._comments.map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: Colors.grey.shade300,
                            child: Text((c['author'] ?? '?')[0].toUpperCase(),
                                style: const TextStyle(fontSize: 11)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(c['author'] ?? '',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(width: 8),
                                    Text(c['created_at'] ?? '',
                                        style: const TextStyle(
                                            fontSize: 11, color: Colors.grey)),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(c['content'] ?? '',
                                    style: const TextStyle(fontSize: 14)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )),
                const SizedBox(height: 12),
                // 输入框
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentCtrl,
                        decoration: const InputDecoration(
                          hintText: "写下你的评论...",
                          border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(20))),
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _sendComment(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor: AppColors.primary,
                      child: IconButton(
                        icon: const Icon(Icons.send,
                            color: Colors.white, size: 18),
                        onPressed: _sending ? null : _sendComment,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 40),
              ],
            ),
    );
  }
}

// ==================== 游记详情页 ====================

class TravelogueDetailPage extends StatefulWidget {
  final ApiService apiService;
  final int travelogueId;
  final String title;
  final void Function(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds])? onImportToCanvas;

  const TravelogueDetailPage({
    super.key,
    required this.apiService,
    required this.travelogueId,
    required this.title,
    this.onImportToCanvas,
  });

  @override
  State<TravelogueDetailPage> createState() => _TravelogueDetailPageState();
}

class _TravelogueDetailPageState extends State<TravelogueDetailPage> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  bool _favorited = false;
  bool _liked = false;
  int _likeCount = 0;
  List<Map<String, dynamic>> _travComments = [];
  final _travCommentCtrl = TextEditingController();
  bool _sendingComment = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _travCommentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final detail = await widget.apiService.getTravelogueDetail(widget.travelogueId);
    final comments = await widget.apiService.getTravelogueComments(widget.travelogueId);
    if (mounted) setState(() {
      _detail = detail;
      _loading = false;
      _favorited = detail?['favorited'] ?? false;
      _liked = detail?['liked'] ?? false;
      _likeCount = detail?['like_count'] ?? 0;
      _travComments = comments;
    });
  }

  Future<void> _toggleLike() async {
    final result = await widget.apiService.toggleTravelogueLike(widget.travelogueId);
    if (result != null && mounted) setState(() {
      _liked = result['liked'] ?? false;
      _likeCount = result['like_count'] ?? _likeCount;
    });
  }

  Future<void> _sendComment() async {
    final text = _travCommentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sendingComment = true);
    final result = await widget.apiService.addTravelogueComment(widget.travelogueId, text);
    if (result != null && mounted) {
      _travCommentCtrl.clear();
      _travComments.insert(0, result);
    }
    setState(() => _sendingComment = false);
  }

  Future<void> _toggleFav() async {
    final ok = await widget.apiService.toggleTravelogueFavorite(widget.travelogueId);
    if (ok && mounted) setState(() => _favorited = !_favorited);
  }

  void _importPlan() {
    final plan = _detail?['plan'];
    if (plan == null || widget.onImportToCanvas == null) return;
    final sites = plan['sites'] as List? ?? [];
    final ids = sites.map((s) => (s as Map<String, dynamic>)['id'] as int).toList();
    final days = List<Map<String, dynamic>>.from(plan['day_groups'] ?? []);
    final restaurantIds = (plan['restaurant_ids'] as List?)?.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList();
    Navigator.of(context).pop();
    widget.onImportToCanvas!(ids, days, (restaurantIds != null && restaurantIds.isNotEmpty) ? restaurantIds : null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("已导入「${plan['title']}」到画布")),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_favorited ? Icons.bookmark : Icons.bookmark_border, color: Colors.white),
            onPressed: _toggleFav,
            tooltip: _favorited ? "取消收藏" : "收藏游记",
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _detail == null
              ? const Center(child: Text("游记不存在"))
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Row(
                      children: [
                        CircleAvatar(backgroundColor: Colors.orange.shade100,
                          child: Text((_detail!['author'] ?? '?')[0].toUpperCase(),
                              style: TextStyle(color: Colors.orange.shade700, fontWeight: FontWeight.bold))),
                        const SizedBox(width: 12),
                        Column(crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_detail!['author'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            Text(_detail!['created_at'] ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(_detail!['content'] ?? '', style: const TextStyle(fontSize: 16, height: 1.8)),
                    const SizedBox(height: 20),
                    // 点赞 + 评论计数
                    Row(children: [
                      InkWell(onTap: _toggleLike, child: Row(children: [
                        Icon(_liked ? Icons.favorite : Icons.favorite_border, size: 20, color: _liked ? Colors.red : Colors.grey),
                        const SizedBox(width: 4),
                        Text('$_likeCount', style: TextStyle(fontSize: 14, color: _liked ? Colors.red : Colors.grey)),
                      ])),
                      const SizedBox(width: 24),
                      const Icon(Icons.chat_bubble_outline, size: 18, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text('${_travComments.length}', style: const TextStyle(fontSize: 14, color: Colors.grey)),
                    ]),
                    const SizedBox(height: 16), const Divider(), const SizedBox(height: 8),
                    // 评论区
                    const Text("评论", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ..._travComments.map((c) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CircleAvatar(radius: 12, backgroundColor: Colors.grey.shade300, child: Text((c['author'] ?? '?')[0].toUpperCase(), style: const TextStyle(fontSize: 10))),
                      const SizedBox(width: 8),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [Text(c['author'] ?? '', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)), const SizedBox(width: 8), Text(c['created_at'] ?? '', style: const TextStyle(fontSize: 10, color: Colors.grey))]),
                        Text(c['content'] ?? '', style: const TextStyle(fontSize: 13)),
                      ])),
                    ]))),
                    if (_travComments.isEmpty) const Text("暂无评论", style: TextStyle(color: Colors.grey, fontSize: 13)),
                    const SizedBox(height: 8),
                    // 发评论
                    Row(children: [
                      Expanded(child: TextField(controller: _travCommentCtrl, decoration: const InputDecoration(hintText: "写下评论...", border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16))), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8), isDense: true), onSubmitted: (_) => _sendComment())),
                      const SizedBox(width: 8),
                      CircleAvatar(radius: 16, backgroundColor: AppColors.primary, child: IconButton(icon: const Icon(Icons.send, color: Colors.white, size: 14), onPressed: _sendingComment ? null : _sendComment, padding: EdgeInsets.zero)),
                    ]),
                    const SizedBox(height: 24),
                    if (_detail!['plan'] != null) ...[
                      const Divider(),
                      const SizedBox(height: 16),
                      const Text("关联行程", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      _buildPlanSection(_detail!['plan']),
                      const SizedBox(height: 16),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: _importPlan,
                          icon: const Icon(Icons.file_download),
                          label: const Text("导入到画布"),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                  ],
                ),
    );
  }

  Widget _buildPlanSection(Map<String, dynamic> plan) {
    final siteNames = List<String>.from(plan['site_names'] ?? []);
    final dayGroups = plan['day_groups'] as List? ?? [];
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.map, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(plan['title'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            Text('${plan['day_count'] ?? 1}天 · ${plan['site_count'] ?? 0}景点',
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
          ]),
          if (siteNames.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(siteNames.join(' → '), style: const TextStyle(color: AppColors.mutedFg, fontSize: 13)),
          ],
          if (dayGroups.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...dayGroups.map((d) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(8)),
                  child: Text("第${d['day']}天", style: const TextStyle(fontSize: 11, color: AppColors.primary)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  (d['site_ids'] as List?)?.map((sid) {
                    final sites = plan['sites'] as List? ?? [];
                    final site = sites.firstWhere((s) => (s as Map)['id'] == sid, orElse: () => {'name': '?'});
                    return (site as Map)['name'] ?? '?';
                  }).join(' → ') ?? '',
                  style: const TextStyle(fontSize: 13),
                )),
              ]),
            )),
          ],
        ]),
      ),
    );
  }
}
