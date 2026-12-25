import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/shortcut_constants.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart';
import 'package:flutter_hbb/desktop/widgets/uu_settings_dialog.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/uistyle_flags.dart';
import 'package:get/get.dart';

// ---- UU 远程风格会话顶栏 / 控制中心 ----
// 视觉参照网易 UU 远程会话内界面：顶部一条悬浮栏（左：显示屏 + 信号计时；
// 右：仅控制中心）。2026-12-21：删掉自造的最小化/全屏/关闭三按钮 ——
// macOS 系统已有左上红黄绿三点承担同功能，且 UU 原版此区域只有控制中心；
// 全屏/退出远控仍在控制中心菜单内，不丢功能。
const _uuBlue = Color(0xFF3D7DF6);
const _uuInk = Color(0xFF1A1A1A);
const _uuInk2 = Color(0xFF5F6673);
const _uuMuted = Color(0xFF9AA1AD);
const _uuLine = Color(0xFFEEF0F3);
const _uuHover = Color(0xFFF4F6F9);
const _uuRed = Color(0xFFE5484D);

const _uuPanelTitleStyle = TextStyle(
  fontSize: 13,
  color: _uuMuted,
  fontWeight: FontWeight.w500,
  height: 1.2,
);

class UURemoteTopBar extends StatefulWidget {
  final String id;
  final FFI ffi;
  final ToolbarState state;
  final ValueChanged<bool> setFullscreen;
  final VoidCallback minimize;
  final VoidCallback onClose;
  final ValueChanged<bool>? onMenuOpenChanged;

  const UURemoteTopBar({
    Key? key,
    required this.id,
    required this.ffi,
    required this.state,
    required this.setFullscreen,
    required this.minimize,
    required this.onClose,
    this.onMenuOpenChanged,
  }) : super(key: key);

  @override
  State<UURemoteTopBar> createState() => _UURemoteTopBarState();
}

class _UURemoteTopBarState extends State<UURemoteTopBar> {
  final _ccKey = GlobalKey();
  final _monitorKey = GlobalKey();
  OverlayEntry? _overlay;
  bool _panelOpen = false;
  Worker? _fullscreenWorker;

  @override
  void initState() {
    super.initState();
    // uistyle: UU「全屏状态隐藏悬浮球」—— 默认开启：进入全屏自动收起顶栏，
    // 右上角留一枚圆形浮动球（见 UUFloatingBall）；退出全屏恢复顶栏。
    // 开关关闭时全屏也能一直显示顶栏，不出现球。
    _fullscreenWorker = ever(stateGlobal.fullscreen, (bool fullscreen) {
      if (!mounted) return;
      if (bind.mainGetLocalOption(key: kOptionHideToolbarInFullscreen) == 'N') {
        return;
      }
      if (fullscreen) {
        if (widget.state.collapse.isFalse) {
          widget.state.switchCollapse(widget.ffi.sessionId);
        }
      } else if (widget.state.collapse.isTrue) {
        widget.state.switchCollapse(widget.ffi.sessionId);
      }
    });
  }

  @override
  void dispose() {
    _fullscreenWorker?.dispose();
    final hadOverlay = _overlay != null;
    _overlay?.remove();
    _overlay = null;
    if (hadOverlay) {
      widget.onMenuOpenChanged?.call(false);
    }
    super.dispose();
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  void _closePanel() {
    final had = _overlay != null;
    _removeOverlay();
    if (mounted) {
      setState(() => _panelOpen = false);
    }
    if (had) {
      widget.onMenuOpenChanged?.call(false);
    }
  }

  void _openPanel({
    required GlobalKey anchorKey,
    required bool alignRightToAnchor,
    required bool isControlCenter,
    required Widget Function(VoidCallback close, double maxHeight) builder,
  }) {
    _removeOverlay();
    final anchorContext = anchorKey.currentContext;
    if (anchorContext == null) return;
    final box = anchorContext.findRenderObject();
    if (box is! RenderBox) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final size = box.size;
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(builder: (overlayContext) {
      final media = MediaQuery.of(overlayContext).size;
      final top = topLeft.dy + size.height + 6;
      final maxHeight =
          (media.height - top - 16).clamp(160.0, 760.0).toDouble();
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closePanel,
              onSecondaryTap: _closePanel,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            top: top,
            left: alignRightToAnchor ? null : topLeft.dx,
            right: alignRightToAnchor
                ? (media.width - topLeft.dx - size.width)
                : null,
            child: builder(_closePanel, maxHeight),
          ),
        ],
      );
    });
    overlay.insert(entry);
    _overlay = entry;
    setState(() => _panelOpen = isControlCenter);
    widget.onMenuOpenChanged?.call(true);
  }

  void _toggleControlCenter() {
    if (_overlay != null) {
      _closePanel();
      return;
    }
    _openPanel(
      anchorKey: _ccKey,
      alignRightToAnchor: true,
      isControlCenter: true,
      builder: (close, maxHeight) => _UUControlCenterPanel(
        id: widget.id,
        ffi: widget.ffi,
        state: widget.state,
        setFullscreen: widget.setFullscreen,
        onClose: widget.onClose,
        closePanel: close,
        maxHeight: maxHeight,
      ),
    );
  }

  void _toggleDisplayPanel() {
    if (!_panelOpen && _overlay != null) {
      _closePanel();
      return;
    }
    _openPanel(
      anchorKey: _monitorKey,
      alignRightToAnchor: false,
      isControlCenter: false,
      builder: (close, maxHeight) => _PanelCard(
        width: 264,
        maxHeight: maxHeight,
        child: _UUDisplayPanel(
          id: widget.id,
          ffi: widget.ffi,
          onClose: close,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      decoration: const BoxDecoration(
        color: Color(0xF2FFFFFF),
        border: Border(bottom: BorderSide(color: Color(0x14000000))),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          // 2026-12-21：macOS 系统把红黄绿三点画在窗口左上角 (~x12..68)，
          // 与「显示屏1」胶囊重叠。留一段让位区，跟 UU 图一致（三点后才是内容）。
          if (isMacOS) const SizedBox(width: 62),
          KeyedSubtree(
            key: _monitorKey,
            child: _UUDisplayPill(
              id: widget.id,
              ffi: widget.ffi,
              onTap: _toggleDisplayPanel,
            ),
          ),
          const SizedBox(width: 8),
          const _UUConnectionTimer(),
          const Spacer(),
          // uistyle: 照 UU 截图，控制中心左边放一个静音麦克风按钮，
          // 直接复用「声音」子面板的 disable-audio 状态。
          _UUMicButton(ffi: widget.ffi),
          const SizedBox(width: 6),
          KeyedSubtree(
            key: _ccKey,
            child: _UUControlCenterButton(
              open: _panelOpen,
              onTap: _toggleControlCenter,
            ),
          ),
        ],
      ),
    );
  }
}

/// 2026-12-23：网易 UU 全屏右上圆形浮动球。
/// 约束：仅「目标屏占满自身窗口（全屏）的单路远控」出现，每窗口唯一一枚；
/// 招标 4 格田字格不创建本组件（见 RemoteToolbar 的 bidWindow）。
/// 点按展开控制中心，可沿顶端水平拖动，也可从菜单一键恢复顶栏。
class UUFloatingBall extends StatefulWidget {
  final String id;
  final FFI ffi;
  final ToolbarState state;
  final ValueChanged<bool> setFullscreen;
  final VoidCallback onClose;
  final VoidCallback onExpandToolbar;

