import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/ui/widgets/gamepad_hints.dart';

void main() {
  testWidgets('提示随手柄输入出现，最后一次输入五秒后消失', (tester) async {
    final activity = GamepadHintActivity();
    addTearDown(activity.dispose);
    const message = 'A 开始游戏 · X 详情';
    await tester.pumpWidget(
      MaterialApp(
        home: GamepadHints(activity: activity, message: message),
      ),
    );
    expect(find.text(message), findsNothing);
    activity.show();
    await tester.pump();
    expect(find.text(message), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    activity.show();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(message), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(message), findsNothing);

    activity.show();
    await tester.pump();
    activity.hide();
    await tester.pump();
    expect(find.text(message), findsNothing);
  });
}
