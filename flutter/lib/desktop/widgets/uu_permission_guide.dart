import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher.dart';

import 'uu_kit.dart';

/// uistyle: 系统权限引导 —— 首次启动弹一次，之后不再打扰。
///
/// 之前是左栏常驻一行橙黄色「权限待开启 N 项」，问题有三：
///   1. 颜色太跳，和 UU 的安静基调不搭，用户第一眼就被这一行抓住；
///   2. 授权完不会自己消失，看起来像「一直没做完」；
///   3. 占掉左栏一行，把「我的设备」整体往下推。
/// 现在改成 UU 的做法：装完第一次打开弹一次引导，看过了就不再出现；
/// 想再处理，从右上角 ☰ 菜单的「系统权限」重新打开。

/// 首次引导是否已弹过的持久化标记。写进 RustDesk 自己的配置里，
/// 重装应用、换服务器都不会重置（换服务器只动 rendezvous/api/key）。
const kUUGuideShownKey = 'uu-perm-guide-shown';

/// 一项权限的缺失状态。
class UUPermStatus {
  final bool missScreen;
  final bool missAccess;
  final bool missInput;
  final bool missService;

  const UUPermStatus({
    this.missScreen = false,
    this.missAccess = false,
    this.missInput = false,
    this.missService = false,
  });

  int get missingCount =>
      (missScreen ? 1 : 0) +
      (missAccess ? 1 : 0) +
      (missInput ? 1 : 0) +
      (missService ? 1 : 0);

  bool get isEmpty => missingCount == 0;
}

/// 读一次当前权限状态。出异常时按「全都有」处理，
/// 免得检查失败反而弹窗骚扰用户。
UUPermStatus uuReadPermStatus() {
  var missScreen = false;
  var missAccess = false;
  var missInput = false;
  var missService = false;
  try {
    final outgoingOnly = bind.isOutgoingOnly();
    if (isMacOS) {
      if (!outgoingOnly) {
        missScreen = !bind.mainIsCanScreenRecording(prompt: false);
        missAccess = !bind.mainIsProcessTrusted(prompt: false);
      }
      missInput = !bind.mainIsCanInputMonitoring(prompt: false);
    }
    if (!outgoingOnly &&
        bind.mainIsInstalled() &&
        !bind.mainIsInstalledDaemon(prompt: false)) {
      missService = true;
    }
  } catch (e) {
    debugPrint('perm check failed: $e');
    return const UUPermStatus();
  }
  return UUPermStatus(
    missScreen: missScreen,
    missAccess: missAccess,
    missInput: missInput,
    missService: missService,
  );
}

/// 首次启动调一次：没弹过、且确实缺权限，才弹。
/// 已经全开也记一笔，避免以后某天权限被系统重置又突然冒出来。
Future<void> uuMaybeShowPermissionGuideOnce(BuildContext context) async {
  if (bind.isOutgoingOnly()) return;
  final shown = bind.mainGetOptionSync(key: kUUGuideShownKey).trim();
  if (shown.isNotEmpty) return;
  // 先落标记再弹：用户中途强杀进程也不会变成「每次启动都弹」。
  await bind.mainSetOption(key: kUUGuideShownKey, value: '1');
  final st = uuReadPermStatus();
  if (st.isEmpty) return;
  if (!context.mounted) return;
  await uuShowPermissionGuide(context, firstTime: true);
}

/// 手动打开（☰ 菜单 → 系统权限）。不写标记、不判断是否弹过。
Future<void> uuShowPermissionGuide(BuildContext context,
    {bool firstTime = false}) async {
  await showDialog(
    context: context,
    barrierColor: Colors.black.withOpacity(0.28),
    builder: (_) => UUPermissionGuideDialog(firstTime: firstTime),
  );
}

class UUPermissionGuideDialog extends StatefulWidget {
  final bool firstTime;

  const UUPermissionGuideDialog({Key? key, this.firstTime = false})
      : super(key: key);

  @override
  State<UUPermissionGuideDialog> createState() =>
      _UUPermissionGuideDialogState();
}

class _UUPermissionGuideDialogState extends State<UUPermissionGuideDialog> {
  Timer? _timer;
  UUPermStatus _st = uuReadPermStatus();