  const UUFloatingBall({
    Key? key,
    required this.id,
    required this.ffi,
    required this.state,
    required this.setFullscreen,
    required this.onClose,
    required this.onExpandToolbar,
  }) : super(key: key);

  @override
  State<UUFloatingBall> createState() => _UUFloatingBallState();
}

class _UUFloatingBallState extends State<UUFloatingBall> {
  static const double _kSize = 44;
  static const double _kTop = 22;
  static const double _kRight = 20;
  final _ballKey = GlobalKey();
  OverlayEntry? _overlay;
  double _right = _kRight;
  bool _hover = false;
  // 2026-12-25：控制中心展开二级菜单时整体向左加宽（原来外层卡片写死 300，
  // 二级卡片被挤在 300 里溢出，导致一级菜单点不到/别处选不了）。
  double _panelWidth = 302;

  @override
  void dispose() {
    _overlay?.remove();
    _overlay = null;
    super.dispose();
  }

  void _closePanel() {
    _overlay?.remove();
    _overlay = null;
  }

  void _togglePanel() {
    if (_overlay != null) {
      _closePanel();
      return;
    }
    final ctx = _ballKey.currentContext;
    if (ctx == null) return;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    final overlay = Overlay.of(context);
    _panelWidth = 302;
    final entry = OverlayEntry(builder: (oc) {
      final media = MediaQuery.of(oc).size;
      final top = rect.bottom + 8;
      final maxHeight =
          (media.height - top - 16).clamp(160.0, 720.0).toDouble();
      final panelWidth = _panelWidth;
      final maxRight = media.width - panelWidth - 12;
      final right = (media.width - rect.right)
          .clamp(12.0, maxRight < 12.0 ? 12.0 : maxRight);
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closePanel,
              onSecondaryTap: _closePanel,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            top: top,
            right: right,
            child: _PanelCard(
              width: panelWidth,
              maxHeight: maxHeight + 46,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _UUControlCenterPanel(
                    id: widget.id,
                    ffi: widget.ffi,
                    state: widget.state,
                    setFullscreen: widget.setFullscreen,
                    onClose: widget.onClose,
                    closePanel: _closePanel,
                    maxHeight: maxHeight,
                    onWidthChanged: (w) {
                      if ((w - _panelWidth).abs() <= 0.5) return;
                      _panelWidth = w;
                      _overlay?.markNeedsBuild();
                    },
                  ),
                  const _UUDivider(),
                  InkWell(
                    onTap: () {
                      _closePanel();
                      widget.onExpandToolbar();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.expand_more,
                              size: 16, color: _uuInk2),
                          const SizedBox(width: 8),
                          Text('展开顶栏',
                              style: TextStyle(
                                  fontSize: 13, color: _uuInk)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    });
    overlay.insert(entry);
    _overlay = entry;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: _kTop,
          right: _right,
          child: KeyedSubtree(
            key: _ballKey,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _togglePanel,
              onPanUpdate: (d) {
                final media = MediaQuery.of(context).size;
                setState(() => _right = (_right - d.delta.dx)
                    .clamp(12.0, media.width - _kSize - 12.0));
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hover = true),
                onExit: (_) => setState(() => _hover = false),
                child: Container(
                  width: _kSize,
                  height: _kSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hover
                        ? const Color(0xE63D7DF6)
                        : const Color(0xD91C2430),
                    border: Border.all(
                        color: Colors.white.withOpacity(0.28), width: 1),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x4D0F192D),
                        blurRadius: 16,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: _UUControlCenterIcon(
                    color: _overlay != null
                        ? Colors.white
                        : Colors.white.withOpacity(0.92),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _UUDisplayPill extends StatelessWidget {
  final String id;
  final FFI ffi;
  final VoidCallback onTap;

  const _UUDisplayPill({
    required this.id,
    required this.ffi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final pi = ffi.ffiModel.pi;
      final count =
          pi.displaysCount.value > 0 ? pi.displaysCount.value : pi.displays.length;
      final cur = CurrentDisplayState.find(id).value;
      String label;
      if (cur == kAllDisplayValue) {
        label = '全部显示屏';
      } else if (count > 0 && cur >= 0 && cur < count) {
        label = '显示屏 ${cur + 1}';
      } else {
        label = '显示屏 1';
      }
      final clickable = count > 1;
      return _UUPillButton(
        label: label,
        icon: Icons.desktop_windows_outlined,
        onTap: clickable ? onTap : null,
      );
    });
  }
}

class _UUPillButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _UUPillButton({
    required this.label,
    required this.icon,
    this.onTap,
  });

  @override
  State<_UUPillButton> createState() => _UUPillButtonState();
}

class _UUPillButtonState extends State<_UUPillButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hover && enabled ? const Color(0xFFE9EEF6) : const Color(0xFFF2F4F7),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 15, color: const Color(0xFF4A5262)),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF2C3444),
                  fontWeight: FontWeight.w500,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UUConnectionTimer extends StatefulWidget {
  const _UUConnectionTimer();

  @override
  State<_UUConnectionTimer> createState() => _UUConnectionTimerState();
}

class _UUConnectionTimerState extends State<_UUConnectionTimer> {
  late final DateTime _start;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 12,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final h in const [4.0, 6.0, 9.0, 12.0])
                Container(
                  width: 3,
                  height: h,
                  margin: const EdgeInsets.only(right: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF39B36A),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          _format(DateTime.now().difference(_start)),
          style: const TextStyle(
            fontSize: 12.5,
            color: Color(0xFF4A5262),
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// 顶栏静音按钮：照 UU 截图放在控制中心左侧，点一下切换 disable-audio。
/// 状态与「声音」子面板共用同一个 session option，所以两边始终一致。
class _UUMicButton extends StatefulWidget {
  final FFI ffi;

  const _UUMicButton({required this.ffi});

  @override
  State<_UUMicButton> createState() => _UUMicButtonState();
}

class _UUMicButtonState extends State<_UUMicButton> {
  bool _hover = false;
  late final bool _canAudio;
  late bool _mute;

  @override
  void initState() {
    super.initState();
    _canAudio = widget.ffi.connType == ConnType.defaultConn &&
        widget.ffi.ffiModel.permissions['audio'] != false;
    _mute = bind.sessionGetToggleOptionSync(
        sessionId: widget.ffi.sessionId, arg: 'disable-audio');
  }

  Future<void> _toggle() async {
    await bind.sessionToggleOption(
        sessionId: widget.ffi.sessionId, value: 'disable-audio');
    if (mounted) setState(() => _mute = !_mute);
  }

  @override
  Widget build(BuildContext context) {
    if (!_canAudio) return const SizedBox.shrink();
    final icon = _mute ? Icons.mic_off : Icons.mic_none;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: _toggle,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hover ? const Color(0xFFE9ECF1) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Tooltip(
            message: _mute ? '取消静音' : '静音',
            waitDuration: const Duration(milliseconds: 400),
            child: Icon(
              icon,
              size: 17,
              color: _mute
                  ? const Color(0xFFE02020)
                  : const Color(0xFF4A5262),
            ),
          ),
        ),
      ),
    );
  }
}

class _UUControlCenterButton extends StatefulWidget {
  final bool open;
  final VoidCallback onTap;

  const _UUControlCenterButton({
    required this.open,
    required this.onTap,
  });

  @override
  State<_UUControlCenterButton> createState() => _UUControlCenterButtonState();
}

class _UUControlCenterButtonState extends State<_UUControlCenterButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.open || _hover;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: widget.open
                ? const Color(0xFFE9ECF1)
                : (_hover ? const Color(0xFFF4F5F7) : const Color(0xFFF2F3F5)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.open
                  ? const Color(0xFFD6DAE1)
                  : const Color(0xFFE4E6EA),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _UUControlCenterIcon(
                color: active
                    ? const Color(0xFF1A1A1A)
                    : const Color(0xFF3C414B),
              ),
              const SizedBox(width: 6),
              Text(
                '控制中心',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: active
                      ? const Color(0xFF1A1A1A)
                      : const Color(0xFF3C414B),
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UUControlCenterIcon extends StatelessWidget {
  final Color color;
  const _UUControlCenterIcon({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: CustomPaint(painter: _UUControlCenterIconPainter(color: color)),
    );
  }
}

class _UUControlCenterIconPainter extends CustomPainter {
  final Color color;
  _UUControlCenterIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final barW = size.width * 0.78;
    final barH = size.height * 0.30;
    final left = (size.width - barW) / 2;
    final topY = size.height * 0.08;
    final bottomY = size.height * 0.54;
    final radius = Radius.circular(barH / 2);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(left, topY, barW, barH), radius),
        stroke);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(left, bottomY, barW, barH), radius),
        stroke);
    final dot = Paint()..color = color;
    canvas.drawCircle(
        Offset(left + barW * 0.22, topY + barH / 2), 1.5, dot);
    canvas.drawCircle(
        Offset(left + barW * 0.78, bottomY + barH / 2), 1.5, dot);
  }

  @override
  bool shouldRepaint(covariant _UUControlCenterIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _UUWindowButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;

  const _UUWindowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
  });

  @override
  State<_UUWindowButton> createState() => _UUWindowButtonState();
}

