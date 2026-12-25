import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// 2026-12-22 招标模式：投标机身份配置。
///
/// 设计（用户 2026-12-22 拍板）：
/// - 投标机 = 构建时预置的固定密码 + ID 白名单 + 预置投标机专用账号，本质仍是普通 RustDesk 设备，
///   不需要人工登录、不需要服务端白名单、不需要改 Rust。
/// - 4 台投标机写死同一固定密码（机器用，非人工输入）；主控端同一份代码自动带出。
/// - 投标机用 ID 白名单只放行主控 ID —— 这就是「指定主控能连」的落点，
///   用的是 RustDesk 现成的 kOptionIdWhitelist 能力。
///
/// 本文件只放配置常量与读写函数，不依赖 UI，便于构建脚本/其它端复用。

/// 4 台投标机与主控端统一使用的固定密码（构建时预置，非人工输入）。
/// 投标机把它写为 permanent password；主控端连接时由代码自动带出，用户不接触。
/// 4 台投标机与主控端用同一份客户端代码，因此天然一致。
/// 若后续改为服务端下发，只需把这里换成读取服务端配置，其余逻辑不用动。
const String kBidFixedPassword = 'kXsxokyYa5gOAOpKnmDS515w0nTKn3GV';

/// verification-method 的「只用永久密码」取值（与 models/server_model.dart 中
/// kUsePermanentPassword 一致；这里不引入该模型文件，避免与 common.dart 形成循环导入）。
const String _kUsePermanentPassword = 'use-permanent-password';

/// 投标机专用账号（安装包预置，服务端 apimain 已建号）。
/// 设为投标机时自动登录换取 access_token 并向服务端自注册，操作员不接触账号密码。
const String kBidMachineAccount = 'bid_machine';
const String kBidMachinePassword = 'q0sbN9CKd4PX3yBukC';

/// 本地配置 key：主控端保存的 4 台投标机 ID / 别名。
/// 值是 JSON 字符串：[{"id":"...","alias":"..."}, ...] 最多 4 条。
const String kBidMachinesKey = 'uu-bid-machines';

/// 本地配置 key：本机是否为投标机（'Y'/'N'）。
const String kBidMachineModeKey = 'uu-bid-machine-mode';

/// 本地配置 key：主控 ID（投标机白名单里放的就是它）。
const String kBidControllerIdKey = 'uu-bid-controller-id';

/// 本地配置 key：本机作为投标机时登记的槽位（1–4）与机器名（备注）。
const String kBidMachineSlotKey = 'uu-bid-machine-slot';
const String kBidMachineAliasKey = 'uu-bid-machine-alias';

/// 主窗口事件：任一招标窗口被关闭 → 主控端统一退出全部招标窗口。
/// 子窗口（remote_tab_page）在最后一个标签关闭时发给主窗口。
const String kWindowEventBidExit = 'uu_bid_exit';

/// 预置主控 ID（构建时写死，投标机设为投标机时自动写入 ID 白名单）。
/// 2026-12-22：填主控这台 Mac 的 RustDesk ID（本机 1104348092），
/// 投标机白名单只放行它；空串时才退回界面人工填写的 kBidControllerIdKey。
const String kBidPresetControllerId = '1104348092';

class BidMachine {
  final String id;
  final String alias;
  final int slot;

  const BidMachine({
    required this.id,
    required this.alias,
    this.slot = 0,
  });

  Map<String, dynamic> toJson() => {'id': id, 'alias': alias, 'slot': slot};

  static BidMachine fromJson(Map<String, dynamic> json) => BidMachine(
        id: (json['id'] ?? '').toString(),
        alias: (json['alias'] ?? '').toString(),
        slot: int.tryParse('${json['slot'] ?? 0}') ?? 0,
      );
}

