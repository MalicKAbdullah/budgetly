import 'dart:typed_data';

import 'package:budgetly/src/core/storage/vault_file.dart';
import 'package:budgetly/src/features/capture/capture_service.dart';
import 'package:core_storage/core_storage.dart';

class MemoryVaultFile implements IVaultFile {
  Uint8List? bytes;
  int writes = 0;
  bool failWrites = false;

  @override
  Future<Uint8List?> read() async => bytes;

  @override
  Future<void> write(Uint8List value) async {
    if (failWrites) throw StateError('disk full');
    writes++;
    bytes = value;
  }
}

class MemorySecureStorage implements ISecureStorage {
  final _map = <String, String>{};

  @override
  Future<void> write({required String key, required String value}) async =>
      _map[key] = value;

  @override
  Future<String?> read({required String key}) async => _map[key];

  @override
  Future<void> delete({required String key}) async => _map.remove(key);

  @override
  Future<void> deleteAll() async => _map.clear();

  @override
  Future<Map<String, String>> readAll() async => Map.of(_map);
}

class FakeCaptureService implements CaptureService {
  List<String> queue = [];
  bool? available;

  @override
  bool get supported => true;

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<void> setAvailable(bool value) async => available = value;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<String>> getPending() async => List.of(queue);

  @override
  Future<void> remove(List<String> saved) async =>
      queue = queue.where((text) => !saved.contains(text)).toList();
}
