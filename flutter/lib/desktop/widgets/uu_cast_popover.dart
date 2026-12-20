import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';

/// 2026-12-20（cast-1~5）：UU 右上第一枚「叠窗」点开的是「无线副屏」浮层
/// 308×238 —— 标题 + VIP 金标 + 说明 + 可连接设备 + 设备行 + 底部布局方向。
void showUUCastPopover(BuildContext context) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'cast',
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
          child: const _UUCastPopover(),
        ),
      ],
    ),
  );
}

class _UUCastPopover extends StatelessWidget {
  const _UUCastPopover();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 308,
      height: 238,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 18, spreadRadius: 1),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // cast-1：标题「无线副屏」+ VIP 金标。
            Row(
              children: [
                const Text('无线副屏',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1A1A1A))),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [
                      Color(0xFFF7E2B0),
                      Color(0xFFEFD08A),
                    ]),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const Text('VIP',
                      style: TextStyle(fontSize: 10, color: Color(0xFF8A6420))),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // cast-2：说明文案。
            const Text(
              '可将移动设备扩展为本机的可触控副屏。使用时，请确保已启动网易UU远程并登录同账号。',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF8A8A8A), height: 1.4),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFFECECEC)),
            const SizedBox(height: 10),
            // cast-3：可连接设备标题。
            const Text('可连接设备',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A))),
            const SizedBox(height: 8),
            // cast-4：设备行（本机无手机设备时给出占位提示）。
            Expanded(
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7F7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                          strokeWidth: 1.5, color: Color(0xFF3F8BFF)),
                    ),
                    const SizedBox(width: 8),
                    const Text('正在查找可连接的设备…',
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // cast-5：底部「布局方向」。
            InkWell(
              onTap: () {},
              child: Row(
                children: [
                  const Icon(Icons.screen_rotation, size: 15, color: Color(0xFF5A5A5A)),
                  const SizedBox(width: 6),
                  const Text('布局方向',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF5A5A5A))),
                  const Spacer(),
                  const Icon(Icons.chevron_right, size: 15, color: Color(0xFFB0B0B0)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
