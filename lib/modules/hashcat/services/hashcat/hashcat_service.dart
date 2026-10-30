import 'dart:math';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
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
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

/// `IHashcatService` implementation.
///
/// Genera el id del trabajo (`dd_<timestamp>_<random>`) y añade la
/// temperatura del host al poll de estado; el resto es traducción de
/// `Result` a output tipado.
final class HashcatService implements IHashcatService {
  HashcatService({
    required IHashcatRepository repository,
    required ISystemInfoService systemInfo,
    String Function()? idGenerator,
  }) : _repository = repository,
       _systemInfo = systemInfo,
       _idGenerator = idGenerator ?? _defaultId;

  static final Random _random = Random();

  final IHashcatRepository _repository;
  final ISystemInfoService _systemInfo;
  final String Function() _idGenerator;

  @override
  Future<DetectHashcatDevicesOutput> detectDevices(
    DetectHashcatDevicesInput input,
  ) async {
    final result = await _repository.detectDevices();
    return result.fold(
      onSuccess: HashcatDevicesSuccess.new,
      onFailure: HashcatDevicesFailed.new,
    );
  }

  @override
  Future<ListHashcatWordlistsOutput> listWordlists(
    ListHashcatWordlistsInput input,
  ) async {
    final result = await _repository.listWordlists(
      ListHashcatWordlistsQuery(
        customDirectory: input.customDirectory,
        ssids: input.ssids,
      ),
    );
    return result.fold(
      onSuccess: HashcatWordlistsSuccess.new,
      onFailure: HashcatWordlistsFailed.new,
    );
  }

  @override
  Future<WriteSsidWordlistOutput> writeSsidWordlist(
    WriteSsidWordlistInput input,
  ) async {
    final result = await _repository.writeSsidWordlist(
      WriteSsidWordlistQuery(
        jobId: input.jobId,
        candidates: input.candidates,
      ),
    );
    return result.fold(
      onSuccess: HashcatWordlistWriteSuccess.new,
      onFailure: HashcatWordlistWriteFailed.new,
    );
  }

  @override
  Future<StartHashcatJobOutput> startJob(StartHashcatJobInput input) async {
    final jobId = _idGenerator();
    final result = await _repository.startJob(
      StartHashcatJobCommand(config: input.config.copyWith(jobId: jobId)),
    );
    return result.fold(
      onSuccess: HashcatStartSuccess.new,
      onFailure: HashcatStartFailed.new,
    );
  }

  @override
  Future<RestoreHashcatJobOutput> restoreJob(
    RestoreHashcatJobInput input,
  ) async {
    final result = await _repository.restoreJob(
      RestoreHashcatJobCommand(jobId: input.jobId),
    );
    return result.fold(
      onSuccess: HashcatRestoreSuccess.new,
      onFailure: HashcatRestoreFailed.new,
    );
  }

  @override
  Future<ControlHashcatJobOutput> controlJob(
    ControlHashcatJobInput input,
  ) async {
    final result = await _repository.controlJob(
      HashcatJobControlCommand(jobId: input.jobId, action: input.action),
    );
    return result.fold(
      onSuccess: (_) => const HashcatControlSuccess(),
      onFailure: HashcatControlFailed.new,
    );
  }

  @override
  Future<ReadHashcatStatusOutput> readStatus(
    ReadHashcatStatusInput input,
  ) async {
    final result = await _repository.readStatus(
      HashcatLiveStatusQuery(jobId: input.jobId, fromLine: input.fromLine),
    );
    return switch (result) {
      Success(:final value) => HashcatStatusSuccess(
        status: value,
        temperatureC: await _temperature(),
      ),
      Failure(:final error) => HashcatStatusFailed(error),
    };
  }

  @override
  Future<LoadHashcatJobsOutput> loadJobs(LoadHashcatJobsInput input) async {
    final result = await _repository.loadJobs(const LoadHashcatJobsQuery());
    return result.fold(
      onSuccess: HashcatJobsSuccess.new,
      onFailure: HashcatJobsFailed.new,
    );
  }

  @override
  Future<DeleteHashcatJobOutput> deleteJob(DeleteHashcatJobInput input) async {
    final result = await _repository.deleteJob(
      DeleteHashcatJobCommand(jobId: input.jobId),
    );
    return result.fold(
      onSuccess: (_) => const HashcatDeleteSuccess(),
      onFailure: HashcatDeleteFailed.new,
    );
  }

  Future<double?> _temperature() async {
    try {
      final output = await _systemInfo.getSystemInfo(
        const GetSystemInfoInput(),
      );
      return switch (output) {
        GetSystemInfoSuccess(:final info) => info.temperatureCelsius,
        GetSystemInfoFailed() => null,
      };
    } catch (_) {
      return null;
    }
  }

  static String _defaultId() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final suffix = _random
        .nextInt(0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0');
    return 'dd_${now}_$suffix';
  }
}
