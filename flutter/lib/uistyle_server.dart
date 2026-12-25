import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/models/platform_model.dart';

/// 内置服务端地址（自建 RustDesk 服务）。
///
/// 一台服务器上同时跑两件事 —— 只做握手，不做中转：
///   - hbbs（ID 服务器）124.220.151.151:21116 —— 设备互相找到对方、交换地址
///   - rustdesk-api（账号中心）http://124.220.151.151:21114 —— 登录、账号、设备清单
///   - key —— 这台 hbbs 的公钥，客户端用它验证「对面确实是自家服务器」，不是身份凭据
///
/// **中继（hbbr:21117）按产品要求已撤下**：画面只在两端之间直连（P2P）传输，
/// 服务器不转发任何画面数据。打不通直连就是连不上，不做中转兜底 ——
/// 这是刻意的取舍，不是故障。服务端 hbbr 已 stop + disable，见手册 §11。
///
/// 这些都是「出厂设置」：配置项为空时写入，或仍是已退役旧机地址时自动切到新机；
/// 之后用户在设置→网络 里改成别的一样生效，不会被这里覆盖。
const kUUIdServer = '124.220.151.151';
const kUUApiServer = 'http://124.220.151.151:21114';
// hbbs 的非对称公钥（base64 编码的 32 字节 Ed25519 公钥）。
// 2026-12-18 起服务端 hbbs 以对应私钥启动（-k <secret>），登录账号的连接会先和 hbbs
// 做密钥交换再发 token；公钥不对会报 "invalid public key from rendezvous server" 或
// "Failed to secure tcp: deadline has elapsed"。不要改回口令串。
const kUUServerKey = 'Qz7mYl3s0YHYYCJazcG86VmgE6Sym6fu7yiQkEztotc=';

/// 早期版本默认写入过的服务器地址（2026-12-23 迁移到新机 124.220.151.151）。
/// 老客户端本地配置里仍是这个地址时，启动后自动切到新机；用户手填的其他地址不动。
const _kLegacyServers = ['62.234.50.173'];

/// 判断配置值（可能带协议、端口、路径）的主机是否属于旧服务器。
bool _isLegacyServer(String value) {
  var v = value.trim();
  v = v.replaceFirst(RegExp(r'^[a-zA-Z]+://'), '');
  final host = v.split(RegExp(r'[:/]')).first.trim();
  return _kLegacyServers.contains(host);
}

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
  final api = (await bind.mainGetApiServer()).trim();
  if (api.isEmpty || _isLegacyServer(api)) {
    await bind.mainSetOption(key: 'api-server', value: kUUApiServer);
  }
  final idServer = bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
  if (idServer.isEmpty || _isLegacyServer(idServer)) {
    await bind.mainSetOption(key: 'custom-rendezvous-server', value: kUUIdServer);
  }
  if (_blank(bind.mainGetOptionSync(key: 'key'))) {
    await bind.mainSetOption(key: 'key', value: kUUServerKey);
  }
  // 中继已撤：清掉早期版本写入的默认中继地址，让客户端不去连一个关闭的端口。
  // 注意旧版本实际写进配置的是带端口的 `62.234.50.173:21117`，
  // 只写主机名的写法也见过 —— 两种都要认，否则清不掉（2026-12-14 实测踩到）。
  // 迁移后新旧两台机器的地址都清，避免残留指向已撤下的中继。
  final relay = bind.mainGetOptionSync(key: 'relay-server').trim();
  if (relay.isNotEmpty &&
      (_isLegacyServer(relay) || relay.split(':').first.trim() == kUUIdServer)) {
    await bind.mainSetOption(key: 'relay-server', value: '');
  }
  // 2026-12-25：默认「连接确认方式」只认密码。
  // 不写 approve-mode 时 Rust 侧按 Both 处理：密码没带/不对会退化为「等本机点击允许」，
  // 并在被控端右上角弹出连接窗口（实测同账号两台机器互连时仍要人工点一次允许）。
  // FlowHub 是同一账号体系、无人值守的工具，不需要也不应该出现这个确认弹窗；
  // 已有值（用户/旧配置设过 click 等）不覆盖，只补空值。
  if (_blank(bind.mainGetOptionSync(key: 'approve-mode'))) {
    await bind.mainSetOption(key: 'approve-mode', value: 'password');
  }
}

/// 界面语言固定为简体中文（用户 2026-12-14 拍板：设置里不再给语言选项）。
///
/// 写的是 RustDesk 的本地配置项 `lang`：Rust 侧 `translate_locale` 每次翻译都会
/// 读它，所以写一次就全场生效 —— 系统语言是英文也不会被切成英文。
/// Flutter 自带控件的语言另在 main.dart 的 `locale` 里钉住。
Future<void> ensureUULanguage() async {
  const lang = 'zh-CN';
  if (bind.mainGetLocalOption(key: 'lang') == lang) return;
  await bind.mainSetLocalOption(key: 'lang', value: lang);
  if (!isWeb) bind.mainChangeLanguage(lang: lang);
}

/// 当前**生效**的配置（优先本地配置，不是上面的出厂默认值）。
/// 用户在设置里改过、或导入过新配置，这里读到的就是新的。
Future<ServerConfig> uuCurrentConfig() async => ServerConfig(
      idServer: bind.mainGetOptionSync(key: 'custom-rendezvous-server'),
      // 中继已撤：导出/展示都不带它，免得这串码发出去又被人当中继地址用。
      relayServer: '',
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
    // 中继已撤：别人发来的配置里就算带了 relay 也丢掉，不让它悄悄生效。
    relayServer: '',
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
