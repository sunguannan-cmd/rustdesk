import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';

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
  // 2026-12-22：用户「左上角除了苹果自带的，有块空白，整体上提」。
  // 主窗口顶部系统标题栏已承载红黄绿，这里只留 8pt 给拖动/双击最大化，
  // 左栏首行「我的设备」紧贴窗口顶部，不再有整块空白。
  static const double titleBarHeight = 8;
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
  static const Color leftPaneSelected = Color(0xFFDFDFDF);
  static const Color onlineGreen = Color(0xFF4DDE51);
  static const Color cardFill = Color(0xFFF1F3F5);
  static const Color cardBorder = Color(0xFFEBEBEB);
  static const Color tipFill = Color(0xFFEFF1F3);
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF646464);
  static const Color textMuted = Color(0xFF9A9A9A);
  static const Color accent = Color(0xFF3F8BFF);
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
  static const TextStyle navText = TextStyle(fontSize: 13.5);
  static const TextStyle deviceText = TextStyle(fontSize: 13.5);
  static const TextStyle pageTitle =
      TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600);
  static const TextStyle sectionTitle =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const TextStyle cardName = TextStyle(fontSize: 14.5);
  static const TextStyle caption = TextStyle(fontSize: 12.5, height: 1.5);
}

/// 二级弹窗标题：18px 彩色流形标 + 标题文字，克制不抢眼。
/// 用在设置 / 文件传输 / 端口映射 / 安全锁定等只有文字标题的窗口。
class UUMarkTitle extends StatelessWidget {
  final String text;
  final double fontSize;
  final Color color;
  const UUMarkTitle(
    this.text, {
    Key? key,
    this.fontSize = 14,
    this.color = const Color(0xFF1A1A1A),
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/uu_flowhub_mark.png',
            width: 18, height: 18, fit: BoxFit.contain),
        const SizedBox(width: 8),
        Text(text,
            style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                color: color)),
      ],
    );
  }
}

/// 左栏可折叠的分组标题：图标 + 组名 + 右上折叠箭头，整行可点。
class UUGroupHeader extends StatelessWidget {
  final IconData icon;

  /// 2026-12-20（U5）：组头图标改为可传自绘图形（我的设备=叠窗线框、远程协助=连接弧线）。
  /// 为空时退回 [icon]。
  final Widget? leading;
  final String label;
  final bool expanded;
  final VoidCallback onTap;
  final Widget? trailing;

