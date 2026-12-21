import 'dart:async';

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

/// 2026-12-22 招标模式（4 路田字格）。
///
/// 方案：
/// - 4 个独立原生窗口摆成 2×2（现有架构一个窗口一个 FFI，单窗口塞 4 路风险高）。
/// - 4 台投标机写死同一固定密码（见 uu_bid_config.dart），主控端连接时自动带上 → 免密。
/// - 打开即 4 路 rotate 模式：后台窗口自动低画质只读，点某格 focus 时恢复画质与输入。
/// - 设备 ID / 备注 / 槽位只由服务端后台维护，主控端只缓存；界面不出现 ID 输入。
/// - 退出：关闭任意一格 → 其余 3 格一起退出，主窗口轻提示；再点一次四方格也退出。
///
/// 不依赖服务端新接口、不改 Rust。

/// 入口：点右上四方格直接进入 4 路田字格。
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
        tmp[idx] = BidMachine(id: m.id, alias: m.alias);
        if (m.password.isNotEmpty) passwords[idx] = m.password;
      }
      machines = [
        for (final m in tmp) m ?? const BidMachine(id: '', alias: '')
      ];
      await bidSaveMachines(machines);
    } else if (local.isNotEmpty) {
      machines = [
        for (var i = 0; i < 4; i++)
          i < local.length ? local[i] : const BidMachine(id: '', alias: '')
      ];
    } else {
      showToast('招标名单暂不可用，请稍后重试');
      return;
    }
    final opened = await _openWindows(machines, passwords);
    if (opened == 0) {
      showToast('招标名单暂不可用，请稍后重试');
    } else {
      showToast('已进入 $opened 路监看 · 关闭任意一格退出全部');
    }
  } finally {
    _bidStarting = false;
  }
}

/// 打开 4 个窗口并摆成田字格，返回实际打开的窗口数。
Future<int> _openWindows(
    List<BidMachine> machines, Map<int, String> passwords) async {
  // 重复进入：先关掉上一轮招标窗口，避免 8 路同时在线抢带宽。
  if (_bidWindowIds.isNotEmpty) await _stopAll(silent: true);
  var slot = 0;
  try {
    final rect = await _primaryWorkArea();
    final w = rect.width / 2;
    final h = rect.height / 2;
    for (var i = 0; i < 4; i++) {
      final id = machines[i].id.trim().replaceAll(' ', '');
      if (id.isEmpty) continue;
      final alias = machines[i].alias.trim();
      // 标题只显示序号与备注；备注为空就只显示「投标机 N」，永不写设备 ID。
      final windowTitle =
          alias.isEmpty ? '投标机 ${i + 1}' : '投标机 ${i + 1} · $alias';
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
          // 窗口标题带序号+备注，田字格里一眼认出是哪台投标机。
          'window_title': windowTitle,
          // 标记为招标窗口：关闭任意一格时通知主窗口统一退出。
          'bid_window': true,
        },
      );
      // 记下本轮窗口 ID，退出只关这些，不误伤用户手开的文件传输等窗口。
      _bidWindowIds.add(result.windowId);
      // sub window id 用返回值的 windowId；摆到田字格对应象限。
      unawaited(_placeWindow(result.windowId, rect.left + (slot % 2) * w,
          rect.top + (slot ~/ 2) * h, w, h));
      slot++;
    }
  } catch (e) {
    debugPrint('bid start failed: $e');
  }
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
          const Text('以上信息装机时设置一次，之后不可在客户端修改。',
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
  int _slot = 1;
  bool _busy = false;

  @override
  void dispose() {
    _aliasCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    await bidSetMachineMode(true);
    final alias =
        _aliasCtrl.text.trim().isEmpty ? '投标机 $_slot' : _aliasCtrl.text.trim();
    await bidSaveMachineIdentity(slot: _slot, alias: alias);
    // 向服务端自注册（ID/机器名/固定密码/slot），失败不阻断本地设置。
    final err = await bidRegisterSelf(slot: _slot, alias: alias);
    if (mounted) setState(() => _busy = false);
    if (err.isEmpty) {
      if (mounted) Navigator.pop(context);
      showToast('已设为投标机并注册到服务端（槽位 $_slot）');
    } else {
      showToast('本机已设为投标机，但注册失败：$err');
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
          const Text('设为本机后：使用统一固定密码、仅允许指定主控连接，并自动注册到服务端。主控白名单已随安装包预置，无需填写。',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          Row(children: [
            const Text('槽位', style: TextStyle(fontSize: 13)),
            const SizedBox(width: 10),
            DropdownButton<int>(
              value: _slot,
              items: [1, 2, 3, 4]
                  .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                  .toList(),
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _slot = v ?? 1),
            ),
          ]),
          TextField(
            controller: _aliasCtrl,
            decoration: const InputDecoration(
              labelText: '机器名（备注）',
              hintText: '如：一号投标机',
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
