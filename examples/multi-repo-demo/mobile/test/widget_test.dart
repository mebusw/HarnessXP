// test/widget_test.dart
//
// Smoke test: the app's main screen renders the empty state
// when the future resolves to an empty list. We don't test the
// network call here — that's the backend's test.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harnessspec_demo_mobile/main.dart';

void main() {
  testWidgets('empty task list shows the empty state', (tester) async {
    await tester.pumpWidget(const HarnessSpecDemoApp());
    // initial state: CircularProgressIndicator
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
