import 'package:anywhere/bridge/types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a Core error reads as its code and message, not the class name', () {
    const err = FfiError(code: 'protocol', message: 'herdr-core is not running');
    expect('$err', '[protocol] herdr-core is not running');
  });
}
