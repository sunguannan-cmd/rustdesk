#!/usr/bin/env bash
# uistyle 2026-12-23: 消除 macOS 子窗口连接时「闪一下」。
#
# 上游 desktop_multi_window 的 macOS 实现有三处会造成可见闪烁：
#   1. 窗口以 480x270 系统浅灰白底创建后才由 Flutter 画成黑色画布；
#   2. setFrame 写死 animate: true，窗口从 480x270 动画放大到目标尺寸；
#   3. showTitleBar(false) 把背景设成 clear，透明标题栏露出白底。
# 同时 Windows 分支已有 setInitBackgroundColor，macOS 未实现。
#
# 本脚本在 flutter pub get 后、Xcode 编译前补丁 pub cache 里的 Swift 源码：
#   - 初始黑底 + 不透明，新增 setInitBackgroundColor 通道；
#   - setFrame 改为 display: true, animate: false；
#   - 支持从 createWindow 的 JSON 参数读取 _init_frame 直接按目标尺寸创建窗口；
#   - showTitleBar(false) 保持初始背景色而非 clear。
# 幂等：重复执行不会二次插入。
set -euo pipefail

PLUGIN_DIR="${1:-}"
if [[ -z "$PLUGIN_DIR" ]]; then
  # 优先从 package_config.json 定位，避免 pub cache 路径随版本变化。
  CONFIG="$(cd "$(dirname "$0")/../.." && pwd)/flutter/.dart_tool/package_config.json"
  if [[ -f "$CONFIG" ]]; then
    PLUGIN_DIR="$(python3 - "$CONFIG" <<'PY'
import json, os, sys
cfg = json.load(open(sys.argv[1]))
for p in cfg.get('packages', []):
    if p.get('name') == 'desktop_multi_window':
        root = p.get('rootUri', '')
        if root.startswith('file://'):
            root = root[7:]
        print(os.path.normpath(os.path.join(os.path.dirname(sys.argv[1]), root)))
        break
PY
)"
  fi
fi
if [[ -z "$PLUGIN_DIR" || ! -d "$PLUGIN_DIR/macos/Classes" ]]; then
  echo "patch_macos_multi_window: cannot locate desktop_multi_window/macos/Classes" >&2
  exit 1
fi

CLASSES="$PLUGIN_DIR/macos/Classes"
python3 - "$CLASSES" <<'PY'
import os, sys
classes = sys.argv[1]

def patch(name, pairs):
    path = os.path.join(classes, name)
    text = open(path, encoding='utf-8').read()
    for old, new in pairs:
        if new in text:
            continue
        if old not in text:
            raise SystemExit('patch anchor missing in %s: %r' % (name, old[:80]))
        text = text.replace(old, new, 1)
    open(path, 'w', encoding='utf-8').write(text)
    print('patched', name)

patch('FlutterWindow.swift', [
    (
        '  public var _isMaximized: Bool = false\n',
        '  public var _isMaximized: Bool = false\n'
        '  public var initBackgroundColor: NSColor = .black\n\n'
        '  func setInitBackgroundColor(r: Int, g: Int, b: Int, a: Int) {\n'
        '    let color = NSColor(calibratedRed: CGFloat(r) / 255.0,\n'
        '                        green: CGFloat(g) / 255.0,\n'
        '                        blue: CGFloat(b) / 255.0,\n'
        '                        alpha: CGFloat(a) / 255.0)\n'
        '    initBackgroundColor = color\n'
        '    window.backgroundColor = color\n'
        '    window.isOpaque = a >= 255\n'
        '    window.contentView?.wantsLayer = true\n'
        '    window.contentView?.layer?.backgroundColor = color.cgColor\n'
        '  }\n',
    ),
    (
        '      window.backgroundColor = NSColor.clear\n',
        '      window.backgroundColor = initBackgroundColor\n',
    ),
    (
        '    window.setFrame(frame, display: false, animate: true)\n',
        '    // uistyle: 关掉 480x270 -> 目标尺寸的缩放动画，开窗不再跳动。\n'
        '    window.setFrame(frame, display: true, animate: false)\n',
    ),
    (
        '    windowId = id\n'
        '    window = FlutterWindowInner(\n'
        '      contentRect: NSRect(x: 0, y: 0, width: 480, height: 270),\n',
        '    windowId = id\n'
        '    // uistyle: 若主窗口已算好目标 frame，直接以最终尺寸创建，避免先白闪再跳。\n'
        '    var initialRect = NSRect(x: 0, y: 0, width: 480, height: 270)\n'
        '    if let data = arguments.data(using: .utf8),\n'
        '       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],\n'
        '       let f = obj["_init_frame"] as? [String: Any],\n'
        '       let l = f["l"] as? Double, let t = f["t"] as? Double,\n'
        '       let w = f["w"] as? Double, let h = f["h"] as? Double,\n'
        '       w > 0, h > 0 {\n'
        '      initialRect = NSRect(x: l, y: t, width: w, height: h)\n'
        '      initialRect.topLeft.x = l\n'
        '      initialRect.topLeft.y = t\n'
        '    }\n'
        '    window = FlutterWindowInner(\n'
        '      contentRect: initialRect,\n',
    ),
    (
        '    window.titleVisibility = .hidden\n'
        '    window.titlebarAppearsTransparent = true\n',
        '    window.titleVisibility = .hidden\n'
        '    window.titlebarAppearsTransparent = true\n'
        '    // uistyle: 先铺黑底，Flutter 首帧前不会露出系统浅灰白底。\n'
        '    window.backgroundColor = NSColor.black\n'
        '    window.isOpaque = true\n',
    ),
])

patch('MultiWindowManager.swift', [
    (
        '  func show(windowId: Int64) {\n',
        '  func setInitBackgroundColor(windowId: Int64, arguments: [String: Any?]) {\n'
        '    guard let window = windows[windowId] else { return }\n'
        '    let a = arguments["a"] as? Int ?? 255\n'
        '    let r = arguments["r"] as? Int ?? 0\n'
        '    let g = arguments["g"] as? Int ?? 0\n'
        '    let b = arguments["b"] as? Int ?? 0\n'
        '    window.setInitBackgroundColor(r: r, g: g, b: b, a: a)\n'
        '  }\n\n'
        '  func show(windowId: Int64) {\n',
    ),
])

patch('FlutterMultiWindowPlugin.swift', [
    (
        '    case "show":\n',
        '    case "setInitBackgroundColor":\n'
        '      let arguments = call.arguments as! [String: Any?]\n'
        '      let windowId = arguments["windowId"] as! Int64\n'
        '      MultiWindowManager.shared.setInitBackgroundColor(windowId: windowId, arguments: arguments)\n'
        '      result(nil)\n'
        '    case "show":\n',
    ),
])
PY
