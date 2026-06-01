import 'package:flutter/material.dart';
import '../api/api_service.dart';
import '../services/speech_service.dart';
import '../theme/app_colors.dart';

class PublishScreen extends StatefulWidget {
  final ApiService apiService;

  const PublishScreen({super.key, required this.apiService});

  @override
  State<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends State<PublishScreen> {
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  final _speech = SpeechService();
  bool _listening = false;
  bool _publishing = false;
  String _interimText = '';
  Map<String, dynamic>? _linkedPlan;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _speech.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      setState(() {
        _listening = false;
        _interimText = '正在识别语音...';
      });

      final path = await _speech.stopRecording();
      if (path != null && mounted) {
        final text = await widget.apiService.recognizeSpeech(path);
        if (mounted) {
          setState(() => _interimText = '');
          if (text != null && text.isNotEmpty) {
            final current = _contentCtrl.text;
            _contentCtrl.text = current + (current.isEmpty ? '' : ' ') + text;
            _contentCtrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _contentCtrl.text.length),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("未识别到语音内容，请重试")),
            );
          }
        }
      } else if (mounted) {
        setState(() => _interimText = '');
      }
      return;
    }

    try {
      await _speech.startRecording();
      setState(() {
        _listening = true;
        _interimText = '';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("录音启动失败: $e")),
        );
      }
    }
  }

  Future<void> _pickPlan() async {
    final plans = await widget.apiService.getMyPlans();
    if (!mounted) return;
    if (plans.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("暂无保存的行程，请先在行程画布中保存")),
      );
      return;
    }
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("关联行程"),
        content: SizedBox(
          width: 300,
          height: 400,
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
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("取消")),
        ],
      ),
    );
    if (selected != null) {
      setState(() => _linkedPlan = selected);
    }
  }

  Future<void> _publish() async {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty || content.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("标题不能为空，正文至少5个字")),
      );
      return;
    }
    setState(() => _publishing = true);
    final result = await widget.apiService.publishTravelogue(
      title: title,
      content: content,
      planId: _linkedPlan?['plan_id'],
    );
    if (mounted) {
      setState(() => _publishing = false);
      if (result != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("发布成功")),
        );
        Navigator.of(context).pop(true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("发布失败")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("发布游记"),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          TextButton(
            onPressed: _publishing ? null : _publish,
            child: _publishing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text("发布", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: "游记标题",
                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                prefixIcon: Icon(Icons.title),
              ),
            ),
            const SizedBox(height: 16),
            if (_linkedPlan != null)
              Chip(
                avatar: const Icon(Icons.map, size: 16),
                label: Text("关联行程: ${_linkedPlan!['title']}"),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () => setState(() => _linkedPlan = null),
              ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: _pickPlan,
                  icon: const Icon(Icons.link, size: 16),
                  label: Text(_linkedPlan == null ? "关联行程" : "更换行程"),
                ),
                const Spacer(),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TextField(
                controller: _contentCtrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: const InputDecoration(
                  hintText: "写下你的游记...",
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _toggleListening,
                    icon: Icon(_listening ? Icons.stop : Icons.mic_none, size: 22),
                    label: Text(_listening ? "点击停止录音" : "语音输入"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _listening ? Colors.red : AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            if (_interimText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.secondary),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(_listening ? Icons.mic : Icons.hourglass_top, size: 14, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Text(_listening ? "正在录音..." : "正在识别...", style: TextStyle(fontSize: 12, color: AppColors.primary)),
                        ],
                      ),
                      if (_listening) ...[
                        const SizedBox(height: 6),
                        Text(_interimText.isNotEmpty ? _interimText : "请说话...", style: const TextStyle(fontSize: 16)),
                      ] else ...[
                        const SizedBox(height: 6),
                        const Text("AI 正在将语音转为文字...", style: TextStyle(fontSize: 14, color: Colors.grey)),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
