import 'package:flutter/material.dart';
// common.dart 导出了自己的 Dialog（远程会话对话框），这里 hide 掉避免与 Material Dialog 冲突。
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher.dart';

/// 2026-12-22：UU 同款「关于」品牌页。
/// 视觉结构对齐 UU 4.48.4 关于页：顶部品牌锁标 → 版本号 → 蓝色居中条目。
///
/// 与 UU 的差异（按用户实际资产决定，不编造链接）：
/// - 暂无官网地址，故不放官网行；
/// - 暂无法务协议 URL，故蓝色条目先放真实可兑现的「软件信息 / 开源许可 / 第三方版权」；
/// - 未来拿到官网与协议 URL 后，只需填下面 4 个常量，即自动切换为 UU 同款协议链接列表。
const String kAboutWebsite = '';
const String kAboutTermsUrl = '';
const String kAboutPrivacyUrl = '';
const String kAboutThirdPartyNoticeUrl = '';

const Color _kLinkBlue = Color(0xFF3378F6);
const Color _kSubGray = Color(0xFF8A8A8A);

Future<void> uuShowAboutDialog(BuildContext context) async {
  var version = '';
  var myId = '';
  var apiServer = '';
  try {
    version = await bind.mainGetVersion();
    myId = await bind.mainGetMyId();
    apiServer = await bind.mainGetApiServer();
  } catch (_) {}
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => Dialog(
      elevation: 0,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: 420,
          constraints: const BoxConstraints(maxHeight: 620),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x26000000), blurRadius: 24, offset: Offset(0, 8)),
            ],
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 56, 24, 36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 品牌锁标（FlowHub 冻结母版派生，彩色横版）
                  Image.asset(
                    'assets/uu_flowhub_lockup.png',
                    width: 228,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 44),
                  // 真实版本号，对齐 UU 的 "V4.48.4" 样式
                  Text(
                    version.isEmpty ? '' : 'V$version',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w400,
                        color: _kSubGray),
                  ),
                  if (kAboutWebsite.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _AboutLink(
                      label: kAboutWebsite.replaceFirst(RegExp(r'^https?://'), ''),
                      onTap: () => _openUrl(kAboutWebsite),
                    ),
                  ],
                  const SizedBox(height: 36),
                  // 蓝色居中条目（UU 同款排版）
                  if (_hasLegalLinks) ...[
                    if (kAboutTermsUrl.isNotEmpty)
                      _AboutLink(
                          label: '《用户协议》',
                          onTap: () => _openUrl(kAboutTermsUrl)),
                    if (kAboutPrivacyUrl.isNotEmpty)
                      _AboutLink(
                          label: '《隐私政策》',
                          onTap: () => _openUrl(kAboutPrivacyUrl)),
                    if (kAboutThirdPartyNoticeUrl.isNotEmpty)
                      _AboutLink(
                          label: '《第三方版权》',
                          onTap: () => _openUrl(kAboutThirdPartyNoticeUrl)),
                  ] else ...[
                    _AboutLink(
                      label: '《软件信息》',
                      onTap: () => _showInfoSheet(ctx, version, myId, apiServer),
                    ),
                    _AboutLink(
                      label: '《开源许可》',
                      onTap: () => _showLicenseSheet(ctx),
                    ),
                    _AboutLink(
                      label: '《第三方版权》',
                      onTap: () => _showThirdPartySheet(ctx),
                    ),
                  ],
                  const SizedBox(height: 44),
                  const Text(
                    '© 2026 FlowHub',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB0B0B0)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

bool get _hasLegalLinks =>
    kAboutTermsUrl.isNotEmpty ||
    kAboutPrivacyUrl.isNotEmpty ||
    kAboutThirdPartyNoticeUrl.isNotEmpty;

Future<void> _openUrl(String url) async {
  try {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  } catch (_) {}
}

class _AboutLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _AboutLink({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w400, color: _kLinkBlue),
          ),
        ),
      );
}

void _showInfoSheet(
        BuildContext context, String version, String myId, String apiServer) =>
    _showDetail(
      context,
      '软件信息',
      [
        '品牌：FlowHub',
        '版本：${version.isEmpty ? '-' : 'V$version'}',
        '本机 ID：${myId.isEmpty ? '-' : myId}',
        '服务端：${apiServer.isEmpty ? '默认服务端' : apiServer}',
        '平台：${isMacOS ? 'macOS' : isWindows ? 'Windows' : isLinux ? 'Linux' : '其他'}',
      ],
    );

void _showLicenseSheet(BuildContext context) => _showDetail(
      context,
      '开源许可',
      const [
        'FlowHub 远程桌面客户端基于 RustDesk 1.5.5 构建与定制。',
        'RustDesk 依据 GNU Affero General Public License v3.0（AGPL-3.0）开源发布，本客户端遵循相同开源许可。',
        'RustDesk 原始版权归 RustDesk 作者及贡献者所有。',
      ],
    );

void _showThirdPartySheet(BuildContext context) => _showDetail(
      context,
      '第三方版权',
      const [
        '本软件使用以下主要开源组件：',
        'Flutter — BSD 3-Clause License（Google）',
        'Rust — MIT / Apache-2.0 License（Rust Foundation）',
        'desktop_multi_window — MIT License',
        'window_manager — BSD 3-Clause License',
        'url_launcher — BSD 3-Clause License',
        '完整依赖清单见项目 pubspec.yaml 与 Cargo.toml。',
      ],
    );

void _showDetail(BuildContext context, String title, List<String> lines) {
  showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => AlertDialog(
      title: Text(title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines) ...[
              Text(line, style: const TextStyle(fontSize: 13, height: 1.6)),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭')),
      ],
    ),
  );
}
