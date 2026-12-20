import 'package:flutter/material.dart';

/// 2026-12-20（filetrans-1/2/3）：UU「文件传输」独立窗 962×616，
/// 双栏文件浏览（本机 ↔ 远端）+ 中间「发送」按钮 + 下方传输列表。
/// 视觉外壳；真实文件传输仍走会话内功能（见底部按钮）。
void showUUFileTransferDialog(BuildContext context,
    {VoidCallback? onRealTransfer}) {
  showDialog(
    context: context,
    builder: (_) => UUFileTransferDialog(onRealTransfer: onRealTransfer),
  );
}

class UUFileTransferDialog extends StatelessWidget {
  final VoidCallback? onRealTransfer;
  const UUFileTransferDialog({Key? key, this.onRealTransfer}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 962,
        height: 616,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            // 标题栏：红黄绿 + 居中标题。
            SizedBox(
              height: 34,
              child: Stack(alignment: Alignment.center, children: [
                const Positioned(
                    left: 12,
                    child: Row(children: [
                      _L(Colors.red),
                      SizedBox(width: 7),
                      _L(Color(0xFFF5C518)),
                      SizedBox(width: 7),
                      _L(Color(0xFF28C840)),
                    ])),
                const Text('文件传输',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1A1A1A))),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: Column(
                  children: [
                    // 双栏。
                    Expanded(
                      flex: 6,
                      child: Row(
                        children: [
                          const Expanded(child: _Pane(title: '本机 Mac')),
                          SizedBox(
                            width: 64,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _SendBtn(label: '发送 →', onTap: onRealTransfer),
                                const SizedBox(height: 10),
                                _SendBtn(label: '← 发送', onTap: onRealTransfer),
                              ],
                            ),
                          ),
                          const Expanded(child: _Pane(title: '远端设备')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // 传输列表。
                    Expanded(
                      flex: 4,
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFEBEBEB)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(14, 10, 14, 8),
                              child: Text('传输列表',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF1A1A1A))),
                            ),
                            const Divider(height: 1, color: Color(0xFFECECEC)),
                            Expanded(
                              child: Center(
                                child: Text('暂无传输任务',
                                    style: TextStyle(
                                        fontSize: 13, color: Color(0xFF9A9A9A))),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _L extends StatelessWidget {
  final Color color;
  const _L(this.color);
  @override
  Widget build(BuildContext context) => Container(
      width: 10, height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _Pane extends StatelessWidget {
  final String title;
  const _Pane({required this.title});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFEBEBEB)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.centerLeft,
              decoration: const BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: Color(0xFFECECEC)))),
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A1A))),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text('名称    修改日期    类型    大小',
                  style: TextStyle(fontSize: 11, color: Color(0xFF9A9A9A))),
            ),
            const Expanded(
              child: Center(
                child: Text('暂无文件',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB0B0B0))),
              ),
            ),
          ],
        ),
      );
}

class _SendBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _SendBtn({required this.label, this.onTap});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 60,
        height: 28,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFFEAF2FF),
            foregroundColor: const Color(0xFF3378F6),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6)),
          ),
          child: Text(label, style: const TextStyle(fontSize: 11)),
        ),
      );
}
