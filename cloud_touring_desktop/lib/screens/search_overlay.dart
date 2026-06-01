import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';

class SearchOverlay extends StatefulWidget {
  final ApiService apiService;
  final void Function(int siteId, Map<String, dynamic> data)? onSelectSite;
  final VoidCallback? onClose;

  const SearchOverlay({
    super.key,
    required this.apiService,
    this.onSelectSite,
    this.onClose,
  });

  @override
  State<SearchOverlay> createState() => _SearchOverlayState();
}

class _SearchOverlayState extends State<SearchOverlay> {
  final _ctrl = TextEditingController();
  final _focusNode = FocusNode();
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _loose = false;

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final keyword = _ctrl.text.trim();
    if (keyword.isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searching = true);
    final results = await widget.apiService.searchSites(keyword,
        loose: _loose, limit: _loose ? 20 : 8);
    if (mounted) {
      setState(() { _results = results; _searching = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        margin: const EdgeInsets.only(top: 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 搜索输入框
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: Colors.black.withAlpha(40), blurRadius: 20, offset: const Offset(0, 8))
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 输入行
                  Row(
                    children: [
                      const SizedBox(width: 16),
                      const Icon(Icons.search, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          focusNode: _focusNode,
                          decoration: const InputDecoration(
                            hintText: "搜索景点、城市...",
                            border: InputBorder.none,
                          ),
                          onChanged: (_) => _search(),
                          onSubmitted: (_) => _showFullSearch(),
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      if (_ctrl.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _ctrl.clear();
                            _search();
                          },
                        ),
                      if (widget.onClose != null)
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: widget.onClose,
                        ),
                      const SizedBox(width: 4),
                    ],
                  ),
                  // 搜索结果
                  if (_searching)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else if (_results.isNotEmpty)
                    Container(
                      constraints: const BoxConstraints(maxHeight: 400),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: _results.length + 1,
                        separatorBuilder: (_, __) => const Divider(height: 1, indent: 16, endIndent: 16),
                        itemBuilder: (_, i) {
                          if (i == _results.length) {
                            // "查看更多" 按钮
                            return InkWell(
                              onTap: _loose ? null : () {
                                setState(() => _loose = true);
                                _search();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Center(
                                  child: _loose
                                      ? const Text("已展示全部结果", style: TextStyle(color: Colors.grey, fontSize: 12))
                                      : const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text("查看更多结果", style: TextStyle(color: AppColors.primary, fontSize: 13)),
                                            SizedBox(width: 4),
                                            Icon(Icons.arrow_forward, size: 14, color: AppColors.primary),
                                          ],
                                        ),
                                ),
                              ),
                            );
                          }
                          final item = _results[i];
                          final imageUrl = item['image_url'] as String?;
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: const Color(0xFFB2DFDB),
                              backgroundImage: (imageUrl != null && imageUrl.isNotEmpty) ? NetworkImage(imageUrl) : null,
                              onBackgroundImageError: (imageUrl != null && imageUrl.isNotEmpty) ? (_, __) {} : null,
                              child: (imageUrl == null || imageUrl.isEmpty) ? const Icon(Icons.place, size: 16, color: AppColors.primary) : null,
                            ),
                            title: Text(item['name'] ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            subtitle: Text(
                              '${item['city'] ?? ""} · ${item['match_type'] ?? ""}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: (item['rating'] ?? 0) > 0
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.star, size: 14, color: Colors.amber),
                                      const SizedBox(width: 2),
                                      Text('${item['rating']}', style: const TextStyle(fontSize: 12)),
                                    ],
                                  )
                                : null,
                            onTap: () => widget.onSelectSite?.call(item['id'], item),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFullSearch() {
    // 点击回车进入完整搜索页
    setState(() => _loose = true);
    _search();
  }
}
