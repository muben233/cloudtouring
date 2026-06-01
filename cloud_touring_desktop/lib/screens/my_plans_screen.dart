import 'dart:io';
import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';

class MyPlansScreen extends StatefulWidget {
  final ApiService apiService;
  final void Function(String title, List<int> orderedIds, List<Map<String, dynamic>> dayGroups, [List<int>? restaurantIds])? onLoadToCanvas;

  const MyPlansScreen({
    super.key,
    required this.apiService,
    this.onLoadToCanvas,
  });

  @override
  State<MyPlansScreen> createState() => _MyPlansScreenState();
}

class _MyPlansScreenState extends State<MyPlansScreen> {
  List<Map<String, dynamic>> _plans = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final plans = await widget.apiService.getMyPlans();
    if (mounted) setState(() { _plans = plans; _loading = false; });
  }

  Future<void> _loadToCanvas(Map<String, dynamic> plan) async {
    final planId = plan['plan_id'] as int;
    final detail = await widget.apiService.getMyPlanDetail(planId);
    if (detail != null && widget.onLoadToCanvas != null && mounted) {
      final canvasData = detail['canvas_data'] ?? {};
      final orderedIds = List<int>.from(canvasData['ordered_sites'] ?? []);
      final dayGroups = List<Map<String, dynamic>>.from(canvasData['day_groups'] ?? []);
      final restaurantIds = (canvasData['restaurant_ids'] as List?)?.map((e) => e is int ? e : int.tryParse('$e') ?? 0).where((e) => e > 0).toList();
      if (orderedIds.isNotEmpty) {
        Navigator.of(context).pop();
        widget.onLoadToCanvas!(detail['title'] ?? plan['title'] ?? '', orderedIds, dayGroups,
          (restaurantIds != null && restaurantIds.isNotEmpty) ? restaurantIds : null);
      }
    }
  }

  Future<void> _exportPlan(int planId, String title) async {
    // 优先使用用户设置的下载路径，否则用默认 Downloads
    final profile = await widget.apiService.getUserProfile();
    final folder = (profile?['download_folder'] as String?) ??
        '${Platform.environment['USERPROFILE'] ?? Platform.environment['HOME']}\\Downloads';
    final savePath = '$folder\\$title.docx';

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("正在生成行程文档，请稍候..."), duration: Duration(seconds: 1)),
    );

    final savedPath = await widget.apiService.exportPlan(planId, savePath);
    if (!mounted) return;

    if (savedPath != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("导出成功！已保存至 $savedPath")),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("导出失败，请重试"), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _deletePlan(int planId, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("删除行程"),
        content: Text("确定删除「$title」吗？"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("取消")),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text("删除"),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.apiService.deletePlan(planId);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("我的行程"),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _plans.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.map_outlined, size: 72, color: Colors.grey),
                      SizedBox(height: 16),
                      Text("暂无保存的行程", style: TextStyle(fontSize: 18, color: Colors.grey)),
                      SizedBox(height: 8),
                      Text("在行程画布中保存后即可在此查看", style: TextStyle(color: AppColors.mutedFg, fontSize: 13)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _plans.length,
                    itemBuilder: (_, i) {
                      final p = _plans[i];
                      final sites = List<String>.from(p['site_names'] ?? []);
                      final siteCount = p['site_count'] ?? 0;
                      final days = p['day_count'] ?? 1;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _loadToCanvas(p),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.map, color: AppColors.primary, size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(p['title'] ?? '',
                                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.file_download_outlined, color: AppColors.primary, size: 20),
                                      tooltip: '导出 Word 文档',
                                      onPressed: () => _exportPlan(p['plan_id'], p['title'] ?? '行程'),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                      onPressed: () => _deletePlan(p['plan_id'], p['title'] ?? ''),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    _buildBadge('${days}天', AppColors.primary),
                                    const SizedBox(width: 8),
                                    _buildBadge('${siteCount}景点', Colors.blue),
                                    if (p['is_public'] == true) ...[
                                      const SizedBox(width: 8),
                                      _buildBadge('已公开', Colors.orange),
                                    ],
                                    const Spacer(),
                                    Text(p['created_at'] ?? '',
                                        style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                  ],
                                ),
                                if (sites.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(sites.join(' → '),
                                      style: const TextStyle(fontSize: 12, color: AppColors.mutedFg),
                                      maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500)),
    );
  }
}
