import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const Color kUSetAccent = Color(0xFF3378F6);
const Color kUSetTitle = Color(0xFF1A1A1A);
const Color kUSetSub = Color(0xFF9A9A9A);

class USection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const USection({Key? key, this.title = '', required this.children})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 0, 6),
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: kUSetAccent)),
            ),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFEBEBEB)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    const Divider(
                        height: 1, thickness: 1, color: Color(0xFFECECEC)),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class URow extends StatelessWidget {
  final String title;
  final String sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Widget? leading;
  const URow({
    Key? key,
    required this.title,
    this.sub = '',
    this.trailing,
    this.onTap,
    this.leading,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final content = Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          if (leading != null)
            Padding(padding: const EdgeInsets.only(right: 10), child: leading),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: kUSetTitle)),
                if (sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11.5, height: 1.25, color: kUSetSub)),
                  ),
              ],
            ),
          ),
          if (trailing != null)
            Padding(padding: const EdgeInsets.only(left: 12), child: trailing),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

class UToggle extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool>? onChanged;
  const UToggle(
      {Key? key, required this.value, this.enabled = true, this.onChanged})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final canTap = enabled && onChanged != null;
    final on = value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: canTap ? () => onChanged!(!on) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 36,
        height: 20,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: !enabled
              ? const Color(0xFFE6E8EB)
              : (on ? kUSetAccent : const Color(0xFFD8D8D8)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 120),
          alignment: on ? Alignment.centerRight : Alignment.centerLeft,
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
}

class USmallButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  const USmallButton({Key? key, required this.text, this.onTap})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF2FF),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(text,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: kUSetAccent)),
        ),
      ),
    );
  }
}

class USwitchRow extends StatelessWidget {
  final String title;
  final String sub;
  final bool value;
  final bool enabled;
  final ValueChanged<bool>? onChanged;
  final Widget? leading;
  const USwitchRow({
    Key? key,
    required this.title,
    this.sub = '',
    required this.value,
    this.enabled = true,
    this.onChanged,
    this.leading,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final canTap = enabled && onChanged != null;
    return URow(
      title: title,
      sub: sub,
      leading: leading,
      onTap: canTap ? () => onChanged!(!value) : null,
      trailing: UToggle(value: value, enabled: enabled, onChanged: onChanged),
    );
  }
}

class UActionRow extends StatelessWidget {
  final String title;
  final String sub;
  final String action;
  final VoidCallback? onTap;
  const UActionRow({
    Key? key,
    required this.title,
    this.sub = '',
    required this.action,
    this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return URow(
      title: title,
      sub: sub,
      onTap: onTap,
      trailing: USmallButton(text: action, onTap: onTap),
    );
  }
}

class USelectRow extends StatelessWidget {
  final String title;
  final String sub;
  final List<String> values;
  final List<String> labels;
  final String value;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  const USelectRow({
    Key? key,
    required this.title,
    this.sub = '',
    required this.values,
    required this.labels,
    required this.value,
    this.enabled = true,
    this.onChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final idx = values.indexOf(value);
    final label = labels.isNotEmpty ? labels[idx >= 0 ? idx : 0] : '';
    final ok = enabled && onChanged != null && values.isNotEmpty;
    return URow(
      title: title,
      sub: sub,
      trailing: PopupMenuButton<String>(
        tooltip: '',
        padding: EdgeInsets.zero,
        enabled: ok,
        position: PopupMenuPosition.under,
        onSelected: (v) => onChanged?.call(v),
        itemBuilder: (_) => [
          for (var i = 0; i < values.length; i++)
            PopupMenuItem<String>(
              value: values[i],
              height: 34,
              child: Text(labels[i],
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: values[i] == value
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: values[i] == value ? kUSetAccent : kUSetTitle)),
            ),
        ],
        child: Container(
          height: 30,
          constraints: const BoxConstraints(maxWidth: 200, minWidth: 72),
          padding: const EdgeInsets.only(left: 10, right: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F3F5),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        color: ok ? kUSetTitle : const Color(0xFF9A9A9A))),
              ),
              const SizedBox(width: 2),
              Icon(Icons.expand_more,
                  size: 16, color: ok ? const Color(0xFF7A7A7A) : kUSetSub),
            ],
          ),
        ),
      ),
    );
  }
}

class UOptSwitchRow extends StatelessWidget {
  final String title;
  final String sub;
  final String bindKey;
  final bool isServer;
  final bool reverse;
  final bool enabled;
  final bool? fakeValue;
  final ValueChanged<bool>? afterChange;
  final VoidCallback? onChanged;
  const UOptSwitchRow({
    Key? key,
    required this.title,
    this.sub = '',
    required this.bindKey,
    this.isServer = true,
    this.reverse = false,
    this.enabled = true,
    this.fakeValue,
    this.afterChange,
    this.onChanged,
  }) : super(key: key);

  bool _read() => isServer
      ? mainGetBoolOptionSync(bindKey)
      : mainGetLocalBoolOptionSync(bindKey);

  @override
  Widget build(BuildContext context) {
    var value = _read();
    if (reverse) value = !value;
    var on = enabled;
    if (fakeValue != null) {
      value = fakeValue!;
      on = false;
    }
    final fixed = isOptionFixed(bindKey);
    final can = on && !fixed && fakeValue == null;
    return USwitchRow(
      title: title,
      sub: sub,
      value: value,
      enabled: on && !fixed,
      onChanged: can
          ? (v) async {
              final opt = reverse ? !v : v;
              if (isServer) {
                await mainSetBoolOption(bindKey, opt);
              } else {
                await mainSetLocalBoolOption(bindKey, opt);
              }
              afterChange?.call(_read());
              onChanged?.call();
            }
          : null,
    );
  }
}

class UIntApplyRow extends StatefulWidget {
  final String title;
  final String bindKey;
  final String hint;
  final bool enabled;
  final bool digitsOnly;
  final VoidCallback? onApplied;
  const UIntApplyRow({
    Key? key,
    required this.title,
    required this.bindKey,
    required this.hint,
    this.enabled = true,
    this.digitsOnly = true,
    this.onApplied,
  }) : super(key: key);

  @override
  State<UIntApplyRow> createState() => _UIntApplyRowState();
}

class _UIntApplyRowState extends State<UIntApplyRow> {
  late final TextEditingController _c;
  bool _dirty = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: bind.mainGetOptionSync(key: widget.bindKey));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_busy) return;
    setState(() => _busy = true);
    await bind.mainSetOption(key: widget.bindKey, value: _c.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _dirty = false;
    });
    widget.onApplied?.call();
  }

  @override
  Widget build(BuildContext context) {
    final fixed = isOptionFixed(widget.bindKey);
    final can = widget.enabled && !fixed;
    final applyOn = can && _dirty && !_busy;
    return URow(
      title: widget.title,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE3E5E8)),
            ),
            child: TextField(
              controller: _c,
              enabled: can,
              keyboardType: TextInputType.number,
              inputFormatters: widget.digitsOnly
                  ? [FilteringTextInputFormatter.digitsOnly]
                  : null,
              onChanged: (_) {
                if (!_dirty) setState(() => _dirty = true);
              },
              style: const TextStyle(fontSize: 13, color: kUSetTitle),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle:
                    const TextStyle(fontSize: 13, color: Color(0xFFABABAB)),
                border: InputBorder.none,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              ),
            ),
          ),
          const SizedBox(width: 8),
          USmallButton(text: '应用', onTap: applyOn ? _apply : null),
        ],
      ),
    );
  }
}
