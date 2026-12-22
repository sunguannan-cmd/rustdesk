import 'dart:async';
import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/uu_bid_config.dart';
import 'package:flutter_hbb/desktop/widgets/uu_bid_service.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;

/// 本轮招标模式打开的窗口 ID。退出时只关这些，避免误伤其它子窗口
/// （文件传输、终端等由用户手动打开的窗口）。
final List<int> _bidWindowIds = [];
bool _bidStarting = false;

/// 2026-12-22 招标模式（固定 2×2 田字格，最多 4 台）。
///
/// 方案：
/// - 4 个槽位各一个独立原生窗口摆成 2×2（现有架构一个窗口一个 FFI）。
/// - 4 台是上限，实际注册几台就接入几路；未上线的槽位同样开窗，显示
///   黑屏 + 大字备注名 +「未连接」，保证田字格位置固定。
/// - 每屏标题、标签与黑屏大字直接用备注名（未填备注才回退「投标机 N」），
///   永不出现设备 ID；业务信息不由机器生成。
/// - 投标机写死同一固定密码（见 uu_bid_config.dart），主控端连接时自动带上 → 免密。
/// - 打开即 rotate 模式：后台窗口自动低画质只读，点某格 focus 时恢复画质与输入。
/// - 退出：关闭任意一格 → 其余几格一起退出，主窗口轻提示；再点一次四方格也退出。
///
/// 不依赖服务端新接口、不改 Rust。

/// 入口：点右上四方格直接进入 2×2 田字格。
/// 全程不弹面板、不出现设备 ID；名单未就绪时只在底部给轻提示并重试。
Future<void> showUUBidMode(BuildContext context) async {
  if (_bidStarting) return;
  // 已在监看中：再点一次四方格 = 退出全部。
  if (_bidWindowIds.isNotEmpty) {
    await _stopAll();
    return;
  }
  _bidStarting = true;
  try {
    // 1. 本地缓存兜底（服务端不可达时仍可直接进入）。
    final local = bidLoadMachines();
    // 2. 服务端拉名单（含每台密码）；失败重试一次，期间只给轻提示。
    BidFetchResult? res;
    for (var attempt = 0; attempt < 2; attempt++) {
      res = await bidFetchMachines();
      if (res.error.isEmpty && res.machines.isNotEmpty) break;
      if (attempt == 0) {
        showToast('招标名单未就绪，正在重试…');
        await Future.delayed(const Duration(milliseconds: 1200));
      }
    }
    final List<BidMachine> machines;
    final passwords = <int, String>{};
    if (res != null && res.error.isEmpty && res.machines.isNotEmpty) {
      final tmp = List<BidMachine?>.filled(4, null);
      for (final m in res.machines) {
        final idx = m.slot - 1;
        if (idx < 0 || idx >= 4) continue;
        tmp[idx] = BidMachine(id: m.id, alias: m.alias, slot: m.slot);
        if (m.password.isNotEmpty) passwords[idx] = m.password;
      }
      machines = [
        for (var i = 0; i < 4; i++)
          tmp[i] ?? BidMachine(id: '', alias: '', slot: i + 1)
      ];
    } else if (local.any((m) => m.id.trim().isNotEmpty)) {
      // 缓存兜底也按槽位还原，兼容旧缓存（无 slot）时按顺序补齐。
      final tmp = List<BidMachine?>.filled(4, null);
      var legacy = 0;
      for (final m in local) {
        final idx = m.slot - 1;
        if (idx >= 0 && idx < 4) {
          tmp[idx] = m;
        } else {
          while (legacy < 4 && tmp[legacy] != null) {
            legacy++;
          }
          if (legacy < 4) tmp[legacy++] = m;
        }
      }
      machines = [
        for (var i = 0; i < 4; i++)
          tmp[i] ?? BidMachine(id: '', alias: '', slot: i + 1)
      ];
    } else {
      showToast('招标名单暂不可用，请稍后重试');
      return;
    }
    // 未上线槽位沿用本地缓存的备注名，保证黑屏占位也能认出是哪台投标机。
    for (final cached in local) {
      final idx = cached.slot - 1;
      if (idx < 0 || idx >= 4) continue;
      if (machines[idx].id.isEmpty && cached.alias.isNotEmpty) {
        machines[idx] =
            BidMachine(id: '', alias: cached.alias, slot: cached.slot);
      }
    }
    await bidSaveMachines(machines);
    var connected = 0;
    final opened = await _openWindows(
      machines,
      passwords,
      onConnected: (n) => connected = n,
    );
    if (opened == 0) {
      showToast('招标名单暂不可用，请稍后重试');
    } else {
      showToast('已进入 2×2 田字格（$connected 路在线）· 关闭任意一格退出全部');
    }
  } finally {
    _bidStarting = false;
  }
}

