import 'package:flutter/material.dart';
import 'src/data/library.dart';
import 'src/engine/pdf_engine.dart';
import 'src/ui/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(YourPdfApp(engine: NativePdfEngine(), library: LocalLibrary()));
}
