import 'package:flutter/foundation.dart';

/// Customer builds compile this to false. Tests can pass false to prove the gate.
bool internalDemoControlsVisible([bool? debugMode]) => debugMode ?? kDebugMode;
