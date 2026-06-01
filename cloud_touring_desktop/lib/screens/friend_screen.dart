import 'dart:async';
import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';
import 'friend_chat_dialog.dart';
import 'favorite_screen.dart';

class FriendScreen extends StatefulWidget {
  final ApiService apiService;
  final void Function(List<int> siteIds, [List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds])? onImportToCanvas;

  const FriendScreen({
    super.key,
    required this.apiService,
    this.onImportToCanvas,
  });

  @override
  State<FriendScreen> createState() => _FriendScreenState();
}

class _FriendScreenState extends State<FriendScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _myPlans = [];
  bool _loading = true;
  Map<int, int> _unreadMap = {};
  Timer? _unreadTimer;
  String _groupFilter = ''; // 空=全部
  int get _totalUnread => _unreadMap.values.fold(0, (a, b) => a + b);

  List<String> get _groups {
    final gs = <String>{};
    for (final f in _friends) {
      final g = f['group_name'] as String? ?? '';
      if (g.isNotEmpty) gs.add(g);
    }
    return gs.toList()..sort();
  }

  List<Map<String, dynamic>> get _filteredFriends {
    if (_groupFilter.isEmpty) return _friends;
    return _friends.where((f) => (f['group_name'] ?? '') == _groupFilter).toList();
  }

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _loadAll();
    _pollUnread();
    _unreadTimer = Timer.periodic(const Duration(seconds: 3), (_) => _pollUnread());
  }

  @override
  void dispose() {
    _unreadTimer?.cancel();
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _pollUnread() async {
    final map = await widget.apiService.getUnreadCounts();
    if (mounted) setState(() => _unreadMap = map);
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final [friends, requests] = await Future.wait([
      widget.apiService.getFriendList(),
      widget.apiService.getFriendRequests(),
    ]);
    // 加载我的行程列表（用于分享）
    try {
      final response = await widget.apiService.getMyPlans();
      _myPlans = response;
    } catch (_) {}
    if (mounted) {
      setState(() {
        _friends = friends;
        _requests = requests;
        _loading = false;
      });
    }
  }

  void _openChat(Map<String, dynamic> friend) {
    final friendId = friend['user_id'] as int;
    // 标记已读
    widget.apiService.markRead(friendId);
    setState(() => _unreadMap[friendId] = 0);

    showDialog(
      context: context,
      builder: (_) => FriendChatDialog(
        apiService: widget.apiService,
        friendId: friend['user_id'],
        friendName: friend['remark'] ?? friend['username'] ?? '',
        onImportToCanvas: widget.onImportToCanvas,
        myPlans: _myPlans,
      ),
    );
  }

  void _showAddDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("添加好友"),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: "输入对方的用户名",
            prefixIcon: Icon(Icons.person_search),
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _doAdd(ctx, ctrl.text),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消")),
          ElevatedButton(
            onPressed: () => _doAdd(ctx, ctrl.text),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            child: const Text("发送请求"),
          ),
        ],
      ),
    );
  }

  Future<void> _doAdd(BuildContext ctx, String username) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty) return;
    final result = await widget.apiService.addFriend(trimmed);
    Navigator.pop(ctx);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result ?? "请求失败")),
      );
      _loadAll();
    }
  }

  Future<void> _accept(int requestId) async {
    if (await widget.apiService.acceptFriend(requestId)) _loadAll();
  }

  Future<void> _reject(int requestId) async {
    if (await widget.apiService.rejectFriend(requestId)) _loadAll();
  }

  Future<void> _deleteFriend(int friendId, String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("删除好友"),
        content: Text("确定要删除好友「$name」吗？"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text("取消")),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("删除"),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await widget.apiService.removeFriend(friendId);
      _loadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("好友"),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add),
            onPressed: _showAddDialog,
            tooltip: "添加好友",
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text("好友"),
                  const SizedBox(width: 4),
                  Text("(${_friends.length})"),
                  if (_totalUnread > 0) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text('$_totalUnread', style: const TextStyle(color: Colors.white, fontSize: 10)),
                    ),
                  ],
                ],
              ),
            ),
            Tab(text: "请求 (${_requests.length})"),
            const Tab(text: "收藏"),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _buildFriendList(),
                _buildRequestList(),
                FavoriteScreen(
                  apiService: widget.apiService,
                  onImportToCanvas: widget.onImportToCanvas,
                ),
              ],
            ),
    );
  }

  void _showEditRemark(Map<String, dynamic> f) {
    final ctrl = TextEditingController(text: f['remark'] == f['username'] ? '' : f['remark']);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("修改备注 - ${f['username']}", style: const TextStyle(fontSize: 16)),
        content: TextField(controller: ctrl,
          decoration: const InputDecoration(labelText: "备注名", border: OutlineInputBorder()),
          onSubmitted: (_) => _doEditRemark(ctx, f['id'], ctrl.text)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消")),
          ElevatedButton(onPressed: () => _doEditRemark(ctx, f['id'], ctrl.text),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            child: const Text("保存")),
        ],
      ),
    );
  }

  void _showSetGroup(Map<String, dynamic> f) {
    final ctrl = TextEditingController(text: f['group_name'] ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("设置分组 - ${f['remark'] ?? f['username']}", style: const TextStyle(fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: ctrl,
            decoration: const InputDecoration(labelText: "分组名（如：同事/家人/旅友）", border: OutlineInputBorder(),
              hintText: "留空则移出分组"),
            onSubmitted: (_) => _doSetGroup(ctx, f['id'], ctrl.text)),
          const SizedBox(height: 12),
          if (_groups.isNotEmpty)
            Wrap(spacing: 6, children: _groups.map((g) => ActionChip(
              label: Text(g, style: const TextStyle(fontSize: 11)),
              onPressed: () => ctrl.text = g,
              visualDensity: VisualDensity.compact,
            )).toList()),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消")),
          ElevatedButton(onPressed: () => _doSetGroup(ctx, f['id'], ctrl.text),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            child: const Text("保存")),
        ],
      ),
    );
  }

  Future<void> _doEditRemark(BuildContext ctx, int friendId, String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await widget.apiService.updateRemark(friendId, t);
    Navigator.pop(ctx);
    _loadAll();
  }

  Future<void> _doSetGroup(BuildContext ctx, int friendId, String text) async {
    await widget.apiService.setFriendGroup(friendId, text.trim());
    Navigator.pop(ctx);
    _loadAll();
  }

  Widget _buildGroupChips() {
    if (_groups.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal,
        child: Row(children: [
          FilterChip(
            label: const Text('全部', style: TextStyle(fontSize: 11)),
            selected: _groupFilter.isEmpty,
            onSelected: (_) => setState(() => _groupFilter = ''),
            visualDensity: VisualDensity.compact,
            selectedColor: AppColors.primary.withAlpha(30),
          ),
          const SizedBox(width: 6),
          ..._groups.map((g) => Padding(padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              label: Text(g, style: const TextStyle(fontSize: 11)),
              selected: _groupFilter == g,
              onSelected: (v) => setState(() => _groupFilter = v ? g : ''),
              visualDensity: VisualDensity.compact,
              selectedColor: AppColors.primary.withAlpha(30),
            ),
          )),
        ])),
    );
  }

  Widget _buildFriendList() {
    if (_friends.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.people_outline, size: 72, color: Colors.grey),
            const SizedBox(height: 16),
            const Text("暂无好友", style: TextStyle(fontSize: 18, color: Colors.grey)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _showAddDialog,
              icon: const Icon(Icons.person_add),
              label: const Text("添加好友"),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            ),
          ],
        ),
      );
    }
    final displayed = _filteredFriends;
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: Column(children: [
        _buildGroupChips(),
        Expanded(child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: displayed.length,
          itemBuilder: (_, i) {
            final f = displayed[i];
            final name = f['username'] ?? '';
            final remark = f['remark'] ?? name;
            final group = f['group_name'] as String? ?? '';
            final unread = _unreadMap[f['user_id']] ?? 0;
            return ListTile(
              leading: Stack(
                children: [
                  CircleAvatar(
                    backgroundColor: Color(0xFFB2DFDB),
                    child: Text(name[0].toUpperCase(),
                        style: TextStyle(
                            color: AppColors.primary, fontWeight: FontWeight.bold)),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          unread > 99 ? '99+' : '$unread',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
              title: Row(children: [
                Flexible(child: Text(remark, style: const TextStyle(fontWeight: FontWeight.w500),
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (group.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: AppColors.primary.withAlpha(20), borderRadius: BorderRadius.circular(4)),
                    child: Text(group, style: TextStyle(fontSize: 10, color: AppColors.primary))),
                ],
              ]),
              subtitle: remark != name
                  ? Text("用户名: $name", style: const TextStyle(fontSize: 12))
                  : null,
              onTap: () => _openChat(f),
              trailing: PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'remark') _showEditRemark(f);
                  if (action == 'group') _showSetGroup(f);
                  if (action == 'delete') _deleteFriend(f['id'], remark);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'remark',
                    child: Row(children: [Icon(Icons.edit, size: 18), SizedBox(width: 8), Text("修改备注")])),
                  const PopupMenuItem(value: 'group',
                    child: Row(children: [Icon(Icons.folder, size: 18), SizedBox(width: 8), Text("设置分组")])),
                  PopupMenuItem(value: 'delete',
                    child: Row(children: const [Icon(Icons.delete, size: 18, color: Colors.red), SizedBox(width: 8), Text("删除好友", style: TextStyle(color: Colors.red))])),
                ],
              ),
            );
          },
        )),
      ]),
    );
  }

  Widget _buildRequestList() {
    if (_requests.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 72, color: Colors.grey),
            SizedBox(height: 16),
            Text("没有待处理的好友请求",
                style: TextStyle(fontSize: 16, color: Colors.grey)),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _requests.length,
      itemBuilder: (_, i) {
        final r = _requests[i];
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.orange.shade100,
              child: Text((r['username'] ?? '?')[0].toUpperCase(),
                  style: TextStyle(
                      color: Colors.orange.shade700,
                      fontWeight: FontWeight.bold)),
            ),
            title: Text(r['username'] ?? ''),
            subtitle:
                Text(r['created_at'] ?? '', style: const TextStyle(fontSize: 11)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton.icon(
                  onPressed: () => _accept(r['id']),
                  icon: const Icon(Icons.check, color: Colors.green, size: 18),
                  label: const Text("接受"),
                ),
                TextButton.icon(
                  onPressed: () => _reject(r['id']),
                  icon: const Icon(Icons.close, color: Colors.red, size: 18),
                  label: const Text("拒绝"),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
