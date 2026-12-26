import 'dart:io';

import '../engine/pdf_engine.dart';

class CompressionResult {
  const CompressionResult({required this.targetBytes, required this.actualBytes});

  final int targetBytes;
  final int actualBytes;
  bool get targetMet => actualBytes <= targetBytes;
}

/// Creates a rasterized copy using progressively smaller render settings.
/// The input is never modified. If the requested size cannot be reached, the
/// smallest successful candidate is still returned with [targetMet] false.
Future<CompressionResult> compressToTarget({
  required PdfEngine engine,
  required String input,
  required String output,
  required int targetBytes,
}) async {
  if (targetBytes <= 0) {
    throw ArgumentError.value(targetBytes, 'targetBytes', 'Must be positive.');
  }

  const settings = <(int, int)>[
    (1800, 87),
    (1500, 78),
    (1250, 68),
    (1000, 56),
    (800, 44),
    (640, 32),
    (480, 22),
  ];
  String? bestPath;
  var bestBytes = 1 << 62;
  try {
    for (var i = 0; i < settings.length; i++) {
      final candidate = '$output.candidate-$i.pdf';
      final (width, quality) = settings[i];
      await engine.rasterize(input, candidate, width: width, quality: quality);
      final bytes = await File(candidate).length();
      if (bytes < bestBytes) {
        if (bestPath != null) await File(bestPath).delete();
        bestPath = candidate;
        bestBytes = bytes;
      } else {
        await File(candidate).delete();
      }
      if (bytes <= targetBytes) break;
    }
    if (bestPath == null) throw StateError('No compressed PDF was created.');
    await File(bestPath).rename(output);
    return CompressionResult(targetBytes: targetBytes, actualBytes: bestBytes);
  } finally {
    for (var i = 0; i < settings.length; i++) {
      final candidate = File('$output.candidate-$i.pdf');
      if (await candidate.exists()) await candidate.delete();
    }
  }
}
