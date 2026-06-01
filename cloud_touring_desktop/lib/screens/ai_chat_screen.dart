import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../api/api_service.dart';
import '../providers/auth_provider.dart';
import '../theme/app_colors.dart';

class AiChatScreen extends StatefulWidget {
  final ApiService apiService;
  const AiChatScreen({super.key, required this.apiService});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  String? _currentSessionId;
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _sessions = [];
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _sessionsLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadSessions() async {
    final sessions = await widget.apiService.getChatSessions();
    if (!mounted) return;
    setState(() {
      _sessions = sessions;
      _sessionsLoaded = true;
    });
    // 首次加载时，自动打开最近一个会话
    if (_currentSessionId == null && sessions.isNotEmpty) {
      _loadMessages(sessions.first['session_id']);
    }
  }

  Future<void> _loadMessages(String sessionId) async {
    setState(() => _currentSessionId = sessionId);
    final msgs = await widget.apiService.getSessionMessages(sessionId);
    if (mounted) setState(() => _messages = msgs);
    _scrollToBottom();
  }

  Future<void> _newChat() async {
    setState(() {
      _currentSessionId = null;
      _messages = [];
    });
  }

  Future<void> _deleteSession(String sessionId) async {
    final ok = await widget.apiService.deleteChatSession(sessionId);
    if (ok && mounted) {
      await _loadSessions();
      if (_currentSessionId == sessionId) {
        setState(() {
          _currentSessionId = null;
          _messages = [];
        });
      }
    }
  }

  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isLoading) return;
    _inputController.clear();

    setState(() {
      _messages.add({
        "role": "user",
        "content": text,
        "created_at": DateTime.now().toString().substring(0, 19),
      });
      _isLoading = true;
    });
    _scrollToBottom();

    final result = await widget.apiService.sendMessage(
      sessionId: _currentSessionId,
      message: text,
    );

    if (!mounted) return;
    if (result != null) {
      setState(() {
        _currentSessionId = result['session_id'];
        _messages.add({
          "role": "assistant",
          "content": result['reply'],
          "created_at": DateTime.now().toString().substring(0, 19),
        });
        _isLoading = false;
      });
      _scrollToBottom();
      _loadSessions();
    } else {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("发送失败，请检查后端是否启动")),
      );
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _buildSessionSidebar(),
        const VerticalDivider(thickness: 1, width: 1),
        _buildChatArea(),
      ],
    );
  }

  // ============ 左侧会话列表 ============
  Widget _buildSessionSidebar() {
    final auth = context.watch<AuthProvider>();
    return SizedBox(
      width: 260,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _newChat,
                icon: const Icon(Icons.add, size: 18),
                label: const Text("新建对话"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _sessionsLoaded
                ? (_sessions.isEmpty
                    ? const Center(child: Text("暂无历史对话", style: TextStyle(color: Colors.grey)))
                    : ListView.builder(
                        itemCount: _sessions.length,
                        itemBuilder: (context, index) {
                          final session = _sessions[index];
                          final sid = session['session_id'] as String;
                          final isActive = sid == _currentSessionId;
                          return ListTile(
                            selected: isActive,
                            selectedTileColor: AppColors.background,
                            dense: true,
                            title: Text(
                              session['last_message'] ?? '新对话',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, fontWeight: isActive ? FontWeight.bold : FontWeight.normal),
                            ),
                            subtitle: Text('${session['message_count'] ?? 0} 条消息', style: const TextStyle(fontSize: 11)),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                              onPressed: () => _deleteSession(sid),
                            ),
                            onTap: () => _loadMessages(sid),
                          );
                        },
                      ))
                : const Center(child: CircularProgressIndicator()),
          ),
          const Divider(height: 1),
          // 底部用户信息 + 退出
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFFB2DFDB),
                  child: Text(
                    (auth.username ?? 'U')[0].toUpperCase(),
                    style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(auth.username ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                ),
                IconButton(
                  icon: const Icon(Icons.logout, size: 18, color: Colors.grey),
                  tooltip: "退出登录",
                  onPressed: () => auth.logout(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============ 右侧聊天区 ============
  Widget _buildChatArea() {
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(13), blurRadius: 4, offset: const Offset(0, 2))],
            ),
            child: const Row(
              children: [
                CircleAvatar(radius: 16, backgroundColor: AppColors.primary, child: Icon(Icons.smart_toy, color: Colors.white, size: 18)),
                SizedBox(width: 10),
                Text('云游先生 · AI 伴游', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          Expanded(
            child: _messages.isEmpty
                ? _buildWelcomeScreen()
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + (_isLoading ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_isLoading && index == _messages.length) return _buildLoadingBubble();
                      final msg = _messages[index];
                      final isUser = msg['role'] == 'user';
                      return _buildMessageBubble(msg, isUser);
                    },
                  ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildWelcomeScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.smart_toy, size: 80, color: AppColors.secondary),
          const SizedBox(height: 16),
          const Text('云游先生已就位', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('问我任何关于景点、路线、历史文化的问题吧！', style: TextStyle(color: AppColors.mutedFg, fontSize: 14)),
          const SizedBox(height: 32),
          Wrap(
            spacing: 8,
            children: [
              _buildQuickChip('推荐一个成都三日游路线'),
              _buildQuickChip('故宫有什么历史故事？'),
              _buildQuickChip('西安有哪些必去的景点？'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChip(String text) {
    return ActionChip(
      label: Text(text, style: const TextStyle(fontSize: 12)),
      avatar: const Icon(Icons.send, size: 14),
      onPressed: () {
        _inputController.text = text;
        _sendMessage();
      },
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isUser) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser ? AppColors.primary : Colors.grey.shade100,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
        ),
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              isUser ? '我' : '云游先生',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isUser ? Colors.white70 : AppColors.primary),
            ),
            const SizedBox(height: 4),
            SelectableText(
              msg['content'] ?? '',
              style: TextStyle(fontSize: 14, color: isUser ? Colors.white : Colors.black87, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text('云游先生正在思考...', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(13), blurRadius: 4, offset: const Offset(0, -2))],
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.image_outlined),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("图片功能即将上线"))),
            tooltip: "发送图片",
          ),
          Expanded(
            child: TextField(
              controller: _inputController,
              decoration: const InputDecoration(
                hintText: '输入你想问的问题...',
                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                isDense: true,
              ),
              maxLines: 3,
              minLines: 1,
              textInputAction: TextInputAction.newline,
              onSubmitted: (_) => _sendMessage(),
            ),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            backgroundColor: AppColors.primary,
            child: IconButton(
              icon: const Icon(Icons.send, color: Colors.white, size: 18),
              onPressed: _isLoading ? null : _sendMessage,
            ),
          ),
        ],
      ),
    );
  }
}
