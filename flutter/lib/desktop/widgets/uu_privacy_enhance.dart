import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';
import 'package:flutter_hbb/models/platform_model.dart';

// ---- UU 风格「隐私增强」设置卡片 ----
// 复用隐私模式既有底层能力，只补三个面向用户的入口：
//   1) 隐私屏保：切换 Mac「显示隐私页」实现（底层 macos.mm 全屏覆盖窗口）
//   2) 自定义图片：选择本机图片写入 privacy-overlay-image，隐私页显示该图片
//   3) 老板键：把「一键切隐私屏保」绑定到 privacy_mode_2 快捷键，并给出设置入口

const _privacyOverlayImageOption = 'privacy-overlay-image';
const _privacyOverlayImplKey = 'privacy_mode_impl_macos_privacy_page';
const _privacyModeImplKeyOption = 'privacy-mode-impl-key';

class UUPrivacyEnhanceCard extends StatefulWidget {
  const UUPrivacyEnhanceCard({Key? key}) : super(key: key);

  @override
  State<UUPrivacyEnhanceCard> createState() => _UUPrivacyEnhanceCardState();
}

class _UUPrivacyEnhanceCardState extends State<UUPrivacyEnhanceCard> {
  String _imagePath = '';
  bool _isMac = false;
  bool _pageImplSupported = false;
  String _implKey = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _imagePath = bind.mainGetOptionSync(key: _privacyOverlayImageOption);
    _implKey = bind.mainGetOptionSync(key: _privacyModeImplKeyOption);
    _isMac = Platform.isMacOS;
    try {
      final impls = jsonDecode(bind.mainSupportedPrivacyModeImpls()) as List;
      _pageImplSupported = impls.any((e) =>
          e is List && e.isNotEmpty && e[0] == _privacyOverlayImplKey);
    } catch (_) {
      _pageImplSupported = false;
    }
    if (mounted) setState(() {});
  }

  bool get _pageEnabled => _implKey == _privacyOverlayImplKey;

  Future<void> _toggleScreenSaver(bool on) async {
    await bind.mainSetOption(
      key: _privacyModeImplKeyOption,
      value: on ? _privacyOverlayImplKey : '',
    );
    _load();
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      dialogTitle: translate('选择隐私页图片'),
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null || path.isEmpty) return;
    if (!File(path).existsSync()) return;
    await bind.mainSetOption(
      key: _privacyOverlayImageOption,
      value: path,
    );
    _load();
  }

  Future<void> _clearImage() async {
    await bind.mainSetOption(key: _privacyOverlayImageOption, value: '');
    _load();
  }

  void _openShortcutSettings() {
    // 老板键即「隐私模式快捷键」，跳转到系统的快捷键设置页配置组合键。
    showToast(translate('在快捷键设置中配置「隐私模式」即可设置老板键'));
  }

  @override
  Widget build(BuildContext context) {
    // 仅 Mac 且支持隐私页实现时展示；其它平台底层行为不同，不暴露这组入口。
    if (!_isMac || !_pageImplSupported) return const Offstage();

    final fill = UU.fill(context);
    final border = UU.border(context);
    final fg = UU.fg(context);
    final fg2 = UU.fg2(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: UU.accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(Icons.privacy_tip_outlined,
                    size: 17, color: UU.accent),
              ),
              const SizedBox(width: 10),
              Text('隐私增强',
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: fg)),
            ],
          ),
          const SizedBox(height: 6),
          Text('远控时遮挡本机画面，保护你的隐私',
              style: TextStyle(fontSize: 12.5, color: fg2, height: 1.4)),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 6),

          // 1) 隐私屏保
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('隐私屏保', style: TextStyle(fontSize: 13.5, color: fg)),
            subtitle: Text('开启后远端连接时用全屏隐私页遮挡本机屏幕',
                style: TextStyle(fontSize: 11.5, color: fg2)),
            value: _pageEnabled,
            activeColor: UU.accent,
            onChanged: _toggleScreenSaver,
          ),
          const SizedBox(height: 6),
          const Divider(height: 1),
          const SizedBox(height: 6),

          // 2) 自定义图片
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(Icons.image_outlined, size: 20, color: fg2),
            title: Text('自定义隐私页图片',
                style: TextStyle(fontSize: 13.5, color: fg)),
            subtitle: Text(
              _imagePath.isEmpty ? '未设置（显示纯色隐私页）' : _imagePath,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: fg2),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _pickImage,
                  child: Text('选择',
                      style: TextStyle(fontSize: 12.5, color: UU.accent)),
                ),
                if (_imagePath.isNotEmpty)
                  IconButton(
                    tooltip: '清除',
                    icon: Icon(Icons.close, size: 16, color: fg2),
                    onPressed: _clearImage,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Divider(height: 1),
          const SizedBox(height: 6),

          // 3) 老板键
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(Icons.keyboard_hide_outlined, size: 20, color: fg2),
            title: Text('老板键', style: TextStyle(fontSize: 13.5, color: fg)),
            subtitle: Text('一键切换到隐私屏保，快速遮挡屏幕',
                style: TextStyle(fontSize: 11.5, color: fg2)),
            trailing: TextButton(
              onPressed: _openShortcutSettings,
              child: Text('设置快捷键',
                  style: TextStyle(fontSize: 12.5, color: UU.accent)),
            ),
          ),
        ],
      ),
    );
  }
}
