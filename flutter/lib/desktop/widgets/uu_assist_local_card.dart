import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart' show formatID;
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show setPasswordDialog;
import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:provider/provider.dart';

/// 开始协助页「本设备」卡片（照 UU 远程协助页 2026-12-16 截图）。
///
/// 结构：标题行（本设备 + 允许他人远程协助开关）→ 分割线 →
/// 左列「本设备 ID」/ 右列「验证方式下拉 + 验证码 + 眼睛 + 齿轮 + 复制并分享」。
///
/// 开关落到 Rust 配置项 `uu-allow-remote-assist`：缺省=允许，`N`=拒绝连入
/// （由 `src/server/connection.rs` 的 `check_id_whitelist` 直接拦掉并回错误）。
/// 不去动 `stop-service`，避免 macOS 卸载守护进程那套危险副作用。
const kUuAllowRemoteAssistOption = 'uu-allow-remote-assist';

/// 验证方式下拉的显示名（与 Rust 配置值一一对应）。
String uuVerificationMethodLabel(String method) {
  if (method == kUsePermanentPassword) return '仅使用固定验证码';
  if (method == kUseBothPasswords) return '同时使用两种验证码';
  return '仅使用临时验证码';
}

class UUAssistLocalCard extends StatefulWidget {
  const UUAssistLocalCard({Key? key}) : super(key: key);

  @override
  State<UUAssistLocalCard> createState() => _UUAssistLocalCardState();
}

class _UUAssistLocalCardState extends State<UUAssistLocalCard> {
  bool _allowAssist = true;
  bool _showCode = true;

  @override
  void initState() {
    super.initState();
    _loadAllowState();
  }

  Future<void> _loadAllowState() async {
    final v = await bind.mainGetOption(key: kUuAllowRemoteAssistOption);
    if (!mounted) return;
    setState(() => _allowAssist = v != 'N');
  }

  Future<void> _onAllowChanged(bool v) async {
    setState(() => _allowAssist = v);
    await bind.mainSetOption(
        key: kUuAllowRemoteAssistOption, value: v ? '' : 'N');
    if (!mounted) return;
    showToast(v ? '已允许他人远程协助' : '已关闭远程协助，他人将无法连入');
  }

  Future<void> _onMethodChanged(String method) async {
    final model = gFFI.serverModel;
    if (method == model.verificationMethod) return;
    if (method != kUseTemporaryPassword) {
      final set =
          (await bind.mainGetCommon(key: 'permanent-password-set')) == 'true';
      if (!set) {
        setPasswordDialog(notEmptyCallback: () async {
          await model.setVerificationMethod(method);
          await model.updatePasswordModel();
        });
        return;
      }
    }
    await model.setVerificationMethod(method);
    await model.updatePasswordModel();
  }