/// 读取主控端保存的 4 个槽位（含空槽位，用于离线时仍保留备注名）。
List<BidMachine> bidLoadMachines() {
  try {
    final raw = bind.mainGetLocalOption(key: kBidMachinesKey);
    if (raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(BidMachine.fromJson)
        .take(4)
        .toList(growable: false);
  } catch (e) {
    debugPrint('bidLoadMachines failed: $e');
    return const [];
  }
}

/// 保存主控端投标机列表（截断到 4 台）。
Future<void> bidSaveMachines(List<BidMachine> machines) async {
  final list = machines.take(4).map((m) => m.toJson()).toList();
  await bind.mainSetLocalOption(key: kBidMachinesKey, value: jsonEncode(list));
}

bool bidIsMachineMode() =>
    bind.mainGetLocalOption(key: kBidMachineModeKey) == 'Y';

Future<void> bidSetMachineMode(bool on) async {
  await bind.mainSetLocalOption(
      key: kBidMachineModeKey, value: on ? 'Y' : 'N');

  if (on) {
    // 投标机：写固定永久密码 + 只放行主控 ID + 只认密码（无人值守，不弹「允许/拒绝」确认窗）。
    await bind.mainSetPermanentPasswordWithResult(password: kBidFixedPassword);
    // 2026-12-25：默认不写 approve-mode 时 Rust 侧按 Both 处理——密码不对/没带密码会退化成
    // 「等到本机点击允许」并弹出连接管理窗口（实测 iMac 上就是要人工点一次允许）。
    // 投标机必须纯密码验证：这里钉死 approve-mode=password，并只用永久密码。
    await bind.mainSetOption(key: kOptionApproveMode, value: 'password');
    await bind.mainSetOption(
        key: kOptionVerificationMethod, value: _kUsePermanentPassword);
    // 优先用构建时预置的主控 ID；没预置才用界面上人工填的。
    final controllerId = bidEffectiveControllerId();
    if (controllerId.isNotEmpty) {
      await bind.mainSetOption(key: kOptionIdWhitelist, value: controllerId);
    }
  } else {
    // 关闭投标机身份：清掉白名单（密码保留，避免误改用户既有密码）。
    await bind.mainSetOption(key: kOptionIdWhitelist, value: '');
  }
}

String bidControllerId() =>
    bind.mainGetLocalOption(key: kBidControllerIdKey);

/// 投标机白名单里实际会写入的主控 ID：预置值优先，其次才是界面/本地保存的值。
String bidEffectiveControllerId() {
  final preset = kBidPresetControllerId.trim();
  if (preset.isNotEmpty) return preset;
  return bidControllerId().trim();
}

Future<void> bidSetControllerId(String id) async {
  await bind.mainSetLocalOption(key: kBidControllerIdKey, value: id.trim());
}

/// 本机作为投标机登记的槽位（0 表示未登记）与机器名。
int bidMachineSlot() =>
    int.tryParse(bind.mainGetLocalOption(key: kBidMachineSlotKey)) ?? 0;

String bidMachineAlias() =>
    bind.mainGetLocalOption(key: kBidMachineAliasKey);

Future<void> bidSaveMachineIdentity({required int slot, required String alias}) async {
  await bind.mainSetLocalOption(key: kBidMachineSlotKey, value: '$slot');
  await bind.mainSetLocalOption(key: kBidMachineAliasKey, value: alias.trim());
}

/// 主控端连接 [id] 时应自动带出的密码：
/// 只要这台设备是已知的投标机（服务端/本地缓存的四格里出现过），就带上预置固定密码，
/// 主控端无需人工输入，投标机端也无需点击确认（配合 approve-mode=password）。
/// 不是投标机则返回 null，走 RustDesk 原本的流程。
String? bidFixedPasswordForPeer(String id) {
  try {
    final target = id.replaceAll(' ', '').trim();
    if (target.isEmpty) return null;
    final hit = bidLoadMachines()
        .any((m) => m.id.replaceAll(' ', '').trim() == target);
    return hit ? kBidFixedPassword : null;
  } catch (_) {
    return null;
  }
}
