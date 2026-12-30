import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rf_uangku/sync.dart';

void main() {
  test('galat DNS login Google ditampilkan sebagai pesan yang dapat ditindaklanjuti', () {
    const raw = "ClientException with SocketException: Failed host lookup: "
        "'yhpqojwgxwlhlqclqcig.supabase.co' (OS Error: No address associated with hostname, "
        'errno = 7), uri=https://yhpqojwgxwlhlqclqcig.supabase.co/auth/v1/user';
    final message = friendlyNetworkError(Exception(raw),
        host: 'yhpqojwgxwlhlqclqcig.supabase.co');
    expect(message, contains('yhpqojwgxwlhlqclqcig.supabase.co'));
    expect(message, contains('Private DNS'));
    expect(message, isNot(contains('ClientException')));
    expect(message, isNot(contains('SocketException')));
    expect(message, isNot(contains('errno')));
  });

  test('SocketException langsung menghasilkan pesan yang sama', () {
    final message = friendlyNetworkError(
      const SocketException('No address associated with hostname'),
      host: 'example.supabase.co',
    );
    expect(message, contains('example.supabase.co'));
    expect(message, isNot(contains('OS Error')));
  });
}
