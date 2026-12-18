import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ---- UU 风格端口映射四步向导 ----
// 步骤：1 选择场景 → 2 本地端口 → 3 远端地址 → 4 确认完成。
// 最终通过 onFinish 回调把 (localPort, remoteHost, remotePort) 交给调用方写入配置。

const _pfBlue = Color(0xFF3D7DF6);
const _pfInk = Color(0xFF1A1A1A);
const _pfInk2 = Color(0xFF5F6673);
const _pfMuted = Color(0xFF9AA1AD);
const _pfLine = Color(0xFFEEF0F3);
const _pfHover = Color(0xFFF4F6F9);
const _pfGreen = Color(0xFF1E9E6A);

class _PfScenario {
  final String title;
  final String desc;
  final IconData icon;
  final String remoteHost;
  final String remotePort;
  final String localPort;
  const _PfScenario(
    this.title,
    this.desc,
    this.icon,
    this.remoteHost,
    this.remotePort,
    this.localPort,
  );
}

const List<_PfScenario> _pfScenarios = [
  _PfScenario('远程桌面', '连接对方 Windows 远程桌面 (RDP)',
      Icons.desktop_windows_outlined, 'localhost', '3389', '3389'),
  _PfScenario('SSH 终端', '连接对方 Linux / macOS 的 SSH 服务',
      Icons.terminal, 'localhost', '22', '2222'),
  _PfScenario('网站服务', '访问对方本机搭建的网页或接口',
      Icons.language, 'localhost', '80', '8080'),
  _PfScenario('自定义', '自己指定远端主机和端口',
      Icons.tune, 'localhost', '', ''),
];

/// 弹出端口映射向导。
/// [onFinish] 返回 true 表示写入成功，可借此决定是否关闭弹窗。
Future<bool> showPortForwardWizard(
  BuildContext context, {
  required Future<bool> Function(
      int localPort, String remoteHost, int remotePort) onFinish,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _PortForwardWizard(onFinish: onFinish),
  );
  return result ?? false;
}

class _PortForwardWizard extends StatefulWidget {
  final Future<bool> Function(int localPort, String remoteHost, int remotePort)
      onFinish;
  const _PortForwardWizard({Key? key, required this.onFinish})
      : super(key: key);

  @override
  State<_PortForwardWizard> createState() => _PortForwardWizardState();
}

class _PortForwardWizardState extends State<_PortForwardWizard> {
  int _step = 0;
  int _scenario = 0;

  final _localPortCtrl = TextEditingController();
  final _remoteHostCtrl = TextEditingController(text: 'localhost');
  final _remotePortCtrl = TextEditingController();

  bool _saving = false;
  String? _error;