class _UUWindowButtonState extends State<_UUWindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final iconColor = _hover && widget.danger ? _uuRed : _uuInk2;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hover
                  ? (widget.danger
                      ? const Color(0xFFFFE8E8)
                      : const Color(0xFFEEF1F5))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(widget.icon, size: 17, color: iconColor),
          ),
        ),
      ),
    );
  }
}

// ---------------- 卡片与通用条目 ----------------

class _PanelCard extends StatelessWidget {
  final double width;
  final double maxHeight;
  final Widget child;

  const _PanelCard({
    required this.width,
    required this.maxHeight,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0x14000000)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x380F192D),
              blurRadius: 36,
              offset: Offset(0, 12),
            ),
            BoxShadow(
              color: Color(0x1F0F192D),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(8),
              // uistyle: 统一面板内所有文字字号。原生 CheckboxMenuButton /
              // RadioMenuButton 会用 MenuButtonTheme 的默认 textStyle（约 16px），
              // 不受外层 DefaultTextStyle 影响，导致和自绘菜单项大小不一。这里
              // 显式把 MenuButtonTheme 也压到 13px，视觉上和其余行保持一致。
              child: MenuButtonTheme(
                data: MenuButtonThemeData(
                  style: ButtonStyle(
                    textStyle: MaterialStatePropertyAll<TextStyle>(
                      TextStyle(
                        color: _uuInk,
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    color: _uuInk,
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                    height: 1.2,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UUDivider extends StatelessWidget {
  const _UUDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      color: _uuLine,
    );
  }
}

class _UUSectionTitle extends StatelessWidget {
  final String text;

  const _UUSectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Text(text, style: _uuPanelTitleStyle),
    );
  }
}

class _UURow extends StatefulWidget {
  final String title;
  final IconData? icon;
  final bool selected;
  final bool danger;
  final bool enabled;
  final VoidCallback? onTap;
  final VoidCallback? onHover;
  final Widget? trailing;
  final Widget? leading;

  const _UURow({
    required this.title,
    this.icon,
    this.selected = false,
    this.danger = false,
    this.enabled = true,
    this.onTap,
    this.onHover,
    this.trailing,
    this.leading,
  });

  @override
  State<_UURow> createState() => _UURowState();
}

class _UURowState extends State<_UURow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && widget.onTap != null;
    final color = !enabled
        ? _uuMuted
        : widget.danger
            ? _uuRed
            : widget.selected
                ? _uuBlue
                : _uuInk;
    return Opacity(
      opacity: widget.enabled ? 1 : 0.55,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) {
          setState(() => _hover = true);
          widget.onHover?.call();
        },
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? widget.onTap : null,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hover && enabled ? _uuHover : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: [
                if (widget.leading != null) ...[
                  widget.leading!,
                  const SizedBox(width: 8),
                ] else if (widget.icon != null) ...[
                  Icon(
                    widget.icon!,
                    size: 16,
                    color: widget.danger && enabled ? _uuRed : _uuInk2,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: color,
                      fontWeight: widget.selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
                widget.trailing ??
                    (widget.selected
                        ? const Icon(Icons.check, size: 15, color: _uuBlue)
                        : const SizedBox.shrink()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UUToggleRow extends StatefulWidget {
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final IconData? icon;
  final VoidCallback? onHover;

  const _UUToggleRow({
    required this.title,
    required this.value,
    this.onChanged,
    this.icon,
    this.onHover,
  });

  @override
  State<_UUToggleRow> createState() => _UUToggleRowState();
}

class _UUToggleRowState extends State<_UUToggleRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) {
          setState(() => _hover = true);
          widget.onHover?.call();
        },
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => widget.onChanged!(!widget.value) : null,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hover && enabled ? _uuHover : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon!, size: 16, color: _uuInk2),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, color: _uuInk),
                  ),
                ),
                Icon(
                  widget.value
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  size: 17,
                  color: widget.value ? _uuBlue : const Color(0xFFB3B9C4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UUGroupRow extends StatefulWidget {
  final String title;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onHover;

  const _UUGroupRow({
    required this.title,
    required this.icon,
    required this.active,
    required this.onTap,
    this.onHover,
  });

  @override
  State<_UUGroupRow> createState() => _UUGroupRowState();
}

class _UUGroupRowState extends State<_UUGroupRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    const color = _uuInk;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hover = true);
        widget.onHover?.call();
      },
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hover || widget.active ? _uuHover : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 16, color: _uuInk2),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: color,
                    fontWeight:
                        widget.active ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 17,
                color: _uuInk2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- 控制中心 ----------------

class _UUEntry {
  final IconData icon;
  final double subWidth;
  final Widget Function(BuildContext context, VoidCallback close) content;

  const _UUEntry({
    required this.icon,
    required this.content,
    this.subWidth = 252,
  });
}

class _UUControlCenterPanel extends StatefulWidget {
  final String id;
  final FFI ffi;
  final ToolbarState state;
  final ValueChanged<bool> setFullscreen;
  final VoidCallback onClose;
  final VoidCallback closePanel;
  final double maxHeight;
  final ValueChanged<double>? onWidthChanged;

  const _UUControlCenterPanel({
    Key? key,
    required this.id,
    required this.ffi,
    required this.state,
    required this.setFullscreen,
    required this.onClose,
    required this.closePanel,
    required this.maxHeight,
    this.onWidthChanged,
  }) : super(key: key);

  @override
  State<_UUControlCenterPanel> createState() => _UUControlCenterPanelState();
}

