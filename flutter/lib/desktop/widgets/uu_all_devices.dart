import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';

/// 右栏「全部设备」页 —— 照 UU 的设备仪表盘列表：
///   顶部提示条（可关闭）→「电脑 N」分组 → 设备卡片 →「手机/平板 N」分组 → 设备卡片
/// 每张卡片：平台图标块 + 设备名 +（本机时）蓝色「本机」标签 + 右侧 ⓘ / ›。
class UUAllDevicesPage extends StatefulWidget {
  final ValueChanged<Peer> onOpen;

  const UUAllDevicesPage({Key? key, required this.onOpen}) : super(key: key);

  @override
  State<UUAllDevicesPage> createState() => _UUAllDevicesPageState();
}

class _UUAllDevicesPageState extends State<UUAllDevicesPage> {

  static bool _isMobile(String platform) {
    final p = platform.toLowerCase();
    return p.contains('android') || p.contains('ios') || p.contains('phone');
  }

  @override
  Widget build(BuildContext context) {
    final model = gFFI.recentPeersModel;
    // 设备来源：登录后以服务端地址簿为准 —— 同一账号换台机器登录看到的是同一份
    // 清单；没登录或地址簿还没拉回来时，退回本机「最近连接」。
    return Obx(() {
      final abPeers = gFFI.abModel.currentAbPeers.toList();
      final useAb = gFFI.userModel.isLogin && abPeers.isNotEmpty;
      return ChangeNotifierProvider<Peers>.value(
        value: model,
        child: Consumer<Peers>(builder: (context, peers, _) {
          final localId = uuLocalId();
          final all = useAb ? abPeers : peers.peers;
          final computers = all.where((p) => !_isMobile(p.platform)).toList();
          final mobiles = all.where((p) => _isMobile(p.platform)).toList();

          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: UUContentPadding(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  if (computers.isNotEmpty) ...[
                    _groupHeader(context, '电脑', computers.length),
                    ...computers.map((p) => _card(context, p, localId)),
                    const SizedBox(height: 14),
                  ],
                  if (mobiles.isNotEmpty) ...[
                    _groupHeader(context, '手机/平板', mobiles.length),
                    ...mobiles.map((p) => _card(context, p, localId)),
                    const SizedBox(height: 14),
                  ],
                  if (all.isEmpty) _empty(context),
                ],
              ),
            ),
          );
        }),
      );
    });
  }

  /// 分组标题：⌄ + 组名 + 数量。实测 UU 是「电脑 2」，字重 600。
  Widget _groupHeader(BuildContext context, String name, int count) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10, top: 4),
      child: Row(
        children: [
          Icon(Icons.keyboard_arrow_down, size: 18, color: UU.fg2(context)),
          const SizedBox(width: 4),
          Text(name,
              style: UU.sectionTitle.copyWith(color: UU.fg(context))),
          const SizedBox(width: 6),
          Text('$count',
              style: UU.sectionTitle.copyWith(color: UU.fg3(context))),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, Peer peer, String localId) {
    final name = peer.alias.isNotEmpty
        ? peer.alias
        : (peer.hostname.isNotEmpty ? peer.hostname : peer.id);
    final isLocal = localId.isNotEmpty && trimID(peer.id) == localId;
    // 2026-12-20（all_zoom）：UU 实测远端桌面卡高 56、间距 9；本机 mini 与
    // 手机卡只有 ⓘ，只有「远端桌面」卡才带 ›（RustDesk 无子设备层级，
    // 这里用「非本机 且 非手机」近似 UU 的远端桌面卡）。
    final isMobile = _isMobile(peer.platform);
    final showChevron = !isLocal && !isMobile;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: UUCard(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        onTap: () => widget.onOpen(peer),
        // all-2 / all_zoom-1：底 #FAFAFA + 1px #EBEBEB 边。
        fillColor: const Color(0xFFFAFAFA),
        borderColor: const Color(0xFFEBEBEB),
        child: Row(
          children: [
            UUDeviceBadge(platform: peer.platform, online: peer.online),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // all-2：卡名 #191919（原来是 #646464 偏浅）。
                        style: UU.cardName.copyWith(
                            color: const Color(0xFF191919))),
                  ),
                  if (isLocal) ...[
                    const SizedBox(width: 6),
                    const UUTag('本机'),
                  ],
                ],
              ),
            ),
            // all-3：信息入口 ⓘ 恒定；› 仅远端桌面卡显示。
            InkResponse(
              onTap: () => widget.onOpen(peer),
              radius: 15,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(Icons.info_outline,
                    size: 16, color: UU.fg3(context)),
              ),
            ),
            if (showChevron) ...[
              const SizedBox(width: 2),
              Icon(Icons.chevron_right, size: 18, color: UU.fg3(context)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final loggedIn = gFFI.userModel.isLogin;
    // 2026-12-20（empty-1/2）：照 UU 未登录空态 —— 垂直居中、蓝色设备插画 +
    // 一行说明 +「立即登录」80×28 蓝钮。原先是顶对齐灰图标、无按钮。
    return SizedBox(
      height: 360,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            UUEmptyIllustration(color: UU.accent),
            const SizedBox(height: 22),
            Text(
              loggedIn ? '还没有设备' : '登录后，你的设备会自动出现在这里',
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF191919)),
            ),
            const SizedBox(height: 16),
            if (!loggedIn)
              SizedBox(
                width: 80,
                height: 28,
                child: Material(
                  color: const Color(0xFF447BF1),
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    onTap: () => loginDialog(),
                    borderRadius: BorderRadius.circular(6),
                    child: const Center(
                      child: Text('立即登录',
                          style: TextStyle(fontSize: 13, color: Colors.white)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 空态插画：一只打开的箱子 + 上浮设备，照 UU 空态的蓝色调。
/// 用自绘而不是图片资源，避免引入二进制资源。
class UUEmptyIllustration extends StatelessWidget {
  final Color color;
  const UUEmptyIllustration({required this.color});

  @override
  Widget build(BuildContext context) {
    // 2026-12-22：右下角叠一枚 44px、30% 透明度的流形标当水印，不改文案与布局。
    return SizedBox(
      width: 112,
      height: 86,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            bottom: 0,
            child: CustomPaint(
                size: const Size(104, 78), painter: _EmptyBoxPainter(color)),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Opacity(
              opacity: 0.30,
              child: Image.asset('assets/uu_flowhub_mark.png',
                  width: 44, height: 44, fit: BoxFit.contain),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyBoxPainter extends CustomPainter {
  final Color color;
  _EmptyBoxPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width, h = size.height;
    // 盖子（斜开的矩形）
    canvas.save();
    canvas.translate(w * 0.5, h * 0.30);
    canvas.rotate(-0.18);
    canvas.drawRect(Rect.fromLTWH(-w * 0.28, -h * 0.13, w * 0.56, h * 0.22), p);
    canvas.restore();
    // 箱体
    final box = Path()
      ..moveTo(w * 0.16, h * 0.46)
      ..lineTo(w * 0.84, h * 0.46)
      ..lineTo(w * 0.76, h * 0.88)
      ..lineTo(w * 0.24, h * 0.88)
      ..close();
    canvas.drawPath(box, p);
    canvas.drawLine(Offset(w * 0.5, h * 0.46), Offset(w * 0.5, h * 0.88), p);
    // 上浮的小设备（显示器）
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.40, h * 0.04, w * 0.20, h * 0.16),
            const Radius.circular(3)),
        p..color = color.withOpacity(0.75));
    canvas.drawLine(Offset(w * 0.5, h * 0.20), Offset(w * 0.5, h * 0.28), p);
  }

  @override
  bool shouldRepaint(covariant _EmptyBoxPainter old) => old.color != color;
}