  @override
  void initState() {
    super.initState();
    // 用户切到系统设置勾选时，这里的 ✓ 会自己亮起来，不用关窗重开。
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      final st = uuReadPermStatus();
      if (!mounted) return;
      if (st.missingCount != _st.missingCount ||
          st.missScreen != _st.missScreen ||
          st.missAccess != _st.missAccess ||
          st.missInput != _st.missInput ||
          st.missService != _st.missService) {
        setState(() => _st = st);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _openAccessibility() {
    bind.mainIsProcessTrusted(prompt: true);
    launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'));
  }

  void _openScreenRecording() {
    bind.mainIsCanScreenRecording(prompt: true);
    // macOS 每个进程只弹一次授权框，之后再点只能靠深链打开设置面板
    launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'));
  }

  void _openInputMonitoring() {
    bind.mainIsCanInputMonitoring(prompt: true);
    launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent'));
  }

  /// 授权后必须换进程才生效（尤其屏幕录制），这里替用户完成「退出并重开」。
  /// 用 sh 延迟 0.6s 再 open，避开主进程还没退出时的单实例锁。
  Future<void> _restartApp() async {
    try {
      final exe = Platform.resolvedExecutable;
      if (isMacOS && exe.contains('/Contents/MacOS/')) {
        final bundle = exe.split('/Contents/MacOS/').first;
        await Process.start(
          '/bin/sh',
          ['-c', 'sleep 0.6; open "\$0"', bundle],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(exe, const [], mode: ProcessStartMode.detached);
      }
    } catch (e) {
      debugPrint('restart failed: $e');
      // 重开失败就别退：直接 exit 会把用户晾在「应用关了又没起来」的境地
      return;
    }
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    // uistyle 2026-12-14: 字号/颜色全部改成 UU 首页那一套（见 uu_kit.dart 的 UU 常量），
    // 之前标题 18、正文 13.5 比首页大一号，橙黄 #D9902B 也和整体不搭。
    const green = Color(0xFF34C759);
    final fg = UU.fg(context);      // 首页正文色 14.5 号字用这个
    final fg2 = UU.fg2(context);    // 说明文字 12.5 号字用这个
    final accent = UU.accent;       // 待处理状态统一用主色蓝，不再用橙黄

    Widget row({
      required IconData icon,
      required String title,
      required String desc,
      required bool ok,
      required VoidCallback? onTap,
      bool dimmed = false,
    }) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        decoration: BoxDecoration(
          color: UU.fill(context),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 19,
                color: ok ? green : (dimmed ? UU.fg3(context) : accent)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: fg)),
                  const SizedBox(height: 2),
                  Text(desc,
                      style: TextStyle(
                          fontSize: 12.5, height: 1.4, color: fg2)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (ok)
              Row(children: [
                const Icon(Icons.check_circle, size: 14, color: green),
                const SizedBox(width: 4),
                Text('已授权',
                    style: TextStyle(fontSize: 12.5, color: green)),
              ])
            else
              TextButton(
                onPressed: onTap,
                style: TextButton.styleFrom(
                  foregroundColor: dimmed ? fg2 : accent,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('去开启', style: TextStyle(fontSize: 13)),
              ),
          ],
        ),
      );
    }

    // 用 material 的 AlertDialog，不用 Dialog：
    // common.dart 里 RustDesk 自己定义了一个 `class Dialog<T>`（对话框管理器），
    // 两个 import 都有 Dialog，编译器会报 ambiguous_import。
    return AlertDialog(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: EdgeInsets.zero,
      content: Container(
        width: 440,
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                      widget.firstTime
                          ? (isMacOS ? '开启系统权限' : '开启系统服务')
                          : (isMacOS ? '系统权限配置' : '系统服务配置'),
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: fg)),
                ),
                InkResponse(
                  onTap: () => Navigator.pop(context),
                  radius: 16,
                  child: Icon(Icons.close, size: 17, color: fg2),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isMacOS
                  ? '让远端看到并操作这台 Mac，需要下面两项权限。勾选后要重启本应用才会生效。'
                  : '让它作为系统服务常驻，开机自启、桌面会话不被系统休眠打断。装好后需要重启本应用。',
              style: TextStyle(fontSize: 12.5, color: fg2, height: 1.6),
            ),
            // macOS：辅助功能管操作、屏幕录制管画面，两项都是 macOS 独有的授权；
            // Windows/Linux 没有这两类权限，不能把它们当成「已授权」展示，
            // 否则会显示两颗绿勾，等于谎报状态。
            if (isMacOS) ...[
              row(
                icon: Icons.keyboard,
                title: '辅助功能',
                desc: '授权后远端键鼠才能操作这台 Mac',
                ok: !_st.missAccess,
                onTap: _openAccessibility,
              ),
              row(
                icon: Icons.monitor,
                title: '屏幕录制',
                desc: '授权后远端才能看到这台 Mac 的画面',
                ok: !_st.missScreen,
                onTap: _openScreenRecording,
              ),
              if (_st.missInput || _st.missService) ...[
                const SizedBox(height: 12),
                Text('另外还需要', style: TextStyle(fontSize: 12.5, color: fg2)),
                if (_st.missInput)
                  row(
                    icon: Icons.settings_remote,
                    title: '输入监控',
                    desc: 'Mac 控 Mac 时，把系统快捷键传到远端',
                    ok: false,
                    dimmed: true,
                    onTap: _openInputMonitoring,
                  ),
                if (_st.missService)
                  row(
                    icon: Icons.dns_outlined,
                    title: '系统服务 · 开机自启',
                    desc: '让它作为服务常驻，不被系统休眠打断',
                    ok: false,
                    dimmed: true,
                    onTap: () => bind.mainIsInstalledDaemon(prompt: true),
                  ),
              ],
            ] else if (_st.missService)
              row(
                icon: Icons.dns_outlined,
                title: '系统服务 · 开机自启',
                desc: '让它作为服务常驻，开机自动运行',
                ok: false,
                onTap: () => bind.mainIsInstalledDaemon(prompt: true),
              ),
            if (isMacOS) ...[
              const SizedBox(height: 10),
              Text(
                '若系统设置列表里没有本应用，点「去开启」跳到对应页面后，把 RustDesk 拖进列表再勾选。',
                style: TextStyle(fontSize: 12.5, color: UU.fg3(context), height: 1.5),
              ),
            ],
            if (widget.firstTime) ...[
              const SizedBox(height: 4),
              Text(
                '以后想再处理，从右上角 ☰ 菜单 → 系统权限 打开。',
                style: TextStyle(fontSize: 12.5, color: UU.fg3(context), height: 1.5),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(foregroundColor: fg2),
                  child: const Text('稍后', style: TextStyle(fontSize: 13.5)),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _restartApp();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child:
                      const Text('重启生效', style: TextStyle(fontSize: 13.5)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
