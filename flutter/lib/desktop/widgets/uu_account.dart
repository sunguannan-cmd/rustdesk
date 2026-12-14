import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

// common.dart 里有一个自己的 Dialog<T>，会和 material 的 Dialog 撞名，
// 这个文件要画 material 的 Dialog，所以把那个藏起来。
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';
import 'package:flutter_hbb/desktop/widgets/uu_server_config.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/uistyle_server.dart';

/// 登录 / 账号面板。
///
/// 版式照 UU 远程的登录页（实测 702×501）：
///   顶部居中 logo + 产品名 → 居中栏目标题 → 下划线式输入框 →
///   全宽按钮（未填完时是浅灰禁用态）→ 协议勾选行 → 底部居中版权说明。
/// 内容换成内部账号密码：UU 那栏是手机号 + 短信验证码，这里换成账号 + 密码，
/// 输入框的下划线、聚焦蓝线、右侧蓝色操作文字全部沿用同一套。
///
/// 账号不再存在本机，全部走自建服务端（见 uistyle_server.dart）：
///   登录 -> POST /api/login 拿 access_token -> 落盘 -> 拉地址簿。
/// 账号的增删改（加人、停用、重置密码）在服务端管理后台完成，客户端不做。
class UUAccountDialog extends StatefulWidget {
  const UUAccountDialog({Key? key}) : super(key: key);

  @override
  State<UUAccountDialog> createState() => _UUAccountDialogState();
}

class _UUAccountDialogState extends State<UUAccountDialog> {
  final _nameCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();
  bool _agree = false;
  String? _error;
  bool _busy = false;

  /// 底部那行「账号服务 xxx」显示的是当前生效的地址，不是编译进来的常量 ——
  /// 换过服务器、导入过新配置之后要跟着变，否则用户看到的地址是错的。
  String _apiLabel = '读取中…';

  @override
  void initState() {
    super.initState();
    _refreshServerLabel();
  }

  Future<void> _refreshServerLabel() async {
    final c = await uuCurrentConfig();
    if (!mounted) return;
    setState(() => _apiLabel =
        c.apiServer.trim().isEmpty ? '未设置' : uuHostLabel(c.apiServer));
  }

