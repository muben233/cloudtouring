import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';

typedef ImportPlanCallback = void Function(String title, List<int> orderedIds, List<Map<String, dynamic>> days, [List<int>? restaurantIds]);

class SmartPlanScreen extends StatefulWidget {
  final ApiService apiService;
  final ImportPlanCallback? onImportToCanvas;

  const SmartPlanScreen({
    super.key,
    required this.apiService,
    this.onImportToCanvas,
  });

  @override
  State<SmartPlanScreen> createState() => _SmartPlanScreenState();
}

class _SmartPlanScreenState extends State<SmartPlanScreen> {
  String _city = '成都';
  int _days = 3;
  String _budget = '中等';
  final Set<String> _styles = {'人文历史'};
  bool _loading = false;
  Map<String, dynamic>? _result;
  List<String> _availableCities = [];
  bool _checkedCities = false;

  static const _allStyles = ['人文历史', '自然风光', '美食探店', '休闲度假', '亲子乐园'];
  static const _budgets = ['经济', '中等', '豪华'];

  @override
  void initState() {
    super.initState();
    _loadCities();
  }

  Future<void> _loadCities() async {
    final cities = await widget.apiService.getCities();
    if (cities.isNotEmpty) {
      _availableCities = cities;
      if (!cities.contains(_city) && cities.isNotEmpty) {
        _city = cities.first;
      }
    } else {
      _availableCities = ['成都', '北京', '西安'];
    }
    if (mounted) setState(() => _checkedCities = true);
  }

  Future<void> _generate() async {
    setState(() { _loading = true; _result = null; });
    final result = await widget.apiService.smartPlan(
      city: _city,
      days: _days,
      budget: _budget,
      style: _styles.toList(),
    );
    if (mounted) {
      setState(() { _loading = false; _result = result; });
    }
  }

  void _importAll() {
    if (_result == null || widget.onImportToCanvas == null) return;
    final title = _result!['title'] ?? 'AI行程';
    final days = _result!['days'] as List? ?? [];

    // 从 days 数组按顺序提取所有 site_ids
    final orderedIds = <int>[];
    for (final day in days) {
      for (final id in (day['site_ids'] as List? ?? [])) {
        orderedIds.add(id is int ? id : int.parse('$id'));
      }
    }

    if (orderedIds.isNotEmpty) {
      widget.onImportToCanvas!(title, orderedIds, List<Map<String, dynamic>>.from(days));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("已导入 ${orderedIds.length} 个景点，${days.length} 天行程")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("AI 智能规划"),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // 标题
          const Text("让 AI 为你规划完美旅程",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),

          // 城市选择
          _buildCityPicker(),
          const SizedBox(height: 20),

          // 天数
          _buildDaysSlider(),
          const SizedBox(height: 20),

          // 预算
          _buildBudgetSelector(),
          const SizedBox(height: 20),

          // 偏好
          _buildStyleSelector(),
          const SizedBox(height: 28),

          // 生成按钮
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _generate,
              icon: _loading
                  ? const SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome),
              label: Text(_loading ? "AI 正在规划中..." : "生成智能行程",
                  style: const TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),

          // 结果展示
          if (_result != null) ...[
            const SizedBox(height: 32),
            _buildResult(),
          ],
        ],
      ),
    );
  }

  Widget _buildCityPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("目标城市", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          children: _availableCities.map((c) {
            final selected = _city == c;
            return ChoiceChip(
              label: Text(c),
              selected: selected,
              onSelected: (_) => setState(() => _city = c),
              selectedColor: Color(0xFFB2DFDB),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildDaysSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text("旅行天数", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            Text("$_days 天", style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _days.toDouble(),
          min: 1,
          max: 7,
          divisions: 6,
          activeColor: AppColors.primary,
          label: "$_days天",
          onChanged: (v) => setState(() => _days = v.round()),
        ),
      ],
    );
  }

  Widget _buildBudgetSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("预算", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          children: _budgets.map((b) {
            final selected = _budget == b;
            final icon = {'经济': Icons.savings, '中等': Icons.account_balance_wallet, '豪华': Icons.diamond};
            return ChoiceChip(
              label: Text(b),
              avatar: Icon(icon[b], size: 16),
              selected: selected,
              onSelected: (_) => setState(() => _budget = b),
              selectedColor: Color(0xFFB2DFDB),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildStyleSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("旅行偏好（可多选）", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: _allStyles.map((s) {
            final selected = _styles.contains(s);
            return FilterChip(
              label: Text(s),
              selected: selected,
              onSelected: (v) {
                setState(() {
                  if (v) { _styles.add(s); } else { _styles.remove(s); }
                });
              },
              selectedColor: Color(0xFFB2DFDB),
              checkmarkColor: AppColors.primary,
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildResult() {
    final data = _result!;
    if (data['code'] != null && data['code'] != 200) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(data['message'] ?? '规划失败', style: TextStyle(color: Colors.orange.shade800)),
      );
    }

    final days = data['days'] as List? ?? [];
    final tips = data['tips'] as List? ?? [];
    final siteMap = data['site_map'] as Map<String, dynamic>? ?? {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 导入按钮
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(data['title'] ?? '',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(data['overview'] ?? '',
                      style: const TextStyle(color: AppColors.mutedFg, fontSize: 14)),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: _importAll,
              icon: const Icon(Icons.file_download, size: 16),
              label: const Text("导入画布"),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // 每日行程
        ...days.map((d) {
          final daySites = (d['site_ids'] as List? ?? [])
              .map((id) => siteMap['$id']?['name'] ?? '景点$id')
              .toList();
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Color(0xFFB2DFDB)),
            ),
            child: ExpansionTile(
              initiallyExpanded: true,
              title: Text("第${d['day']}天：${d['title'] ?? ''}",
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (daySites.isNotEmpty)
                        Wrap(
                          spacing: 8,
                          children: daySites.map((name) => Chip(
                            label: Text(name, style: const TextStyle(fontSize: 12)),
                            backgroundColor: Color(0xFFB2DFDB),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          )).toList(),
                        ),
                      const SizedBox(height: 6),
                      Text(d['description'] ?? '',
                          style: const TextStyle(fontSize: 14, height: 1.6)),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),

        // 贴士
        if (tips.isNotEmpty) ...[
          const Text("旅行贴士", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...tips.map((t) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lightbulb_outline, size: 16, color: Colors.amber),
                const SizedBox(width: 6),
                Expanded(child: Text("$t", style: const TextStyle(fontSize: 13, height: 1.5))),
              ],
            ),
          )),
        ],
        const SizedBox(height: 40),
      ],
    );
  }
}
