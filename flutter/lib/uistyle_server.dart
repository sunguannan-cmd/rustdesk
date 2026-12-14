import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// 内置服务端地址（自建 RustDesk 服务）。
///
/// 一台服务器上同时跑三件事，客户端这边对应三个地址：
///   - hbbs（ID 服务器）62.234.50.173:21116 —— 设备互相找到对方
///   - hbbr（中继服务器）62.234.50.173:21117 —— 打不通直连时中转
///   - rustdesk-api（账号中心）http://62.234.50.173:21114 —— 登录、账号、设备清单
///
/// 这些都是「出厂设置」：只在配置项为空时写入一次，之后用户在
/// 设置→网络 里改成别的一样生效，不会被这里覆盖。
const kUUIdServer = '62.234.50.173';
const kUURelayServer = '62.234.50.173';
const kUUApiServer = 'http://62.234.50.173:21114';
const kUUServerKey = 'sgn-home-2026';

/// 给界面显示用的一句话地址（去掉协议前缀，避免一行太长）。
String get kUUApiServerLabel =>
    kUUApiServer.replaceFirst('http://', '').replaceFirst('https://', '');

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
