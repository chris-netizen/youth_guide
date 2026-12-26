import 'dart:io';

import 'package:flutter/foundation.dart';

class AdHelper {
  /// Google's official test banner ad unit IDs, used automatically in debug
  /// builds so local testing never triggers production no-fill errors or
  /// AdMob self-impression policy violations.
  static const _androidTestBanner = 'ca-app-pub-3940256099942544/6300978111';
  static const _iosTestBanner = 'ca-app-pub-3940256099942544/2934735716';

  static const _androidProdBanner = 'ca-app-pub-8743478038035209/4687361642';

  static String get getAdUnitId {
    if (Platform.isAndroid) {
      return kDebugMode ? _androidTestBanner : _androidProdBanner;
    } else if (Platform.isIOS) {
      return kDebugMode ? _iosTestBanner : '';
    } else {
      throw UnsupportedError('Unsupported platform');
    }
  }
}