class _UUControlCenterPanelState extends State<_UUControlCenterPanel> {
  int _hover = -1;
  // 2026-12-21：鼠标离开控制中心区域后延迟关闭（留冗余，避免擦边/滚动误触）。
  Timer? _leaveTimer;
  bool _inside = false;

  @override
  void dispose() {
    _leaveTimer?.cancel();
    super.dispose();
  }

  static const double _kMainCardWidth = 286;

  /// 控制中心外层面板宽度：收起时只放一级菜单，展开后为「二级 + 间距 + 一级」再加
  /// 外层面板左右 padding 16（_PanelCard 的 SingleChildScrollView padding）。
  double _panelWidthFor(int activeIndex) {
    if (activeIndex < 0) return _kMainCardWidth + 16;
    final entries = _entries(context);
    if (activeIndex >= entries.length) return _kMainCardWidth + 16;
    return entries[activeIndex].subWidth + 8 + _kMainCardWidth + 16;
  }

  void _setActive(int index) {
    final next = _hover == index ? -1 : index;
    if (next == _hover) return;
    setState(() => _hover = next);
    widget.onWidthChanged?.call(_panelWidthFor(next));
  }

  void _onMenuEnter() {
    _inside = true;
    _leaveTimer?.cancel();
    _leaveTimer = null;
  }

  void _onMenuExit() {
    _inside = false;
    _leaveTimer?.cancel();
    _leaveTimer = Timer(const Duration(milliseconds: 260), () {
      if (!mounted || _inside) return;
      widget.closePanel();
    });
  }

  String _displayTitle() {
    final pi = widget.ffi.ffiModel.pi;
    final cur = CurrentDisplayState.find(widget.id).value;
    final count =
        pi.displaysCount.value > 0 ? pi.displaysCount.value : pi.displays.length;
    String base;
    if (cur == kAllDisplayValue) {
      base = '全部显示屏';
    } else if (count > 0 && cur >= 0 && cur < count) {
      base = '显示屏 ${cur + 1}';
    } else {
      base = '显示屏 1';
    }
    final name = (cur >= 0 && cur < pi.displays.length)
        ? pi.displays[cur].name.trim()
        : '';
    return name.isEmpty ? base : '$base ($name)';
  }

  List<_UUEntry> _entries(BuildContext context) {
    return [
      _UUEntry(
        icon: Icons.desktop_windows_outlined,
        content: (ctx, close) => _UUDisplayPanel(
          id: widget.id,
          ffi: widget.ffi,
          onClose: close,
        ),
      ),
      _UUEntry(
        icon: Icons.tune,
        content: (ctx, close) => _UUQualityPanel(
          id: widget.id,
          ffi: widget.ffi,
        ),
      ),
      _UUEntry(
        icon: Icons.web_asset_outlined,
        content: (ctx, close) => _UUWindowPanel(
          id: widget.id,
          ffi: widget.ffi,
        ),
      ),
      _UUEntry(
        icon: Icons.volume_up_outlined,
        content: (ctx, close) => _UUSoundPanel(
          id: widget.id,
          ffi: widget.ffi,
        ),
      ),
      _UUEntry(
        icon: Icons.shield_outlined,
        content: (ctx, close) => _UUSecurityPanel(
          id: widget.id,
          ffi: widget.ffi,
        ),
      ),
      _UUEntry(
        icon: Icons.keyboard_outlined,
        subWidth: 268,
        content: (ctx, close) => _UUPeripheralPanel(
          id: widget.id,
          ffi: widget.ffi,
          onClose: close,
        ),
      ),
      _UUEntry(
        icon: Icons.build_outlined,
        subWidth: 286,
        content: (ctx, close) => _UUToolsPanel(
          id: widget.id,
          ffi: widget.ffi,
          onClose: close,
        ),
      ),
      _UUEntry(
        icon: Icons.more_horiz,
        subWidth: 252,
        content: (ctx, close) => _UUMorePanel(
          ffi: widget.ffi,
          state: widget.state,
          closePanel: close,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries(context);
    final titles = [
      _displayTitle(),
      '画质',
      '窗口',
      '声音',
      '安全',
      '外设',
      '工具',
      '更多',
    ];
    final active =
        (_hover >= 0 && _hover < entries.length) ? entries[_hover] : null;
    final pi = widget.ffi.ffiModel.pi;
    final displayCount = pi.displaysCount.value > 0
        ? pi.displaysCount.value
        : pi.displays.length;
    final canSwitchDisplay = displayCount > 1 &&
        CurrentDisplayState.find(widget.id).value != kAllDisplayValue;

    final mainCard = _PanelCard(
      width: 286,
      maxHeight: widget.maxHeight,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 2026-12-20（cc-1）：UU 实机顺序是「显示屏 1 → 切换下一个屏幕 → 分隔线
          // → 画质/窗口/声音/安全/外设/工具/更多 → 分隔线 → 进入全屏幕 → 退出远控」。
          // 原来「切换下一个屏幕」排在 8 项之后，这里移到显示屏项之后。
          for (var i = 0; i < entries.length; i++) ...[
            _UUGroupRow(
              title: titles[i],
              icon: entries[i].icon,
              active: _hover == i,
              // 2026-12-25：不再悬停自动展开二级菜单。鼠标从浮动球下滑经过各项时
              // 会沿路一连串弹出/切换二级卡片，导致想点的项被遮挡、别处选不了；
              // 改为单击才展开（再点一次收起），悬停只做高亮。
              onTap: () => _setActive(i),
            ),
            if (i == 0) ...[
              _UURow(
                title: '切换下一个屏幕',
                icon: Icons.swap_horiz,
                enabled: canSwitchDisplay,
                onTap: () {
                  widget.closePanel();
                  widget.ffi.shortcutModel
                      .onTriggered(kShortcutActionSwitchDisplayNext);
                },
              ),
              const _UUDivider(),
            ],
          ],
          // cc-3：UU 4.48.4 文案为「进入全屏幕」。
          _UURow(
            title: '进入全屏幕',
            icon: Icons.fullscreen,
            onTap: () {
              widget.closePanel();
              widget.setFullscreen(!stateGlobal.fullscreen.isTrue);
            },
          ),
          const _UUDivider(),
          _UURow(
            title: '退出远控',
            icon: Icons.logout,
            danger: true,
            onTap: () {
              widget.closePanel();
              widget.onClose();
            },
          ),
        ],
      ),
    );
    final body = active == null
        ? mainCard
        : Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PanelCard(
                width: active.subWidth,
                maxHeight: widget.maxHeight,
                child: active.content(context, widget.closePanel),
              ),
              const SizedBox(width: 8),
              mainCard,
            ],
          );
    // 整体包一层 MouseRegion —— 鼠标离开一级菜单+二级菜单区域即关闭控制中心；
    // 260ms 延迟兜底，擦边/从一级移到二级不误关。外层宽度由 onWidthChanged 动态给。
    return MouseRegion(
      onEnter: (_) => _onMenuEnter(),
      onExit: (_) => _onMenuExit(),
      child: body,
    );
  }
}

class _UUMorePanel extends StatefulWidget {
  final FFI ffi;
  final ToolbarState state;
  final VoidCallback closePanel;

  const _UUMorePanel({
    required this.ffi,
    required this.state,
    required this.closePanel,
  });

  @override
  State<_UUMorePanel> createState() => _UUMorePanelState();
}

class _UUMorePanelState extends State<_UUMorePanel> {
  bool _autoFit = true;
  bool _showNet = false;
  bool _hideOnFullscreen = true;

