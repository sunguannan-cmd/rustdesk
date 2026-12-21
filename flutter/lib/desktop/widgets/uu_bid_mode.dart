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

/// 2026-12-22 招标模式（4 路田字格）。
///
/// 用户拍板方案：
/// - 4 个独立原生窗口摆成 2×2（现有架构一个窗口一个 FFI，单窗口塞 4 路风险高）。
/// - 4 台投标机写死同一固定密码（见 uu_bid_config.dart），主控端连接时自动带上 → 免密。
/// - 打开即 4 路 rotate 模式：后台窗口自动低画质只读，点某格 focus 时恢复画质与输入。
/// - 一键退出关闭全部 4 个窗口。
///
/// 不依赖服务端新接口、不改 Rust。

/// 打开招标模式面板（右上四方格入口）。
void showUUBidMode(BuildContext context) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'bid',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, anim, secondary) => Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => Navigator.of(ctx).pop(),
          ),
        ),
        const Positioned(
          right: 16,
          top: 48,
          child: _UUBidPanel(),
        ),
      ],
    ),
  );
}

class _UUBidPanel extends StatefulWidget {
  const _UUBidPanel();

  @override
  State<_UUBidPanel> createState() => _UUBidPanelState();
}

class _UUBidPanelState extends State<_UUBidPanel> {
  final List<TextEditingController> _idCtrls =
      List.generate(4, (_) => TextEditingController());
  final List<TextEditingController> _aliasCtrls =
      List.generate(4, (_) => TextEditingController());
  bool _starting = false;
  bool _loading = false;
  /// 服务端下发的每台密码（按 slot）。连接时优先用服务端密码，
  /// 没有则用本地固定密码兜底。
  final Map<int, String> _serverPasswords = {};
  String _sourceHint = '';

  @override
  void initState() {
    super.initState();
    _loadLocal();
    _fetchFromServer();
  }

  void _loadLocal() {
    final saved = bidLoadMachines();
    for (var i = 0; i < 4; i++) {
      if (i < saved.length) {
        _idCtrls[i].text = saved[i].id;
        _aliasCtrls[i].text = saved[i].alias;
      }
    }
  }

  /// 从服务端拉 4 台名单填入槽位（覆盖本地手填）。
  Future<void> _fetchFromServer() async {
    if (_loading) return;
    setState(() => _loading = true);
    final result = await bidFetchMachines();
    if (!mounted) return;
    if (result.error.isEmpty && result.machines.isNotEmpty) {
      _serverPasswords.clear();
      // 先清空，再按服务端 slot 落位（slot 从 1 开始）。
      for (var i = 0; i < 4; i++) {
        _idCtrls[i].text = '';
        _aliasCtrls[i].text = '';
      }
      for (final m in result.machines) {
        final idx = m.slot - 1;
        if (idx >= 0 && idx < 4) {
          _idCtrls[idx].text = m.id;
          _aliasCtrls[idx].text = m.alias;
          if (m.password.isNotEmpty) _serverPasswords[idx] = m.password;
        }
      }
      await _save();
      _sourceHint = '已从服务端载入 ${result.machines.length} 台';
    } else {
      _sourceHint = result.error.isNotEmpty
          ? '服务端：${result.error}（可手动填写 ID）'
          : '服务端暂无投标机，请手动填写 ID';
    }
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in _idCtrls) {
      c.dispose();
    }
    for (final c in _aliasCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    await bidSaveMachines(List.generate(4, (i) {
      return BidMachine(
        id: _idCtrls[i].text.trim().replaceAll(' ', ''),
        alias: _aliasCtrls[i].text.trim(),
      );
    }));
  }

