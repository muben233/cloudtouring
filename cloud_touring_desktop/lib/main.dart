import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/api_service.dart';
import 'providers/auth_provider.dart';
import 'screens/login_screen.dart';
import 'screens/main_layout.dart';
import 'theme/app_theme.dart';

void main() {
  final apiService = ApiService();
  runApp(CloudTouringApp(apiService: apiService));
}

class CloudTouringApp extends StatelessWidget {
  final ApiService apiService;
  const CloudTouringApp({super.key, required this.apiService});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AuthProvider(apiService),
      child: MaterialApp(
        title: '景胜云游 Desktop',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: _AppEntry(apiService: apiService),
      ),
    );
  }
}

class _AppEntry extends StatelessWidget {
  final ApiService apiService;
  const _AppEntry({required this.apiService});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isLoggedIn) {
      return MainLayout(apiService: apiService);
    }
    return LoginScreen(onLoginSuccess: () {});
  }
}
