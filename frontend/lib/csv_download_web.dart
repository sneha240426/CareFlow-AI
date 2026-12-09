import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<void> downloadCsv(List<int> bytes, String filename) async {
  final csvBytes = Uint8List.fromList(bytes);

  final blob = web.Blob(
    <JSAny>[csvBytes.toJS].toJS,
    web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
  );

  final url = web.URL.createObjectURL(blob);

  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;

  try {
    web.document.body?.appendChild(anchor);
    anchor.click();
  } finally {
    anchor.remove();

    Future<void>.delayed(
      const Duration(seconds: 2),
      () => web.URL.revokeObjectURL(url),
    );
  }
}
