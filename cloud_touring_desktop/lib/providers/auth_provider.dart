import 'package:flutter/material.dart';
import '../api/api_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _apiService;
  String? _username;
  bool _loggedIn = false;

  AuthProvider(this._apiService);

  bool get isLoggedIn => _loggedIn;
  String? get username => _username;

  Future<String?> register(String username, String password) async {
    final result = await _apiService.register(username, password);
    if (result == username) {
      return await login(username, password);
    }
    return result;
  }

  Future<String?> login(String username, String password) async {
    final result = await _apiService.login(username, password);
    if (result != null && result.length > 10) {
      _loggedIn = true;
      _username = username;
      notifyListeners();
      return null; // 成功
    }
    return result ?? '登录失败';
  }

  void setUsername(String username) {
    _username = username;
    notifyListeners();
  }

  void logout() {
    _apiService.clearToken();
    _loggedIn = false;
    _username = null;
    notifyListeners();
  }
}
