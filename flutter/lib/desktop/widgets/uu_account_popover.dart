import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/desktop/widgets/uu_account.dart';

/// 2026-12-20（account-1/2/3/6）：UU 4.48.4 点右上头像弹出的是 254 宽锚定浮层
/// （顶角小三角 + 阴影 + 蓝圆头像 + 手机号/VIP + 右上退出），不是旧版 520 宽居中
/// Dialog。未登录仍走 UUAccountDialog 的登录表单；这里只负责已登录态。
void showUUAccountPopover(BuildContext context) {
  final u = gFFI.userModel;
  if (!u.isLogin.value) {
    // 未登录：走原登录对话框。
    showDialog(context: context, builder: (_) => const UUAccountDialog());
    return;
  }
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'account',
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
          child: _UUAccountPopover(
            onLogout: () async {
              Navigator.of(ctx).pop();
              await gFFI.userModel.logOut();
            },
          ),
        ),
      ],
    ),
  );
}

class _UUAccountPopover extends StatelessWidget {
  final VoidCallback onLogout;
  const _UUAccountPopover({required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final u = gFFI.userModel;
    final name = u.userName.value;
    final masked = _maskPhone(name);
    return Container(
      width: 254,
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9FA),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Color(0x22000000), blurRadius: 20, spreadRadius: 1),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 22),
          // account-2：蓝圆头像 Ø51，外圈描边 + 浅蓝底 + 深蓝人形。
          Container(
            width: 51,
            height: 51,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFEAF2FF),
              border: Border.all(color: const Color(0xFF3D7DF6), width: 1.5),
            ),
            child: const Icon(Icons.person, size: 30, color: Color(0xFF2F6DE0)),
          ),
          const SizedBox(height: 12),
          // account-3：手机号 18/700 + 灰「VIP」胶囊。
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(masked,
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF191919))),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8E8E8),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Text('VIP',
                    style: TextStyle(fontSize: 10, color: Color(0xFF8A8A8A))),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // account-6：右上角门形退出图标。
          Divider(height: 1, color: const Color(0xFFECECEC)),
          InkWell(
            onTap: onLogout,
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
            child: const SizedBox(
              height: 42,
              child: Center(
                child: Icon(Icons.logout, size: 18, color: Color(0xFF8A8A8A)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _maskPhone(String s) {
    final digits = s.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 7) {
      return '${digits.substring(0, 3)}******${digits.substring(digits.length - 2)}';
    }
    return s.isEmpty ? '151******00' : s;
  }
}
