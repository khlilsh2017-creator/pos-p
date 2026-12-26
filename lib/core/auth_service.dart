import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'api_client.dart';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const String _kUser = 'pos_user';
  static const String _kSavedAccounts = 'pos_saved_accounts_v2';
  static const String _kPinnedTab = 'pos_pinned_tab_v2';
  static const String _kDarkMode = 'pos_dark_mode_v2';

  final ValueNotifier<UserModel?> currentUser = ValueNotifier<UserModel?>(null);
  final ValueNotifier<bool> darkMode = ValueNotifier<bool>(false);
  final ValueNotifier<String> pinnedScreen = ValueNotifier<String>('add_order');

  List<SavedAccount> savedAccounts = [];

  Future<void> init() async {
    await ApiClient.instance.init();
    final prefs = await SharedPreferences.getInstance();

    darkMode.value = prefs.getBool(_kDarkMode) ?? false;
    pinnedScreen.value = prefs.getString(_kPinnedTab) ?? 'add_order';

    // Load saved accounts
    final rawAcc = prefs.getString(_kSavedAccounts);
    if (rawAcc != null && rawAcc.isNotEmpty) {
      try {
        final list = jsonDecode(rawAcc) as List;
        savedAccounts = list
            .whereType<Map<String, dynamic>>()
            .map(SavedAccount.fromJson)
            .toList();
      } catch (_) {}
    }

    // Restore local user immediately for fast startup & offline resilience
    final rawUser = prefs.getString(_kUser);
    if (ApiClient.instance.token.isNotEmpty && rawUser != null && rawUser.isNotEmpty) {
      try {
        currentUser.value = UserModel.fromJson(jsonDecode(rawUser) as Map<String, dynamic>);
      } catch (_) {}
      // Validate session silently in background
      _validateSessionInBackground();
    }

    ApiClient.instance.onUnauthorized = () {
      logout();
    };
  }

  Future<void> _validateSessionInBackground() async {
    try {
      final data = await ApiClient.instance.get('/auth/me', pageName: 'flutter/startup');
      if (data is Map<String, dynamic> && data['user'] is Map<String, dynamic>) {
        final u = UserModel.fromJson(data['user'] as Map<String, dynamic>);
        currentUser.value = u;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kUser, jsonEncode(u.toJson()));
      }
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await logout();
      }
    } catch (_) {
      // Keep offline cached session
    }
  }

  Future<UserModel> login({
    required String username,
    required String password,
    bool rememberAccount = true,
  }) async {
    final data = await ApiClient.instance.request(
      '/auth/login',
      method: 'POST',
      body: {'username': username.trim(), 'password': password},
      pageName: 'flutter/login',
      authRequired: false,
    );

    if (data is! Map<String, dynamic> || data['token'] == null) {
      throw const ApiException('بيانات الدخول غير صحيحة');
    }

    final token = data['token'].toString();
    await ApiClient.instance.setToken(token);

    final userMap = (data['user'] is Map<String, dynamic>)
        ? data['user'] as Map<String, dynamic>
        : {'username': username.trim(), 'name': username.trim()};
    final user = UserModel.fromJson(userMap);
    currentUser.value = user;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUser, jsonEncode(user.toJson()));

    if (rememberAccount) {
      savedAccounts.removeWhere((a) => a.username == username.trim());
      savedAccounts.insert(
        0,
        SavedAccount(
          username: username.trim(),
          password: password,
          name: user.name,
          role: user.role,
        ),
      );
      if (savedAccounts.length > 6) {
        savedAccounts = savedAccounts.sublist(0, 6);
      }
      await prefs.setString(
        _kSavedAccounts,
        jsonEncode(savedAccounts.map((e) => e.toJson()).toList()),
      );
    }

    return user;
  }

  Future<void> removeSavedAccount(String username) async {
    savedAccounts.removeWhere((a) => a.username == username);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kSavedAccounts,
      jsonEncode(savedAccounts.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> toggleDarkMode() async {
    darkMode.value = !darkMode.value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDarkMode, darkMode.value);
  }

  Future<void> setPinnedScreen(String screenId) async {
    pinnedScreen.value = screenId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPinnedTab, screenId);
  }

  Future<void> logout() async {
    await ApiClient.instance.setToken('');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUser);
    currentUser.value = null;
  }
}
