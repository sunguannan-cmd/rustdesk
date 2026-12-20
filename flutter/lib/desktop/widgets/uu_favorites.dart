import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:provider/provider.dart';

import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';
import 'package:flutter_hbb/desktop/widgets/uu_all_devices.dart';

/// 右栏「收藏设备」页 —— 2026-12-20（fav-1/2/3）：
/// UU 4.48.4 是独立页：白底 51 页头 + 右上「添加收藏设备」120×24 灰胶囊，
/// 内容区居中蓝色开箱插画 +「暂无收藏」。有收藏时复用全部设备页卡片样式。
class UUFavoritesPage extends StatelessWidget {
  final ValueChanged<Peer> onOpen;

  const UUFavoritesPage({Key? key, required this.onOpen}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final model = gFFI.favoritePeersModel;
    return ChangeNotifierProvider<Peers>.value(
      value: model,
      child: Consumer<Peers>(builder: (context, peers, _) {
        final list = peers.peers;
        return Stack(
          children: [
            if (list.isEmpty)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    UUEmptyIllustration(color: UU.accent),
                    const SizedBox(height: 18),
                    const Text('暂无收藏',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF191919))),
                  ],
                ),
              )
            else
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: UUContentPadding(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      ...list.map((p) => UUFavoriteCard(
                            peer: p,
                            onOpen: () => onOpen(p),
                          )),
                    ],
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

/// 复用全部设备页的卡片规格（56 高、#FAFAFA、#191919、仅远端卡 ›）。
class UUFavoriteCard extends StatelessWidget {
  final Peer peer;
  final VoidCallback onOpen;
  const UUFavoriteCard({Key? key, required this.peer, required this.onOpen})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final name = uuPeerDisplayName(peer);
    final p = peer.platform.toLowerCase();
    final isMobile =
        p.contains('android') || p.contains('ios') || p.contains('phone');
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: UUCard(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        onTap: onOpen,
        fillColor: const Color(0xFFFAFAFA),
        borderColor: const Color(0xFFEBEBEB),
        child: Row(
          children: [
            UUDeviceBadge(platform: peer.platform, online: peer.online),
            const SizedBox(width: 12),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: UU.cardName.copyWith(color: const Color(0xFF191919))),
            ),
            InkResponse(
              onTap: onOpen,
              radius: 15,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(Icons.info_outline, size: 16, color: UU.fg3(context)),
              ),
            ),
            if (!isMobile) ...[
              const SizedBox(width: 2),
              Icon(Icons.chevron_right, size: 18, color: UU.fg3(context)),
            ],
          ],
        ),
      ),
    );
  }
}