  /// 换服务器 / 首次部署时在这里填，不用重新打包，也不用进设置页翻。
  Future<void> _openServerConfig() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const UUServerConfigDialog(),
    );
    if (!mounted) return;
    await _refreshServerLabel();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_agree) {
      setState(() => _error = '请先勾选同意使用条款');
      return;
    }
    final name = _nameCtrl.text.trim();
    final pwd = _pwdCtrl.text;
    if (name.isEmpty) {
      setState(() => _error = '请填写账号');
      return;
    }
    if (pwd.isEmpty) {
      setState(() => _error = '请填写密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final resp = await gFFI.userModel.login(LoginRequest(
        username: name,
        password: pwd,
        // 带上本机的 id / uuid，服务端才会把「这台机器」记到账号名下。
        id: await bind.mainGetMyId(),
        uuid: await bind.mainGetUuid(),
        autoLogin: true,
        type: HttpType.kAuthReqTypeAccount,
      ));
      if (resp.type == HttpType.kAuthResTypeToken && resp.access_token != null) {
        await bind.mainSetLocalOption(
            key: 'access_token', value: resp.access_token!);
        await bind.mainSetLocalOption(
            key: 'user_info', value: jsonEncode(resp.user ?? {}));
        // 用户名 / 管理员标记在 login() 里已经解析并落盘了；这里再让上层把
        // currentUser 与地址簿拉一遍（refreshCurrentUser 返回 void，不能 await）。
        gFFI.userModel.refreshCurrentUser();
        if (!mounted) return;
        setState(() {
          _busy = false;
          _pwdCtrl.clear();
        });
        return;
      }
      setState(() {
        _busy = false;
        _error = resp.type == HttpType.kAuthResTypeEmailCheck
            ? '这个账号开了邮箱验证，请在服务端后台关掉后再登录'
            : '服务端没有返回登录凭据';
      });
    } on RequestException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.cause.trim().isEmpty
            ? '登录失败（HTTP ${e.statusCode}）'
            : e.cause.trim();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '连不上账号服务 $_apiLabel';
      });
      debugPrint('uu login failed: $e');
    }
  }

  Future<void> _logout() async {
    await gFFI.userModel.logOut();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        width: 520,
        constraints: const BoxConstraints(maxHeight: 560),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFEDF4FB), Color(0xFFF8FBFE)],
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 34),
            _logoRow(),
            const SizedBox(height: 26),
            Flexible(
              child: Obx(() {
                final loggedIn = gFFI.userModel.isLogin;
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 56),
                  child: loggedIn ? _accountCard() : _loginForm(),
                );
              }),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    '账号服务 $_apiLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(fontSize: 11.5, color: UU.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                _serverConfigLink(),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  /// 「服务器配置」小入口。换服务器时从这里导入新配置即可迁移，
  /// 不需要重新打包，也不必去设置页里翻网络那一栏。
  Widget _serverConfigLink() {
    return InkWell(
      onTap: _openServerConfig,
      borderRadius: BorderRadius.circular(4),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.dns_outlined, size: 12, color: Color(0xFF2E6BF6)),
            SizedBox(width: 3),
            Text('服务器配置',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF2E6BF6))),
          ],
        ),
      ),
    );
  }

  Widget _logoRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // UU 的 logo 是一枚蓝色纸飞机；这里用同尺寸的圆角方块占位，
        // 换品牌信息时只改这一处。
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFF2E6BF6),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.near_me, size: 20, color: Colors.white),
        ),
        const SizedBox(width: 10),
        const Text(
          '远程协助',
          style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: Color(0xFF111111)),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- 登录表单

  Widget _loginForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(
          child: Text(
            '账号登录',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1A1A1A)),
          ),
        ),
        const SizedBox(height: 6),
        const Center(
          child: Text(
            '账号由管理员在服务端统一开通',
            style: TextStyle(fontSize: 12, color: UU.textMuted),
          ),
        ),
        const SizedBox(height: 26),
        _UnderlineField(
          controller: _nameCtrl,
          hint: '账号',
          autofocus: true,
        ),
        const SizedBox(height: 18),
        _UnderlineField(
          controller: _pwdCtrl,
          hint: '密码',
          obscure: true,
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!,
              style: const TextStyle(fontSize: 12, color: Color(0xFFE5484D))),
        ],
        const SizedBox(height: 22),
        _primaryButton(),
        const SizedBox(height: 18),
        _agreeRow(),
      ],
    );
  }

  Widget _primaryButton() {
    final enabled = _agree && !_busy;
    return SizedBox(
      height: 42,
      child: ElevatedButton(
        onPressed: enabled ? _submit : null,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: const Color(0xFF3D7DF6),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFF0F1F3),
          disabledForegroundColor: const Color(0xFFB4B4B8),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Text('登录', style: TextStyle(fontSize: 14.5)),
      ),
    );
  }

  Widget _agreeRow() {
    return InkWell(
      onTap: () => setState(() => _agree = !_agree),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: _agree,
              onChanged: (v) => setState(() => _agree = v ?? false),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              side: const BorderSide(color: Color(0xFFC9C9CC), width: 1.2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(
                    fontSize: 12, height: 1.5, color: UU.textMuted),
                children: const [
                  TextSpan(text: '我已阅读并同意 '),
                  TextSpan(
                      text: '《内部使用约定》',
                      style: TextStyle(color: Color(0xFF2E6BF6))),
                  TextSpan(text: ' 与 '),
                  TextSpan(
                      text: '《数据安全说明》',
                      style: TextStyle(color: Color(0xFF2E6BF6))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 已登录态

  Widget _accountCard() {
    final u = gFFI.userModel;
    final name = u.displayNameOrUserName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: UU.cardBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, color: Color(0xFF3D7DF6)),
                child: Text(
                  name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'U',
                  style: const TextStyle(
                      fontSize: 16,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A1A1A))),
                    const SizedBox(height: 3),
                    Text(
                      u.isAdmin.value ? '管理员 · ${u.userName.value}' : u.userName.value,
                      style:
                          const TextStyle(fontSize: 12, color: UU.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _deviceSection(),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _logout,
          style: OutlinedButton.styleFrom(
            foregroundColor: UU.textSecondary,
            side: const BorderSide(color: UU.cardBorder),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            minimumSize: const Size(0, 40),
          ),
          child: const Text('退出登录'),
        ),
      ],
    );
  }

  /// 这个账号名下的设备 —— 数据来自服务端地址簿，换台机器登录同一账号能看到同一份。
  /// 只读：加设备靠「在这台机器上登录」，删设备去服务端后台。
  Widget _deviceSection() {
    return Obx(() {
      final peers = gFFI.abModel.currentAbPeers;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('我的设备',
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A1A))),
              const SizedBox(width: 6),
              Text('${peers.length}',
                  style: const TextStyle(fontSize: 14.5, color: UU.textMuted)),
            ],
          ),
          const SizedBox(height: 8),
          if (peers.isEmpty)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: UU.cardBorder),
              ),
              child: const Text('这个账号还没有登记设备，在这台机器上登录后会自动出现',
                  style: TextStyle(fontSize: 12.5, color: UU.textMuted)),
            )
          else
            ...peers.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: UU.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.desktop_windows_outlined,
                            size: 18, color: UU.textSecondary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                    p.alias.isNotEmpty
                                        ? p.alias
                                        : (p.hostname.isNotEmpty
                                            ? p.hostname
                                            : p.id),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        color: Color(0xFF333333))),
                              ),
                              const SizedBox(width: 6),
                              if (p.online)
                                const UUTag('在线')
                              else
                                const Text('离线',
                                    style: TextStyle(
                                        fontSize: 11, color: UU.textMuted)),
                            ],
                          ),
                        ),
                        Text(p.id,
                            style: const TextStyle(
                                fontSize: 11, color: UU.textMuted)),
                      ],
                    ),
                  ),
                )),
        ],
      );
    });
  }
}

/// 下划线式输入框 —— UU 登录页的两个输入框都是这种：无边框、底部 1px 细线，
/// 聚焦时线变蓝加粗，占位符灰色。不是圆角描边输入框。
class _UnderlineField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  const _UnderlineField({
    Key? key,
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.autofocus = false,
    this.onSubmitted,
  }) : super(key: key);

  @override
  State<_UnderlineField> createState() => _UnderlineFieldState();
}

class _UnderlineFieldState extends State<_UnderlineField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: widget.controller,
          focusNode: _focus,
          obscureText: widget.obscure,
          autofocus: widget.autofocus,
          onSubmitted: widget.onSubmitted,
          cursorColor: const Color(0xFF2E6BF6),
          style: const TextStyle(fontSize: 14.5, color: Color(0xFF1A1A1A)),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            contentPadding: const EdgeInsets.only(bottom: 9),
            hintText: widget.hint,
            hintStyle: const TextStyle(fontSize: 14.5, color: UU.textMuted),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
        // 下划线：聚焦蓝、未聚焦浅灰；用 2px/1px 区分
        AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: focused ? 2 : 1,
          color: focused
              ? const Color(0xFF2E6BF6)
              : const Color(0xFFDCDCE0),
        ),
      ],
    );
  }
}
