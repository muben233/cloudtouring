import 'dart:async';
import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';

class FriendChatDialog extends StatefulWidget {
  final ApiService apiService;
  final int friendId;
  final String friendName;
  final void Function(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds])? onImportToCanvas;
  final List<Map<String, dynamic>> myPlans;

  const FriendChatDialog({
    super.key,
    required this.apiService,
    required this.friendId,
    required this.friendName,
    this.onImportToCanvas,
    required this.myPlans,
  });

  @override
  State<FriendChatDialog> createState() => _FriendChatDialogState();
}

class _FriendChatDialogState extends State<FriendChatDialog> {
  List<Map<String, dynamic>> _messages = [];
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _loading = true;
  Timer? _pollTimer;
  final Set<int> _favoritedPlanIds = {};

  @override
  void initState() {
    super.initState();
    _load();
    _loadFavorites();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final msgs = await widget.apiService.getChatMessages(widget.friendId);
    if (!mounted) return;
    setState(() {
      // 合并而非覆盖：保留乐观更新期间手动添加的消息
      for (final m in msgs) {
        final existing = _messages.where((e) => e['id'] == m['id']);
        if (existing.isEmpty) {
          _messages.add(m);
        }
      }
      _loading = false;
    });
    _scrollToBottom();
  }

  Future<void> _poll({bool silent = true}) async {
    if (!mounted) return;
    final msgs = await widget.apiService.getChatMessages(widget.friendId);
    if (!mounted) return;
    var hasNew = false;
    // 只追加新消息
    for (final m in msgs) {
      if (!_messages.any((e) => e['id'] == m['id'])) {
        _messages.add(m);
        hasNew = true;
      }
    }
    if (hasNew) {
      setState(() {});
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  Future<void> _toggleFav(int planId) async {
    final ok = await widget.apiService.toggleFavorite(planId);
    if (!ok || !mounted) return;
    setState(() {
      if (_favoritedPlanIds.contains(planId)) {
        _favoritedPlanIds.remove(planId);
      } else {
        _favoritedPlanIds.add(planId);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_favoritedPlanIds.contains(planId) ? "已收藏" : "已取消收藏")),
    );
  }

  Future<void> _loadFavorites() async {
    final favs = await widget.apiService.getFavorites();
    if (!mounted) return;
    final ids = <int>{};
    for (final f in favs) {
      if (f['fav_type'] == 'plan') {
        ids.add(f['plan_id'] as int);
      }
    }
    setState(() => _favoritedPlanIds.addAll(ids));
  }

  Future<void> _sendText() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();

    final tempId = -DateTime.now().millisecondsSinceEpoch;
    setState(() => _messages.add({
      "content": text,
      "msg_type": "text",
      "is_me": true,
      "sender_name": "我",
      "created_at": "刚刚",
      "id": tempId,
    }));
    _scrollToBottom();

    final result = await widget.apiService.sendFriendMessage(
      receiverId: widget.friendId,
      content: text,
    );
    // 用真实 ID 替换临时 ID
    if (result != null && mounted) {
      setState(() {
        final idx = _messages.indexWhere((m) => m['id'] == tempId);
        if (idx >= 0) _messages[idx]['id'] = result['id'];
      });
      // 发送成功后立即同步一次
      _poll();
    }
  }

  Future<void> _sendPlan() async {
    // 每次分享前重新拉取最新行程
    final latestPlans = await widget.apiService.getMyPlans();
    final plans = latestPlans.isNotEmpty ? latestPlans : widget.myPlans;
    if (plans.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("你还没有保存过行程")),
      );
      return;
    }
    final plan = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text("选择要分享的行程"),
        children: plans.map((p) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, p),
            child: Text(p['title'] ?? ''),
          );
        }).toList(),
      ),
    );
    if (plan == null) return;
    final planId = plan['plan_id'] as int;
    final title = plan['title'] ?? '行程';

    final tempId = -DateTime.now().millisecondsSinceEpoch;
    setState(() => _messages.add({
      "content": "分享了一个行程: $title",
      "msg_type": "plan_share",
      "plan": {"plan_id": planId, "title": title},
      "is_me": true,
      "sender_name": "我",
      "created_at": "刚刚",
      "id": tempId,
    }));
    _scrollToBottom();

    final result = await widget.apiService.sendFriendMessage(
      receiverId: widget.friendId,
      content: "分享了一个行程: $title",
      msgType: "plan_share",
      planId: planId,
    );
    if (result != null && mounted) {
      setState(() {
        final idx = _messages.indexWhere((m) => m['id'] == tempId);
        if (idx >= 0) _messages[idx]['id'] = result['id'];
      });
      _poll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(40),
      child: SizedBox(
        width: 600,
        height: 650,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16), topRight: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.person, color: Colors.white)),
                  const SizedBox(width: 10),
                  Text(widget.friendName,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.refresh, color: Colors.white, size: 18),
                    tooltip: "刷新消息",
                    onPressed: () => _poll(silent: false),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.all(12),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) {
                        final m = _messages[i];
                        final isMe = m['is_me'] == true;
                        return _buildBubble(m, isMe);
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.map, color: AppColors.primary),
                    tooltip: "分享行程",
                    onPressed: _sendPlan,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      decoration: const InputDecoration(
                        hintText: "输入消息...",
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onSubmitted: (_) => _sendText(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send, color: AppColors.primary, size: 20),
                    onPressed: _sendText,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBubble(Map<String, dynamic> m, bool isMe) {
    final isPlan = m['msg_type'] == 'plan_share';
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.3),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isMe ? Color(0xFFB2DFDB) : Colors.grey.shade100,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: isMe ? const Radius.circular(12) : Radius.zero,
            bottomRight: isMe ? Radius.zero : const Radius.circular(12),
          ),
        ),
        child: isPlan
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isMe ? "你分享了一个行程" : "分享了一个行程",
                      style: const TextStyle(fontSize: 11, color: AppColors.mutedFg)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.map, color: AppColors.primary, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(m['plan']?['title'] ?? '',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                        IconButton(
                          icon: Icon(
                            _favoritedPlanIds.contains(m['plan']?['plan_id']) ? Icons.bookmark : Icons.bookmark_border,
                            size: 18,
                            color: _favoritedPlanIds.contains(m['plan']?['plan_id']) ? Colors.orange : Colors.grey,
                          ),
                          onPressed: () {
                            final pid = m['plan']?['plan_id'];
                            if (pid != null) _toggleFav(pid);
                          },
                          tooltip: "收藏",
                          visualDensity: VisualDensity.compact,
                        ),
                        TextButton(
                          onPressed: () {
                            final plan = m['plan'];
                            if (plan != null) _importPlan(plan);
                          },
                          child: const Text("导入", style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Text(m['content'] ?? '', style: const TextStyle(fontSize: 14)),
      ),
    );
  }

  Future<void> _importPlan(Map<String, dynamic> plan) async {
    var ids = (plan['site_ids'] as List?)?.cast<int>() ?? [];
    List<Map<String, dynamic>>? dayGroups;
    final rawDg = plan['day_groups'];
    if (rawDg is List && rawDg.isNotEmpty) {
      dayGroups = rawDg.cast<Map<String, dynamic>>();
    }

    // 如果没有直接数据，从 API 获取
    if (ids.isEmpty && plan['plan_id'] != null) {
      final detail = await widget.apiService.getPlanDetail(plan['plan_id']);
      if (detail != null) {
        final sites = detail['sites'] as List? ?? [];
        ids = sites.map((s) => (s as Map<String, dynamic>)['id'] as int).toList();
        final dg = detail['day_groups'] as List?;
        if (dg != null && dg.isNotEmpty) dayGroups = List<Map<String, dynamic>>.from(dg);
      }
    }
    if (ids.isNotEmpty && widget.onImportToCanvas != null && mounted) {
      final restaurantIds = (plan['restaurant_ids'] as List?)?.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList();
      widget.onImportToCanvas!(ids, dayGroups, (restaurantIds != null && restaurantIds.isNotEmpty) ? restaurantIds : null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("已导入到画布")),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("导入失败，行程数据不完整")),
      );
    }
  }
}