  final _portFormatter = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(5),
  ];

  @override
  void initState() {
    super.initState();
    _applyScenario(0);
  }

  @override
  void dispose() {
    _localPortCtrl.dispose();
    _remoteHostCtrl.dispose();
    _remotePortCtrl.dispose();
    super.dispose();
  }

  void _applyScenario(int index) {
    final s = _pfScenarios[index];
    setState(() {
      _scenario = index;
      _localPortCtrl.text = s.localPort;
      _remoteHostCtrl.text = s.remoteHost;
      _remotePortCtrl.text = s.remotePort;
      _error = null;
    });
  }

  bool get _isCustom => _scenario == _pfScenarios.length - 1;

  String? _validateCurrent() {
    if (_step == 1) {
      final p = int.tryParse(_localPortCtrl.text.trim());
      if (p == null || p < 1 || p > 65535) return '请输入 1 - 65535 之间的本地端口';
    }
    if (_step == 2) {
      if (_remoteHostCtrl.text.trim().isEmpty) return '远端主机不能为空';
      final p = int.tryParse(_remotePortCtrl.text.trim());
      if (p == null || p < 1 || p > 65535) return '请输入 1 - 65535 之间的远端端口';
    }
    return null;
  }

  void _next() {
    final err = _validateCurrent();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _error = null;
      if (_step < 3) {
        _step++;
      }
    });
  }

  void _prev() {
    setState(() {
      _error = null;
      if (_step > 0) _step--;
    });
  }

  Future<void> _finish() async {
    final local = int.tryParse(_localPortCtrl.text.trim());
    final remote = int.tryParse(_remotePortCtrl.text.trim());
    final host = _remoteHostCtrl.text.trim().isEmpty
        ? 'localhost'
        : _remoteHostCtrl.text.trim();
    if (local == null || remote == null) {
      setState(() => _error = '端口填写有误，请返回检查');
      return;
    }
    setState(() => _saving = true);
    final ok = await widget.onFinish(local, host, remote);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = '添加失败，请检查该本地端口是否已被占用';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 12,
      backgroundColor: Colors.white,
      child: Container(
        width: 460,
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
        child: DefaultTextStyle(
          style: const TextStyle(color: _pfInk, fontFamily: 'WorkSans'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              const SizedBox(height: 22),
              _stepper(),
              const SizedBox(height: 24),
              SizedBox(height: 232, child: _stepBody()),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style: const TextStyle(color: Color(0xFFE5484D), fontSize: 12)),
              ],
              const SizedBox(height: 18),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _pfBlue.withOpacity(0.1),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.account_tree_outlined, size: 19, color: _pfBlue),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('端口映射向导',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              SizedBox(height: 2),
              Text('把本机端口指向远端服务，四步完成配置',
                  style: TextStyle(fontSize: 12, color: _pfMuted)),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 18, color: _pfMuted),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }

  Widget _stepper() {
    const labels = ['选择场景', '本地端口', '远端地址', '确认完成'];
    return Row(
      children: List.generate(4, (i) {
        final done = i < _step;
        final active = i == _step;
        final color = done || active ? _pfBlue : const Color(0xFFD8DCE3);
        return Expanded(
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: done || active ? _pfBlue : const Color(0xFFF0F2F5),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: done
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : Text('${i + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: active ? Colors.white : _pfMuted,
                          )),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  labels[i],
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: active || done ? _pfInk : _pfMuted,
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
              if (i < 3)
                Container(width: 16, height: 1, color: _pfLine),
            ],
          ),
        );
      }),
    );
  }

  Widget _stepBody() {
    switch (_step) {
      case 0:
        return _scenarioStep();
      case 1:
        return _localPortStep();
      case 2:
        return _remoteStep();
      default:
        return _confirmStep();
    }
  }

  Widget _sectionTitle(String text) => Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      );

  Widget _scenarioStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('你想映射什么服务？'),
        const SizedBox(height: 4),
        const Text('选择常见场景会自动填入端口，也可以自定义',
            style: TextStyle(fontSize: 12, color: _pfMuted)),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            itemCount: _pfScenarios.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final s = _pfScenarios[i];
              final selected = i == _scenario;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _applyScenario(i),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? _pfBlue.withOpacity(0.06) : Colors.white,
                    border: Border.all(
                      color: selected ? _pfBlue : _pfLine,
                      width: selected ? 1.5 : 1,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(s.icon, size: 20, color: selected ? _pfBlue : _pfInk2),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.title,
                                style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: selected ? _pfBlue : _pfInk)),
                            const SizedBox(height: 2),
                            Text(s.desc,
                                style: const TextStyle(
                                    fontSize: 11.5, color: _pfMuted)),
                          ],
                        ),
                      ),
                      if (s.remotePort.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F2F5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text('端口 ${s.remotePort}',
                              style: const TextStyle(
                                  fontSize: 11, color: _pfInk2)),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _localPortStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('本机监听端口'),
        const SizedBox(height: 4),
        const Text('在本机打开此端口，即可访问远端服务',
            style: TextStyle(fontSize: 12, color: _pfMuted)),
        const SizedBox(height: 16),
        TextField(
          controller: _localPortCtrl,
          inputFormatters: _portFormatter,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '例如 3389',
            prefixIcon: const Icon(Icons.numbers, size: 18, color: _pfMuted),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfLine)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfLine)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfBlue)),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: _pfHover,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 15, color: _pfMuted),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '请确保该端口未被本机其他程序占用。映射建立后，访问 本机IP:此端口 就等同于访问远端服务。',
                  style: TextStyle(fontSize: 11.5, color: _pfInk2, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _remoteStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('远端服务地址'),
        const SizedBox(height: 4),
        const Text('填写远端设备上服务实际监听的地址',
            style: TextStyle(fontSize: 12, color: _pfMuted)),
        const SizedBox(height: 16),
        TextField(
          controller: _remoteHostCtrl,
          decoration: InputDecoration(
            labelText: '远端主机',
            hintText: 'localhost',
            prefixIcon: const Icon(Icons.dns_outlined, size: 18, color: _pfMuted),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfLine)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfLine)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfBlue)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _remotePortCtrl,
          inputFormatters: _portFormatter,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: '远端端口',
            hintText: '例如 3389',
            prefixIcon: const Icon(Icons.numbers, size: 18, color: _pfMuted),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfLine)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfLine)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _pfBlue)),
          ),
        ),
      ],
    );
  }

  Widget _confirmStep() {
    final local = _localPortCtrl.text.trim();
    final host = _remoteHostCtrl.text.trim().isEmpty
        ? 'localhost'
        : _remoteHostCtrl.text.trim();
    final remote = _remotePortCtrl.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('确认映射配置'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _pfHover,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              _infoRow('场景', _pfScenarios[_scenario].title),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _endpoint('本机', '127.0.0.1', local),
                  const SizedBox(width: 8),
                  Icon(Icons.arrow_forward, color: _pfBlue, size: 20),
                  const SizedBox(width: 8),
                  _endpoint('远端', host, remote),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.check_circle_outline, size: 15, color: _pfGreen),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                '完成后保持本页面开启，映射即持续有效。可随时在列表中删除该规则。',
                style: TextStyle(fontSize: 11.5, color: _pfInk2, height: 1.4),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: _pfMuted)),
          Text(value,
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600, color: _pfInk)),
        ],
      );

  Widget _endpoint(String tag, String host, String port) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _pfLine),
          ),
          child: Column(
            children: [
              Text(tag, style: const TextStyle(fontSize: 11, color: _pfMuted)),
              const SizedBox(height: 4),
              Text(host,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: _pfInk)),
              const SizedBox(height: 2),
              Text('端口 $port',
                  style: const TextStyle(fontSize: 11.5, color: _pfBlue)),
            ],
          ),
        ),
      );

  Widget _footer() {
    return Row(
      children: [
        if (_step > 0)
          TextButton(
            onPressed: _saving ? null : _prev,
            child: const Text('上一步',
                style: TextStyle(color: _pfInk2, fontSize: 13)),
          ),
        const Spacer(),
        SizedBox(
          height: 38,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _pfBlue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9)),
              padding: const EdgeInsets.symmetric(horizontal: 22),
            ),
            onPressed: _saving
                ? null
                : () {
                    if (_step == 3) {
                      _finish();
                    } else {
                      _next();
                    }
                  },
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : Text(
                    _step == 3 ? '完成映射' : '下一步',
                    style: const TextStyle(fontSize: 13.5),
                  ),
          ),
        ),
      ],
    );
  }
}
