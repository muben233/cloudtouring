import 'dart:io';
import 'package:dio/dio.dart';
import '../models/site_model.dart';
import '../models/restaurant_model.dart';
import 'package:latlong2/latlong.dart';

class ApiService {
  static const String baseUrl = "http://127.0.0.1:8000";
  String? _token;

  bool get hasToken => _token != null;

  late final Dio _dio;

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
    ));
    // 拦截器：自动给每个请求注入 Token
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        if (_token != null) {
          options.headers["Authorization"] = "Bearer $_token";
        }
        handler.next(options);
      },
    ));
  }

  /// 设置登录 Token（登录成功后调用）
  void setToken(String token) {
    _token = token;
  }

  /// 清除 Token（登出时调用）
  void clearToken() {
    _token = null;
  }

  // ==================== 用户注册/登录 ====================

  Future<String?> register(String username, String password) async {
    try {
      final response = await _dio.post('/user/register', data: {
        "username": username,
        "password": password,
      });
      if (response.data['code'] == 200) {
        return response.data['data']['username'];
      }
      return null;
    } on DioException catch (e) {
      return e.response?.data['detail'] ?? '注册失败';
    }
  }

  Future<String?> login(String username, String password) async {
    try {
      final response = await _dio.post('/user/login', data: {
        "username": username,
        "password": password,
      });
      if (response.data['code'] == 200) {
        final token = response.data['data']['access_token'] as String;
        setToken(token);
        return token;
      }
      return null;
    } on DioException catch (e) {
      return e.response?.data['detail'] ?? '登录失败';
    }
  }

  // ==================== 用户中心 ====================

  Future<Map<String, dynamic>?> getUserProfile() async {
    try {
      final response = await _dio.get('/user/me');
      if (response.data['code'] == 200) {
        return response.data['data'];
      }
      return null;
    } catch (e) {
      print("获取用户信息失败: $e");
      return null;
    }
  }

  Future<String?> updateUsername(String username) async {
    try {
      final response = await _dio.put('/user/profile', queryParameters: {
        "username": username,
      });
      if (response.data['code'] == 200) {
        return response.data['data']['username'];
      }
      return null;
    } on DioException {
      return null;
    }
  }

  Future<String?> setDownloadFolder(String folder) async {
    try {
      final response = await _dio.put('/user/download_folder', queryParameters: {
        "folder": folder,
      });
      if (response.data['code'] == 200) {
        return response.data['data']['download_folder'];
      }
      return null;
    } on DioException catch (e) {
      return e.response?.data['detail'] ?? '设置失败';
    }
  }

  Future<String?> changePassword(String oldPwd, String newPwd) async {
    try {
      final response = await _dio.post('/user/change_password', data: {
        "old_password": oldPwd,
        "new_password": newPwd,
      });
      if (response.data['code'] == 200) {
        return response.data['message'];
      }
      return null;
    } on DioException {
      return null;
    }
  }

  Future<String?> uploadAvatar(String filePath) async {
    try {
      final formData = FormData.fromMap({
        "file": await MultipartFile.fromFile(filePath),
      });
      final response = await _dio.post('/user/upload_avatar', data: formData);
      if (response.data['code'] == 200) {
        return response.data['data']['avatar'];
      }
      return null;
    } catch (e) {
      print("上传头像失败: $e");
      return null;
    }
  }

  Future<bool> deletePlan(int planId) async {
    try {
      final response = await _dio.delete('/plan/$planId');
      return response.data['code'] == 200;
    } catch (e) {
      print("删除行程失败: $e");
      return false;
    }
  }

  Future<String?> exportPlan(int planId, String savePath, {String budget = "中等"}) async {
    try {
      final response = await _dio.get(
        '/plan/$planId/export',
        queryParameters: {'budget': budget},
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      if (response.statusCode == 200) {
        final file = File(savePath);
        await file.writeAsBytes(response.data);
        return savePath;
      }
      return null;
    } on DioException catch (e) {
      print("导出行程失败: ${e.message}");
      return null;
    }
  }

  // ==================== 我的行程 ====================

  Future<Map<String, dynamic>?> getMyPlanDetail(int planId) async {
    try {
      final response = await _dio.get('/plan/$planId');
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("获取行程详情失败: $e");
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getMyPlans() async {
    try {
      final response = await _dio.get('/plan/my');
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']['plans'] ?? []);
      }
      return [];
    } catch (e) {
      print("获取我的行程失败: $e");
      return [];
    }
  }

  // ==================== 路线优化 ====================

  Future<Map<String, dynamic>?> optimizeRoute(List<int> siteIds, {bool splitByDay = false, int days = 1}) async {
    try {
      final response = await _dio.post('/plan/optimize', data: {
        "site_ids": siteIds,
        "algorithm": "auto",
        "split_by_day": splitByDay,
        "days": days,
      });
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("路线优化失败: $e");
      return null;
    }
  }

  // ==================== 周边美食 ====================

  Future<List<Map<String, dynamic>>> getNearbyRestaurants(List<int> siteIds, {double radius = 5.0}) async {
    try {
      final response = await _dio.post('/restaurant/nearby_route', data: {
        "site_ids": siteIds,
        "radius": radius,
      });
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']['restaurants'] ?? []);
      }
      return [];
    } catch (e) {
      print("获取餐厅失败: $e");
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getRestaurantsByIds(List<int> ids) async {
    try {
      final resp = await _dio.post('/restaurant/batch', data: {"ids": ids});
      if (resp.data['code'] == 200) return List<Map<String, dynamic>>.from(resp.data['data'] ?? []);
      return [];
    } catch (e) { print("批量查询餐厅失败: $e"); return []; }
  }

  Future<RestaurantModel?> getRestaurantDetail(int id) async {
    try {
      final resp = await _dio.get('/restaurant/$id');
      if (resp.data['code'] == 200) return RestaurantModel.fromJson(resp.data['data']);
      return null;
    } catch (e) { print("获取餐厅详情失败: $e"); return null; }
  }

  Future<List<Map<String, dynamic>>> getRestaurantReviews(int restaurantId) async {
    try {
      final resp = await _dio.get('/restaurant/$restaurantId/reviews');
      if (resp.data['code'] == 200) return List<Map<String, dynamic>>.from(resp.data['data'] ?? []);
      return [];
    } catch (e) { print("获取餐厅评价失败: $e"); return []; }
  }

  Future<Map<String, dynamic>?> addRestaurantReview(int restaurantId, String content, int rating) async {
    try {
      final resp = await _dio.post('/restaurant/$restaurantId/review', data: {
        "content": content,
        "rating": rating,
      });
      if (resp.data['code'] == 200) return resp.data['data'];
      return null;
    } catch (e) { print("发表餐厅评价失败: $e"); return null; }
  }

  Future<List<Map<String, dynamic>>> searchSites(String keyword, {bool loose = false, int limit = 8}) async {
    try {
      final response = await _dio.get('/site/search', queryParameters: {
        "keyword": keyword,
        "limit": limit,
        "loose": loose,
      });
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']['results'] ?? []);
      }
      return [];
    } catch (e) {
      print("搜索失败: $e");
      return [];
    }
  }

  Future<List<String>> getCities() async {
    try {
      final response = await _dio.get('/site/cities');
      if (response.data['code'] == 200) return List<String>.from(response.data['data']);
      return [];
    } catch (e) {
      print("获取城市失败: $e");
      return [];
    }
  }

  // ==================== 智能规划 ====================

  Future<Map<String, dynamic>?> smartPlan({
    required String city,
    required int days,
    required String budget,
    required List<String> style,
  }) async {
    try {
      final response = await _dio.post('/plan/smart', data: {
        "city": city,
        "days": days,
        "budget": budget,
        "style": style,
      });
      if (response.data['code'] == 200) return response.data['data'];
      return response.data; // 返回错误信息
    } catch (e) {
      print("智能规划失败: $e");
      return null;
    }
  }

  // ==================== 收藏夹 ====================

  Future<bool> toggleFavorite(int planId) async {
    try {
      final response = await _dio.post('/favorite/toggle/$planId');
      return response.data['code'] == 200;
    } catch (e) {
      print("收藏操作失败: $e");
      return false;
    }
  }

  Future<bool> toggleSiteFavorite(int siteId) async {
    try {
      final response = await _dio.post('/favorite/toggle/site/$siteId');
      return response.data['code'] == 200;
    } catch (e) {
      print("收藏景点失败: $e");
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getFavorites() async {
    try {
      final response = await _dio.get('/favorite/list');
      if (response.data['code'] == 200) return List<Map<String, dynamic>>.from(response.data['data']);
      return [];
    } catch (e) {
      print("获取收藏失败: $e");
      return [];
    }
  }

  Future<bool> reorderFavorites(List<Map<String, int>> items) async {
    try {
      final response = await _dio.put('/favorite/reorder', data: {"items": items});
      return response.data['code'] == 200;
    } catch (e) {
      print("排序更新失败: $e");
      return false;
    }
  }

  // ==================== 历史评价 ====================

  Future<Map<String, dynamic>?> getSiteReviews(int siteId) async {
    try {
      final response = await _dio.get('/review/site/$siteId');
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("获取景点评价失败: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> getMyActivity() async {
    try {
      final resp = await _dio.get('/review/activity');
      if (resp.data['code'] == 200) return resp.data['data'];
      return null;
    } catch (e) { print("获取活动记录失败: $e"); return null; }
  }

  Future<List<Map<String, dynamic>>> getMyReviews() async {
    try {
      final response = await _dio.get('/review/my');
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']['reviews'] ?? []);
      }
      return [];
    } catch (e) {
      print("获取评价列表失败: $e");
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getMyReviewedSites() async {
    try {
      final response = await _dio.get('/review/my/sites');
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']['sites'] ?? []);
      }
      return [];
    } catch (e) {
      print("获取已评价景点失败: $e");
      return [];
    }
  }

  Future<Map<String, dynamic>?> createReview({
    required int siteId,
    required String content,
    required int rating,
  }) async {
    try {
      final response = await _dio.post('/review/create', data: {
        "site_id": siteId,
        "content": content,
        "rating": rating,
      });
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("发布评价失败: $e");
      return null;
    }
  }

  // ==================== 好友消息 ====================

  Future<Map<String, dynamic>?> sendFriendMessage({
    required int receiverId,
    required String content,
    String msgType = "text",
    int? planId,
  }) async {
    try {
      final response = await _dio.post('/message/send', data: {
        "receiver_id": receiverId,
        "content": content,
        "msg_type": msgType,
        if (planId != null) "plan_id": planId,
      });
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } on DioException catch (e) {
      print("发送消息失败: ${e.response?.data}");
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getChatMessages(int friendId) async {
    try {
      final response = await _dio.get('/message/chat/$friendId');
      if (response.data['code'] == 200) return List<Map<String, dynamic>>.from(response.data['data']);
      return [];
    } catch (e) {
      print("获取聊天失败: $e");
      return [];
    }
  }

  // ==================== 好友系统 ====================

  Future<Map<int, int>> getUnreadCounts() async {
    try {
      final response = await _dio.get('/friend/unread');
      if (response.data['code'] == 200) {
        final data = response.data['data'] as List;
        final map = <int, int>{};
        for (final item in data) {
          map[item['friend_id']] = item['unread'] ?? 0;
        }
        return map;
      }
      return {};
    } catch (e) {
      return {};
    }
  }

  Future<void> markRead(int friendId) async {
    try {
      await _dio.post('/friend/read/$friendId');
    } catch (_) {}
  }

  // ==================== 好友系统 ====================

  Future<String?> addFriend(String username) async {
    try {
      final response = await _dio.post('/friend/add', data: {
        "username": username,
      });
      if (response.data['code'] == 200) return response.data['message'];
      return null;
    } on DioException catch (e) {
      return e.response?.data['detail'] ?? '添加失败';
    }
  }

  Future<List<Map<String, dynamic>>> getFriendRequests() async {
    try {
      final response = await _dio.get('/friend/requests');
      if (response.data['code'] == 200) return List<Map<String, dynamic>>.from(response.data['data']);
      return [];
    } catch (e) {
      print("获取好友请求失败: $e");
      return [];
    }
  }

  Future<bool> acceptFriend(int requestId) async {
    try {
      final response = await _dio.post('/friend/accept/$requestId');
      return response.data['code'] == 200;
    } catch (e) {
      print("接受好友失败: $e");
      return false;
    }
  }

  Future<bool> rejectFriend(int requestId) async {
    try {
      final response = await _dio.post('/friend/reject/$requestId');
      return response.data['code'] == 200;
    } catch (e) {
      print("拒绝好友失败: $e");
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getFriendList() async {
    try {
      final response = await _dio.get('/friend/list');
      if (response.data['code'] == 200) return List<Map<String, dynamic>>.from(response.data['data']);
      return [];
    } catch (e) {
      print("获取好友列表失败: $e");
      return [];
    }
  }

  Future<bool> updateRemark(int friendId, String remark) async {
    try {
      final response = await _dio.put('/friend/remark/$friendId',
          queryParameters: {"remark": remark});
      return response.data['code'] == 200;
    } catch (e) {
      print("修改备注失败: $e");
      return false;
    }
  }

  Future<bool> setFriendGroup(int friendId, String group) async {
    try {
      final response = await _dio.put('/friend/group/$friendId',
          queryParameters: {"group": group});
      return response.data['code'] == 200;
    } catch (e) {
      print("设置分组失败: $e");
      return false;
    }
  }

  Future<bool> removeFriend(int friendId) async {
    try {
      final response = await _dio.delete('/friend/remove/$friendId');
      return response.data['code'] == 200;
    } catch (e) {
      print("删除好友失败: $e");
      return false;
    }
  }

  // ==================== 社区广场 ====================

  Future<bool> publishPlan(int planId) async {
    try {
      final response = await _dio.put('/plan/$planId/publish');
      return response.data['code'] == 200;
    } catch (e) {
      print("发布行程失败: $e");
      return false;
    }
  }

  Future<Map<String, dynamic>?> publishTravelogue({
    required String title,
    required String content,
    int? planId,
  }) async {
    try {
      final data = {
        "title": title,
        "content": content,
        if (planId != null) "plan_id": planId,
      };
      final response = await _dio.post('/community/publish', data: data);
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("发布游记失败: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> getTravelogueDetail(int id) async {
    try {
      final response = await _dio.get('/community/travelogue/$id');
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("获取游记详情失败: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> toggleTravelogueLike(int travelogueId) async {
    try {
      final resp = await _dio.post('/community/travelogue/$travelogueId/like');
      if (resp.data['code'] == 200) return resp.data['data'];
      return null;
    } catch (e) { print("游记点赞失败: $e"); return null; }
  }

  Future<Map<String, dynamic>?> addTravelogueComment(int travelogueId, String content) async {
    try {
      final resp = await _dio.post('/community/travelogue/$travelogueId/comment', data: {"content": content});
      if (resp.data['code'] == 200) return resp.data['data'];
      return null;
    } catch (e) { print("游记评论失败: $e"); return null; }
  }

  Future<List<Map<String, dynamic>>> getTravelogueComments(int travelogueId) async {
    try {
      final resp = await _dio.get('/community/travelogue/$travelogueId/comments');
      if (resp.data['code'] == 200) return List<Map<String, dynamic>>.from(resp.data['data']);
      return [];
    } catch (e) { print("获取游记评论失败: $e"); return []; }
  }

  Future<bool> toggleTravelogueFavorite(int travelogueId) async {
    try {
      final response = await _dio.post('/favorite/toggle/travelogue/$travelogueId');
      return response.data['code'] == 200;
    } catch (e) {
      print("收藏游记失败: $e");
      return false;
    }
  }

  Future<Map<String, dynamic>?> getCommunityFeed({int page = 1, int size = 10}) async {
    try {
      final response = await _dio.get('/community/feed', queryParameters: {
        "page": page,
        "size": size,
      });
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("获取社区流失败: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> getPlanDetail(int planId) async {
    try {
      final response = await _dio.get('/community/$planId');
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("获取游记详情失败: $e");
      return null;
    }
  }

  Future<bool> toggleLike(int planId) async {
    try {
      final response = await _dio.post('/community/$planId/like');
      return response.data['code'] == 200;
    } catch (e) {
      print("点赞失败: $e");
      return false;
    }
  }

  Future<Map<String, dynamic>?> addComment(int planId, String content) async {
    try {
      final response = await _dio.post('/community/$planId/comment', data: {
        "content": content,
      });
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("评论失败: $e");
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getComments(int planId) async {
    try {
      final response = await _dio.get('/community/$planId/comments');
      if (response.data['code'] == 200) return List<Map<String, dynamic>>.from(response.data['data']);
      return [];
    } catch (e) {
      print("获取评论失败: $e");
      return [];
    }
  }

  Future<Map<String, dynamic>?> importPlan(int planId) async {
    try {
      final response = await _dio.post('/community/$planId/import');
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("导入路线失败: $e");
      return null;
    }
  }

  // ==================== 首页推荐 ====================

  Future<Map<String, dynamic>?> getHomeRecommend() async {
    try {
      final response = await _dio.get('/home/recommend');
      if (response.data['code'] == 200) return response.data['data'];
      return null;
    } catch (e) {
      print("获取首页推荐失败: $e");
      return null;
    }
  }

  // ==================== 语音识别 ====================

  Future<String?> recognizeSpeech(String filePath) async {
    try {
      final file = await MultipartFile.fromFile(filePath, filename: 'speech.wav');
      final formData = FormData();
      formData.files.add(MapEntry('file', file));

      final response = await _dio.post('/speech/recognize', data: formData);
      if (response.data['code'] == 200) {
        return response.data['data']['text'] as String?;
      }
      print("语音识别失败: ${response.data['message']}");
      return null;
    } catch (e) {
      print("语音识别网络请求失败: $e");
      return null;
    }
  }

  // 保留之前的 ping 方法...
  Future<String> pingBackend() async {
    try {
      final response = await _dio.get('/ping');
      return response.data['message'] ?? '请求成功，但没有返回 message';
    } catch (e) {
      return '连接失败: $e';
    }
  }

  Future<List<Map<String, dynamic>>> getSitesByCity(String city) async {
    try {
      final response = await _dio.get('/site/list', queryParameters: {"city": city});
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data'] ?? []);
      }
      return [];
    } catch (e) {
      print("获取城市景点失败: $e");
      return [];
    }
  }

  Future<List<SiteModel>> getSitesByIds(List<int> ids) async {
    try {
      final response = await _dio.post('/site/batch', data: {"ids": ids});
      if (response.data['code'] == 200) {
        final dataList = List<Map<String, dynamic>>.from(response.data['data'] ?? []);
        return dataList.map((json) => SiteModel.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      print("批量查询景点失败: $e");
      return [];
    }
  }

  Future<SiteModel?> getSiteDetail(int id) async {
    try {
      final response = await _dio.get('/site/$id');
      if (response.data['code'] == 200) {
        return SiteModel.fromJson(response.data['data']);
      }
      return null;
    } catch (e) {
      print("获取景点详情失败: $e");
      return null;
    }
  }

  // --- 新增：获取景点列表的方法 ---
  // --- 更新：获取景点列表的方法 ---
  Future<List<SiteModel>> getRecommendedSites() async {
    try {
      // 1. 换成你真实的路由路径
      final response = await _dio.get('/site/list'); 
      
      // 2. 判断业务状态码 (你的代码里成功是返回 code: 200)
      if (response.data['code'] == 200) {
        // 3. 提取真实的列表数据 (在 'data' 字段里)
        List<dynamic> dataList = response.data['data']; 
        
        // 4. 映射为 Dart 对象列表
        return dataList.map((json) => SiteModel.fromJson(json)).toList();
      } else {
        print("后端返回错误: ${response.data['message']}");
        return [];
      }
    } catch (e) {
      print("获取景点网络失败: $e");
      return [];
    }
  }
  // --- 新增：调用智能路线规划引擎 ---
  // --- 真实对接：调用 Apriori 智能路线推演 ---
  // --- 更新：调用后端的 Apriori 智能推演引擎 ---
  Future<List<int>?> recommendNextSites(List<int> currentSiteIds) async {
    try {
      // 构造符合后端 CanvasState 的结构 (传入当前购物车里的景点 ID)
      final requestData = {
        "current_sites": currentSiteIds
      };

      // 呼叫 FastAPI 中的 /plan/recommend 接口
      final response = await _dio.post('/plan/recommend', data: requestData);
      
      if (response.data['code'] == 200) {
        // 后端返回的是 recommended_next_sites: [3, 5] 这种 ID 列表
        List<dynamic> recSites = response.data['data']['recommended_next_sites'];
        return recSites.map((e) => e as int).toList();
      } else {
        print("推演失败: ${response.data['message']}");
        return null;
      }
    } catch (e) {
      print("Apriori 推荐网络请求失败: $e");
      return null;
    }
  }
  // --- 新增：保存用户的行程画布 ---
  Future<bool> saveTravelPlan(String title, List<int> orderedSiteIds, {bool isPublic = false, List<Map<String, dynamic>>? dayGroups, List<int>? restaurantIds}) async {
    try {
      final requestData = {
        "title": title,
        "canvas_data": {
          "ordered_sites": orderedSiteIds,
          if (dayGroups != null && dayGroups.isNotEmpty) "day_groups": dayGroups,
          if (restaurantIds != null && restaurantIds.isNotEmpty) "restaurant_ids": restaurantIds,
        },
        "is_public": isPublic
      };

      // 注意：这里需要携带 Token 才能保存（根据您的后端要求需登录）
      // 如果您目前前端还没接登录，可以先在请求头硬编码一个后端生成的 Token 测试，或者临时关闭后端的 Depends(get_current_user)
      final response = await _dio.post(
        '/plan/create', 
        data: requestData,
        // options: Options(headers: {"Authorization": "Bearer 您的Token"}) // 接了登录后把这里解开
      );
      
      if (response.data['code'] == 200) {
        print("保存成功: ${response.data['message']}");
        return true;
      } else {
        print("保存失败: ${response.data['message']}");
        return false;
      }
    } catch (e) {
      print("保存行程网络请求失败: $e");
      return false;
    }
  }
  // ==================== AI 伴游 Chat 模块 ====================

  Future<Map<String, dynamic>?> sendMessage({
    String? sessionId,
    required String message,
    String? imageUrl,
  }) async {
    try {
      final requestData = {
        "message": message,
        if (sessionId != null) "session_id": sessionId,
        if (imageUrl != null) "image_url": imageUrl,
      };
      final response = await _dio.post('/chat/send',
          data: requestData);
      if (response.data['code'] == 200) {
        return response.data['data'];
      }
      return null;
    } catch (e) {
      print("发送消息失败: $e");
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getChatSessions() async {
    try {
      final response = await _dio.get('/chat/sessions');
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']);
      }
      return [];
    } catch (e) {
      print("获取会话列表失败: $e");
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getSessionMessages(String sessionId) async {
    try {
      final response = await _dio.get('/chat/sessions/$sessionId');
      if (response.data['code'] == 200) {
        return List<Map<String, dynamic>>.from(response.data['data']);
      }
      return [];
    } catch (e) {
      print("获取会话消息失败: $e");
      return [];
    }
  }

  Future<bool> deleteChatSession(String sessionId) async {
    try {
      final response = await _dio.delete('/chat/sessions/$sessionId');
      return response.data['code'] == 200;
    } catch (e) {
      print("删除会话失败: $e");
      return false;
    }
  }

  // --- 向后端索要真实的贴地路线 ---
  Future<List<LatLng>> getRealRoute(List<int> siteIds) async {
    try {
      final response = await _dio.post('/plan/real_route', data: {
        "site_ids": siteIds
      });
      
      if (response.data['code'] == 200) {
        List<dynamic> data = response.data['data'];
        // 把后端的 JSON 坐标转换为 Flutter 地图所需的 LatLng 对象
        return data.map((e) => LatLng(e['latitude'], e['longitude'])).toList();
      }
      return [];
    } catch (e) {
      print("获取真实路线网络失败: $e");
      return [];
    }
  }
}