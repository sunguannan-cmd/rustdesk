import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';

/// 2026-12-20（set_common/sec/kb/net）：UU 4.48.4「设置」是独立 640×452 窗口，
/// 居中标题 + 顶部 4 tab（常规/安全/键盘/网络）+ 白卡列表。
/// 本项目以 Dialog 承载，视觉照实测；开关为展示态，真实功能仍走原设置页。
void showUUSettingsDialog(BuildContext context, {int initialTab = 0}) {
  showDialog(
    context: context,
    builder: (_) => UUSettingsDialog(initialTab: initialTab),
  );
}

class UUSettingsDialog extends StatefulWidget {
  final int initialTab;
  const UUSettingsDialog({Key? key, this.initialTab = 0}) : super(key: key);

  @override
  State<UUSettingsDialog> createState() => _UUSettingsDialogState();
}

class _UUSettingsDialogState extends State<UUSettingsDialog> {
  late int _tab = widget.initialTab;
  static const _tabs = ['常规', '安全', '键盘', '网络'];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 640,
        height: 452,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            // 顶部：红黄绿灯占位 + 居中标题「设置」。
            SizedBox(
              height: 34,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Positioned(
                    left: 12,
                    child: Row(
                      children: [
                        _Light(Colors.red),
                        SizedBox(width: 7),
                        _Light(Color(0xFFF5C518)),
                        SizedBox(width: 7),
                        _Light(Color(0xFF28C840)),
                      ],
                    ),
                  ),
                  const Text('设置',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1A1A1A))),
                ],
              ),
            ),
            // 4 tab 栏：选中蓝字 + 浅蓝胶囊底。
            Container(
              height: 48,
              decoration: const BoxDecoration(
                border: Border(
                    bottom: BorderSide(color: Color(0xFFECECEC), width: 1)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _tabs.length; i++) ...[
                    if (i > 0) const SizedBox(width: 24),
                    GestureDetector(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: _tab == i
                              ? const Color(0xFFEAF2FF)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _tabs[i],
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _tab == i
                                ? const Color(0xFF3378F6)
                                : const Color(0xFF5A5A5A),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: _content(),
              ),
            ),
            // 保留真实设置入口：UU 视觉外壳是展示态，开关不落盘，
            // 需要真正改配置时从这里进 RustDesk 原生设置页。
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 18, bottom: 8),
                child: GestureDetector(
                  onTap: () {
                    Navigator.of(context).pop();
                    DesktopTabPage.onAddSetting();
                  },
                  child: const Text('完整设置 →',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF9A9A9A))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    switch (_tab) {
      case 0:
        return const _List(rows: [
          _RowData('开机自启动', '登录系统后自动运行', true),
          _RowData('让这台 Mac 保持唤醒状态', '远程期间防止系统休眠', true),
          _RowData('关闭窗口时', '隐藏到菜单栏', null),
          _RowData('被控时拖拽文件显示发送浮窗', '', true),
          _RowData('移动设备传输文件存储路径', '修改路径 / 打开文件夹', null),
          _RowData('实名认证', '去认证', null),
        ]);
      case 1:
        return const _List(rows: [
          _RowData('允许同账号控制本设备', '', true),
          _RowData('允许他人远程协助', '', true),
          _RowData('远程协助连接本设备的验证方式', '仅使用临时验证码', null),
          _RowData('客户端锁定', '', false),
          _RowData('被远程协助时允许文件互传', '', false),
        ]);
      case 2:
        // cc-6：按 UU 官方键盘设置页三组重排（2026-08-25 改版手册）。
        return const _List(rows: [
          _RowData('仅控制端响应的快捷键', '添加', null,
              group: '仅控制端响应的快捷键'),
          _RowData('Ctrl + Alt + F', '进入/退出全屏幕', null),
          _RowData('远控 macOS 按键映射', '还原默认按键', null,
              group: '远控 macOS 按键映射'),
          _RowData('Win 键', '⌘ Command', null),
          _RowData('Alt 键', '⌥ Option', null),
          _RowData('Ctrl 键', '^ Control', null),
          _RowData('功能快捷键', '还原默认按键', null, group: '功能快捷键'),
          _RowData('切换上一个屏幕', '', null),
          _RowData('切换下一个屏幕', '', null),
          _RowData('显示/隐藏悬浮球', '', null),
          _RowData('静音/取消静音', '', null),
          _RowData('截屏', '', null),
          _RowData('发送 Ctrl+Alt+Delete', '', null),
        ]);
      default:
        return const _List(rows: [
          _RowData('代理设置', '不使用代理', null),
        ]);
    }
  }
}

class _Light extends StatelessWidget {
  final Color color;
  const _Light(this.color);
  @override
  Widget build(BuildContext context) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class _RowData {
  final String title;
  final String sub;
  final bool? toggle;
  final String? group;
  const _RowData(this.title, this.sub, this.toggle, {this.group});
}

class _List extends StatelessWidget {
  final List<_RowData> rows;
  const _List({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEBEBEB)),
      ),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: rows.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 1, color: Color(0xFFECECEC)),
        itemBuilder: (ctx, i) {
          final r = rows[i];
          final showGroup = r.group != null &&
              (i == 0 || rows[i - 1].group != r.group);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showGroup)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
                  child: Text(r.group!,
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF2E6BE8))),
                ),
              SizedBox(
            height: 54,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.title,
                          style: const TextStyle(
                              fontSize: 14, color: Color(0xFF1A1A1A))),
                      if (r.sub.isNotEmpty)
                        Text(r.sub,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF9A9A9A))),
                    ],
                  ),
                ),
                if (r.toggle != null)
                  _Toggle(initial: r.toggle!)
                else if (r.sub.isNotEmpty)
                  Text(r.sub,
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF5A5A5A))),
              ],
            ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Toggle extends StatefulWidget {
  final bool initial;
  const _Toggle({required this.initial});
  @override
  State<_Toggle> createState() => _ToggleState();
}

class _ToggleState extends State<_Toggle> {
  late bool on = widget.initial;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => on = !on),
        child: Container(
          width: 34,
          height: 20,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: on ? const Color(0xFF3378F6) : const Color(0xFFD8D8D8),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Align(
            alignment: Alignment(on ? 1 : -1, 0),
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
            ),
          ),
        ),
      );
}
