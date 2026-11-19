import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_output.dart';

/// Envía un `.ddshare` ya exportado a un peer de la libreta.
abstract interface class ISendBundleUseCase {
  Future<SendBundleOutput> execute(SendBundleInput input);
}
