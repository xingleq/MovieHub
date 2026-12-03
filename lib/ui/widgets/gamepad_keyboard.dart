import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import 'gamepad_actions.dart';
import 'jelly_button.dart';

EditableTextState? gamepadEditorOf(FocusNode focus) {
  final context = focus.context;
  final editor = context != null && context.mounted
      ? context.findAncestorStateOfType<EditableTextState>()
      : null;
  return editor != null &&
          editor.widget.focusNode == focus &&
          !editor.widget.readOnly
      ? editor
      : null;
}

Future<void> editWithGamepad(
  BuildContext context,
  EditableTextState field,
) async {
  final editor = field.widget;
  final numeric = editor.keyboardType.index == TextInputType.number.index;
  final value = await showDialog<TextEditingValue>(
    context: context,
    builder: (_) => GamepadKeyboard(
      value: editor.controller.value,
      obscure: editor.obscureText,
      numeric: numeric,
    ),
  );
  if (value != null && field.mounted && !field.widget.readOnly) {
    field.userUpdateTextEditingValue(value, SelectionChangedCause.keyboard);
    field.widget.focusNode.requestFocus();
  }
}

enum _Layout { english, pinyin, symbols }

Future<Map<String, String>>? _pinyin;

Future<Map<String, String>> _loadPinyin() => _pinyin ??= rootBundle
    .loadString('assets/input/pinyin.json')
    .then((source) => Map<String, String>.from(jsonDecode(source) as Map));

class GamepadKeyboard extends StatefulWidget {
  const GamepadKeyboard({
    super.key,
    required this.value,
    this.obscure = false,
    this.numeric = false,
  });

  final TextEditingValue value;
  final bool obscure;
  final bool numeric;

  @override
  State<GamepadKeyboard> createState() => _GamepadKeyboardState();
}

class _GamepadKeyboardState extends State<GamepadKeyboard> {
  static const _candidatePageSize = 8;
  static const _letters = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
  static const _symbols = [
    '1234567890',
    r'!@#$%^&*()',
    '-_=+[]{}',
    r'\|;:'
        "'"
        r'".,<>',
    r'/?`~。！？、',
  ];

  late var _value = widget.value.selection.isValid
      ? widget.value.copyWith(composing: TextRange.empty)
      : TextEditingValue(
          text: widget.value.text,
          selection: TextSelection.collapsed(offset: widget.value.text.length),
        );
  late var _layout = widget.numeric ? _Layout.symbols : _Layout.english;
  var _uppercase = false;
  var _syllable = '';
  var _page = 0;

  void _edit(String text, {bool delete = false}) {
    final selection = _value.selection;
    var start = selection.start;
    final end = selection.end;
    if (delete && selection.isCollapsed && start > 0) {
      start -= _characterLengthBefore(_value.text, start);
    }
    setState(() {
      _value = TextEditingValue(
        text: _value.text.replaceRange(start, end, text),
        selection: TextSelection.collapsed(offset: start + text.length),
      );
      _syllable = '';
      _page = 0;
    });
  }

  static int _characterLengthBefore(String text, int offset) {
    final last = text.codeUnitAt(offset - 1);
    return offset > 1 && last >= 0xDC00 && last <= 0xDFFF ? 2 : 1;
  }

  void _moveCaret(int direction) {
    if (_syllable.isNotEmpty) {
      return;
    }
    final selection = _value.selection;
    final text = _value.text;
    var offset = direction < 0 ? selection.start : selection.end;
    if (selection.isCollapsed) {
      if (direction < 0 && offset > 0) {
        offset -= _characterLengthBefore(text, offset);
      } else if (direction > 0 && offset < text.length) {
        final next = text.codeUnitAt(offset);
        offset += next >= 0xD800 && next <= 0xDBFF ? 2 : 1;
      }
    }
    setState(() {
      _value = _value.copyWith(
        selection: TextSelection.collapsed(offset: offset),
      );
    });
  }

  void _press(String letter) {
    if (_layout == _Layout.pinyin) {
      if (_syllable.length < 6) {
        setState(() {
          _syllable += letter;
          _page = 0;
        });
      }
    } else {
      _edit(letter);
    }
  }

  void _erase() {
    if (_syllable.isNotEmpty) {
      setState(() {
        _syllable = _syllable.substring(0, _syllable.length - 1);
        _page = 0;
      });
    } else {
      _edit('', delete: true);
    }
  }