/// 打开 4 个窗口按槽位摆成固定 2×2 田字格；未上线槽位显示黑屏占位。
/// 返回实际打开的窗口数（含占位格），同时把在线路数写入 connectedCount。
Future<int> _openWindows(
  List<BidMachine> machines,
  Map<int, String> passwords, {
  void Function(int)? onConnected,
}) async {
  // 重复进入：先关掉上一轮招标窗口，避免多路同时在线抢带宽。
  if (_bidWindowIds.isNotEmpty) await _stopAll(silent: true);
  var slot = 0;
  var connected = 0;
  try {
    final rect = await _primaryWorkArea();
    final w = rect.width / 2;
    final h = rect.height / 2;
    for (var i = 0; i < 4; i++) {
      final machine = machines[i];
      final displaySlot = machine.slot > 0 ? machine.slot : i + 1;
      final alias = machine.alias.trim();
      // 装机填了备注就直接用备注名作窗口名（投标机后期即以备注名为准）；
      // 从未填过备注才回退「投标机 N」。永不出现设备 ID。
      final windowTitle = alias.isEmpty ? '投标机 $displaySlot' : alias;
      final id = machine.id.trim().replaceAll(' ', '');
      // uistyle: 主窗口先算好每格最终矩形，原生窗口直接按此尺寸创建，
      // 不再 480x270 白底 -> 动画放大到象限，四格同时落位无闪跳。
      final cellLeft = rect.left + (i % 2) * w;
      final cellTop = rect.top + (i ~/ 2) * h;
      final initFrame = {
        'l': cellLeft,
        't': cellTop,
        'w': w,
        'h': h,
      };
      final int windowId;
      if (id.isEmpty) {
        // 未上线：开一个纯占位窗口，黑屏 + 大字备注名 +「未连接」。
        final wc = await DesktopMultiWindow.createWindow(jsonEncode({
          'type': WindowType.RemoteDesktop.index,
          'bid_window': true,
          'bid_placeholder': true,
          'bid_slot': displaySlot,
          'window_title': windowTitle,
          '_init_frame': initFrame,
          '_skip_restore_window_position': true,
        }));
        windowId = wc.windowId;
      } else {
        // 服务端下发的密码优先，没有则用本地固定密码兜底。
        final password = passwords[i] ?? kBidFixedPassword;
        final result = await rustDeskWinManager.newRemoteDesktop(
          id,
          password: password,
          extraParams: {
            // rotate = 前台那路保画质+可输入，其余失焦自动降载只读。
            'multi_mode': kMultiSessionModeRotate,
            // 关键切屏保障：相对鼠标会把光标锁在单窗口，无法点另一路切入。
            'multi_force_absolute_mouse': true,
            'window_title': windowTitle,
            'bid_window': true,
            '_init_frame': initFrame,
          },
        );
        windowId = result.windowId;
        connected++;
      }
      // 记下本轮窗口 ID，退出只关这些，不误伤用户手开的文件传输等窗口。
      _bidWindowIds.add(windowId);
      // 兜底校准（非 macOS 或初始 frame 未生效时仍可正确摆位）。
      unawaited(_placeWindow(windowId, cellLeft, cellTop, w, h));
      slot++;
    }
  } catch (e) {
    debugPrint('bid start failed: $e');
  }
  onConnected?.call(connected);
  return slot;
}

/// 取主屏可用区（扣掉菜单栏/Dock），用于田字格摆位。
Future<Rect> _primaryWorkArea() async {
  // 用主窗口所在屏幕的 visibleFrame（macOS 已扣菜单栏/Dock），避免田字格
  // 超出屏幕或被 Dock 遮挡。取不到时退回主窗口尺寸近似。
  try {
    final info = await window_size.getWindowInfo();
    final screen = info.screen;
    if (screen != null) return screen.visibleFrame;
  } catch (_) {}
  final size = await windowManager.getSize();
  final pos = await windowManager.getPosition();
  return Rect.fromLTWH(
      pos.dx,
      pos.dy,
      size.width > 800 ? size.width : 1280,
      size.height > 600 ? size.height : 800);
}

