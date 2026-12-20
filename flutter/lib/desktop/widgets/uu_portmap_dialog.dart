import 'package:flutter/material.dart';

/// 2026-12-20（portmap-1/2、pm_dialog-1~4）：UU「端口映射」独立窗 920×680，
/// 设备行 + 映射列表 + 空态；右上「添加」开 496×394 四行表单弹窗。
/// 视觉外壳；真实 TCP 隧道仍走会话内功能。
void showUUPortMapDialog(BuildContext context, {VoidCallback? onRealTunnel}) {
  showDialog(
    context: context,
    builder: (_) => UUPortMapDialog(onRealTunnel: onRealTunnel),
  );
}

class UUPortMapDialog extends StatelessWidget {
  final VoidCallback? onRealTunnel;
  const UUPortMapDialog({Key? key, this.onRealTunnel}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 920,
        height: 680,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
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
                const Text('端口映射',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                        color: Color(0xFF1A1A1A))),
              ]),
            ),
            // portmap-1：设备行 + 工具栏。
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.desktop_windows_outlined, size: 18,
                      color: Color(0xFF3F8BFF)),
                  const SizedBox(width: 8),
                  const Text('远端设备',
                      style: TextStyle(fontSize: 14, color: Color(0xFF1A1A1A))),
                  Container(
                    width: 7, height: 7,
                    decoration: const BoxDecoration(
                        color: Color(0xFF4DDE51), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  const Text('已连接',
                      style: TextStyle(fontSize: 12, color: Color(0xFF5A5A5A))),
                  const Spacer(),
                  const Text('映射列表',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                          color: Color(0xFF1A1A1A))),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 28,
                    child: TextButton.icon(
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const _AddRuleDialog(),
                      ),
                      icon: const Icon(Icons.add, size: 15),
                      label: const Text('添加', style: TextStyle(fontSize: 12)),
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFEAF2FF),
                        foregroundColor: const Color(0xFF3378F6),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // portmap-2：表头 + 空态。
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Divider(height: 1, color: Color(0xFFECECEC)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: ['名称', '本地端口', '目标地址', '目标端口', '映射状态', '操作']
                    .map((t) => Expanded(
                        child: Text(t,
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF5A5A5A)))))
                    .toList(),
              ),
            ),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inbox_outlined, size: 56, color: const Color(0xFF3F8BFF)),
                    const SizedBox(height: 12),
                    const Text('暂无映射规则',
                        style: TextStyle(fontSize: 15, color: Color(0xFF191919))),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: 80, height: 28,
                      child: TextButton(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => const _AddRuleDialog(),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFF3378F6),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6)),
                        ),
                        child: const Text('添加', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    if (onRealTunnel != null) ...[
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).pop();
                          onRealTunnel!();
                        },
                        child: const Text('打开真实端口映射 →',
                            style: TextStyle(
                                fontSize: 11.5, color: Color(0xFF9A9A9A))),
                      ),
                    ],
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

class _AddRuleDialog extends StatelessWidget {
  const _AddRuleDialog();
  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: SizedBox(
        width: 496,
        height: 394,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('添加映射规则',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A1A))),
              const SizedBox(height: 20),
              for (final label in ['名称', '本地端口', '目标地址', '目标端口']) ...[
                Text(label,
                    style: const TextStyle(fontSize: 12.5,
                        color: Color(0xFF5A5A5A))),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      hintText: label == '目标地址' ? '127.0.0.1' : '',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(color: Color(0xFF3378F6)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 68, height: 30,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFF2F2F2),
                        foregroundColor: const Color(0xFF1A1A1A),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('取消', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 116, height: 30,
                    child: TextButton(
                      onPressed: null,
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFE8E8E8),
                        foregroundColor: Color(0xFFB0B0B0),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('保存并启用',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
