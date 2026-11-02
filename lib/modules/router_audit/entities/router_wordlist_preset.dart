import 'package:equatable/equatable.dart';

/// Diccionario descargable para la auditoría de credenciales.
final class RouterWordlistPreset extends Equatable {
  const RouterWordlistPreset({
    required this.id,
    required this.name,
    required this.url,
    required this.description,
    required this.approxBytes,
  });

  final String id;
  final String name;
  final String url;
  final String description;
  final int approxBytes;

  @override
  List<Object?> get props => [id, name, url, description, approxBytes];
}

/// Catálogo fijo de diccionarios comunes.
///
/// Sólo URLs HTTPS de SecLists. No se aceptan URLs arbitrarias desde la UI.
abstract final class RouterWordlistCatalog {
  static const List<RouterWordlistPreset> presets = [
    RouterWordlistPreset(
      id: 'top1000',
      name: 'Top 1000',
      url:
          'https://raw.githubusercontent.com/danielmiessler/SecLists/master/'
          'Passwords/Common-Credentials/'
          'Pwdb_top-1000.txt',
      description: 'Contraseñas más comunes filtradas',
      approxBytes: 8 * 1024,
    ),
    RouterWordlistPreset(
      id: 'top10000',
      name: 'Top 10k',
      url:
          'https://raw.githubusercontent.com/danielmiessler/SecLists/master/'
          'Passwords/Common-Credentials/'
          'Pwdb_top-10000.txt',
      description: 'Diez mil contraseñas comunes',
      approxBytes: 80 * 1024,
    ),
    RouterWordlistPreset(
      id: 'top100000',
      name: 'Top 100k',
      url:
          'https://raw.githubusercontent.com/danielmiessler/SecLists/master/'
          'Passwords/Common-Credentials/'
          'Pwdb_top-100000.txt',
      description: 'Cien mil contraseñas comunes',
      approxBytes: 809 * 1024,
    ),
  ];
}
