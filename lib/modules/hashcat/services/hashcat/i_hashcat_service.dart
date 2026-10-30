import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_output.dart';

/// Casos de uso de hashcat que consume el cubit del asistente.
abstract interface class IHashcatService {
  Future<DetectHashcatDevicesOutput> detectDevices(
    DetectHashcatDevicesInput input,
  );

  Future<ListHashcatWordlistsOutput> listWordlists(
    ListHashcatWordlistsInput input,
  );

  Future<WriteSsidWordlistOutput> writeSsidWordlist(
    WriteSsidWordlistInput input,
  );

  Future<StartHashcatJobOutput> startJob(StartHashcatJobInput input);

  Future<RestoreHashcatJobOutput> restoreJob(RestoreHashcatJobInput input);

  Future<ControlHashcatJobOutput> controlJob(ControlHashcatJobInput input);

  Future<ReadHashcatStatusOutput> readStatus(ReadHashcatStatusInput input);

  Future<LoadHashcatJobsOutput> loadJobs(LoadHashcatJobsInput input);

  Future<DeleteHashcatJobOutput> deleteJob(DeleteHashcatJobInput input);
}
