import 'package:flutter/foundation.dart';

import '../core/gacha/gacha_pack_store.dart';

class GachaPacksController extends ChangeNotifier {
  GachaPacksController({GachaPackStore? store})
    : _store = store ?? GachaPackStore();

  final GachaPackStore _store;
  var _library = GachaPackLibrary.builtIn();
  var _loading = true;
  var _importing = false;
  var _disposed = false;
  String? _error;

  GachaPackLibrary get library => _library;
  bool get loading => _loading;
  bool get importing => _importing;
  String? get error => _error;

  Future<void> load() async {
    try {
      _library = await _store.load();
    } catch (error) {
      _error = '读取卡包失败：${_describe(error)}';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> importZip(String path) async {
    if (_loading || _importing || _disposed) {
      return;
    }
    _importing = true;
    _error = null;
    notifyListeners();
    try {
      _library = await _store.importZip(path);
    } catch (error) {
      _error = '导入卡包失败：${_describe(error)}';
    } finally {
      _importing = false;
      notifyListeners();
    }
  }

  static Object _describe(Object error) =>
      error is FormatException ? error.message : error;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
