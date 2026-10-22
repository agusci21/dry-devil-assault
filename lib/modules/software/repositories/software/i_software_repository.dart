import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

/// Reads installed native tools and installs missing Debian packages.
abstract interface class ISoftwareRepository {
  Future<Result<SoftwareReport>> check();

  Future<Result<SoftwareReport>> install(InstallSoftwareQuery query);
}

final class InstallSoftwareQuery {
  const InstallSoftwareQuery(this.packages);

  final List<String> packages;
}
