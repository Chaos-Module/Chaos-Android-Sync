import 'package:chaos_bandpack/chaos/session.dart';
import 'package:chaos_bandpack/chaos/session_scope.dart';
import 'package:chaos_bandpack/ui/screen/mi_wear_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class Paired extends ChaosSession {
  @override
  List<BandDevice> get devices => const [
        BandDevice(
            name: 'Xiaomi Smart Band 10 Pro', address: '00:11:22:33:44:55')
      ];
  @override
  Future<void> scan() async {}
}

void main() {
  test('只从带标签的日志字段提取 AuthKey', () {
    expect(
      extractMiAuthKey('serial=00112233445566778899aabbccddeeff'),
      isNull,
    );
    expect(
      extractMiAuthKey('"encrypt_key": "0xAABBCCDDEEFF00112233445566778899"'),
      'aabbccddeeff00112233445566778899',
    );
    expect(
      extractMiAuthKey('Auth-Key=11223344556677889900aabbccddeeff'),
      '11223344556677889900aabbccddeeff',
    );
  });

  const channel = MethodChannel('com.chaosstudio.sync/miwear');
  const codec = StandardMethodCodec();
  for (final ok in [true, false]) {
    testWidgets('原生连接校验和安装 $ok', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final session = Paired();
      addTearDown(session.dispose);
      tester.view.physicalSize = const Size(360, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      int? token;
      String? installed;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'connect') {
          token = call.arguments['token'] as int;
          expect((call.arguments['key'] as Uint8List).length, 16);
        }
        if (call.method == 'install')
          installed = call.arguments['edition'] as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> event(String stage, {bool stale = false}) async {
        await messenger.handlePlatformMessage(
            channel.name,
            codec.encodeMethodCall(MethodCall('event', {
              'token': token! + (stale ? 1 : 0),
              'stage': stage,
              'eligible': ok,
              'model': 'M2551B1',
              'product': 'miwear.watch.p67cn',
              'firmware': ok ? '3.101.043' : '4.103.053',
            })),
            (_) {});
        await tester.pump();
      }

      await tester.pumpWidget(MaterialApp(
          home: SessionScope(session: session, child: const MiWearScreen())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xiaomi Smart Band 10 Pro'));
      await tester.pumpAndSettle();
      expect(
          tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text('验证并连接'));
      await tester.pumpAndSettle();
      expect(token, isNull);
      await tester.enterText(find.byType(TextField), 'ab' * 16);
      await tester.tap(find.text('验证并连接'));
      await tester.pump();
      expect(token, isNotNull);
      await event('READY', stale: true);
      expect(find.text('手环信息'), findsNothing);
      await event('READY');
      await tester.pumpAndSettle();
      if (!ok) {
        expect(find.text('4.103.053'), findsOneWidget);
        expect(find.textContaining('已禁止安装'), findsOneWidget);
        expect(find.text('安装 Little'), findsNothing);
        expect(installed, isNull);
        await tester.tap(find.text('断开'));
        await tester.pumpAndSettle();
        expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            isEmpty);
        return;
      }
      expect(find.text('安装 Little'), findsOneWidget);
      await tester.tap(find.text('Full'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('安装 Full'));
      await tester.pumpAndSettle();
      expect(installed, isNull);
      await tester.tap(find.text('确认安装'));
      await tester.pump();
      expect(installed, 'full');
      await event('RESULT');
      expect(find.textContaining('已送达'), findsNothing);
      await event('DONE');
      await tester.pumpAndSettle();
      expect(find.textContaining('Full 安装器已送达'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