  @override
  void initState() {
    super.initState();
    _autoFit =
        bind.mainGetLocalOption(key: kOptionAutoFitResolutionOnConnect) != 'N';
    _showNet = bind.sessionGetToggleOptionSync(
        sessionId: widget.ffi.sessionId, arg: 'show-quality-monitor');
    _hideOnFullscreen =
        bind.mainGetLocalOption(key: kOptionHideToolbarInFullscreen) != 'N';
  }

  Future<void> _setShowNet(bool v) async {
    final cur = bind.sessionGetToggleOptionSync(
        sessionId: widget.ffi.sessionId, arg: 'show-quality-monitor');
    if (cur != v) {
      await bind.sessionToggleOption(
          sessionId: widget.ffi.sessionId, value: 'show-quality-monitor');
      widget.ffi.qualityMonitorModel
          .checkShowQualityMonitor(widget.ffi.sessionId);
    }
    if (mounted) setState(() => _showNet = v);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _UUSectionTitle('更多'),
        // uistyle: UU 官方「更多」的两项 —— 显示网络状态 / 全屏时隐藏悬浮球。
        _UUToggleRow(
          title: '显示网络状态',
          icon: Icons.network_check_outlined,
          value: _showNet,
          onChanged: _setShowNet,
        ),
        _UUToggleRow(
          title: '全屏状态隐藏悬浮球',
          icon: Icons.fullscreen_exit,
          value: _hideOnFullscreen,
          onChanged: (v) async {
            await bind.mainSetLocalOption(
              key: kOptionHideToolbarInFullscreen,
              value: v ? 'Y' : 'N',
            );
            // 立即生效：开着且在全屏就收起，关掉就展开。
            if (v && stateGlobal.fullscreen.isTrue &&
                widget.state.collapse.isFalse) {
              widget.state.switchCollapse(widget.ffi.sessionId);
            } else if (!v && stateGlobal.fullscreen.isTrue &&
                widget.state.collapse.isTrue) {
              widget.state.switchCollapse(widget.ffi.sessionId);
            }
            if (mounted) setState(() => _hideOnFullscreen = v);
          },
        ),
        const _UUDivider(),
        // uistyle: 本次会话新增，按用户要求保留。
        _UUToggleRow(
          title: '连接时自动匹配分辨率',
          icon: Icons.aspect_ratio,
          value: _autoFit,
          onChanged: (v) async {
            await bind.mainSetLocalOption(
              key: kOptionAutoFitResolutionOnConnect,
              value: v ? 'Y' : 'N',
            );
            if (mounted) setState(() => _autoFit = v);
          },
        ),
      ],
    );
  }
}

// ---------------- 显示屏子面板 ----------------

class _UUDisplayPanel extends StatefulWidget {
  final String id;
  final FFI ffi;
  final VoidCallback onClose;

  const _UUDisplayPanel({
    Key? key,
    required this.id,
    required this.ffi,
    required this.onClose,
  }) : super(key: key);

  @override
  State<_UUDisplayPanel> createState() => _UUDisplayPanelState();
}

class _UUDisplayPanelState extends State<_UUDisplayPanel> {
  bool? _individualWindows;
  bool _useAll = false;
  bool _canUseAll = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sid = widget.ffi.sessionId;
    final ind = bind.sessionGetDisplaysAsIndividualWindows(sessionId: sid) ==
        'Y';
    final useAll =
        bind.sessionGetUseAllMyDisplaysForTheRemoteSession(sessionId: sid) ==
            'Y';
    bool canUseAll = false;
    try {
      canUseAll = !isWeb && (await getScreenRectList()).length > 1;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _individualWindows = ind;
      _useAll = useAll;
      _canUseAll = canUseAll;
    });
  }

  void _switchTo(int target) {
    final pi = widget.ffi.ffiModel.pi;
    final isIndividual = pi.isSupportMultiDisplay &&
        target != kAllDisplayValue &&
        bind.sessionGetDisplaysAsIndividualWindows(sessionId: widget.ffi.sessionId) ==
            'Y';
    if (isIndividual) {
      openMonitorInNewTabOrWindow(target, widget.ffi.id, pi);
    } else {
      openMonitorInTheSameTab(target, widget.ffi, pi, updateCursorPos: true);
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    return Obx(() {
      final cur = CurrentDisplayState.find(widget.id).value;
      final privacy = PrivacyModeState.find(widget.id);
      final blocked = privacy.isNotEmpty &&
          !allowDisplaySwitchInPrivacyMode(pi, privacy.value);
      final count = pi.displays.length;
      final children = <Widget>[
        const _UUSectionTitle('显示屏'),
      ];
      if (blocked) {
        children.add(const Padding(
          padding: EdgeInsets.fromLTRB(10, 4, 10, 8),
          child: Text(
            '隐私模式下不可切换显示屏',
            style: TextStyle(fontSize: 12, color: _uuMuted),
          ),
        ));
      } else {
        for (var i = 0; i < count; i++) {
          final name = i < pi.displays.length ? pi.displays[i].name.trim() : '';
          children.add(_UURow(
            title: name.isEmpty ? '显示屏 ${i + 1}' : '显示屏 ${i + 1} ($name)',
            icon: Icons.desktop_windows_outlined,
            selected: cur == i,
            onTap: () => _switchTo(i),
          ));
        }
        if (pi.isSupportMultiDisplay && count > 1) {
          children.add(_UURow(
            title: '全部显示屏',
            icon: Icons.grid_view_outlined,
            selected: cur == kAllDisplayValue,
            onTap: () => _switchTo(kAllDisplayValue),
          ));
        }
      }
      if (pi.isSupportMultiDisplay && count > 1 && _individualWindows != null) {
        children.addAll([
          const _UUDivider(),
          _UUToggleRow(
            title: translate('Show displays as individual windows'),
            value: _individualWindows!,
            onChanged: (v) async {
              await bind.sessionSetDisplaysAsIndividualWindows(
                  sessionId: widget.ffi.sessionId, value: v ? 'Y' : 'N');
              if (mounted) setState(() => _individualWindows = v);
            },
          ),
        ]);
      }
      if (pi.isSupportMultiDisplay && _canUseAll) {
        children.add(_UUToggleRow(
          title: translate('Use all my displays for the remote session'),
          value: _useAll,
          onChanged: (v) async {
            await bind.sessionSetUseAllMyDisplaysForTheRemoteSession(
                sessionId: widget.ffi.sessionId, value: v ? 'Y' : 'N');
            if (mounted) setState(() => _useAll = v);
          },
        ));
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    });
  }
}

// ---------------- 画质子面板 ----------------

class _UUQualityPanel extends StatefulWidget {
  final String id;
  final FFI ffi;

  const _UUQualityPanel({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  State<_UUQualityPanel> createState() => _UUQualityPanelState();
}

class _UUQualityPanelState extends State<_UUQualityPanel> {
  String _quality = '';
  String _fps = '30';
  bool _i444 = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sid = widget.ffi.sessionId;
    final q = await bind.sessionGetImageQuality(sessionId: sid) ?? '';
    final fps = await bind.sessionGetOption(sessionId: sid, arg: 'custom-fps');
    final i444 = bind.sessionGetToggleOptionSync(sessionId: sid, arg: 'i444');
    if (!mounted) return;
    setState(() {
      _quality = q;
      _fps = (fps == null || fps.isEmpty) ? '30' : fps;
      _i444 = i444;
      _loaded = true;
    });
  }

  Future<void> _setQuality(String value) async {
    await bind.sessionSetImageQuality(
        sessionId: widget.ffi.sessionId, value: value);
    if (mounted) setState(() => _quality = value);
  }

  Future<void> _setFps(String value) async {
    await bind.sessionSetCustomFps(
        sessionId: widget.ffi.sessionId, fps: int.parse(value));
    if (mounted) setState(() => _fps = value);
  }

  Future<void> _setI444(bool value) async {
    if (value == _i444) return;
    await bind.sessionToggleOption(
        sessionId: widget.ffi.sessionId, value: 'i444');
    bind.sessionChangePreferCodec(sessionId: widget.ffi.sessionId);
    final cur = bind.sessionGetToggleOptionSync(
        sessionId: widget.ffi.sessionId, arg: 'i444');
    if (mounted) setState(() => _i444 = cur);
  }

  @override
  Widget build(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    final codecFormat = widget.ffi.qualityMonitorModel.data.codecFormat;
    final showColor = versionCmp(pi.version, '1.2.4') >= 0 &&
        (codecFormat == 'AV1' || codecFormat == 'VP9' || _i444);
    final qualityOptions = <List<String>>[
      [kRemoteImageQualityLow, translate('Optimize reaction time')],
      [kRemoteImageQualityBalanced, translate('Balanced')],
      [kRemoteImageQualityBest, translate('Good image quality')],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _UUSectionTitle('画质'),
        for (final opt in qualityOptions)
          _UURow(
            title: opt[1],
            selected: _quality == opt[0],
            onTap: () => _setQuality(opt[0]),
          ),
        const _UUDivider(),
        const _UUSectionTitle('帧率'),
        for (final f in const ['30', '60', '120', '144'])
          _UURow(
            title: '$f 帧',
            selected: _fps == f,
            onTap: () => _setFps(f),
          ),
        if (showColor) ...[
          const _UUDivider(),
          const _UUSectionTitle('色彩'),
          _UURow(
            title: '常规色彩',
            selected: !_i444,
            onTap: () => _setI444(false),
          ),
          _UURow(
            title: '真彩 4:4:4',
            selected: _i444,
            onTap: () => _setI444(true),
          ),
        ],
        if (!_loaded)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text('加载中…', style: TextStyle(fontSize: 11.5, color: _uuMuted)),
          ),
      ],
    );
  }
}

