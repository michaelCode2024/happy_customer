import 'package:web/web.dart' as web;

bool openChannelPreview(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty) {
    return false;
  }
  web.window.open(uri.toString(), '_blank', 'noopener,noreferrer');
  return true;
}
