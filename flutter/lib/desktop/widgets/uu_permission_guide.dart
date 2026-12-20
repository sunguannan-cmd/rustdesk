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
    // uistyle 2026-12-20: 按 UU 官方帮助中心原图（1270×865）对齐：
    //   perm-1 两栏（左系统设置示意图 + 右权限项）
    //   perm-2 顶部两枚蓝勾摘要胶囊
    //   perm-3 权限项 = 圆角图标 + 名称 + 一句因果说明 + 右侧状态
    //   perm-4 「去开启」暂缓保留（用户裁决）
    //   perm-5 底部「取消 / 允许被控」
    //   perm-6 宽度保持 440 不变
    const green = Color(0xFF34C759);
    final fg = UU.fg(context);
    final fg2 = UU.fg2(context);
    final accent = UU.accent;

    Widget summaryChip({required String label, required bool ok}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: ok ? green.withOpacity(0.10) : UU.fill(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 12, color: ok ? green : UU.fg3(context)),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(fontSize: 11, color: ok ? green : fg2)),
          ],
        ),
      );
    }

    // 权限项：圆角图标 + 名称 + 一句因果说明 + 右侧状态（perm-3）
    Widget row({
      required IconData icon,
      required String title,
      required String desc,
      required bool ok,
      VoidCallback? onTap,
      bool dimmed = false,
    }) {
      return Container(
        margin: const EdgeInsets.only(top: 7),
        padding: const EdgeInsets.fromLTRB(9, 8, 8, 8),
        decoration: BoxDecoration(
          color: UU.fill(context),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: (ok ? green : (dimmed ? UU.fg3(context) : accent))
                    .withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon,
                  size: 15,
                  color: ok ? green : (dimmed ? UU.fg3(context) : accent)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w500, color: fg)),
                  const SizedBox(height: 2),
                  Text(desc,
                      style: TextStyle(fontSize: 10.5, height: 1.35, color: fg2)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (ok)
              const Icon(Icons.check_circle, size: 14, color: green)
            else
              // perm-4 暂缓：保留「去开启」
              TextButton(
                onPressed: onTap,
                style: TextButton.styleFrom(
                  foregroundColor: dimmed ? fg2 : accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('去开启', style: TextStyle(fontSize: 11)),
              ),
          ],
        ),
      );
    }

    // 左侧蓝框示意图：静态演示系统设置里怎么勾选（UU 原图左栏）
    Widget sketch() {
      return Container(
        width: 132,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F6FF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent.withOpacity(0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('系统设置',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            _sketchLine('隐私与安全性', green, fg2),
            const SizedBox(height: 4),
            _sketchLine('辅助功能', green, fg2),
            const SizedBox(height: 4),
            _sketchLine('录屏与系统录音', green, fg2),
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
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        child: SingleChildScrollView(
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
              const SizedBox(height: 5),
              Text(
                isMacOS
                    ? '请前往系统设置 -「隐私与安全性」开启以下权限，以使用完整功能。'
                    : '让它作为系统服务常驻，开机自启、桌面会话不被系统休眠打断。装好后需要重启本应用。',
                style: TextStyle(fontSize: 12, color: fg2, height: 1.5),
              ),
              // perm-2 顶部摘要胶囊
              if (isMacOS) ...[
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    summaryChip(
                        label: '允许观看本设备屏幕', ok: !_st.missScreen),
                    summaryChip(label: '允许控制本设备', ok: !_st.missAccess),
                  ],
                ),
              ],
              // perm-1 两栏：左示意图 + 右两项权限
              const SizedBox(height: 10),
              if (isMacOS)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sketch(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          row(
                            icon: Icons.keyboard,
                            // sys-1 文案对齐官方「辅助功能」
                            title: '辅助功能',
                            desc: '授权后，远程时方可支持使用键鼠控制本设备。',
                            ok: !_st.missAccess,
                            onTap: _openAccessibility,
                          ),
                          row(
                            icon: Icons.monitor,
                            // sys-1 文案对齐官方「录屏与系统录音」
                            title: '录屏与系统录音',
                            desc: '授权后重启本应用，远程时方可支持观看本设备屏幕。',
                            ok: !_st.missScreen,
                            onTap: _openScreenRecording,
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else if (_st.missService)
                row(
                  icon: Icons.dns_outlined,
                  title: '系统服务 · 开机自启',
                  desc: '让它作为服务常驻，开机自动运行',
                  ok: false,
                  onTap: () => bind.mainIsInstalledDaemon(prompt: true),
                ),
              // sys-2 输入监控：官方帮助页列为第三项，始终展示
              if (isMacOS) ...[
                const SizedBox(height: 7),
                row(
                  icon: Icons.settings_remote,
                  title: '输入监控',
                  desc: 'Mac 控 Mac 时，把系统快捷键传到远端',
                  ok: !_st.missInput,
                  onTap: _openInputMonitoring,
                ),
              ],
              if (_st.missService && isMacOS) ...[
                const SizedBox(height: 7),
                row(
                  icon: Icons.dns_outlined,
                  title: '系统服务 · 开机自启',
                  desc: '让它作为服务常驻，不被系统休眠打断',
                  ok: false,
                  dimmed: true,
                  onTap: () => bind.mainIsInstalledDaemon(prompt: true),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                '若系统设置列表里没有本应用，点「去开启」跳到对应页面后，把本应用拖进列表再勾选；授权后需重启生效。',
                style:
                    TextStyle(fontSize: 11, color: UU.fg3(context), height: 1.45),
              ),
              if (widget.firstTime) ...[
                const SizedBox(height: 3),
                Text(
                  '以后想再处理，从右上角 ☰ 菜单 → 系统权限 打开。',
                  style: TextStyle(
                      fontSize: 11, color: UU.fg3(context), height: 1.45),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(foregroundColor: fg2),
                    child: const Text('取消', style: TextStyle(fontSize: 13)),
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
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('允许被控',
                        style: TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _sketchLine(String label, Color colour, Color fg2) {
  return Row(
    children: [
      Icon(Icons.check_box, size: 11, color: colour),
      const SizedBox(width: 4),
      Expanded(
        child: Text(label,
            style: TextStyle(fontSize: 9.5, color: fg2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}
