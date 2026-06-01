import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../api/api_service.dart';
import '../theme/app_colors.dart';
import '../providers/auth_provider.dart';
import 'my_reviews_screen.dart';

class ProfileScreen extends StatefulWidget {
  final ApiService apiService;
  const ProfileScreen({super.key, required this.apiService});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  Map<String, dynamic>? _profile;
  bool _loading = true;

  // 编辑状态
  final _userCtrl = TextEditingController();
  bool _editingName = false;
  bool _savingName = false;

  final _oldPwdCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();
  bool _savingPwd = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _loadProfile();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _userCtrl.dispose();
    _oldPwdCtrl.dispose();
    _newPwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final p = await widget.apiService.getUserProfile();
    if (mounted) {
      setState(() {
        _profile = p;
        _loading = false;
        _userCtrl.text = p?['username'] ?? '';
      });
    }
  }

  Future<void> _pickAvatar() async {
    final result = await FilePicker.pickFiles(
      type: FileType.image,
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null) return;

    final avatar = await widget.apiService.uploadAvatar(path);
    if (avatar != null && mounted) {
      setState(() => _profile?['avatar'] = avatar);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("头像已更新")));
    }
  }

  Future<void> _saveUsername() async {
    final name = _userCtrl.text.trim();
    if (name.length < 3) {
      _showError("昵称至少3位");
      return;
    }
    setState(() => _savingName = true);
    final result = await widget.apiService.updateUsername(name);
    if (mounted) {
      setState(() => _savingName = false);
      if (result != null) {
        setState(() {
          _editingName = false;
          _profile?['username'] = result;
        });
        // 同步更新 AuthProvider
        context.read<AuthProvider>().setUsername(result);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("昵称已更新")));
      } else {
        _showError("昵称修改失败");
      }
    }
  }

  Future<void> _savePassword() async {
    final oldPwd = _oldPwdCtrl.text;
    final newPwd = _newPwdCtrl.text;
    final confirm = _confirmPwdCtrl.text;

    if (oldPwd.isEmpty || newPwd.isEmpty) {
      _showError("请填写完整");
      return;
    }
    if (newPwd != confirm) {
      _showError("两次输入的新密码不一致");
      return;
    }
    if (newPwd.length < 4) {
      _showError("新密码至少4位");
      return;
    }
    if (oldPwd == newPwd) {
      _showError("新密码不能与原密码相同");
      return;
    }

    setState(() => _savingPwd = true);
    final result = await widget.apiService.changePassword(oldPwd, newPwd);
    if (mounted) {
      setState(() => _savingPwd = false);
      if (result != null) {
        _oldPwdCtrl.clear();
        _newPwdCtrl.clear();
        _confirmPwdCtrl.clear();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result)));
        // 密码修改成功，自动登出回到登录界面
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) context.read<AuthProvider>().logout();
        });
      } else {
        _showError("密码修改失败");
      }
    }
  }

  String _defaultDownloadDir() {
    return '${Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.'}\\Downloads';
  }

  Future<void> _saveDownloadFolder(String path) async {
    final folder = path.trim();
    if (folder.isEmpty) return;
    final result = await widget.apiService.setDownloadFolder(folder);
    if (mounted && result != null) {
      setState(() => _profile?['download_folder'] = result);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("下载路径已更新：$result")));
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: Colors.red.shade400,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("用户中心"),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(icon: Icon(Icons.person), text: "个人资料"),
            Tab(icon: Icon(Icons.lock), text: "修改密码"),
            Tab(icon: Icon(Icons.info), text: "关于"),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _buildProfileTab(),
                _buildPasswordTab(),
                _buildAboutTab(),
              ],
            ),
    );
  }

  // ==================== 资料页 ====================
  Widget _buildProfileTab() {
    final avatar = _profile?['avatar'] ?? '';
    final avatarWidget = (avatar.isNotEmpty)
        ? ClipOval(
            child: Image.network(
              '${ApiService.baseUrl}$avatar',
              width: 96,
              height: 96,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _defaultAvatar(),
            ),
          )
        : _defaultAvatar();

    return Center(
      child: SizedBox(
        width: 420,
        child: Column(
          children: [
            const SizedBox(height: 32),
            GestureDetector(
              onTap: _pickAvatar,
              child: Stack(
                children: [
                  avatarWidget,
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.camera_alt,
                          size: 18, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text("点击更换头像",
                style: TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 32),
            // 用户名
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _userCtrl,
                    enabled: _editingName,
                    decoration: InputDecoration(
                      labelText: "昵称",
                      prefixIcon: const Icon(Icons.edit),
                      border: const OutlineInputBorder(
                          borderRadius:
                              BorderRadius.all(Radius.circular(12))),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (_editingName) ...[
                  TextButton(
                    onPressed: () => setState(() => _editingName = false),
                    child: const Text("取消"),
                  ),
                  ElevatedButton(
                    onPressed: _savingName ? null : _saveUsername,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white),
                    child: _savingName
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Text("保存"),
                  ),
                ] else
                  ElevatedButton(
                    onPressed: () => setState(() => _editingName = true),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white),
                    child: const Text("修改"),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            // 注册时间
            ListTile(
              leading: Icon(Icons.calendar_today, color: AppColors.primary),
              title: const Text("注册时间"),
              subtitle: Text(_profile?['created_at'] ?? '-'),
            ),
            const Divider(),
            // 下载路径设置
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.folder_open, color: AppColors.primary, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: TextEditingController(
                          text: _profile?['download_folder'] ?? _defaultDownloadDir()),
                      decoration: const InputDecoration(
                        labelText: "导出下载路径",
                        hintText: "输入文件夹路径后按回车保存",
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(Radius.circular(10))),
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 13),
                      onSubmitted: (path) => _saveDownloadFolder(path),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.rate_review_outlined, color: Colors.orange),
              title: const Text("我的活动"),
              subtitle: const Text("评价、评论、点赞记录"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => MyReviewsScreen(
                      apiService: widget.apiService,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _defaultAvatar() {
    final name = _profile?['username'] ?? 'U';
    return CircleAvatar(
      radius: 48,
      backgroundColor: AppColors.secondary,
      child: Text(
        name[0].toUpperCase(),
        style: const TextStyle(
            fontSize: 36, color: Colors.white, fontWeight: FontWeight.bold),
      ),
    );
  }

  // ==================== 密码页 ====================
  Widget _buildPasswordTab() {
    return Center(
      child: SizedBox(
        width: 380,
        child: Column(
          children: [
            const SizedBox(height: 40),
            Icon(Icons.lock_outline, size: 56, color: AppColors.primary),
            const SizedBox(height: 16),
            const Text("修改登录密码",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 32),
            TextField(
              controller: _oldPwdCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "原密码",
                prefixIcon: Icon(Icons.vpn_key),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _newPwdCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "新密码（至少4位）",
                prefixIcon: Icon(Icons.lock),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _confirmPwdCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: "确认新密码",
                prefixIcon: Icon(Icons.lock),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
              onSubmitted: (_) => _savePassword(),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _savingPwd ? null : _savePassword,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _savingPwd
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text("确认修改", style: TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== 关于页 ====================
  Widget _buildAboutTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Column(
        children: [
          const Icon(Icons.public, size: 64, color: AppColors.primary),
          const SizedBox(height: 12),
          const Text("景胜云游 · Cloud Touring",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text("v1.0.0 (build 1)",
              style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 6),
          const Text("Flutter SDK 3.10 · Dart 3.10 · Windows",
              style: TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 28),

          // 技术栈
          _buildSectionCard("技术架构", [
            "前端框架: Flutter Desktop (Windows)",
            "后端框架: FastAPI + Uvicorn",
            "数据库: MySQL + Tortoise ORM",
            "AI 引擎: DeepSeek V4",
            "地图服务: 高德开放平台",
            "路径算法: DFS + 遗传算法 + 模拟退火",
            "推荐算法: Apriori 关联分析",
          ]),
          const SizedBox(height: 16),

          // 免责声明
          _buildSectionCard("免责声明", [
            "1. 本软件仅供个人旅行规划参考使用，不构成任何商业建议。",
            "2. 景点数据来源于高德开放平台，信息的准确性和时效性以高德官方为准。",
            "3. AI 生成的行程建议仅供参考，用户应结合实际情况自行判断。",
            "4. 开发者不对因使用本软件而产生的任何直接或间接损失承担责任。",
            "5. 用户发布的内容（游记、评价等）由用户自行承担责任。",
          ]),
          const SizedBox(height: 16),

          // 开源协议
          _buildSectionCard("开源协议许可", [
            "—— Flutter / Dart 生态 ——",
            "Flutter (BSD 3-Clause)",
            "dio (MIT)",
            "provider (MIT)",
            "shared_preferences (BSD 3-Clause)",
            "flutter_map (BSD 3-Clause)",
            "latlong2 (MIT)",
            "file_picker (MIT)",
            "speech_to_text (MIT)",
            "record (MIT)",
            "",
            "—— Python 生态 ——",
            "FastAPI (MIT)",
            "Uvicorn (BSD 3-Clause)",
            "Tortoise ORM (Apache 2.0)",
            "aiomysql (MIT)",
            "Pydantic (MIT)",
            "bcrypt (Apache 2.0)",
            "PyJWT (MIT)",
            "httpx (BSD 3-Clause)",
            "python-docx (MIT)",
            "aiofiles (Apache 2.0)",
          ]),
          const SizedBox(height: 16),

          const Text("© 2026 景胜云游团队",
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionCard(String title, List<String> items) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const Divider(),
          ...items.map((line) {
            if (line.isEmpty) return const SizedBox(height: 6);
            final isHeader = line.startsWith("——");
            return Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Text(line,
                  style: TextStyle(
                    fontSize: 12,
                    color: isHeader ? AppColors.primary : AppColors.mutedFg,
                    fontWeight: isHeader ? FontWeight.w600 : FontWeight.normal,
                  )),
            );
          }),
        ],
      ),
    );
  }
}
