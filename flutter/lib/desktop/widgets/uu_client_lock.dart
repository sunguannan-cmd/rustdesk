import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// 2026-12-21：☰ 菜单「安全锁定」= 网易 UU 远程的官方语义：客户端锁定。
/// - 首次点击：设置 8–16 位安全密码并立即锁定；
/// - 已设过密码：确认后立即锁定；
/// - 锁定后首页被解锁页覆盖：本机不能改设置 / 用右上菜单，远程连接不受影响；
/// - 输入安全密码解锁。密码以「随机盐 + SHA-256」存进客户端配置，不存明文。
/// 说明：UU 的「连续输错 3 次可用手机号验证码解锁」依赖账号云端发码接口，
/// 本项目暂无该接口，锁定态不落盘（重启客户端即解锁），避免忘密码被永久锁死。

const String _kLockSaltKey = 'uu-client-lock-salt';
const String _kLockHashKey = 'uu-client-lock-hash';

/// 当前是否处于客户端锁定态（仅本次运行期生效，不落盘）。
final ValueNotifier<bool> uuClientLocked = ValueNotifier<bool>(false);

bool uuClientLockPasswordSet() =>
    bind.mainGetOptionSync(key: _kLockHashKey).trim().isNotEmpty;

String _digest(String password, String salt) =>
    sha256.convert(utf8.encode('$salt:$password')).toString();

String _newSalt() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  return base64UrlEncode(bytes);
}

/// 菜单入口：没设过密码 → 设置密码并锁定；设过 → 确认后锁定。
Future<void> uuShowClientLockDialog(BuildContext context) async {
  bool? ok;
  if (uuClientLockPasswordSet()) {
    ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _ConfirmLockDialog(),
    );
  } else {
    ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _SetLockPasswordDialog(),
    );
  }
  if (ok == true) {
    uuClientLocked.value = true;
    // Close any dialog still open (e.g. settings) so the lock screen is on top.
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true)
          .popUntil((route) => route.isFirst);
    }
  }
}

class _SetLockPasswordDialog extends StatefulWidget {
  const _SetLockPasswordDialog();

  @override
  State<_SetLockPasswordDialog> createState() => _SetLockPasswordDialogState();
}

class _SetLockPasswordDialogState extends State<_SetLockPasswordDialog> {
  final _pwd = TextEditingController();
  final _confirm = TextEditingController();
  String _err = '';
  bool _busy = false;

  @override
  void dispose() {
    _pwd.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pwd = _pwd.text;
    if (pwd.length < 8 || pwd.length > 16) {
      setState(() => _err = '安全密码需为 8–16 位');
      return;
    }
    if (pwd != _confirm.text) {
      setState(() => _err = '两次输入的安全密码不一致');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    final salt = _newSalt();
    await bind.mainSetOption(key: _kLockSaltKey, value: salt);
    await bind.mainSetOption(key: _kLockHashKey, value: _digest(pwd, salt));
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return _shell(
      title: '设置安全锁定',
      desc: '设置 8–16 位安全密码。锁定后本机无法修改客户端设置或退出，远程连接不受影响。',
      body: Column(
        children: [
          _field(_pwd, '安全密码', autofocus: true),
          const SizedBox(height: 10),
          _field(_confirm, '确认安全密码', onSubmitted: (_) => _submit()),
          if (_err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_err,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFE5484D))),
            ),
        ],
      ),
      actions: [
        _btn('取消', false, _busy ? null : () => Navigator.of(context).pop(false)),
        _btn('保存并锁定', true, _busy ? null : _submit),
      ],
    );
  }
}

class _ConfirmLockDialog extends StatefulWidget {
  const _ConfirmLockDialog();

  @override
  State<_ConfirmLockDialog> createState() => _ConfirmLockDialogState();
}

class _ConfirmLockDialogState extends State<_ConfirmLockDialog> {
  @override
  Widget build(BuildContext context) {
    return _shell(
      title: '安全锁定',
      desc: '开启后客户端将立即锁定：本机无法修改设置或退出客户端，远程连接不受影响。解锁需要输入已设置的安全密码。',
      body: const SizedBox.shrink(),
      actions: [
        _btn('取消', false, () => Navigator.of(context).pop(false)),
        _btn('立即锁定', true, () => Navigator.of(context).pop(true)),
      ],
    );
  }
}

/// 锁屏覆盖层：盖在首页之上，只提供密码解锁。
class UUClientLockScreen extends StatefulWidget {
  const UUClientLockScreen({Key? key}) : super(key: key);

  @override
  State<UUClientLockScreen> createState() => _UUClientLockScreenState();
}

class _UUClientLockScreenState extends State<UUClientLockScreen> {
  final _pwd = TextEditingController();
  final _focus = FocusNode();
  String _err = '';
  int _failCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _pwd.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final pwd = _pwd.text;
    final salt = bind.mainGetOptionSync(key: _kLockSaltKey);
    final hash = bind.mainGetOptionSync(key: _kLockHashKey);
    if (pwd.isNotEmpty && _digest(pwd, salt) == hash) {
      uuClientLocked.value = false;
      return;
    }
    _failCount++;
    setState(() {
      _pwd.clear();
      _err = _failCount >= 3
          ? '密码错误（已连续错误 $_failCount 次），请确认后再试'
          : '安全密码错误，请重试';
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF5F6F7),
      child: Center(
        child: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFF3378F6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_outline,
                    color: Colors.white, size: 26),
              ),
              const SizedBox(height: 14),
              const Text('客户端已锁定',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1A1A1A))),
              const SizedBox(height: 6),
              const Text('请输入安全密码解锁客户端，远程连接不受影响',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF8A8A8A))),
              const SizedBox(height: 18),
              _field(_pwd, '安全密码', focusNode: _focus, onSubmitted: (_) => _unlock()),
              if (_err.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_err,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFE5484D))),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: _btn('立即解锁', true, _unlock),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _field(
  TextEditingController controller,
  String hint, {
  bool autofocus = false,
  FocusNode? focusNode,
  ValueChanged<String>? onSubmitted,
}) {
  return Container(
    decoration: BoxDecoration(
      color: const Color(0xFFF2F4F7),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0xFFE3E5E8)),
    ),
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      obscureText: true,
      maxLength: 16,
      inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A1A)),
      decoration: InputDecoration(
        counterText: '',
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF9A9A9A)),
        border: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    ),
  );
}

Widget _btn(String text, bool primary, VoidCallback? onTap) {
  return GestureDetector(
    onTap: onTap,
    child: Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: primary ? const Color(0xFF3378F6) : const Color(0xFFF0F1F3),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: primary ? Colors.white : const Color(0xFF4A4A4A),
          ),
        ),
      ),
    ),
  );
}

Widget _shell({
  required String title,
  required String desc,
  required Widget body,
  required List<Widget> actions,
}) {
  return Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    child: Container(
      width: 380,
      padding: const EdgeInsets.fromLTRB(20, 22, 22, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A1A1A))),
          const SizedBox(height: 8),
          Text(desc,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.5, color: Color(0xFF7A7A7A))),
          const SizedBox(height: 14),
          body,
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              actions[0],
              const SizedBox(width: 8),
              actions.last,
            ],
          ),
        ],
      ),
    ),
  );
}
