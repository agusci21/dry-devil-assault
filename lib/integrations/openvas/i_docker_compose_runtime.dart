import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/openvas/entities/docker_compose_status.dart';

/// Controla el proyecto Docker Compose de OpenVAS que vive en `deploy/openvas`.
///
/// Los assets se copian a `<appSupport>/openvas` y se reescribe un `.env`
/// local. Todas las operaciones devuelven [Result] con errores normalizados.
abstract class IDockerComposeRuntime {
  /// Estado actual del proyecto y de las herramientas Docker.
  Future<Result<DockerComposeStatus>> status();

  /// Descarga las imágenes del proyecto (`docker compose pull`).
  Future<Result<void>> pull({void Function(String line)? onLog});

  /// Levanta el proyecto en segundo plano (`docker compose up --detach`).
  Future<Result<void>> up({void Function(String line)? onLog});

  /// Detiene los contenedores sin eliminarlos (`docker compose stop`).
  Future<Result<void>> stop();

  /// Elimina contenedores y red, conservando los volúmenes (`docker compose down`).
  Future<Result<void>> down();

  /// URL publicada por el bridge (`http://<ip-lan>:9391`) o loopback si no se
  /// pudo resolver la IP.
  Future<Result<String?>> publishedUrl();
}
