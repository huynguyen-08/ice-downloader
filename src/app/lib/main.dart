import 'dart:async';

import 'package:faltcalt_android_engine/faltcalt_android_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:storage/sqflite_storage.dart';

import 'app.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final controller = AppController(
    repository: SqfliteTaskRepository(),
    engine: AndroidMediaEngine(),
    shareIntentBridge: const ShareIntentBridge(),
  );
  await controller.initialize();

  runApp(FaltCaltApp(controller: controller));
}
