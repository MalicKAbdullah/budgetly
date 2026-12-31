import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';

typedef _Allocate = Pointer<Uint8> Function(int);

/// Runs the enclosing group as a device in [zone] would, whatever zone the
/// machine is in, by setting the C library's `TZ` for this test process.
void useTimeZone(String zone) {
  final libc = DynamicLibrary.process();
  final allocate = libc
      .lookupFunction<Pointer<Uint8> Function(IntPtr), _Allocate>('malloc');
  final set = libc
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Pointer<Uint8>, Int32),
        int Function(Pointer<Uint8>, Pointer<Uint8>, int)
      >('setenv');
  final unset = libc
      .lookupFunction<
        Int32 Function(Pointer<Uint8>),
        int Function(Pointer<Uint8>)
      >('unsetenv');
  final get = libc
      .lookupFunction<
        Pointer<Uint8> Function(Pointer<Uint8>),
        Pointer<Uint8> Function(Pointer<Uint8>)
      >('getenv');
  final apply = libc.lookupFunction<Void Function(), void Function()>('tzset');

  // Never freed: a handful of short strings for the life of the test process.
  Pointer<Uint8> text(String value) {
    final pointer = allocate(value.length + 1);
    pointer.asTypedList(value.length + 1)
      ..setAll(0, value.codeUnits)
      ..[value.length] = 0;
    return pointer;
  }

  String? previous;
  setUpAll(() {
    final current = get(text('TZ'));
    if (current != nullptr) {
      var length = 0;
      while (current[length] != 0) {
        length++;
      }
      previous = String.fromCharCodes(current.asTypedList(length));
    }
    set(text('TZ'), text(zone), 1);
    apply();
  });
  tearDownAll(() {
    final before = previous;
    before == null ? unset(text('TZ')) : set(text('TZ'), text(before), 1);
    apply();
  });
}
