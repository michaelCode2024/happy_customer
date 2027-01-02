import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

const isAndroidStandalone = false;

void syncBrowserTheme(int rgb, bool dark, {int? topRgb, int? bottomRgb}) {}

final ValueListenable<EdgeInsets> browserSafeInsets =
    ValueNotifier(EdgeInsets.zero);

void markAppReady() {}
