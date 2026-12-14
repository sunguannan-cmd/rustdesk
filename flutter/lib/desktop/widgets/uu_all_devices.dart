import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';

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
  bool _tipClosed = false;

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
          final localId = gFFI.serverModel.serverId.text.trim();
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
                  if (!_tipClosed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 26),
                      child: _tipBar(context),
                    ),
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

  /// 顶部提示条：浅灰底 + 蓝色 ⓘ + 粗体标题 + 两行说明 + 右上 ✕。
  Widget _tipBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 15),
      decoration: BoxDecoration(
        color: UU.tipBg(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 17, color: UU.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('添加你的其他设备',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: UU.fg(context))),
                const SizedBox(height: 7),
                Text.rich(
                  TextSpan(
                    style: UU.caption.copyWith(color: UU.fg2(context)),
                    children: [
                      const TextSpan(text: '用 Windows 或 macOS 设备安装本客户端后，在首页输入设备 ID 登录，即可进行'),
                      TextSpan(
                        text: '远程办公',
                        style: TextStyle(color: UU.accent),
                      ),
                      const TextSpan(text: '、'),
                      TextSpan(
                        text: '远程游戏',
                        style: TextStyle(color: UU.accent),
                      ),
                      const TextSpan(text: '以及文件传输。'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          InkResponse(
            onTap: () => setState(() => _tipClosed = true),
            radius: 12,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close, size: 15, color: UU.fg3(context)),
            ),
          ),
        ],
      ),
    );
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
    final isLocal = localId.isNotEmpty && peer.id == localId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: UUCard(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        onTap: () => widget.onOpen(peer),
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
                        style: UU.cardName.copyWith(color: UU.fg2(context))),
                  ),
                  if (isLocal) ...[
                    const SizedBox(width: 6),
                    const UUTag('本机'),
                  ],
                ],
              ),
            ),
            // 右侧：信息入口。UU 在有多台设备时还会补一个「›」，
            // RustDesk 没有子设备层级，只用 ⓘ 进入详情。
            InkResponse(
              onTap: () => widget.onOpen(peer),
              radius: 15,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(Icons.info_outline,
                    size: 16, color: UU.fg3(context)),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right, size: 18, color: UU.fg3(context)),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final loggedIn = gFFI.userModel.isLogin;
    return Container(
      margin: const EdgeInsets.only(top: 40),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(Icons.devices_other, size: 44, color: UU.fg3(context)),
          const SizedBox(height: 12),
          Text('还没有设备',
              style: TextStyle(fontSize: 14, color: UU.fg2(context))),
          const SizedBox(height: 4),
          Text(
              loggedIn
                  ? '在这台机器上登录后，它会自动登记到账号里，其他机器登录同一账号即可看到'
                  : '登录账号后，你这台机器会自动出现在设备列表里',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: UU.fg3(context))),
        ],
      ),
    );
  }
}
