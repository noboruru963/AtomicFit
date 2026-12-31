import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/services/rest_auto_open.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel('com.example.atomfit/rest_auto_open');

  test('native bridge consumes launch intent and forwards scheduling calls',
      () async {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'consumeRestEndIntent':
          return true;
        case 'hasOverlayPermission':
          return true;
        case 'requestOverlayPermission':
          return true;
        case 'autoOpenPermissionStatus':
          return <String, bool>{
            'notifications': true,
            'fullScreenIntent': false,
            'exactAlarm': true,
            'overlay': true,
          };
        default:
          return null;
      }
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final RestAutoOpen bridge = RestAutoOpen.instance;
    await bridge.init();

    expect(bridge.takePendingRestEnd(), isTrue);
    expect(bridge.takePendingRestEnd(), isFalse);
    expect(await bridge.hasOverlayPermission(), isTrue);
    expect(await bridge.requestOverlayPermission(), isTrue);

    await bridge.scheduleRestEnd(
      exercise: 'Lat pulldown',
      when: DateTime.utc(2026, 12, 31, 12),
    );
    final MethodCall scheduleCall = calls.firstWhere(
      (MethodCall call) => call.method == 'scheduleRestEnd',
    );
    final Map<Object?, Object?> args =
        scheduleCall.arguments as Map<Object?, Object?>;
    expect(args['exercise'], 'Lat pulldown');
    expect(
      args['whenMillis'],
      DateTime.utc(2026, 12, 31, 12).millisecondsSinceEpoch,
    );

    await bridge.cancelRestEnd();
    expect(
      calls.any((MethodCall call) => call.method == 'cancelRestEnd'),
      isTrue,
    );

    final Map<String, bool> status = await bridge.permissionStatus();
    expect(status['overlay'], isTrue);
    expect(status['fullScreenIntent'], isFalse);
  });
}
