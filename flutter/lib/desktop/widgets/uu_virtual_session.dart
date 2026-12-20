import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart';
import 'package:flutter_hbb/desktop/widgets/uu_remote_toolbar.dart';
import 'package:flutter_hbb/models/model.dart';

/// 2026-12-21: virtual connection (UI preview).
/// No real connection is made. A non-started FFI session model plus a fake
/// desktop background renders the real UURemoteTopBar and all of its menus
/// (control center, display, quality, window, sound, security, peripheral,
/// tools, more) so session menus can be inspected without a remote peer.
/// Rust returns None/false for unknown sessionId reads and ignores writes,
/// so toggling items in the preview is safe.
void showUUVirtualSession(BuildContext context) {
  Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (_, __, ___) => const UUVirtualSessionPage(),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ),
  );
}

class UUVirtualSessionPage extends StatefulWidget {
  const UUVirtualSessionPage({Key? key}) : super(key: key);

  @override
  State<UUVirtualSessionPage> createState() => _UUVirtualSessionPageState();
}

class _UUVirtualSessionPageState extends State<UUVirtualSessionPage> {
  late final FFI _ffi = _demoFfi();
  final ToolbarState _toolbarState = ToolbarState();

  static FFI _demoFfi() {
    final f = FFI(null);
    f.id = '000000000';
    try {
      final pi = f.ffiModel.pi;
      pi.platform = kPeerPlatformMacOS;
      pi.hostname = 'DEMO-MAC';
      pi.displays.clear();
      final d1 = Display()..name = 'Built-in Display';
      final d2 = Display()..name = 'External Display';
      pi.displays.addAll([d1, d2]);
      pi.displaysCount.value = 2;
      pi.isSet.value = true;
      // 2026-12-21: 初始化全部会话共享状态（隐私/屏蔽输入/当前屏幕等）。
      // 之前只初始化了 CurrentDisplayState，安全面板里 PrivacyModeState.find
      // 抛异常导致整块空白；显示面板也同样依赖 PrivacyModeState。
      initSharedStates(f.id);
      CurrentDisplayState.find(f.id).value = 0;
    } catch (_) {}
    return f;
  }

  @override
  void dispose() {
    try {
      removeSharedStates(_ffi.id);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E2430),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _FakeRemoteDesktop(),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: UURemoteTopBar(
              id: _ffi.id,
              ffi: _ffi,
              state: _toolbarState,
              setFullscreen: (_) {},
              minimize: () {},
              onClose: () {
                if (mounted) Navigator.of(context).maybePop();
              },
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '虚拟连接 · 界面预览（未连接真实设备）',
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  '点击顶部「显示屏」或「控制中心」查看会话内全部菜单',
                  style: TextStyle(fontSize: 12, color: Color(0xCCFFFFFF)),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0x66FFFFFF)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 10),
                  ),
                  child: const Text('退出预览'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FakeRemoteDesktop extends StatelessWidget {
  const _FakeRemoteDesktop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B3A55), Color(0xFF1B2230)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 120,
            top: 110,
            child: Container(
              width: 420,
              height: 280,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F6F8),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
