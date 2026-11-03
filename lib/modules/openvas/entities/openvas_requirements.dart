import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/openvas/entities/openvas_requirement.dart';

/// Conjunto de requisitos comprobados antes de usar OpenVAS.
final class OpenVasRequirements extends Equatable {
  const OpenVasRequirements({required this.items});

  final List<OpenVasRequirement> items;

  /// `true` si algún requisito está en nivel [OpenVasRequirementLevel.block].
  bool get hasBlocking =>
      items.any((item) => item.level == OpenVasRequirementLevel.block);

  /// `true` si algún requisito está en nivel [OpenVasRequirementLevel.warn].
  bool get hasWarnings =>
      items.any((item) => item.level == OpenVasRequirementLevel.warn);

  /// Devuelve el requisito con [id], o `null` si no existe.
  OpenVasRequirement? byId(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  List<Object?> get props => [items];
}
