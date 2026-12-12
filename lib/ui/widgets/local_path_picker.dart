import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/system/platform_services.dart';
import '../../theme/app_tokens.dart';
import 'gamepad_actions.dart';
import 'jelly_button.dart';
import 'message_banner.dart';

Future<String?> pickLocalPath(
  BuildContext context, {
  required String title,
  String? initialPath,
  Set<String> extensions = const {},
}) => showDialog<String>(
  context: context,
  builder: (_) => LocalPathPicker(
    title: title,
    initialPath: initialPath,
    extensions: extensions,
    locations: PlatformServices.instance.fileLocations,
  ),
);

class LocalPathPicker extends StatefulWidget {
  const LocalPathPicker({
    super.key,
    required this.title,
    required this.locations,
    this.initialPath,
    this.extensions = const {},
  });

  final String title;
  final FileLocations locations;
  final String? initialPath;
  final Set<String> extensions;

  @override
  State<LocalPathPicker> createState() => _LocalPathPickerState();
}

typedef _Entry = ({String name, String path, bool directory});

class _LocalPathPickerState extends State<LocalPathPicker> {
  final _pathInput = TextEditingController();
  var _entries = <_Entry>[];
  String? _directory;
  String? _error;
  var _loading = true;
  var _editingPath = false;
  var _load = 0;

  bool get _pickDirectory => widget.extensions.isEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_openInitial());
  }

  Future<void> _openInitial() async {
    final path = widget.initialPath;
    if (path == null || path.isEmpty) {
      await _open(null);
      return;
    }
    try {
      final type = await FileSystemEntity.type(path);
      final initial = switch (type) {
        FileSystemEntityType.directory => path,
        FileSystemEntityType.file => p.dirname(path),
        _ => null,
      };
      if (mounted) {
        await _open(initial);
      }
    } on FileSystemException {
      if (mounted) {
        await _open(null);
      }
    }
  }

  Future<void> _open(String? path) async {
    final request = ++_load;
    setState(() {
      _loading = true;
      _directory = path;
      _editingPath = false;
      _error = null;
      _entries = [];
    });
    try {
      final entries = path == null
          ? [
              for (final location in await widget.locations.roots())
                (name: location.label, path: location.path, directory: true),
            ]
          : await _list(path);
      if (mounted && request == _load) {
        setState(() => _entries = entries);
      }
    } catch (error) {
      if (mounted && request == _load) {
        setState(() => _error = '读取位置失败：$error');
      }
    } finally {
      if (mounted && request == _load) {
        setState(() => _loading = false);
      }
    }
  }

  Future<List<_Entry>> _list(String path) async {
    final entries = <_Entry>[];
    await for (final entry in Directory(path).list()) {
      if (entry is Directory || (entry is File && _matches(entry.path))) {
        entries.add((
          name: p.basename(entry.path),
          path: entry.path,
          directory: entry is Directory,
        ));
      }
    }
    entries.sort((a, b) {
      if (a.directory != b.directory) {
        return a.directory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  bool _matches(String path) =>
      !_pickDirectory &&
      widget.extensions.contains(p.extension(path).toLowerCase());

  void _back() {
    if (_editingPath) {
      setState(() => _editingPath = false);
    } else if (_directory case final String current) {
      final parent = p.dirname(current);
      unawaited(_open(p.equals(parent, current) ? null : parent));
    }
  }

  void _chooseDirectory() {
    if (_pickDirectory && !_loading && _error == null && _directory != null) {
      Navigator.pop(context, _directory);
    }
  }

  Future<void> _visitTypedPath() async {
    final entered = _pathInput.text.trim();
    if (!p.isAbsolute(entered)) {
      setState(() => _error = '请输入完整路径，例如 D:\\游戏。');
      return;
    }
    try {
      final path = p.normalize(entered);
      final type = await FileSystemEntity.type(path);
      if (!mounted) {
        return;
      }
      if (type == FileSystemEntityType.directory) {
        await _open(path);
      } else if (type == FileSystemEntityType.file && _matches(path)) {
        Navigator.pop(context, path);
      } else {
        setState(() => _error = '没有找到所需类型的文件或目录。');
      }
    } on FileSystemException catch (error) {
      if (mounted) {
        setState(() => _error = '读取路径失败：$error');
      }
    }
  }

  @override
  void dispose() {
    _pathInput.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      if (_editingPath || _directory != null)
        GamepadBackIntent: CallbackAction<GamepadBackIntent>(
          onInvoke: (_) {
            _back();
            return null;
          },
        ),
      if (_pickDirectory && !_editingPath)
        GamepadSubmitIntent: CallbackAction<GamepadSubmitIntent>(
          onInvoke: (_) {
            _chooseDirectory();
            return null;
          },
        ),
    },
    child: AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 640,
        height: 390,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppTokens.of(context).surfaceVariant,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppTokens.of(context).cardBorder),
              ),
              child: Text(
                _directory ?? '磁盘和常用位置',
                style: TextStyle(
                  color: AppTokens.of(context).textPrimary,
                  fontSize: 13,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (_directory != null && !_editingPath)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                    ),
                    onPressed: _back,
                    icon: const Icon(Icons.arrow_upward, size: 18),
                    label: const Text('上一级'),
                  ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                  ),
                  onPressed: () {
                    if (!_editingPath) {
                      _pathInput.text = _directory ?? '';
                    }
                    setState(() {
                      _editingPath = !_editingPath;
                      _error = null;
                    });
                  },
                  child: Text(_editingPath ? '返回浏览' : '输入路径'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_editingPath)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _pathInput,
                      autofocus: true,
                      decoration: const InputDecoration(labelText: '完整本地路径'),
                      onSubmitted: (_) => unawaited(_visitTypedPath()),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (_error case final String error) ...[
                      MessageBanner(icon: Icons.error_outline, message: error),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    FilledButton(
                      onPressed: () => unawaited(_visitTypedPath()),
                      child: const Text('前往路径'),
                    ),
                  ],
                ),
              )
            else if (_error case final String error)
              MessageBanner(icon: Icons.error_outline, message: error)
            else
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTokens.of(
                      context,
                    ).surfaceVariant.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppTokens.of(context).cardBorder),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _entries.isEmpty
                        ? const Center(child: Text('这里没有符合条件的文件。'))
                        : ListView.builder(
                            key: ValueKey(_directory),
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            itemCount: _entries.length,
                            itemBuilder: (context, index) {
                              final entry = _entries[index];
                              return ListTile(
                                autofocus: index == 0,
                                leading: Icon(
                                  entry.directory
                                      ? Icons.folder_outlined
                                      : Icons.insert_drive_file_outlined,
                                  color: entry.directory
                                      ? AppTokens.of(context).accent
                                      : AppTokens.of(context).textSecondary,
                                ),
                                title: Text(
                                  entry.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: entry.directory
                                    ? () => unawaited(_open(entry.path))
                                    : () => Navigator.pop(context, entry.path),
                              );
                            },
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        if (_pickDirectory &&
            !_editingPath &&
            !_loading &&
            _error == null &&
            _directory != null)
          JellyButton(
            icon: Icons.check_rounded,
            label: '选择当前目录',
            onPressed: _chooseDirectory,
          ),
      ],
    ),
  );
}
