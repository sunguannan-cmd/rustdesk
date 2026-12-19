import 'package:flutter/material.dart';

/// UU 复刻规格 —— 所有数值量自 UU 远程 macOS 客户端实测截图（2x 图换算成逻辑 pt）。
/// 这里集中放常量与最小可用组件，避免每个页面各写一套尺寸后互相漂移。
///
/// 实测基准（窗口 918×680 时）：
///   左栏 12..259（宽 247）、右栏 260..940（宽 680）、右栏内容 300..899（左右各留 40）
///   标题区中心线 y=38、左栏首行中心 y=82、行高 36、分组间 36
///   设备卡片高 53.5、卡间距 10.5、卡内图标 32、提示条高 81.5
// uistyle-uubase-0923: 规格基准取自 2026-12-14 实测截图（918×680 窗口）。
class UU {
  const UU._();

  // ---- 骨架 ----
  static const double titleBarHeight = 52;
  static const double leftPaneWidth = 247;
  static const double rowHeight = 36;
  static const double rowRadius = 6;
  static const double panePaddingH = 6;

  /// 右栏正文左右留白：实测卡片左边界 300 减主区左 260
  static const double contentPaddingLeft = 40;
  static const double contentPaddingRight = 41;

  static const double contentMaxWidth = 640;

  // ---- 颜色（浅色） ----
  static const Color leftPane = Color(0xFFF7F7F7);
  static const Color leftPaneSelected = Color(0xFFECECEE);
  static const Color cardFill = Color(0xFFF1F3F5);
  static const Color cardBorder = Color(0xFFEBEBEB);
  static const Color tipFill = Color(0xFFEFF1F3);
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF646464);
  static const Color textMuted = Color(0xFF9A9A9A);
  static const Color accent = Color(0xFF3D7DF6);
  static const Color tagText = Color(0xFF4077F0);

  // ---- 颜色（深色）：UU 无深色版。本项目按用户拍板恒为明亮主题，
  //      下面这些仅保留定义兼容旧引用，isDark() 恒 false，不会被取到。 ----
  static const Color leftPaneDark = Color(0xFF1B1B1D);
  static const Color leftPaneSelectedDark = Color(0xFF2C2C2F);
  static const Color cardFillDark = Color(0xFF232326);
  static const Color cardBorderDark = Color(0xFF303034);
  static const Color tipFillDark = Color(0xFF26262A);
  static const Color textPrimaryDark = Color(0xFFEDEDED);
  static const Color textSecondaryDark = Color(0xFFA8A8AD);
  static const Color textMutedDark = Color(0xFF7A7A80);

  /// 本项目恒为明亮主题（UU 无深色版，用户 2026-12-14 拍板）。
  /// 旧版这里读 Theme.of(context).brightness，导致首页在深色系统下跟着变，
  /// 而会话顶栏/控制中心是硬编码浅色 —— 两处不一致。现在恒 false，
  /// 所有 UU.fg/paneBg/fill 等一律走浅色，界面永远明亮。
  static bool isDark(BuildContext context) => false;

  static Color paneBg(BuildContext c) => isDark(c) ? leftPaneDark : leftPane;
  static Color paneSelected(BuildContext c) =>
      isDark(c) ? leftPaneSelectedDark : leftPaneSelected;
  static Color fill(BuildContext c) => isDark(c) ? cardFillDark : cardFill;
  static Color border(BuildContext c) =>
      isDark(c) ? cardBorderDark : cardBorder;
  static Color tipBg(BuildContext c) => isDark(c) ? tipFillDark : tipFill;
  static Color fg(BuildContext c) => isDark(c) ? textPrimaryDark : textPrimary;
  static Color fg2(BuildContext c) =>
      isDark(c) ? textSecondaryDark : textSecondary;
  static Color fg3(BuildContext c) => isDark(c) ? textMutedDark : textMuted;

  static const TextStyle groupTitle = TextStyle(
      fontSize: 13.5, fontWeight: FontWeight.w500, letterSpacing: 0.1);
  static const TextStyle navText = TextStyle(fontSize: 14.5);
  static const TextStyle deviceText = TextStyle(fontSize: 14.5);
  static const TextStyle pageTitle =
      TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600);
  static const TextStyle sectionTitle =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const TextStyle cardName = TextStyle(fontSize: 14.5);
  static const TextStyle caption = TextStyle(fontSize: 12.5, height: 1.5);
}

