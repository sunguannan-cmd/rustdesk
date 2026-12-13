import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:flutter_hbb/desktop/widgets/account_store.dart';
import 'package:flutter_hbb/desktop/widgets/uu_kit.dart';

/// 登录 / 账号面板。
///
/// 版式照 UU 远程的登录页（实测 702×501）：
///   顶部居中 logo + 产品名 → 居中栏目标题 → 下划线式输入框 →
///   全宽按钮（未填完时是浅灰禁用态）→ 协议勾选行 → 底部居中版权说明。
/// 内容换成内部账号密码：UU 那栏是手机号 + 短信验证码，这里换成账号 + 密码，
/// 输入框的下划线、聚焦蓝线、右侧蓝色操作文字全部沿用同一套。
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

  @override
  void initState() {
    super.initState();
    if (!accountStore.loaded.value) {
      accountStore.load().then((_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  bool get _isFirstRun => accountStore.members.isEmpty;

  Future<void> _submit() async {
    if (_busy) return;
    if (!_agree) {
      setState(() => _error = '请先勾选同意使用条款');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = _isFirstRun
        ? await accountStore.createAdmin(_nameCtrl.text, _pwdCtrl.text)
        : await accountStore.login(_nameCtrl.text, _pwdCtrl.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = accountStore.current.value;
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 56),
                child: loggedIn != null ? _accountCard(loggedIn) : _loginForm(),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '内部系统 · 仅供授权成员使用',
              style: TextStyle(fontSize: 11.5, color: UU.textMuted),
            ),
            const SizedBox(height: 16),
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
        Center(
          child: Text(
            _isFirstRun ? '创建管理员' : '账号登录',
            style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1A1A1A)),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            _isFirstRun ? '首次使用，先为这台机器建一个管理员账号' : '账号由管理员统一开通',
            style: const TextStyle(fontSize: 12, color: UU.textMuted),
          ),
        ),
        const SizedBox(height: 26),
        _UnderlineField(
          controller: _nameCtrl,
          hint: _isFirstRun ? '设置管理员姓名' : '账号 / 姓名',
          autofocus: true,
        ),
        const SizedBox(height: 18),
        _UnderlineField(
          controller: _pwdCtrl,
          hint: _isFirstRun ? '设置密码（至少 6 位）' : '密码',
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
        child: Text(_isFirstRun ? '创建并登录' : '登录',
            style: const TextStyle(fontSize: 14.5)),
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
                children: [
                  const TextSpan(text: '我已阅读并同意 '),
                  TextSpan(
                      text: '《内部使用约定》',
                      style: TextStyle(color: const Color(0xFF2E6BF6))),
                  const TextSpan(text: ' 与 '),
                  TextSpan(
                      text: '《数据安全说明》',
                      style: TextStyle(color: const Color(0xFF2E6BF6))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- 已登录态

  Widget _accountCard(Member me) {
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
                  me.name.isNotEmpty ? me.name.substring(0, 1).toUpperCase() : 'U',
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
                    Text(me.name,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A1A1A))),
                    const SizedBox(height: 3),
                    Text(me.roleLabel,
                        style: const TextStyle(
                            fontSize: 12, color: UU.textMuted)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _memberSection(me),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () {
            accountStore.logout();
            setState(() {});
          },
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

  /// 成员管理：照 UU「设备管理」的行形态 —— 名称 + 状态标签 + 右侧操作。
  Widget _memberSection(Member me) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('成员',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A1A))),
            const SizedBox(width: 6),
            Text('${accountStore.members.length}',
                style: const TextStyle(fontSize: 14.5, color: UU.textMuted)),
            const Spacer(),
            if (me.isAdmin)
              TextButton(
                onPressed: () => _addMemberDialog(),
                style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF2E6BF6),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28)),
                child: const Text('添加成员', style: TextStyle(fontSize: 13)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Obx(() => Column(
              children: accountStore.members
                  .map((m) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _memberRow(m, me),
                      ))
                  .toList(),
            )),
      ],
    );
  }

  Widget _memberRow(Member m, Member me) {
    final isMe = m.id == me.id;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: UU.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.person_outline,
              size: 18, color: UU.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(m.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13.5, color: Color(0xFF333333))),
                ),
                if (isMe) ...[
                  const SizedBox(width: 6),
                  const UUTag('当前'),
                ],
                if (m.disabled) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5484D).withOpacity(0.10),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('已停用',
                        style: TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            color: Color(0xFFE5484D))),
                  ),
                ],
              ],
            ),
          ),
          if (!isMe && me.isAdmin)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz,
                  size: 18, color: UU.textMuted),
              padding: EdgeInsets.zero,
              onSelected: (v) async {
                if (v == 'toggle') {
                  await accountStore.setDisabled(m, !m.disabled);
                  setState(() {});
                } else if (v == 'reset') {
                  _resetPasswordDialog(m);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'toggle',
                    child: Text(m.disabled ? '恢复使用' : '停用')),
                const PopupMenuItem(value: 'reset', child: Text('重置密码')),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _addMemberDialog() async {
    final nameCtrl = TextEditingController();
    final pwdCtrl = TextEditingController();
    final err = await showDialog<String?>(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('添加成员',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '姓名 / 工号'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: '初始密码'),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () =>
                        Navigator.pop(ctx, '${nameCtrl.text}|${pwdCtrl.text}'),
                    child: const Text('添加'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (err == null) return;
    final parts = err.split('|');
    final e = await accountStore.addMember(parts[0], parts[1]);
    if (e != null && mounted) {
      setState(() => _error = e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _resetPasswordDialog(Member m) async {
    final pwdCtrl = TextEditingController();
    final pwd = await showDialog<String?>(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('重置 ${m.name} 的密码',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              TextField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: '新密码'),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, pwdCtrl.text),
                    child: const Text('确定'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (pwd == null || pwd.isEmpty) return;
    await accountStore.resetPassword(m, pwd);
    if (mounted) setState(() {});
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
