import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'uu_bid_config.dart';

/// 2026-12-22 招标模式服务端对接层。
///
/// 服务端 bid_dispatch（systemd 服务，nginx 9443 /bid/ 反代）：
///   - GET  https://<host>:9443/bid/machines  主控拉 4 台名单（带 token）
///   - POST https://<host>:9443/bid/register  投标机自注册（带 token）
/// token 用 apimain 签发的 access_token；服务端只读 apimain 的 sqlite 校验。
/// 拉名单要求账号在服务端主控白名单（本机默认 admin），否则 403。
/// 投标机无需人工登录：用预置投标机账号自动登录取 token；slot 省略/0 时
/// 服务端自动分配 1-4 中最小空槽位，同 ID 重复上报复用原槽位。

/// 招标服务地址。与 uistyle_server.dart 的 kUUIdServer 同一台机器。
/// 走 nginx 9443 的 /bid/ 反代（云安全组只放行了 21114/8080/9443/9444，
/// bid_dispatch 的 8451 直连端口在公网不可达）。9443 用自签证书，见 _newClient。
const String kBidServiceBase = 'https://124.220.151.151:9443/bid';
const String kBidServiceHost = '124.220.151.151';

/// 仅对自建招标服务器放宽自签证书校验，不全局关闭 TLS 校验。
HttpClient _newClient() {
  final c = HttpClient();
  c.badCertificateCallback = (cert, host, port) => host == kBidServiceHost;
  return c;
}

/// 用原生 HttpClient 发 JSON 请求，返回 (statusCode, body)。
Future<MapEntry<int, String>> _request(
  String method,
  String path, {
  Object? body,
}) async {
  final client = _newClient();
  try {
    final uri = Uri.parse('$kBidServiceBase$path');
    final req = method == 'GET'
        ? await client.getUrl(uri)
        : await client.postUrl(uri);
    req.headers.set('Content-Type', 'application/json');
    req.headers.set('api-token', _token());
    if (body != null) {
      req.add(utf8.encode(jsonEncode(body)));
    }
    final resp = await req.close().timeout(const Duration(seconds: 12));
    final text = await utf8.decoder
        .bind(resp)
        .join()
        .timeout(const Duration(seconds: 12));
    return MapEntry(resp.statusCode, text);
  } finally {
    client.close(force: true);
  }
}

class BidRemoteMachine {
  final int slot;
  final String id;
  final String alias;
  final String password;

  const BidRemoteMachine({
    required this.slot,
    required this.id,
    required this.alias,
    required this.password,
  });
}

String _token() => bind.mainGetLocalOption(key: 'access_token');

/// 主控拉取投标机名单。失败返回空列表，并给出可读错误。
///
/// 未登录 / 账号不在白名单 / 网络失败都走这里，界面据此提示。
Future<BidFetchResult> bidFetchMachines() async {
  if (_token().isEmpty) {
    return const BidFetchResult(machines: [], error: '请先登录主控账号');
  }
  try {
    final res = await _request('GET', '/machines');
    if (res.key == 200) {
      final data = jsonDecode(res.value) as Map<String, dynamic>;
      final list = (data['machines'] as List? ?? []);
      final machines = list
          .whereType<Map<String, dynamic>>()
          .map((m) => BidRemoteMachine(
                slot: (m['slot'] is int)
                    ? m['slot'] as int
                    : int.tryParse('${m['slot']}') ?? 0,
                id: '${m['id'] ?? ''}'.trim(),
                alias: '${m['alias'] ?? ''}'.trim(),
                password: '${m['password'] ?? ''}'.trim(),
              ))
          .where((m) => m.id.isNotEmpty)
          .toList();
      return BidFetchResult(machines: machines, error: '');
    }
    if (res.key == 401) {
      return const BidFetchResult(machines: [], error: '登录已过期，请重新登录');
    }
    if (res.key == 403) {
      return const BidFetchResult(
          machines: [], error: '当前账号不是授权主控（需服务端白名单）');
    }
    return BidFetchResult(machines: [], error: '拉取失败：HTTP ${res.key}');
  } catch (e) {
    debugPrint('bidFetchMachines failed: $e');
    return BidFetchResult(machines: [], error: '连接招标服务失败：$e');
  }
}

class BidFetchResult {
  final List<BidRemoteMachine> machines;
  final String error;
  const BidFetchResult({required this.machines, required this.error});
}

/// 投标机自动登录预置专用账号；操作员全程不接触账号与密码。
Future<String> bidEnsureMachineLogin() async {
  try {
    final resp = await gFFI.userModel.login(LoginRequest(
      username: kBidMachineAccount,
      password: kBidMachinePassword,
      id: await bind.mainGetMyId(),
      uuid: await bind.mainGetUuid(),
      autoLogin: true,
      type: HttpType.kAuthReqTypeAccount,
    ));
    if (resp.type != HttpType.kAuthResTypeToken || resp.access_token == null) {
      return '投标机账号未返回登录凭据';
    }
    await bind.mainSetLocalOption(
        key: 'access_token', value: resp.access_token!);
    await bind.mainSetLocalOption(
        key: 'user_info', value: jsonEncode(resp.user ?? {}));
    gFFI.userModel.refreshCurrentUser();
    return '';
  } catch (e) {
    debugPrint('bidEnsureMachineLogin failed: $e');
    return '投标机账号自动登录失败：$e';
  }
}

class BidRegisterResult {
  final int slot;
  final String error;
  const BidRegisterResult({this.slot = 0, required this.error});
}

Future<BidRegisterResult> _postRegister({
  required int slot,
  required String alias,
}) async {
  try {
    final myId = await bind.mainGetMyId();
    final res = await _request('POST', '/register', body: {
      'slot': slot,
      'id': myId,
      'alias': alias,
      'password': kBidFixedPassword,
    });
    if (res.key == 200) {
      final data = jsonDecode(res.value) as Map<String, dynamic>;
      final assigned = (data['slot'] is int)
          ? data['slot'] as int
          : int.tryParse('${data['slot']}') ?? 0;
      return BidRegisterResult(slot: assigned, error: '');
    }
    if (res.key == 401) {
      return const BidRegisterResult(error: '__TOKEN_EXPIRED__');
    }
    return BidRegisterResult(error: '注册失败：HTTP ${res.key} ${res.value}');
  } catch (e) {
    debugPrint('bidRegisterSelf failed: $e');
    return BidRegisterResult(error: '注册失败：$e');
  }
}

/// 投标机自注册：自动登录预置账号 → 上报本机 ID / 机器名 / 固定密码。
/// slot 传 0 由服务端自动分配最小空槽位；token 过期时自动重登一次。
Future<BidRegisterResult> bidRegisterSelf({
  int slot = 0,
  required String alias,
}) async {
  final loginErr = await bidEnsureMachineLogin();
  if (loginErr.isNotEmpty) return BidRegisterResult(error: loginErr);
  var res = await _postRegister(slot: slot, alias: alias);
  if (res.error == '__TOKEN_EXPIRED__') {
    final again = await bidEnsureMachineLogin();
    if (again.isNotEmpty) return BidRegisterResult(error: again);
    res = await _postRegister(slot: slot, alias: alias);
  }
  return res;
}