/// 左栏可折叠的分组标题：图标 + 组名 + 右上折叠箭头，整行可点。
class UUGroupHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool expanded;
  final VoidCallback onTap;
  final Widget? trailing;

  const UUGroupHeader({
    Key? key,
    required this.icon,
    required this.label,
    required this.expanded,
    required this.onTap,
    this.trailing,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: UU.rowHeight,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(UU.rowRadius),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(UU.rowRadius),
                hoverColor: UU.fg(context).withOpacity(0.03),
                child: Padding(
                  padding: EdgeInsets.only(
                      left: 16, right: trailing == null ? 12 : 40),
                  child: Row(
                    children: [
                      Icon(icon, size: 16, color: UU.fg2(context)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: UU.groupTitle.copyWith(color: UU.fg(context))),
                      ),
                      AnimatedRotation(
                        turns: expanded ? 0 : -0.25,
                        duration: const Duration(milliseconds: 160),
                        child: Icon(Icons.keyboard_arrow_up,
                            size: 16, color: UU.fg3(context)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (trailing != null)
            Positioned(right: 4, top: 0, bottom: 0, child: Center(child: trailing!)),
        ],
      ),
    );
  }
}

/// 左栏导航行（全部设备 / 开始协助 / 收藏设备）。
/// 选中态是浅灰圆角块 —— 实测 UU 没有左侧蓝竖条，靠底色区分。
class UUNavRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;

  const UUNavRow({
    Key? key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.iconColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: UU.panePaddingH),
      child: Material(
        color: selected ? UU.paneSelected(context) : Colors.transparent,
        borderRadius: BorderRadius.circular(UU.rowRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(UU.rowRadius),
          hoverColor: selected
              ? Colors.transparent
              : UU.fg(context).withOpacity(0.04),
          child: SizedBox(
            height: UU.rowHeight,
            child: Row(
              children: [
                const SizedBox(width: 16),
                SizedBox(
                  width: 20,
                  child: Icon(icon,
                      size: 17, color: iconColor ?? UU.accent),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: UU.navText.copyWith(color: UU.fg(context))),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 右栏顶部的页面标题。UU 把标题放在标题栏同一行的左侧。
class UUPageTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const UUPageTitle(this.text, {Key? key, this.trailing}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Text(text, style: UU.pageTitle.copyWith(color: UU.fg(context))),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 白色（浅灰）圆角卡片 —— 设备行、设置分组都用它。
class UUCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? height;
  final VoidCallback? onTap;
  final bool hoverable;

  const UUCard({
    Key? key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.height,
    this.onTap,
    this.hoverable = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final body = Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: UU.fill(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UU.border(context), width: 1),
      ),
      child: child,
    );
    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: hoverable ? UU.fg(context).withOpacity(0.03) : null,
        child: body,
      ),
    );
  }
}

/// 设备图标块：实心蓝色圆角方块 + 白色平台符号。
/// 实测 UU 的设备图标是 32×32 圆角 8 的彩色块，离线整体转灰。
class UUDeviceBadge extends StatelessWidget {
  final String platform;
  final double size;
  final bool online;

  const UUDeviceBadge({
    Key? key,
    required this.platform,
    this.size = 32,
    this.online = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final p = platform.toLowerCase();
    Widget glyph;
    if (p.contains('win')) {
      glyph = CustomPaint(
        size: Size(size * 0.44, size * 0.44),
        painter: _WinGridPainter(Colors.white),
      );
    } else if (p.contains('mac') || p.contains('osx') || p.contains('darwin')) {
      glyph = Icon(Icons.apple, size: size * 0.56, color: Colors.white);
    } else if (p.contains('android')) {
      glyph = Icon(Icons.android, size: size * 0.5, color: Colors.white);
    } else if (p.contains('ios') || p.contains('phone')) {
      glyph = Icon(Icons.phone_iphone, size: size * 0.5, color: Colors.white);
    } else if (p.contains('linux')) {
      glyph = Icon(Icons.computer, size: size * 0.5, color: Colors.white);
    } else {
      glyph = Icon(Icons.desktop_windows, size: size * 0.5, color: Colors.white);
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: online
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4A8BFB), Color(0xFF2A64E8)],
              )
            : null,
        color: online ? null : UU.fg3(context).withOpacity(0.25),
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: glyph,
    );
  }
}

class _WinGridPainter extends CustomPainter {
  final Color color;
  _WinGridPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final gap = size.width * 0.12;
    final cell = (size.width - gap) / 2;
    for (var r = 0; r < 2; r++) {
      for (var c = 0; c < 2; c++) {
        canvas.drawRect(
          Rect.fromLTWH(c * (cell + gap), r * (cell + gap), cell, cell),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WinGridPainter old) => old.color != color;
}

/// 蓝色小标签，如设备名后的「本机」。
class UUTag extends StatelessWidget {
  final String text;
  const UUTag(this.text, {Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: UU.tagText.withOpacity(0.10),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(text,
          style: const TextStyle(fontSize: 11, color: UU.tagText, height: 1.4)),
    );
  }
}

/// 右栏宽内容（标题、提示条、卡片）的左右留白与最大宽度约束。
class UUContentPadding extends StatelessWidget {
  final Widget child;
  const UUContentPadding({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
          left: UU.contentPaddingLeft, right: UU.contentPaddingRight),
      child: child,
    );
  }
}

/// uistyle: 「连上之后要做什么」的暂存位。
///
/// 详情页这四个按钮里，文件传输/端口映射在 `connect()` 里就有对应开关，
/// 而「观看模式」（仅观看）和「重启」在 RustDesk 里都不是连接参数，只能等
/// 会话建立后调 `sessionToggleOption` / `sessionRestartRemoteDevice`。
/// 所以这里先按设备 ID 记一笔，RemotePage 连上后取走并执行，用完即清。
class UUConnectIntent {
  UUConnectIntent._();

  static final _viewOnly = <String>{};
  static final _restart = <String>{};

  static void requestViewOnly(String peerId) => _viewOnly.add(peerId);
  static void requestRestart(String peerId) => _restart.add(peerId);

  static bool takeViewOnly(String peerId) => _viewOnly.remove(peerId);
  static bool takeRestart(String peerId) => _restart.remove(peerId);

  static void clear(String peerId) {
    _viewOnly.remove(peerId);
    _restart.remove(peerId);
  }
}