  void _finish() {
    if (_syllable.isEmpty) {
      Navigator.pop(context, _value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final preview = widget.obscure
        ? List.filled(_value.text.runes.length, '•').join()
        : _value.text;
    final caret = widget.obscure
        ? _value.text.substring(0, _value.selection.end).runes.length
        : _value.selection.end;
    final rows = _layout == _Layout.symbols
        ? _symbols
        : _uppercase && _layout == _Layout.english
        ? _letters.map((row) => row.toUpperCase())
        : _letters;
    return Actions(
      actions: {
        GamepadSubmitIntent: CallbackAction<GamepadSubmitIntent>(
          onInvoke: (_) {
            _finish();
            return null;
          },
        ),
        GamepadCaretIntent: CallbackAction<GamepadCaretIntent>(
          onInvoke: (intent) {
            _moveCaret(intent.offset);
            return null;
          },
        ),
      },
      child: AlertDialog(
        title: const Text('屏幕键盘'),
        scrollable: true,
        content: SizedBox(
          width: 640,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + 2,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: tokens.cardBorder, width: 1.5),
                ),
                child: Text(
                  '${preview.substring(0, caret)}│${preview.substring(caret)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.xs + 2,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final (layout, label) in const [
                    (_Layout.english, '英文'),
                    (_Layout.pinyin, '拼音'),
                    (_Layout.symbols, '数字和符号'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: layout == _layout,
                      onSelected: (_) => setState(() {
                        _layout = layout;
                        _syllable = '';
                        _page = 0;
                      }),
                    ),
                  if (_layout == _Layout.english)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                      ),
                      onPressed: () => setState(() => _uppercase = !_uppercase),
                      child: Text(_uppercase ? '切换小写' : '切换大写'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_layout == _Layout.pinyin) ...[
                _candidates(),
                const SizedBox(height: AppSpacing.sm),
              ],
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = (constraints.maxWidth - 9 * AppSpacing.xs) / 10;
                  return Column(
                    children: [
                      for (final (row, letters) in rows.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final (column, rune) in letters.runes.indexed)
                                SizedBox(
                                  width: width,
                                  child: OutlinedButton(
                                    autofocus: row == 0 && column == 0,
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: tokens.surfaceVariant,
                                      foregroundColor: tokens.textPrimary,
                                      minimumSize: const Size(0, 42),
                                      padding: EdgeInsets.zero,
                                    ),
                                    onPressed: () =>
                                        _press(String.fromCharCode(rune)),
                                    child: Text(String.fromCharCode(rune)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  OutlinedButton(
                    onPressed: () => _moveCaret(-1),
                    child: const Text('光标左移'),
                  ),
                  OutlinedButton(
                    onPressed: () => _moveCaret(1),
                    child: const Text('光标右移'),
                  ),
                  OutlinedButton(onPressed: _erase, child: const Text('退格')),
                  if (_syllable.isEmpty)
                    OutlinedButton(
                      onPressed: () => _edit(' '),
                      child: const Text('空格'),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          if (_syllable.isEmpty)
            JellyButton(
              icon: Icons.check_rounded,
              label: '完成',
              onPressed: _finish,
            ),
        ],
      ),
    );
  }

  Widget _candidates() => FutureBuilder<Map<String, String>>(
    future: _loadPinyin(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('拼音字表暂时无法读取。');
      }
      if (_syllable.isEmpty) {
        return const Text('输入一个拼音音节后选字，ü 用 v 输入。');
      }
      final candidates = (snapshot.data?[_syllable] ?? '').runes.toList();
      final start = _page * _candidatePageSize;
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(_syllable),
          if (_page > 0)
            IconButton(
              tooltip: '上一页候选字',
              onPressed: () => setState(() => _page--),
              icon: const Icon(Icons.chevron_left),
            ),
          for (final rune in candidates.skip(start).take(_candidatePageSize))
            TextButton(
              onPressed: () => _edit(String.fromCharCode(rune)),
              child: Text(String.fromCharCode(rune)),
            ),
          if (start + _candidatePageSize < candidates.length)
            IconButton(
              tooltip: '下一页候选字',
              onPressed: () => setState(() => _page++),
              icon: const Icon(Icons.chevron_right),
            ),
        ],
      );
    },
  );
}
