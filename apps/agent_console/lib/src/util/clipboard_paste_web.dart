import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:tongyu_agent_console/src/util/clipboard_paste_api.dart';
import 'package:web/web.dart' as web;

/// 在捕获阶段听 `paste`。文件字节只存在于这次事件里，事后读剪贴板要权限。
///
/// `files` 里是从资源管理器复制来的文件（PDF、压缩包等）。没有文件、但有文字时不拦，
/// 留给输入框贴文字；只有图片条目时当作截图。
WebImagePasteBinding bindWebImagePaste({
  required bool Function() accept,
  required void Function(List<PastedClipboardFile> files) onFiles,
}) {
  var reading = false;
  void listener(web.Event event) {
    if (reading || !accept()) return;
    final data = (event as web.ClipboardEvent).clipboardData;
    if (data == null) return;
    final files = _clipboardFiles(data);
    if (files.isEmpty) return;
    event.preventDefault();
    event.stopPropagation();
    reading = true;
    unawaited(() async {
      try {
        final pasted = <PastedClipboardFile>[];
        for (final file in files) {
          final bytes = await _readFile(file);
          if (bytes == null || bytes.isEmpty) continue;
          final reported = file.type.trim();
          pasted.add(PastedClipboardFile(
            fileName: file.name,
            reportedType: reported.isEmpty ? null : reported,
            bytes: bytes,
          ));
        }
        if (pasted.isNotEmpty) onFiles(pasted);
      } finally {
        reading = false;
      }
    }());
  }

  final callback = listener.toJS;
  web.document.addEventListener('paste', callback, true.toJS);
  return WebImagePasteBinding(() {
    web.document.removeEventListener('paste', callback, true.toJS);
  });
}

List<web.File> _clipboardFiles(web.DataTransfer data) {
  final copied = <web.File>[];
  final files = data.files;
  for (var i = 0; i < files.length; i++) {
    final file = files.item(i);
    if (file != null) copied.add(file);
  }
  if (copied.isNotEmpty) return copied;

  final items = data.items;
  final fromItems = <web.File>[];
  final count = items.length;
  for (var i = 0; i < count; i++) {
    final item = items[i];
    if (item.kind != 'file') continue;
    final file = item.getAsFile();
    if (file == null) continue;
    fromItems.add(file);
  }
  if (fromItems.isEmpty) return copied;
  // 图文一起复制时，图片条目跟着文字走，不单独当附件。
  if (_plainText(data).isNotEmpty &&
      fromItems.every((file) => file.type.startsWith('image/'))) {
    return copied;
  }
  return fromItems;
}

String _plainText(web.DataTransfer data) {
  try {
    return data.getData('text/plain');
  } catch (_) {
    return '';
  }
}

Future<Uint8List?> _readFile(web.File file) async {
  try {
    final buffer = await file.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (_) {
    return null;
  }
}