// ---------------- 窗口子面板 ----------------

class _UUWindowPanel extends StatefulWidget {
  final String id;
  final FFI ffi;

  const _UUWindowPanel({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  State<_UUWindowPanel> createState() => _UUWindowPanelState();
}

class _UUWindowPanelState extends State<_UUWindowPanel> {
  late final ScreenAdjustor _adjustor = ScreenAdjustor(
    id: widget.id,
    ffi: widget.ffi,
    cbExitFullscreen: () => stateGlobal.setFullscreen(false),
  );
  String _viewStyle = kRemoteViewStyleAdaptive;
  String _scrollStyle = kRemoteScrollStyleAuto;
  int _edgeThickness = 50;
  bool _canAdjust = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sid = widget.ffi.sessionId;
    var vs = await bind.sessionGetViewStyle(sessionId: sid) ?? '';
    if (vs.isEmpty) vs = kRemoteViewStyleAdaptive;
    final ss =
        await bind.sessionGetScrollStyle(sessionId: sid) ?? kRemoteScrollStyleAuto;
    final edge =
        await bind.sessionGetEdgeScrollEdgeThickness(sessionId: sid) ?? 50;
    bool canAdjust = false;
    try {
      canAdjust = await _adjustor.isWindowCanBeAdjusted();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _viewStyle = vs;
      _scrollStyle = ss;
      _edgeThickness = edge;
      _canAdjust = canAdjust;
      _loaded = true;
    });
  }

  Future<void> _setViewStyle(String value) async {
    await bind.sessionSetViewStyle(
        sessionId: widget.ffi.sessionId, value: value);
    widget.ffi.canvasModel.updateViewStyle();
    if (mounted) setState(() => _viewStyle = value);
  }

  Future<void> _setScrollStyle(String value) async {
    await bind.sessionSetScrollStyle(
        sessionId: widget.ffi.sessionId, value: value);
    widget.ffi.canvasModel.updateScrollStyle();
    if (mounted) setState(() => _scrollStyle = value);
  }

  Future<void> _setEdgeThickness(double v) async {
    final t = v.round();
    await bind.sessionSetEdgeScrollEdgeThickness(
        sessionId: widget.ffi.sessionId, value: t);
    widget.ffi.canvasModel.updateEdgeScrollEdgeThickness(t);
    if (mounted) setState(() => _edgeThickness = t);
  }

  @override
  Widget build(BuildContext context) {
    final showScroll = _viewStyle == kRemoteViewStyleOriginal ||
        _viewStyle == kRemoteViewStyleCustom;
    final overflow = widget.ffi.canvasModel.imageOverflow.value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _UUSectionTitle('缩放'),
        _UURow(
          title: translate('Scale adaptive'),
          selected: _viewStyle == kRemoteViewStyleAdaptive,
          onTap: () => _setViewStyle(kRemoteViewStyleAdaptive),
        ),
        _UURow(
          title: translate('Scale original'),
          selected: _viewStyle == kRemoteViewStyleOriginal,
          onTap: () => _setViewStyle(kRemoteViewStyleOriginal),
        ),
        _UURow(
          title: translate('Scale custom'),
          selected: _viewStyle == kRemoteViewStyleCustom,
          onTap: () => _setViewStyle(kRemoteViewStyleCustom),
        ),
        if (_viewStyle == kRemoteViewStyleCustom)
          UUCustomScaleMenuControls(ffi: widget.ffi),
        if (_canAdjust) ...[
          const _UUDivider(),
          _UURow(
            title: translate('Adjust Window'),
            icon: Icons.crop_free,
            onTap: () => _adjustor.doAdjustWindow(),
          ),
        ],
        const _UUDivider(),
        const _UUSectionTitle('显示器'),
        UUResolutionsMenu(
          id: widget.id,
          ffi: widget.ffi,
          screenAdjustor: _adjustor,
        ),
        if (showVirtualDisplayMenu(widget.ffi) &&
            widget.ffi.connType == ConnType.defaultConn)
          SubmenuButton(
            child: Row(
              children: [
                const Icon(Icons.desktop_windows_outlined,
                    size: 16, color: _uuInk2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    translate('Virtual display'),
                    style: const TextStyle(fontSize: 14, color: _uuInk),
                  ),
                ),
              ],
            ),
            menuChildren: getVirtualDisplayMenuChildren(
                widget.ffi, widget.id, null),
          ),
        if (showScroll) ...[
          const _UUDivider(),
          const _UUSectionTitle('滚动'),
          _UURow(
            title: translate('ScrollAuto'),
            selected: _scrollStyle == kRemoteScrollStyleAuto,
            enabled: overflow,
            onTap: overflow ? () => _setScrollStyle(kRemoteScrollStyleAuto) : null,
          ),
          _UURow(
            title: translate('Scrollbar'),
            selected: _scrollStyle == kRemoteScrollStyleBar,
            enabled: overflow,
            onTap: overflow ? () => _setScrollStyle(kRemoteScrollStyleBar) : null,
          ),
          if (!isWeb) ...[
            _UURow(
              title: translate('ScrollEdge'),
              selected: _scrollStyle == kRemoteScrollStyleEdge,
              enabled: overflow,
              onTap: overflow ? () => _setScrollStyle(kRemoteScrollStyleEdge) : null,
            ),
            if (_scrollStyle == kRemoteScrollStyleEdge)
              EdgeThicknessControl(
                value: _edgeThickness.toDouble(),
                onChanged: _setEdgeThickness,
                colorScheme: Theme.of(context).colorScheme,
              ),
          ],
        ],
        if (!_loaded)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text('加载中…', style: TextStyle(fontSize: 11.5, color: _uuMuted)),
          ),
      ],
    );
  }
}

