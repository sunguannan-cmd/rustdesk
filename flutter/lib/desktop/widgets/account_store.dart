import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

/// 内部用的「成员」。
///
/// 只做身份识别与设备授权两件事：谁在用、能连哪台。
/// 不做注册、不做找回密码 —— 账号一律由管理员开通，密码忘了由管理员重置。
class Member {
  Member({
    required this.id,
    required this.name,
    required this.role,
    required this.salt,
    required this.hash,
    this.disabled = false,
    Set<String>? peers,
    int? createdAt,
  })  : peers = peers ?? <String>{},
        createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  final String id;
  String name;

  /// 'admin' | 'member'
  String role;
  String salt;
  String hash;
  bool disabled;

  /// 允许连接的设备 id。管理员不受限，这里空着即可。
  Set<String> peers;
  int createdAt;

  bool get isAdmin => role == 'admin';
  String get roleLabel => isAdmin ? '管理员' : '成员';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'salt': salt,
        'hash': hash,
        'disabled': disabled,
        'peers': peers.toList(),
        'createdAt': createdAt,
      };

  static Member fromJson(Map<String, dynamic> j) => Member(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        role: '${j['role'] ?? 'member'}',
        salt: '${j['salt'] ?? ''}',
        hash: '${j['hash'] ?? ''}',
        disabled: j['disabled'] == true,
        peers: ((j['peers'] as List?) ?? const []).map((e) => '$e').toSet(),
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
}

/// 密码哈希：加盐 + 多轮 sha256。
///
/// 这是本地单机账号，文件就在用户自己的机器上，目标只是「别让明文密码躺在
/// 磁盘上」，不追求抗离线爆破到极致，所以不引额外的 KDF 依赖。
String hashPassword(String password, String salt) {
  // 注意类型：utf8.encode 返回 Uint8List，而 Digest.bytes 是 List<int>，
  // 直接 `var bytes = utf8.encode(...)` 再回填会编译不过（Uint8List ← List<int>）。
  // 这里显式用 List<int> 承接，编译期就不会再挑类型。
  List<int> bytes = List<int>.from(utf8.encode('$salt:$password'));
  for (var i = 0; i < 12000; i++) {
    bytes = sha256.convert(bytes).bytes;
  }
  return base64Url.encode(bytes);
}

String newSalt() {
  final r = Random.secure();
  return base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
}

String newId() {
  final r = Random.secure();
  final tail = List<int>.generate(8, (_) => r.nextInt(256));
  return '${DateTime.now().millisecondsSinceEpoch.toRadixString(16)}-'
      '${base64Url.encode(tail).replaceAll('=', '')}';
}

class AccountStore {
  static final AccountStore instance = AccountStore._();
  AccountStore._();

  static const _fileName = 'uistyle_accounts.json';

  /// 全部成员。成员数很少（内部使用），直接整表读进来，不做分页与查询优化。
  final members = <Member>[].obs;

  /// 当前登录的人；null 表示未登录。
  final current = Rxn<Member>();

  /// 是否已经尝试过读取本地账号文件。
  final loaded = false.obs;

  File? _file;

  bool get isEmpty => members.isEmpty;

  Future<File> _fileRef() async {
    if (_file != null) return _file!;
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _file = File('${dir.path}/$_fileName');
    return _file!;
  }

  Future<void> load() async {
    try {
      final f = await _fileRef();
      if (await f.exists()) {
        final txt = await f.readAsString();
        if (txt.trim().isNotEmpty) {
          final raw = jsonDecode(txt);
          if (raw is List) {
            members.assignAll(
                raw.whereType<Map>().map((e) => Member.fromJson(e.cast<String, dynamic>())));
          }
        }
      }
    } catch (e) {
      debugPrint('account load failed: $e');
    } finally {
      loaded.value = true;
    }
  }

  Future<void> _persist() async {
    try {
      final f = await _fileRef();
      final txt = jsonEncode(members.map((m) => m.toJson()).toList());
      await f.writeAsString(txt, flush: true);
    } catch (e) {
      debugPrint('account save failed: $e');
    }
  }

  Member? findByName(String name) {
    final n = name.trim().toLowerCase();
    for (final m in members) {
      if (m.name.trim().toLowerCase() == n) return m;
    }
    return null;
  }

  Member? findById(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// 首次使用：建管理员并直接登录。
  Future<String?> createAdmin(String name, String password) async {
    if (members.isNotEmpty) return '已经有管理员了';
    final n = name.trim();
    if (n.isEmpty) return '请填写姓名或工号';
    if (password.length < 6) return '密码至少 6 位';
    final salt = newSalt();
    final m = Member(
      id: newId(),
      name: n,
      role: 'admin',
      salt: salt,
      hash: hashPassword(password, salt),
    );
    members.add(m);
    await _persist();
    current.value = m;
    return null;
  }

  Future<String?> addMember(String name, String password,
      {String role = 'member'}) async {
    final n = name.trim();
    if (n.isEmpty) return '请填写姓名或工号';
    if (findByName(n) != null) return '这个姓名已经存在';
    if (password.length < 6) return '密码至少 6 位';
    final salt = newSalt();
    members.add(Member(
      id: newId(),
      name: n,
      role: role,
      salt: salt,
      hash: hashPassword(password, salt),
    ));
    await _persist();
    return null;
  }

  /// 登录成功返回 null，失败返回给界面用的提示。
  Future<String?> login(String name, String password) async {
    final m = findByName(name);
    if (m == null) return '没有这个账号';
    if (m.disabled) return '账号已停用，请联系管理员';
    if (hashPassword(password, m.salt) != m.hash) return '密码不对';
    current.value = m;
    return null;
  }

  void logout() {
    current.value = null;
  }

  Future<void> setDisabled(Member m, bool disabled) async {
    m.disabled = disabled;
    if (disabled && current.value?.id == m.id) {
      current.value = null;
    }
    members.refresh();
    await _persist();
  }

  Future<String?> resetPassword(Member m, String password) async {
    if (password.length < 6) return '密码至少 6 位';
    m.salt = newSalt();
    m.hash = hashPassword(password, m.salt);
    members.refresh();
    await _persist();
    return null;
  }

  Future<void> rename(Member m, String name) async {
    final n = name.trim();
    if (n.isEmpty || findByName(n) != null && m.name.trim().toLowerCase() != n.toLowerCase()) {
      return;
    }
    m.name = n;
    members.refresh();
    await _persist();
  }

  Future<void> setGrants(Member m, Set<String> peers) async {
    m.peers
      ..clear()
      ..addAll(peers);
    members.refresh();
    await _persist();
  }

  /// 当前登录的人能不能连这台设备。管理员不受限。
  bool canConnect(String peerId) {
    final m = current.value;
    if (m == null) return false;
    if (m.isAdmin) return true;
    return m.peers.contains(peerId);
  }
}

final accountStore = AccountStore.instance;
