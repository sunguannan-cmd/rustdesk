import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:url_launcher/url_launcher.dart';

import 'uu_permission_guide.dart';
import 'uu_virtual_session.dart';
import 'uu_settings_dialog.dart';

/// 2026-12-21：右上 ☰ 菜单改为锚定浮层（右对齐胶囊、top: 48），与头像浮层一致。原先用 PopupMenuButton + offset(-120, 46)，菜单被整体左移、偏离按钮。
void showUUMoreMenu(BuildContext context) {
  void handle(String v) {
    switch (v) {
      case 'secure':
        uuShowPermissionGuide(context);
        break;
      case 'settings':
        // 2026-12-20（set_*）：UU 4-tab 设置窗；内部「完整设置」可进原生页。
        showUUSettingsDialog(context);
        break;
      case 'help':
        launchUrl(Uri.parse('https://uuyc.163.com/'));
        break;
      case 'service':
        launchUrl(Uri.parse('https://uuyc.163.com/'));
        break;
      case 'about':
        showAboutDialog(
          context: context,
          applicationName: 'RustDesk',
          applicationVersion: '1.5.5',
        );
        break;
      case 'update':
        // 检查更新归设置页的更新入口；此菜单只做跳转。
        if (DesktopSettingPage.tabKeys.isNotEmpty) {
          DesktopSettingPage.switch2page(DesktopSettingPage.tabKeys[0]);
        }
        break;
      case 'preview':
        // 2026-12-21：虚拟连接（未连接时预览会话内全部菜单）。
        showUUVirtualSession(context);
        break;
    }
  }

  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'menu',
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
        Positioned(
          right: 16,
          top: 48,
          child: _UUMoreMenu(
            onPick: (v) {
              Navigator.of(ctx).pop();
              handle(v);
            },
          ),
        ),
      ],
    ),
  );
}

class _UUMoreMenu extends StatelessWidget {
  final ValueChanged<String> onPick;
  const _UUMoreMenu({required this.onPick});

  static const _items = <List<String>>[
    ['secure', '安全锁定'],
    ['settings', '设置'],
    ['help', '帮助与反馈'],
    ['service', '在线客服'],
    ['about', '关于'],
    ['update', '检查更新'],
    ['preview', '虚拟连接预览'],
  ];
  static const _icons = <String, IconData>{
    'secure': Icons.lock_outlined,
    'settings': Icons.settings_outlined,
    'help': Icons.help_outline,
    'service': Icons.headset_mic_outlined,
    'about': Icons.info_outline,
    'update': Icons.system_update_outlined,
    'preview': Icons.play_circle_outline,
  };

  @override
  Widget build(BuildContext context) {
    // 2026-12-20（menu-1/2）：UU 4.48.4 的 ☰ 浮层、圆角≈12、底 #F9F8F7 + 投影，
    // 六项 + 分隔线，图标 16 黑线 + 文字 15/500。
    // 外层 Material 同时给文字提供 Material 祖先，避免 debug 黄色下划线。
    Widget row(String v, String label) => InkWell(
          onTap: () => onPick(v),
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(_icons[v], size: 16, color: const Color(0xFF1A1A1A)),
                  const SizedBox(width: 10),
                  Text(label,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1A1A1A))),
                ],
              ),
            ),
          ),
        );

    const sep = Padding(
      padding: EdgeInsets.symmetric(horizontal: 12),
      child: Divider(height: 1, color: Color(0xFFE6E4E1)),
    );
    const mainKeys = ['secure', 'settings', 'help', 'service', 'about'];

    return Material(
      color: const Color(0xFFF9F8F7),
      elevation: 8,
      shadowColor: const Color(0x33000000),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 172,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final it in _items.where((e) => mainKeys.contains(e[0])))
                row(it[0], it[1]),
              sep,
              for (final it in _items.where((e) => e[0] == 'update'))
                row(it[0], it[1]),
              sep,
              for (final it in _items.where((e) => e[0] == 'preview'))
                row(it[0], it[1]),
            ],
          ),
        ),
      ),
    );
  }
}
