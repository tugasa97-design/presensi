import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:presensi_mobile/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('presensi/device');
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'readValue') return null;
          if (call.method == 'deviceInfo') {
            return {
              'device_id': 'test-device',
              'device_name': 'Flutter Test',
              'platform': 'android',
            };
          }
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async {
          if (call.method == 'read') return null;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test('normalizes mobile API base URL', () {
    expect(
      normalisasiBaseApiMobile('https://presensi.example.test'),
      'https://presensi.example.test/api/mobile',
    );
    expect(
      normalisasiBaseApiMobile('https://presensi.example.test/api'),
      'https://presensi.example.test/api/mobile',
    );
    expect(
      normalisasiBaseApiMobile('https://presensi.example.test/api/mobile'),
      'https://presensi.example.test/api/mobile',
    );
    expect(
      normalisasiBaseApiMobile(
        'https://presensi.example.test/api/mobile/autentikasi/masuk',
      ),
      'https://presensi.example.test/api/mobile',
    );
  });

  test('converts API timestamps to Jakarta time', () {
    final parsed = waktuJakartaDariApi('2026-05-31T08:27:00Z');

    expect(parsed?.year, 2026);
    expect(parsed?.month, 5);
    expect(parsed?.day, 31);
    expect(parsed?.hour, 15);
    expect(parsed?.minute, 27);
  });

  test('keeps business-local timestamps without timezone', () {
    final parsed = waktuJakartaDariApi('2026-05-31 15:27:00');

    expect(parsed?.hour, 15);
    expect(parsed?.minute, 27);
  });

  test('parses location timestamps from native millisecond values', () {
    const epoch = 1784361600000;
    final snapshot = LocationSnapshot.fromMap({
      'latitude': -6.2,
      'longitude': 106.8,
      'accuracy': 8,
      'mocked_location': false,
      'timestamp': epoch,
    });

    expect(snapshot.timestamp.isUtc, isTrue);
    expect(snapshot.timestamp.millisecondsSinceEpoch, epoch);
  });

  testWidgets('renders login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const PresensiApp());
    await tester.pumpAndSettle();

    expect(find.text('Presensi Murid'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Email atau NIS'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
  });

  testWidgets('login screen is usable on xxs phones', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PresensiApp());
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Email atau NIS'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('responsive pair stacks on narrow phone screens', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const firstKey = Key('first-responsive-item');
    const secondKey = Key('second-responsive-item');

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ResponsivePair(
            first: SizedBox(key: firstKey, height: 48),
            second: SizedBox(key: secondKey, height: 48),
          ),
        ),
      ),
    );

    final firstTop = tester.getTopLeft(find.byKey(firstKey));
    final secondTop = tester.getTopLeft(find.byKey(secondKey));
    final firstSize = tester.getSize(find.byKey(firstKey));

    expect(secondTop.dy, greaterThan(firstTop.dy));
    expect(firstSize.width, 390);
  });
}
