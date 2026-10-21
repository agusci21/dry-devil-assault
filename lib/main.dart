import 'package:flutter/material.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  IoCManager.registerDependencies();
  runApp(const DryDevilApp());
}
