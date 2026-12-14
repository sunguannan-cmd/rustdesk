import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/models/platform_model.dart';

/// 内置服务端地址（自建 RustDesk 服务）。
///
/// 一台服务器上同时跑三件事，客户端这边对应三个地址 + 一把钥匙：
///   - hbbs（ID 服务器）62.234.50.173:21116 —— 设备互相找到对方
///   - hbbr（中继服务器）62.234.50.173:21117 —— 打不通直连时中转
///   - rustdesk-api（账号中心）http://62.234.50.173:21114 —— 登录、账号、设备清单
///   - key —— 这台 hbbs 的公钥，客户端用它验证「对面确实是自家服务器」，不是身份凭据
///
/// 这些都是「出厂设置」：只在配置项为空时写入一次，之后用户在
/// 设置→网络 里改成别的一样生效，不会被这里覆盖。
/// 换服务器不必重新打包 —— 登录页的「服务器配置」里导入新配置即可。
const kUUIdServer = '62.234.50.173';
const kUURelayServer = '62.234.50.173';
const kUUApiServer = 'http://62.234.50.173:21114';
const kUUServerKey = 'sgn-home-2026';

/// 给界面显示用的一句话地址（去掉协议前缀，避免一行太长）。
String uuHostLabel(String api) =>
    api.replaceFirst('http://', '').replaceFirst('https://', '');

/// 出厂默认值的显示串（仅在还没读到配置时兜底用）。
String get kUUApiServerLabel => uuHostLabel(kUUApiServer);

bool _blank(String? v) => (v ?? '').trim().isEmpty;

/// 首次启动时把服务端地址写进本地配置。
///
/// 必须在任何一次登录 / 地址簿同步之前调用（见 main.dart 的 initEnv），
/// 否则第一次登录会因为 api-server 还是空值直接失败。
Future<void> ensureUUDefaults() async {
  if (_blank(await bind.mainGetApiServer())) {
    await bind.mainSetOption(key: 'api-server', value: kUUApiServer);
  }
  if (_blank(bind.mainGetOptionSync(key: 'custom-rendezvous-server'))) {
    await bind.mainSetOption(key: 'custom-rendezvous-server', value: kUUIdServer);
  }
  if (_blank(bind.mainGetOptionSync(key: 'relay-server'))) {
    await bind.mainSetOption(key: 'relay-server', value: kUURelayServer);
  }
  if (_blank(bind.mainGetOptionSync(key: 'key'))) {
    await bind.mainSetOption(key: 'key', value: kUUServerKey);
  }
}

/// 当前**生效**的配置（优先本地配置，不是上面的出厂默认值）。
/// 用户在设置里改过、或导入过新配置，这里读到的就是新的。
Future<ServerConfig> uuCurrentConfig() async => ServerConfig(
      idServer: bind.mainGetOptionSync(key: 'custom-rendezvous-server'),
      relayServer: bind.mainGetOptionSync(key: 'relay-server'),
      apiServer: await bind.mainGetApiServer(),
      key: bind.mainGetOptionSync(key: 'key'),
    );

/// 把当前配置编成一段可以直接发给别人的「配置码」。
/// 用的是 RustDesk 自己的分享格式（反转 base64 的 JSON），
/// 因此这串码拿到官方客户端里也能导入。
Future<String> uuExportCode() async => (await uuCurrentConfig()).encode();

/// 解析用户粘贴的配置。返回 null 表示认不出来。
///
/// 容忍三种写法，因为实际会遇到的就这么几种：
///   1. 上面 [uuExportCode] 产出的配置码（一串大小写字母数字）；
///   2. 手写 JSON：{"host":"1.2.3.4","relay":"1.2.3.4","api":"http://1.2.3.4:21114","key":"xxx"}
///   3. 肉眼可读的 key=value，换行 / 逗号 / 分号分隔都行：
///        host=1.2.3.4
///        relay=1.2.3.4
///        api=http://1.2.3.4:21114
///        key=xxx
ServerConfig? uuParseConfig(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  // 1 & 2：官方格式（含纯 JSON）
  try {
    final c = ServerConfig.decode(text);
    if (c.idServer.isNotEmpty || c.apiServer.isNotEmpty) return _normalize(c);
  } catch (_) {
    // 不是官方格式，往下走 key=value
  }

  // 3：key=value
  final map = <String, String>{};
  for (final seg in text.split(RegExp(r'[\r\n,;]+'))) {
    final i = seg.indexOf('=');
    if (i <= 0) continue;
    final k = seg.substring(0, i).trim().toLowerCase();
    var v = seg.substring(i + 1).trim();
    // 去掉可能包裹的引号
    if (v.length >= 2 &&
        ((v.startsWith('"') && v.endsWith('"')) ||
            (v.startsWith("'") && v.endsWith("'")))) {
      v = v.substring(1, v.length - 1).trim();
    }
    if (k.isEmpty || v.isEmpty) continue;
    map[k] = v;
  }
  if (map.isEmpty) return null;

  String pick(List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }

  final c = ServerConfig(
    idServer: pick(['host', 'id', 'id-server', 'idserver', 'server', 'hbbs']),
    relayServer: pick(['relay', 'relay-server', 'relayserver', 'hbbr']),
    apiServer: pick(['api', 'api-server', 'apiserver']),
    key: pick(['key', 'public-key', 'pubkey', 'publickey']),
  );
  if (c.idServer.isEmpty && c.apiServer.isEmpty) return null;
  return _normalize(c);
}

/// 补协议头、去尾部斜杠 —— 少一个字符就连不上，不如这里统一收拾掉。
ServerConfig _normalize(ServerConfig c) {
  String strip(String s) {
    s = s.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  c.idServer = strip(c.idServer);
  c.relayServer = strip(c.relayServer);
  var api = strip(c.apiServer);
  if (api.isNotEmpty && !api.startsWith('http://') && !api.startsWith('https://')) {
    api = 'http://$api';
  }
  c.apiServer = api;
  c.key = c.key.trim();
  return c;
}

/// 应用一份配置：写四项 + 旧账号服务器不同则自动登出（setServerConfig 内部处理）。
/// 返回是否写入成功。
Future<bool> uuApplyConfig(ServerConfig c) async {
  return setServerConfig(null, null, c);
}
