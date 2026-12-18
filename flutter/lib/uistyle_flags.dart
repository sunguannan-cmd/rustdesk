import 'dart:convert';

import 'package:flutter_hbb/models/platform_model.dart';
import 'package:http/http.dart' as http;

/// 账号级功能开关（服务端下发）。
///
/// 读取 API 服务器静态文件 `/_admin/uu-flags.json`（即服务器上的
/// `/opt/rustdesk-api/resources/admin/uu-flags.json`），按登录账号名取配置：
///
/// ```json
/// {
///   "accounts": {
///     "test": { "hide_record": true, "hide_screenshot": true }
///   }
/// }
/// ```
///
/// 未登录、拉取失败或账号不在表里时，默认全部显示。结果会缓存到本地
/// `uu_account_flags`，断网时沿用上次的值。
class UUAccountFlags {
  static final Map<String, dynamic> _flags = {};
  static DateTime _lastTry = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _loaded = false;

  static void _loadCached() {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = bind.mainGetLocalOption(key: 'uu_account_flags');
      if (raw.isEmpty) return;
      final m = json.decode(raw);
      if (m is Map) {
        _flags.addAll(Map<String, dynamic>.from(m));
      }
    } catch (_) {}
  }

  static String _myAccount() {
    try {
      final raw = bind.mainGetLocalOption(key: 'user_info');
      if (raw.isEmpty) return '';
      final info = json.decode(raw);
      if (info is Map) {
        return (info['name'] ?? '').toString().trim();
      }
    } catch (_) {}
    return '';
  }

  static Future<void> refresh({bool force = false}) async {
    _loadCached();
    final now = DateTime.now();
    if (!force && now.difference(_lastTry).inSeconds < 30) return;
    _lastTry = now;
    try {
      final account = _myAccount();
      if (account.isEmpty) {
        _flags.clear();
        return;
      }
      final api = await bind.mainGetApiServer();
      if (api.trim().isEmpty) return;
      final base = api.trim().replaceFirst(RegExp(r'/+$'), '');
      final resp = await http
          .get(Uri.parse('$base/_admin/uu-flags.json'))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode != 200) return;
      final data = json.decode(utf8.decode(resp.bodyBytes));
      if (data is! Map) return;
      final accounts = data['accounts'];
      final next = <String, dynamic>{};
      if (accounts is Map && accounts[account] is Map) {
        next.addAll(Map<String, dynamic>.from(accounts[account] as Map));
      }
      _flags
        ..clear()
        ..addAll(next);
      await bind.mainSetLocalOption(
          key: 'uu_account_flags', value: json.encode(_flags));
    } catch (_) {
      // 网络失败沿用缓存值
    }
  }

  static bool _on(String key) {
    _loadCached();
    final v = _flags[key];
    return v == true || v == 1 || v == '1' || v == 'true' || v == 'Y';
  }

  static bool get hideRecord => _on('hide_record');
  static bool get hideScreenshot => _on('hide_screenshot');
}