Future<void> _placeWindow(
    int windowId, double x, double y, double w, double h) async {
  try {
    // 子窗口刚创建时渲染未就绪，稍等再摆位。
    await Future.delayed(const Duration(milliseconds: 250));
    final wc = WindowController.fromWindowId(windowId);
    await wc.setFrame(Rect.fromLTWH(x, y, w, h));
    await wc.show();
  } catch (e) {
    debugPrint('bid place window $windowId failed: $e');
  }
}

/// 关闭本轮招标打开的全部窗口。只关招标窗口，不误伤用户手开的其它子窗口。
Future<void> _stopAll({bool silent = false}) async {
  final ids = List<int>.from(_bidWindowIds);
  _bidWindowIds.clear();
  for (final id in ids) {
    try {
      await WindowController.fromWindowId(id).close();
    } catch (_) {}
  }
  if (!silent) {
    showToast(ids.isEmpty ? '当前没有招标窗口' : '已退出招标监看');
  }
}

/// 子窗口（投标机 N）被关闭时由主窗口事件处理调用：
/// 任一格关闭 → 其余几格一起退出，并轻提示「已退出招标监看」。
Future<void> bidHandleWindowClosed(int windowId) async {
  if (_bidWindowIds.isEmpty || !_bidWindowIds.contains(windowId)) return;
  await _stopAll();
}

/// 投标机身份按钮（供被控端设置页/系统权限页调用）。
void uuShowBidMachineDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => bidIsMachineMode()
        ? const _BidMachineLockedDialog()
        : const _BidMachineDialog(),
  );
}

/// 已启用后只读展示：槽位 / 机器名装机时设置一次，之后不再可改。
class _BidMachineLockedDialog extends StatelessWidget {
  const _BidMachineLockedDialog();

  @override
  Widget build(BuildContext context) {
    final slot = bidMachineSlot();
    final alias = bidMachineAlias();
    return AlertDialog(
      title: const Text('投标机已启用'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('本机已设为投标机：使用统一固定密码、仅允许指定主控连接，并已注册到服务端。',
              style: TextStyle(fontSize: 13)),
          if (slot > 0 || alias.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              [
                if (slot > 0) '槽位 $slot',
                if (alias.isNotEmpty) '机器名：$alias',
              ].join(' · '),
              style: const TextStyle(fontSize: 13, color: Color(0xFF5A5A5A)),
            ),
          ],
          const SizedBox(height: 6),
          const Text('槽位由服务端自动分配，机器名装机时填一次，之后不可在客户端修改。',
              style: TextStyle(fontSize: 12, color: Color(0xFF8A8A8A))),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('知道了'),
        ),
      ],
    );
  }
}

class _BidMachineDialog extends StatefulWidget {
  const _BidMachineDialog();

  @override
  State<_BidMachineDialog> createState() => _BidMachineDialogState();
}

class _BidMachineDialogState extends State<_BidMachineDialog> {
  final _aliasCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _aliasCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    await bidSetMachineMode(true);
    final alias = _aliasCtrl.text.trim();
    // 自动登录预置投标机账号 → 上报本机 ID/备注/固定密码；槽位由服务端自动分配。
    // 若注册失败，本地投标机模式仍生效，并提示原因。
    final res = await bidRegisterSelf(alias: alias);
    if (res.error.isEmpty) {
      await bidSaveMachineIdentity(slot: res.slot, alias: alias);
    }
    if (mounted) setState(() => _busy = false);
    if (res.error.isEmpty) {
      if (mounted) Navigator.pop(context);
      showToast('已设为投标机并注册到服务端（槽位 ${res.slot}）');
    } else {
      showToast('本机已设为投标机，但注册失败：${res.error}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('设为投标机'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('设为本机后：使用统一固定密码、仅允许指定主控连接，并自动登录、自动向服务端上报。主控白名单与投标机账号均已随安装包预置，无需填写。',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            controller: _aliasCtrl,
            decoration: const InputDecoration(
              labelText: '机器名（备注）',
              hintText: '标明这是哪台投标机，如：一号投标机',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('取消')),
        TextButton(
          onPressed: _busy ? null : _confirm,
          child: Text(_busy ? '注册中…' : '确定'),
        ),
      ],
    );
  }
}
