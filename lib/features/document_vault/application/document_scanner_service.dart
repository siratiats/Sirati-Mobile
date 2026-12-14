import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Platform-agnostic document scanner contract.
///
/// Captures one or more compressed pages via camera (or gallery fallback on
/// devices without Google Play Services) and bundles them into a single PDF
/// inside a background [compute] isolate so the UI never drops frames.
abstract class DocumentScanner {
  Future<Uint8List?> scanToPdf({required List<Uint8List> pageImages});
}

class CameraDocumentScanner implements DocumentScanner {
  CameraDocumentScanner({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Captures a single compressed document page (max 1800px long edge, JPEG 78)
  /// so multi-page PDFs stay well under the 10 MB upload cap.
  Future<Uint8List?> capturePage({bool fromGallery = false}) async {
    final picked = await _picker.pickImage(
      source: fromGallery ? ImageSource.gallery : ImageSource.camera,
      maxWidth: 1800,
      maxHeight: 1800,
      imageQuality: 78,
    );
    if (picked == null) return null;
    return picked.readAsBytes();
  }

  @override
  Future<Uint8List?> scanToPdf({required List<Uint8List> pageImages}) async {
    if (pageImages.isEmpty) return null;
    return compute(_bundleImagesToPdf, pageImages);
  }
}

Future<Uint8List> _bundleImagesToPdf(List<Uint8List> pages) async {
  final doc = pw.Document(compress: true);
  for (final bytes in pages) {
    final image = pw.MemoryImage(bytes);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(16),
        build: (_) => pw.Center(
          child: pw.Image(image, fit: pw.BoxFit.contain),
        ),
      ),
    );
  }
  return doc.save();
}
