import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<void> downloadCsv(List<int> bytes, String filename) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'text/csv;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  try {
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = filename;
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
  } finally {
    Future<void>.delayed(
      const Duration(seconds: 2),
      () => web.URL.revokeObjectURL(url),
    );
  }
}