  /// 一键进入 4 路：开 4 个窗口 + 摆成 2×2 + monitor 只读。
  Future<void> _start() async {
    if (_starting) return;
    final ids = List.generate(4, (i) => _idCtrls[i].text.trim().replaceAll(' ', ''));
    final filled = ids.where((s) => s.isNotEmpty).toList();
    if (filled.isEmpty) {
      showToast('请先填写投标机 ID');
      return;
    }
    setState(() => _starting = true);
    await _save();
    // 重复进入：先关掉上一轮招标窗口，避免 8 路同时在线抢带宽。
    if (_bidWindowIds.isNotEmpty) await _stopAll(silent: true);
    final ctx = context;
    try {
      final rect = await _primaryWorkArea();
      final w = rect.width / 2;
      final h = rect.height / 2;
      var slot = 0;
      for (var i = 0; i < 4; i++) {
        final id = ids[i];
        if (id.isEmpty) continue;
        final alias = _aliasCtrls[i].text.trim();
        final windowTitle = alias.isEmpty
            ? '投标机 ${i + 1} · $id'
            : '投标机 ${i + 1} · $alias';
        // 服务端下发的密码优先，没有则用本地固定密码兜底。
        final password = _serverPasswords[i] ?? kBidFixedPassword;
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
          },
        );
        // 记下本轮窗口 ID，退出只关这些，不误伤用户手开的文件传输等窗口。
        _bidWindowIds.add(result.windowId);
        // sub window id 用返回值的 windowId；摆到田字格对应象限。
        unawaited(_placeWindow(result.windowId, rect.left + (slot % 2) * w,
            rect.top + (slot ~/ 2) * h, w, h));
        slot++;
      }
      if (ctx.mounted) Navigator.of(ctx).pop();
      showToast(slot == 4 ? '已进入 4 路监看' : '已打开 $slot 路');
    } catch (e) {
      debugPrint('bid start failed: $e');
      showToast('进入失败：$e');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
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
    return Rect.fromLTWH(pos.dx, pos.dy,
        size.width > 800 ? size.width : 1280, size.height > 600 ? size.height : 800);
  }

  Future<void> _placeWindow(int windowId, double x, double y, double w, double h) async {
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

  Future<void> _stopAll({bool silent = false}) async {
    // 只关本轮招标打开的窗口，不误伤用户手开的文件传输/终端等子窗口。
    final ids = List<int>.from(_bidWindowIds);
    _bidWindowIds.clear();
    for (final id in ids) {
      try {
        await WindowController.fromWindowId(id).close();
      } catch (_) {}
    }
    if (!silent) {
      showToast(ids.isEmpty ? '当前没有招标窗口' : '已退出 ${ids.length} 路监看');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 360,
        decoration: BoxDecoration(
          color: const Color(0xFFF9F9FA),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(color: Color(0x22000000), blurRadius: 20, spreadRadius: 1),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text('招标模式',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF191919))),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _loading
                          ? '正在从服务端拉取名单…'
                          : (_sourceHint.isEmpty
                              ? '4 路同时监看，点击某路窗口即可接管操作'
                              : '$_sourceHint · 点击窗口接管'),
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF8A8A8A)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  GestureDetector(
                    onTap: _loading ? null : _fetchFromServer,
                    child: Icon(Icons.refresh,
                        size: 16, color: Color(0xFF3D7DF6)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFECECEC)),
            for (var i = 0; i < 4; i++)
              _slot(i),
            const Divider(height: 1, color: Color(0xFFECECEC)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Row(
                children: [
                  Expanded(
                    child: _btn('一键进入 4 路', primary: true,
                        onTap: _starting ? null : _start),
                  ),
                  const SizedBox(width: 10),
                  _btn('退出', onTap: _stopAll),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slot(int i) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF2FF),
              borderRadius: BorderRadius.all(Radius.circular(7)),
            ),
            child: Center(
              child: Text('${i + 1}',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF2F6DE0))),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 155,
            child: TextField(
              controller: _idCtrls[i],
              decoration: const InputDecoration(
                hintText: '设备 ID',
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
                border: UnderlineInputBorder(),
              ),
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _aliasCtrls[i],
              decoration: const InputDecoration(
                hintText: '备注',
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
                border: UnderlineInputBorder(),
              ),
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _btn(String label,
      {required VoidCallback? onTap, bool primary = false}) {
    return SizedBox(
      height: 34,
      child: Material(
        color: primary ? const Color(0xFF3D7DF6) : const Color(0xFFEFEFF1),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: primary ? Colors.white : const Color(0xFF4A4A4A))),
          ),
        ),
      ),
    );
  }
}

/// 投标机身份按钮（供被控端设置页/系统权限页调用）。
/// 点一下把本机设为投标机：写固定密码 + 只放行主控 ID + 向服务端自注册。
void uuShowBidMachineDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => _BidMachineDialog(),
  );
}

class _BidMachineDialog extends StatefulWidget {
  const _BidMachineDialog();

  @override
  State<_BidMachineDialog> createState() => _BidMachineDialogState();
}

class _BidMachineDialogState extends State<_BidMachineDialog> {
  final _idCtrl = TextEditingController(text: bidControllerId());
  final _aliasCtrl = TextEditingController();
  int _slot = 1;
  bool _busy = false;

  @override
  void dispose() {
    _idCtrl.dispose();
    _aliasCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    await bidSetControllerId(_idCtrl.text);
    await bidSetMachineMode(true);
    // 向服务端自注册（ID/机器名/固定密码/slot），失败不阻断本地设置。
    final err = await bidRegisterSelf(
        slot: _slot, alias: _aliasCtrl.text.trim().isEmpty ? '投标机 $_slot' : _aliasCtrl.text.trim());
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
          const Text('设为本机后：使用统一固定密码、仅允许指定主控 ID 连接，并自动注册到服务端。',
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
          const SizedBox(height: 10),
          TextField(
            controller: _idCtrl,
            decoration: const InputDecoration(
              labelText: '主控 ID',
              hintText: '只允许这台机器连接（未预置时填）',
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
