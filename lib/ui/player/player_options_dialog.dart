import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';

class PlayerOption<T extends Object> {
  const PlayerOption(this.value, this.label);

  final T value;
  final String label;
}

Future<T?> showPlayerOptions<T extends Object>(
  BuildContext context, {
  required String title,
  required List<PlayerOption<T>> options,
  T? selected,
}) => showDialog<T>(
  context: context,
  builder: (_) =>
      _PlayerOptionsDialog(title: title, options: options, selected: selected),
);

class _PlayerOptionsDialog<T extends Object> extends StatefulWidget {
  const _PlayerOptionsDialog({
    required this.title,
    required this.options,
    this.selected,
  });

  final String title;
  final List<PlayerOption<T>> options;
  final T? selected;

  @override
  State<_PlayerOptionsDialog<T>> createState() =>
      _PlayerOptionsDialogState<T>();
}

class _PlayerOptionsDialogState<T extends Object>
    extends State<_PlayerOptionsDialog<T>> {
  static const _tileHeight = 54.0;
  static const _listHeight = 360.0;
  late final _selected = widget.options.indexWhere(
    (option) => option.value == widget.selected,
  );
  late final _scroll = ScrollController(
    initialScrollOffset: ((_selected - 2) * _tileHeight)
        .clamp(
          0.0,
          (widget.options.length * _tileHeight - _listHeight).clamp(
            0.0,
            double.infinity,
          ),
        )
        .toDouble(),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 500,
      height: _listHeight,
      child: widget.options.isEmpty
          ? const Center(child: Text('没有可选项目。'))
          : ListView.builder(
              controller: _scroll,
              itemExtent: _tileHeight,
              itemCount: widget.options.length,
              itemBuilder: (context, index) {
                final option = widget.options[index];
                return ListTile(
                  autofocus: index == (_selected < 0 ? 0 : _selected),
                  selected: index == _selected,
                  focusColor: AppTokens.of(
                    context,
                  ).accent.withValues(alpha: 0.18),
                  title: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(context, option.value),
                );
              },
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('返回'),
      ),
    ],
  );
}
