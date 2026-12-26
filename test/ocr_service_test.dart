import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:your_pdf/src/engine/ocr_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.yourpdf/ocr');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('sends the image path to the on-device recognition channel', () async {
    MethodCall? received;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      received = call;
      return 'Recognized words';
    });

    final text = await const OnDeviceOcr().recognizeImage('/tmp/page.png');

    expect(text, 'Recognized words');
    expect(received?.method, 'recognizeText');
    expect(received?.arguments, {'path': '/tmp/page.png'});
  });

  test('returns an empty result when native OCR finds no text', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => null);

    expect(await const OnDeviceOcr().recognizeImage('/tmp/blank.png'), isEmpty);
  });
}