// ---------------- 声音子面板 ----------------

class _UUSoundPanel extends StatefulWidget {
  final String id;
  final FFI ffi;

  const _UUSoundPanel({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  State<_UUSoundPanel> createState() => _UUSoundPanelState();
}

class _UUSoundPanelState extends State<_UUSoundPanel> {
  bool _mute = false;

  @override
  void initState() {
    super.initState();
    _mute = bind.sessionGetToggleOptionSync(
        sessionId: widget.ffi.sessionId, arg: 'disable-audio');
  }

  Future<void> _setMute(bool v) async {
    await bind.sessionToggleOption(
        sessionId: widget.ffi.sessionId, value: 'disable-audio');
    if (mounted) setState(() => _mute = v);
  }

  @override
  Widget build(BuildContext context) {
    final ffi = widget.ffi;
    final ffiModel = ffi.ffiModel;
    final perms = ffiModel.permissions;
    final isDefaultConn = ffi.connType == ConnType.defaultConn;
    final canAudio = isDefaultConn && perms['audio'] != false;
    final canVoice = !isWeb &&
        bind.mainGetBuildinOption(key: kOptionHideToolbarVoiceCall) != 'Y';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _UUSectionTitle('声音'),
        if (canAudio)
          _UUToggleRow(
            title: translate('Mute'),
            icon: Icons.volume_off_outlined,
            value: _mute,
            onChanged: _setMute,
          ),
        if (canAudio && canVoice) const _UUDivider(),
        if (canVoice)
          Obx(() {
            final sid = ffi.sessionId;
            final status = ffi.chatModel.voiceCallStatus.value;
            if (status == VoiceCallStatus.waitingForResponse) {
              return _UURow(
                title: '等待对方接听，点击取消',
                icon: Icons.call_end,
                danger: true,
                onTap: () => bind.sessionCloseVoiceCall(sessionId: sid),
              );
            }
            if (status == VoiceCallStatus.connected) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _UURow(
                    title: translate('Stop voice call'),
                    icon: Icons.call_end,
                    danger: true,
                    onTap: () => bind.sessionCloseVoiceCall(sessionId: sid),
                  ),
                  const _UUSectionTitle('麦克风'),
                  AudioInput(
                    isCm: false,
                    isVoiceCall: true,
                    builder: (devices, current, setDevice) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final d in devices)
                          _UURow(
                            title: d,
                            selected: d == current,
                            onTap: () => setDevice(d),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            }
            return _UURow(
              title: translate('Voice call'),
              icon: Icons.call_outlined,
              onTap: () => bind.sessionRequestVoiceCall(sessionId: sid),
            );
          }),
        if (!canAudio && !canVoice)
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 4, 10, 8),
            child: Text('当前会话无声音控制',
                style: TextStyle(fontSize: 12, color: _uuMuted)),
          ),
      ],
    );
  }
}

// ---------------- 安全子面板 ----------------

class _UUSecurityPanel extends StatefulWidget {
  final String id;
  final FFI ffi;

  const _UUSecurityPanel({Key? key, required this.id, required this.ffi})
      : super(key: key);

  @override
  State<_UUSecurityPanel> createState() => _UUSecurityPanelState();
}

class _UUSecurityPanelState extends State<_UUSecurityPanel> {
  bool _disableClipboard = false;
  bool _fileCopyPaste = false;
  bool _lockAfterEnd = false;

  @override
  void initState() {
    super.initState();
    final sid = widget.ffi.sessionId;
    _disableClipboard = bind.sessionGetToggleOptionSync(
        sessionId: sid, arg: 'disable-clipboard');
    _fileCopyPaste = bind.sessionGetToggleOptionSync(
        sessionId: sid, arg: kOptionEnableFileCopyPaste);
    _lockAfterEnd = bind.sessionGetToggleOptionSync(
        sessionId: sid, arg: 'lock-after-session-end');
  }

  @override
  Widget build(BuildContext context) {
    final ffi = widget.ffi;
    final ffiModel = ffi.ffiModel;
    final pi = ffiModel.pi;
    final perms = ffiModel.permissions;
    final sessionId = ffi.sessionId;
    final isDefaultConn = ffi.connType == ConnType.defaultConn;
    final keyboard = ffiModel.keyboard;
    final enabled = !ffiModel.viewOnly;

    final isSupportIfPeer_1_2_3 = versionCmp(pi.version, '1.2.4') < 0 &&
        isWindows &&
        pi.platform == kPeerPlatformWindows;
    final isSupportIfPeer_1_2_4 = versionCmp(pi.version, '1.2.4') >= 0 &&
        bind.mainHasFileClipboard() &&
        pi.platformAdditions.containsKey(kPlatformAdditionsHasFileClipboard);
    final showFileCopy = isDefaultConn &&
        keyboard &&
        perms['file'] != false &&
        (isSupportIfPeer_1_2_3 || isSupportIfPeer_1_2_4);
    final showDisableClipboard =
        isDefaultConn && keyboard && perms['clipboard'] != false;
    final showLockAfterEnd =
        isDefaultConn && keyboard && !ffiModel.isPeerAndroid;
    final showBlockInput = isDefaultConn &&
        keyboard &&
        perms['block_input'] != false &&
        pi.platform == kPeerPlatformWindows;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Obx(() {
          final privacyState = PrivacyModeState.find(widget.id);
          if (!(isDefaultConn &&
              (pi.features.privacyMode || privacyState.isNotEmpty) &&
              (keyboard || privacyState.isNotEmpty))) {
            return const SizedBox.shrink();
          }
          final list =
              toolbarPrivacyMode(privacyState, context, widget.id, ffi);
          if (list.isEmpty) {
            return const SizedBox.shrink();
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _UUSectionTitle('隐私'),
              for (final e in list)
                _UUToggleRow(
                  title: (e.child is Text)
                      ? ((e.child as Text).data ?? translate('Privacy mode'))
                      : translate('Privacy mode'),
                  icon: Icons.visibility_off_outlined,
                  value: e.value,
                  onChanged: (v) => e.onChanged?.call(v),
                ),
              const _UUDivider(),
            ],
          );
        }),
        if (showDisableClipboard)
          _UUToggleRow(
            title: translate('Disable clipboard'),
            icon: Icons.content_paste_off_outlined,
            value: _disableClipboard || ffiModel.viewOnly,
            onChanged: enabled
                ? (v) {
                    bind.sessionToggleOption(
                        sessionId: sessionId, value: 'disable-clipboard');
                    setState(() => _disableClipboard = v);
                  }
                : null,
          ),
        if (showFileCopy)
          _UUToggleRow(
            title: translate('Enable file copy and paste'),
            icon: Icons.file_copy_outlined,
            value: _fileCopyPaste,
            onChanged: enabled
                ? (v) {
                    bind.sessionToggleOption(
                        sessionId: sessionId,
                        value: kOptionEnableFileCopyPaste);
                    setState(() => _fileCopyPaste = v);
                  }
                : null,
          ),
        if (showLockAfterEnd)
          _UUToggleRow(
            title: translate('Lock after session end'),
            icon: Icons.lock_outline,
            value: _lockAfterEnd,
            onChanged: enabled
                ? (v) {
                    bind.sessionToggleOption(
                        sessionId: sessionId, value: 'lock-after-session-end');
                    setState(() => _lockAfterEnd = v);
                  }
                : null,
          ),
        if (showBlockInput)
          Obx(() {
            final block = BlockInputState.find(widget.id);
            return _UUToggleRow(
              title: translate(
                  block.value ? 'Unblock user input' : 'Block user input'),
              icon: Icons.block,
              value: block.value,
              onChanged: enabled
                  ? (v) {
                      bind.sessionToggleOption(
                          sessionId: sessionId,
                          value: '${v ? '' : 'un'}block-input');
                      block.value = v;
                    }
                  : null,
            );
          }),
        if (!showDisableClipboard &&
            !showFileCopy &&
            !showLockAfterEnd &&
            !showBlockInput &&
            !isDefaultConn)
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 4, 10, 8),
            child: Text('当前会话无安全设置',
                style: TextStyle(fontSize: 12, color: _uuMuted)),
          ),
      ],
    );
  }
}

