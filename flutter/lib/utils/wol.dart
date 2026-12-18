import 'dart:io';
import 'dart:typed_data';

/// 远程开机（Wake-on-LAN）：向局域网广播魔术包。
///
/// 只在主控端与被控端处于同一局域网时有效；跨网需要路由器做端口转发或
/// 由同网段的另一台在线设备代为发送。
Future<void> sendWakeOnLan(
  String mac, {
  String broadcast = '255.255.255.255',
}) async {
  final clean = mac.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
  if (clean.length != 12) {
    throw const FormatException('MAC 地址格式不正确（示例：AA:BB:CC:DD:EE:FF）');
  }
  final macBytes = <int>[];
  for (var i = 0; i < 12; i += 2) {
    macBytes.add(int.parse(clean.substring(i, i + 2), radix: 16));
  }
  final payload = Uint8List(6 + 16 * 6);
  payload.fillRange(0, 6, 0xFF);
  for (var i = 0; i < 16; i++) {
    payload.setRange(6 + i * 6, 6 + (i + 1) * 6, macBytes);
  }
  final target = InternetAddress(broadcast.trim().isEmpty
      ? '255.255.255.255'
      : broadcast.trim());
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  socket.broadcastEnabled = true;
  try {
    // 常见 WOL 端口：9（udp）、7（echo）
    socket.send(payload, target, 9);
    socket.send(payload, target, 7);
  } finally {
    socket.close();
  }
}
