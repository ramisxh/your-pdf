import 'package:flutter/services.dart';

/// Sends image text recognition to the platform's on-device OCR engine.
class OnDeviceOcr {
  const OnDeviceOcr();

  static const _channel = MethodChannel('app.yourpdf/ocr');

  Future<String> recognizeImage(String path) async {
    final text = await _channel.invokeMethod<String>(
      'recognizeText',
      {'path': path},
    );
    return text ?? '';
  }
}
