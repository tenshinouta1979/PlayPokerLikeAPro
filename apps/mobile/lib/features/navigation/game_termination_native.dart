import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

Future<bool> requestGameTermination() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    await SystemNavigator.pop();
    return true;
  }
  exit(0);
}
