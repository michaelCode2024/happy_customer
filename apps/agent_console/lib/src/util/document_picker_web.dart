// Web 条件导入将浏览器文件选择与原生客户端隔离。
import 'dart:async';
import 'dart:js_interop';

import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

Future<XFile?> pickDocument() async {
  final result = Completer<XFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..style.display = 'none';
  web.document.body!.appendChild(input);
  void finish(XFile? file) {
    input.remove();
    if (!result.isCompleted) result.complete(file);
  }

  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
  input.onChange.listen((_) async {
    final file = input.files?.item(0);
    if (file == null) {
      finish(null);
      return;
    }
    try {
      final buffer = await file.arrayBuffer().toDart;
      finish(XFile.fromData(buffer.toDart.asUint8List(),
          name: file.name, mimeType: file.type));
    } catch (_) {
      input.remove();
      if (!result.isCompleted) result.completeError(StateError('文件读取失败'));
    }
  });
  input.click();
  return result.future;
}
