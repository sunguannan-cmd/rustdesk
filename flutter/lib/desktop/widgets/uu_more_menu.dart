import 'package:flutter/material.dart';

import 'package:flutter_hbb/models/platform_model.dart';

import 'uu_client_lock.dart';
import 'uu_permission_guide.dart';
import 'uu_virtual_session.dart';
import 'uu_settings_dialog.dart';

/// 2026-12-21：右上 ☰ 菜单改为锚定浮层（右对齐胶囊、top: 48），与头像浮层一致。原先用 PopupMenuButton + offset(-120, 46)，菜单被整体左移、偏离按钮。
Future<void> _showAbout(BuildContext context) async {
  var version = '';
  try {
    version = await bind.mainGetVersion();
  } catch (_) {}
  if (!context.mounted) return;
  showAboutDialog(
    context: context,
    applicationName: bind.mainGetAppNameSync(),
    applicationVersion: version,
  );
}

void showUUMoreMenu(BuildContext context) {
  void handle(String v) {
    switch (v) {
      case 'secure':
        // 2026-12-21: per UU, 安全锁定 = client lock (not permissions).
        // Permission guide is only auto-shown once on first launch.
        uuShowClientLockDialog(context);
        break;
      case 'settings':
        // 2026-12-21：UU 4-tab 设置窗，原生设置内容已全部并进来。
        showUUSettingsDialog(context);
        break;
      case 'perm':
        // 2026-12-21：按基准 12-14 拍板，权限引导手动入口 = ☰ 菜单 → 系统权限。
        // 「安全锁定」已按 UU 官方改成客户端锁，权限不再挂在它下面。
        uuShowPermissionGuide(context);
        break;
      case 'about':
        _showAbout(context);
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
    ['perm', '系统权限'],
    ['about', '关于'],
    ['preview', '虚拟连接预览'],
  ];
  static const _icons = <String, IconData>{
    'secure': Icons.lock_outlined,
    'settings': Icons.settings_outlined,
    'perm': Icons.verified_user_outlined,
    'about': Icons.info_outline,
    'preview': Icons.play_circle_outline,
  };

  @override
  Widget build(BuildContext context) {
    // 2026-12-20（menu-1/2）：UU 4.48.4 的 ☰ 浮层、圆角≈12、底 #F9F8F7 + 投影，
    // 菜单项按用户要求精简：安全锁定/设置/关于 + 分隔线 + 虚拟连接预览。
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
    const mainKeys = ['secure', 'settings', 'perm', 'about'];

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
              for (final it in _items.where((e) => e[0] == 'preview'))
                row(it[0], it[1]),
            ],
          ),
        ),
      ),
    );
  }
}
