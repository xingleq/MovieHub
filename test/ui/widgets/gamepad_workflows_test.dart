import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/core/system/platform_services.dart';
import 'package:moviehub/theme/app_theme.dart';
import 'package:moviehub/ui/widgets/gamepad_actions.dart';
import 'package:moviehub/ui/widgets/gamepad_keyboard.dart';
import 'package:moviehub/ui/widgets/local_path_picker.dart';

class _Locations implements FileLocations {
  const _Locations(this.path);

  final String path;

  @override
  Future<List<FileLocation>> roots() async => [(label: '测试磁盘', path: path)];
}

void main() {
  testWidgets('屏幕键盘能定位并编辑真实的密码输入框', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: TextField(
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            controller: controller,
            onChanged: (value) => changed = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final editor = gamepadEditorOf(FocusManager.instance.primaryFocus!);
    expect(editor, isNotNull);
    unawaited(editWithGamepad(editor!.context, editor));
    await tester.pumpAndSettle();
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    expect(find.text('••••│'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus!.context!;
    Actions.maybeInvoke(focused, const GamepadSubmitIntent());
    await tester.pumpAndSettle();
    expect(controller.text, '1234');
    expect(changed, '1234');
  });

  testWidgets('拼音选字可写入文本结果', (tester) async {
    await tester.runAsync(
      () => rootBundle.loadString('assets/input/pinyin.json'),
    );
    var result = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final value = await showDialog<TextEditingValue>(
                  context: context,
                  builder: (_) =>
                      const GamepadKeyboard(value: TextEditingValue()),
                );
                result = value?.text ?? '';
              },
              child: const Text('测试输入'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('测试输入'));
    await tester.pumpAndSettle();
    for (final label in ['拼音', 'm', 'a']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final candidate = find.text('马');
    for (
      var attempt = 0;
      attempt < 20 && candidate.evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }
    for (final label in ['马', '完成']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(result, '马');
  });

  testWidgets('文件选择器只列出选定类型并可直接确认', (tester) async {
    final root = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('moviehub-path-');
      await File('${dir.path}/卡包.ZIP').create();
      await File('${dir.path}/其他.txt').create();
      return dir;
    });
    addTearDown(() => root!.delete(recursive: true));
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await showDialog<String>(
                  context: context,
                  builder: (_) => LocalPathPicker(
                    title: '选择卡包',
                    locations: _Locations(root!.path),
                    extensions: const {'.zip'},
                  ),
                );
              },
              child: const Text('测试选择'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('测试选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试磁盘'));
    final zip = find.text('卡包.ZIP');
    for (var attempt = 0; attempt < 20 && zip.evaluate().isEmpty; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 16)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('其他.txt'), findsNothing);
    await tester.tap(zip);
    await tester.pumpAndSettle();
    expect(selected, endsWith('卡包.ZIP'));
  });
}
