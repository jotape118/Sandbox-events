import 'dart:math';

final Random _rnd = Random.secure();

String uuidV4() {
  final bytes = List<int>.generate(16, (_) => _rnd.nextInt(256));

  // RFC 4122 v4
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  String hex(int v) => v.toRadixString(16).padLeft(2, '0');
  final b = bytes.map(hex).join();

  return '${b.substring(0, 8)}-'
      '${b.substring(8, 12)}-'
      '${b.substring(12, 16)}-'
      '${b.substring(16, 20)}-'
      '${b.substring(20, 32)}';
}
