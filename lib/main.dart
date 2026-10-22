import 'package:flutter/material.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/storage/hive_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HiveBootstrap.initForApp();
  IoCManager.registerDependencies();
  runApp(const DryDevilApp());
}