  const UUGroupHeader({
    Key? key,
    required this.icon,
    this.leading,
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
                  // U3/U6 实测：组头图标 x11..28.5（17.5），文字 x36.5；
                  // 折叠箭头近黑 #1A1A1A，距右边 17.5。
                  padding: EdgeInsets.only(
                      left: 11, right: trailing == null ? 17.5 : 40),
                  child: Row(
                    children: [
                      leading ??
                          Icon(icon, size: 17.5, color: UU.fg2(context)),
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
                            size: 16, color: UU.fg(context)),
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

  /// 2026-12-20（U5）：导航行图标可传自绘组件（四圆点 / 蓝底白图）。
  final Widget? leading;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;

  const UUNavRow({
    Key? key,
    required this.icon,
    this.leading,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.iconColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // 2026-12-20 实测（U3/U10）：选中块 x3.5..226.5、高 33.5、底 #DFDFDF，行步进仍 36；
    // 图标列中心 x48，文字 x67。
    return Padding(
      padding: const EdgeInsets.only(left: 3.5, right: 7.5),
      child: SizedBox(
        height: UU.rowHeight,
        child: Center(
          child: SizedBox(
            width: double.infinity,
            height: 33.5,
            child: Material(
              color: selected ? UU.paneSelected(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(UU.rowRadius),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(UU.rowRadius),
                hoverColor: selected
                    ? Colors.transparent
                    : UU.fg(context).withOpacity(0.04),
                child: Row(
                  children: [
                    // 外层左缩进 3.5 + 34.5 = 38 → 20 宽图标盒中心 x48。
                    const SizedBox(width: 34.5),
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Center(
                        child: leading ??
                            Icon(icon, size: 17.5,
                                color: iconColor ?? UU.accent),
                      ),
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
  /// 2026-12-20：全部设备列表卡实测底 #FAFAFA（比通用 #F1F3F5 更浅），
  /// 允许调用方覆盖，避免把其它 UUCard 一并改掉。
  final Color? fillColor;
  final Color? borderColor;

  const UUCard({
    Key? key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.height,
    this.onTap,
    this.hoverable = true,
    this.fillColor,
    this.borderColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final body = Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: fillColor ?? UU.fill(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor ?? UU.border(context), width: 1),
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
      // 2026-12-20 实测：UU 左栏苹果标志占盒高约 68%（原来 0.56 偏小）。
      glyph = Icon(Icons.apple, size: size * 0.68, color: Colors.white);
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
        // 2026-12-20（U5）：UU 蓝实测 #3F8BFF（原来是偏紫的渐变）。
        color: online ? UU.accent : UU.fg3(context).withOpacity(0.25),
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


/// 2026-12-20（U5）：UU 左栏「全部设备」= 2×2 实心四圆点（不是四方格）。
class UUFourDotsIcon extends StatelessWidget {
  final double size;
  final Color color;
  const UUFourDotsIcon(
      {Key? key, this.size = 17.5, this.color = UU.accent})
      : super(key: key);

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _FourDotsPainter(color));
}

class _FourDotsPainter extends CustomPainter {
  final Color color;
  _FourDotsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final r = size.width * 0.205;
    final d = [size.width * 0.27, size.width * 0.73];
    for (final x in d) {
      for (final y in d) {
        canvas.drawCircle(Offset(x, y), r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FourDotsPainter old) => old.color != color;
}

/// 2026-12-20（U5）：UU 的「开始协助 / 收藏设备」= 蓝色实心圆角块 + 白色小图标。
class UUBlueGlyph extends StatelessWidget {
  final IconData icon;
  final double size;
  final double iconSize;
  const UUBlueGlyph(
      {Key? key,
      required this.icon,
      this.size = 20,
      this.iconSize = 12.5})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: UU.accent,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(icon, size: iconSize, color: Colors.white),
    );
  }
}

/// 2026-12-20（U5）：组头图标 —— 我的设备 = 叠窗线框，远程协助 = 连接弧线。
enum UUGroupGlyphKind { devices, assist }

class UUGroupGlyph extends StatelessWidget {
  final UUGroupGlyphKind kind;
  final double size;
  final Color color;
  const UUGroupGlyph(
      {Key? key,
      required this.kind,
      required this.color,
      this.size = 17.5})
      : super(key: key);

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GroupGlyphPainter(kind, color));
}

class _GroupGlyphPainter extends CustomPainter {
  final UUGroupGlyphKind kind;
  final Color color;
  _GroupGlyphPainter(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (kind == UUGroupGlyphKind.devices) {
      // 叠窗：后面的窗在右上，前面的窗在左下，两个线框重叠。
      final back = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.30, s * 0.06, s * 0.64, s * 0.52),
          Radius.circular(s * 0.11));
      final front = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.06, s * 0.38, s * 0.64, s * 0.54),
          Radius.circular(s * 0.11));
      canvas.drawRRect(back, p);
      canvas.drawRRect(front, p);
    } else {
      // 连接弧线：两端小圆点 + 中间 S 弧。
      final dot = Paint()..color = color;
      canvas.drawCircle(Offset(s * 0.20, s * 0.80), s * 0.115, dot);
      canvas.drawCircle(Offset(s * 0.80, s * 0.20), s * 0.115, dot);
      final path = Path()
        ..moveTo(s * 0.28, s * 0.68)
        ..cubicTo(s * 0.50, s * 0.64, s * 0.46, s * 0.38, s * 0.72, s * 0.32);
      canvas.drawPath(path, p..strokeWidth = 1.8);
    }
  }

  @override
  bool shouldRepaint(covariant _GroupGlyphPainter old) =>
      old.color != color || old.kind != kind;
}

/// 2026-12-20（U25）：同一台设备在左栏和详情标题里用同一个名字。
/// alias > hostname > id；如果当前对象 alias 为空但地址簿里有别名，以地址簿为准
/// （左栏来自地址簿、详情可能来自最近设备缓存，两处对象的 alias 不一定同步）。
String uuPeerDisplayName(Peer peer) {
  if (peer.alias.isNotEmpty) return peer.alias;
  try {
    for (final q in gFFI.abModel.currentAbPeers) {
      if (q.id == peer.id && q.alias.isNotEmpty) return q.alias;
    }
  } catch (_) {}
  if (peer.hostname.isNotEmpty) return peer.hostname;
  return peer.id;
}


/// 本机 ID（去掉展示用的空格）。`serverId.text` 是格式化过的（数字每 3 位加空格），
/// 与地址簿里 `peer.id` 的原始串直接比较会永远不相等，必须先 trimID。
String uuLocalId() {
  try {
    return trimID(gFFI.serverModel.serverId.text);
  } catch (_) {
    return '';
  }
}

/// 该设备是不是本机（本机不应出现在「我的设备」左栏，也不允许对自己发起远控）。
bool uuIsLocalPeer(Peer peer) {
  final local = uuLocalId();
  return local.isNotEmpty && trimID(peer.id) == local;
}