  Future<void> _copyAndShare(String id, String? code) async {
    final buf = StringBuffer('【远程协助】设备 ID：$id');
    if (code != null && code.isNotEmpty) {
      buf.write('\n验证码：$code');
    }
    buf.write('\n打开应用 → 开始协助 → 输入设备 ID 和验证码即可连接。');
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    showToast('已复制设备 ID 和验证码，发给对方即可');
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ServerModel>.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(
        builder: (context, model, _) {
          final method = model.verificationMethod;
          return Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFEBEBEB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text('本设备',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: Color(0xFF191919))),
                    const Spacer(),
                    const Text('允许他人远程协助',
                        style: TextStyle(
                            fontSize: 13, color: Color(0xFF191919))),
                    const SizedBox(width: 10),
                    _UUSwitch(value: _allowAssist, onChanged: _onAllowChanged),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(
                    height: 1, thickness: 1, color: Color(0xFFE8E8E8)),
                const SizedBox(height: 28),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 212,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('本设备 ID',
                              style: TextStyle(
                                  fontSize: 12.5, color: Color(0xFF595959))),
                          const SizedBox(height: 9),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: model.serverId,
                            builder: (_, v, __) {
                              final raw = v.text.trim();
                              final id = formatID(raw);
                              return Text(
                                id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                  letterSpacing: 0.6,
                                  color: Color(0xFF191919),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text('验证方式：',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF595959))),
                              _MethodPicker(
                                method: method,
                                label: uuVerificationMethodLabel(method),
                                onChanged: _onMethodChanged,
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: model.serverPasswd,
                            builder: (_, v, __) {
                              final tempCode = v.text.trim();
                              final permanentOnly =
                                  method == kUsePermanentPassword;
                              final hasTemp = !permanentOnly &&
                                  tempCode.isNotEmpty &&
                                  tempCode != '-';
                              final String display;
                              if (permanentOnly) {
                                display = '固定验证码已启用';
                              } else if (!hasTemp) {
                                display = '------';
                              } else {
                                display = _showCode ? tempCode : '••••••••';
                              }
                              return Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      display,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: permanentOnly ? 15 : 22,
                                        fontWeight: permanentOnly
                                            ? FontWeight.w600
                                            : FontWeight.w700,
                                        height: 1.15,
                                        letterSpacing:
                                            permanentOnly ? 0 : 1.4,
                                        color: const Color(0xFF191919),
                                      ),
                                    ),
                                  ),
                                  _IconAction(
                                    tooltip: _showCode ? '隐藏验证码' : '显示验证码',
                                    icon: _showCode
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    onTap: () =>
                                        setState(() => _showCode = !_showCode),
                                  ),
                                  const SizedBox(width: 4),
                                  _GearMenu(
                                    onRefresh: () async {
                                      await bind.mainUpdateTemporaryPassword();
                                      await model.updatePasswordModel();
                                      if (mounted) showToast('验证码已刷新');
                                    },
                                    onSetPermanent: () {
                                      setPasswordDialog(notEmptyCallback: () async {
                                        await model.updatePasswordModel();
                                      });
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  _ShareButton(
                                    onTap: () => _copyAndShare(
                                      formatID(model.serverId.text.trim()),
                                      hasTemp ? tempCode : null,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 5),
                          Text(
                            method == kUsePermanentPassword
                                ? '固定验证码长期有效，可在设置中修改'
                                : '每次远控结束刷新',
                            style: const TextStyle(
                                fontSize: 12.5, color: Color(0xFF8C8C8C)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

}

class _MethodPicker extends StatelessWidget {
  final String method;
  final String label;
  final ValueChanged<String> onChanged;
  const _MethodPicker({
    required this.method,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const methods = [
      kUseTemporaryPassword,
      kUsePermanentPassword,
      kUseBothPasswords,
    ];
    return PopupMenuButton<String>(
      initialValue: method,
      tooltip: '',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      color: Colors.white,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final m in methods)
          PopupMenuItem<String>(
            value: m,
            height: 34,
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  child: m == method
                      ? const Icon(Icons.check, size: 14, color: UU.accent)
                      : null,
                ),
                Text(uuVerificationMethodLabel(m),
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF1A1A1A))),
              ],
            ),
          ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF191919))),
          const SizedBox(width: 1),
          const Icon(Icons.unfold_more, size: 15, color: Color(0xFF191919)),
        ],
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  const _IconAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: InkResponse(
        onTap: onTap,
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(icon, size: 18, color: const Color(0xFF595959)),
        ),
      ),
    );
  }
}

class _GearMenu extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final VoidCallback onSetPermanent;
  const _GearMenu({required this.onRefresh, required this.onSetPermanent});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '验证码设置',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      color: Colors.white,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      onSelected: (v) {
        if (v == 'refresh') {
          onRefresh();
        } else if (v == 'perm') {
          onSetPermanent();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'refresh',
          height: 34,
          child: const Text('刷新验证码',
              style: TextStyle(fontSize: 13, color: Color(0xFF1A1A1A))),
        ),
        PopupMenuItem<String>(
          value: 'perm',
          height: 34,
          child: const Text('设置固定验证码',
              style: TextStyle(fontSize: 13, color: Color(0xFF1A1A1A))),
        ),
      ],
      child: const Padding(
        padding: EdgeInsets.all(3),
        child: Icon(Icons.settings_outlined,
            size: 18, color: Color(0xFF595959)),
      ),
    );
  }
}

class _ShareButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ShareButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFE3E3E4)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: const Text('复制并分享',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1,
                  color: Color(0xFF191919))),
        ),
      ),
    );
  }
}

class _UUSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _UUSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 40,
        height: 22,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: value ? const Color(0xFFABABAB) : const Color(0xFFD9D9D9),
          borderRadius: BorderRadius.circular(11),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 140),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