// ---------------- 外设子面板 ----------------

class _UUPeripheralPanel extends StatelessWidget {
  final String id;
  final FFI ffi;
  final VoidCallback onClose;

  const _UUPeripheralPanel({
    Key? key,
    required this.id,
    required this.ffi,
    required this.onClose,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final hideKb = bind.mainGetBuildinOption(
            key: kOptionHideToolbarKeyboardSettings) ==
        'Y';
    final showKb = ffi.connType == ConnType.defaultConn && !hideKb;
    final kb = UUKeyboardMenu(id: id, ffi: ffi);
    final children = <Widget>[];
    // cc-5：UU 外设子面板前置三项（对齐官方 2026-08-25 改版）。
    //   「发送系统快捷键到被控端」——复用原生 allow_swap_key 会话开关：
    //   Mac 控非 Mac 时它就是「把系统快捷键传过去」的语义；
    //   另两项跳 UU 设置窗的键盘 tab。不引入不存在的 option key。
    children.add(const _UUSectionTitle('键盘'));
    if (showKb &&
        ((isMacOS && ffi.ffiModel.pi.platform != kPeerPlatformMacOS) ||
            (!isMacOS && ffi.ffiModel.pi.platform == kPeerPlatformMacOS))) {
      final option = 'allow_swap_key';
      final value = bind.sessionGetToggleOptionSync(
          sessionId: ffi.sessionId, arg: option);
      children.add(CkbMenuButton(
        value: value,
        onChanged: ffi.ffiModel.viewOnly
            ? null
            : (v) {
                if (v != null) {
                  bind.sessionToggleOption(sessionId: ffi.sessionId, value: option);
                }
              },
        ffi: ffi,
        child: const Text('发送系统快捷键到被控端'),
      ));
    }
    children.add(_UURow(
      title: '配置快捷键',
      icon: Icons.keyboard,
      onTap: () {
        onClose();
        showUUSettingsDialog(context, initialTab: 2);
      },
    ));
    if (isMacOS && ffi.ffiModel.pi.platform == kPeerPlatformMacOS) {
      children.add(_UURow(
        title: '配置 macOS 按键映射',
        icon: Icons.keyboard_alt_outlined,
        onTap: () {
          onClose();
          showUUSettingsDialog(context, initialTab: 2);
        },
      ));
    }
    if (showKb) {
      children.add(const _UUSectionTitle('键盘与鼠标'));
      for (final w in kb.buildMenuItems()) {
        children.add(w is Divider ? const _UUDivider() : w);
      }
    }
    children.add(const _UUSectionTitle('光标'));
    children.add(futureBuilder(
      future: toolbarCursor(context, id, ffi),
      hasData: (data) {
        final list = data as List<TToggleMenu>;
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(10, 2, 10, 8),
            child: Text('无可选项', style: TextStyle(fontSize: 12, color: _uuMuted)),
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: list
              .map((e) => CkbMenuButton(
                  value: e.value,
                  onChanged: e.onChanged,
                  child: e.child,
                  ffi: ffi))
              .toList(),
        );
      },
    ));
    if (ffi.ffiModel.isPeerAndroid) {
      children.add(const _UUDivider());
      children.add(_UURow(
        title: translate('Mobile Actions'),
        icon: Icons.android,
        onTap: () {
          onClose();
          ffi.dialogManager.setMobileActionsOverlayVisible(
              !ffi.dialogManager.mobileActionsOverlayVisible.value);
        },
      ));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

// ---------------- 工具子面板 ----------------

void _openTextChat(FFI ffi) {
  ffi.chatModel
      .changeCurrentKey(MessageKey(ffi.id, ChatModel.clientModeID));
  ffi.chatModel.toggleChatOverlay();
}

class _UUToolsPanel extends StatelessWidget {
  final String id;
  final FFI ffi;
  final VoidCallback onClose;

  const _UUToolsPanel({
    Key? key,
    required this.id,
    required this.ffi,
    required this.onClose,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    children.add(_UURecordingRow(ffi: ffi, onClose: onClose));
    children.add(_UURow(
      title: translate('Text chat'),
      icon: Icons.chat_bubble_outline,
      onTap: () {
        onClose();
        _openTextChat(ffi);
      },
    ));
    if (ffi.ffiModel.isPeerAndroid) {
      children.add(_UURow(
        title: translate('Mobile Actions'),
        icon: Icons.android,
        onTap: () {
          onClose();
          ffi.dialogManager.setMobileActionsOverlayVisible(
              !ffi.dialogManager.mobileActionsOverlayVisible.value);
        },
      ));
    }
    children.add(const _UUDivider());
    final items = toolbarControls(context, id, ffi);
    for (final e in items) {
      if (e.divider) {
        children.add(const _UUDivider());
        continue;
      }
      final onPressed = e.onPressed;
      children.add(MenuButton(
        child: e.child,
        ffi: ffi,
        trailingIcon: e.trailingIcon,
        onPressed: onPressed == null
            ? null
            : () {
                onClose();
                onPressed!();
              },
      ));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _UURecordingRow extends StatelessWidget {
  final FFI ffi;
  final VoidCallback onClose;

  const _UURecordingRow({required this.ffi, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final hideRecordingButton =
        bind.mainGetLocalOption(key: kOptionHideRecordingButton) == 'Y' ||
            UUAccountFlags.hideRecord;
    return AnimatedBuilder(
      animation: ffi.recordingModel,
      builder: (context, _) {
        final visible = !hideRecordingButton &&
            (ffi.recordingModel.start ||
                ffi.ffiModel.permissions['recording'] != false);
        if (!visible) return const SizedBox.shrink();
        final start = ffi.recordingModel.start;
        return _UURow(
          title: translate(
              start ? 'Stop session recording' : 'Start session recording'),
          icon: start ? Icons.stop_circle_outlined : Icons.fiber_manual_record,
          danger: start,
          onTap: () {
            onClose();
            ffi.recordingModel.toggle();
          },
        );
      },
    );
  }
}
