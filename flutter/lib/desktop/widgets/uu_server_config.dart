import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// common.dart 里有一个自己的 Dialog<T>，会和 material 的 Dialog 撞名。
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';
import 'package:flutter_hbb/uistyle_server.dart';

/// 服务器配置面板 —— 换服务器不用重新打包，导入一段配置就迁过去。
///
/// 为什么要有这个：地址虽然编译进了安装包（见 uistyle_server.dart），但那只是
/// 首次启动的默认值。真正生效的是本地配置，所以这里做两个动作：
///   - 导出：把当前四项编成一段「配置码」，发给别人直接粘；
///   - 导入：粘一段配置码 / key=value / JSON，写进本地配置并切过去。
/// 导入后 api-server 变了会自动登出（账号在另一台服务器上，旧 token 无效），
/// 所以下面会提示重新登录 —— 这不是出错，是必须的。
class UUServerConfigDialog extends StatefulWidget {
  const UUServerConfigDialog({Key? key}) : super(key: key);

  @override
  State<UUServerConfigDialog> createState() => _UUServerConfigDialogState();
}

class _UUServerConfigDialogState extends State<UUServerConfigDialog> {
  final _inputCtrl = TextEditingController();
  ServerConfig? _cur;
  String? _error;
  bool _busy = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final c = await uuCurrentConfig();
    if (!mounted) return;
    setState(() => _cur = c);
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() => _error = '剪贴板是空的');
      return;
    }
    setState(() {
      _inputCtrl.text = text;
      _error = null;
    });
  }

  Future<void> _copyCurrent() async {
    final code = await uuExportCode();
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    setState(() {
      _error = null;
      _done = false;
    });
    showToast('当前配置码已复制，可直接发给其他人导入');
  }

  Future<void> _apply() async {
    if (_busy) return;
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _error = '请先粘贴配置');
      return;
    }
    final cfg = uuParseConfig(text);
    if (cfg == null) {
      setState(() => _error = '认不出这段配置，检查一下是不是少了 host 或 api');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await uuApplyConfig(cfg);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = ok;
        _cur = cfg;
        _error = ok ? null : '写配置失败，检查地址是否可达';
        if (ok) _inputCtrl.clear();
      });
      if (ok) {
        // 让上层重新读一次账号状态：切了服务器，登录态和地址簿都作废了。
        gFFI.userModel.refreshCurrentUser();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '导入失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 520,
        constraints: const BoxConstraints(maxHeight: 620),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _currentBlock(),
                    const SizedBox(height: 18),
                    const Text('导入新配置',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A1A1A))),
                    const SizedBox(height: 4),
                    const Text(
                      '粘贴配置码，或 host= / api= / key= 三行（不需要中继）',
                      style: TextStyle(fontSize: 12, color: UU.textMuted),
                    ),
                    const SizedBox(height: 10),
                    _inputBox(),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!,
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFFE5484D))),
                    ],
                    if (_done) ...[
                      const SizedBox(height: 8),
                      const Text('已切换。账号需要重新登录一次。',
                          style: TextStyle(
                              fontSize: 12, color: Color(0xFF1F9D55))),
                    ],
                    const SizedBox(height: 14),
                    _buttonRow(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 12, 10),
      child: Row(
        children: [
          const Text('服务器配置',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1A1A1A))),
          const Spacer(),
          if (_cur != null)
            TextButton.icon(
              onPressed: _copyCurrent,
              icon: const Icon(Icons.copy_all_outlined, size: 15),
              label: const Text('复制当前配置', style: TextStyle(fontSize: 12.5)),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF2E6BF6),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
            ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 18),
            color: UU.textMuted,
            tooltip: '关闭',
          ),
        ],
      ),
    );
  }

  /// 当前生效的四项 —— 只读展示，改值走下面的导入。
  Widget _currentBlock() {
    final c = _cur;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UU.cardBorder),
      ),
      child: c == null
          ? const Text('读取中…',
              style: TextStyle(fontSize: 12.5, color: UU.textMuted))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _row('ID 服务器', c.idServer, '只做握手：帮两台设备交换地址'),
                _row('API 服务器', c.apiServer, '登录、账号、设备清单'),
                _row('Key', c.key, '校验对面是不是自家服务器'),
                _relayOffRow(),
              ],
            ),
    );
  }

  /// 中继已按产品要求撤下 —— 这里说清楚，免得用户把「连不上」当成配置错。
  Widget _relayOffRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            width: 78,
            child: Text('中继',
                style: TextStyle(fontSize: 12.5, color: UU.textSecondary)),
          ),
          Expanded(
            child: Text(
              '已关闭。画面只在两台设备之间直连，不经服务器转发；'
              '打不通直连就是连不上，这是设定，不是故障。',
              style: const TextStyle(
                  fontSize: 11.5, height: 1.45, color: UU.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, String note) {
    final shown = value.trim().isEmpty ? '（未设置）' : value.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(label,
                style: const TextStyle(fontSize: 12.5, color: UU.textSecondary)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  shown,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: value.trim().isEmpty
                        ? UU.textMuted
                        : const Color(0xFF1A1A1A),
                  ),
                ),
                Text(note,
                    style: const TextStyle(fontSize: 11, color: UU.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputBox() {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFDCDCE0)),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: TextField(
        controller: _inputCtrl,
        maxLines: 4,
        minLines: 3,
        cursorColor: const Color(0xFF2E6BF6),
        style: const TextStyle(fontSize: 12.5, height: 1.4),
        decoration: const InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: 'host=1.2.3.4\napi=http://1.2.3.4:21114\nkey=xxxx',
          hintStyle: TextStyle(fontSize: 12, color: Color(0xFFB4B4B8)),
        ),
      ),
    );
  }

  Widget _buttonRow() {
    return Row(
      children: [
        OutlinedButton(
          onPressed: _busy ? null : _pasteFromClipboard,
          style: OutlinedButton.styleFrom(
            foregroundColor: UU.textSecondary,
            side: const BorderSide(color: UU.cardBorder),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            minimumSize: const Size(0, 38),
          ),
          child: const Text('从剪贴板粘贴', style: TextStyle(fontSize: 13)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 38,
            child: ElevatedButton(
              onPressed: _busy ? null : _apply,
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: const Color(0xFF3D7DF6),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFF0F1F3),
                disabledForegroundColor: const Color(0xFFB4B4B8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('导入并应用', style: TextStyle(fontSize: 13.5)),
            ),
          ),
        ),
      ],
    );
  }
}
