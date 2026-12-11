import 'dart:async';
import 'dart:io';

import 'package:dotenv/dotenv.dart';
import 'package:forgottenlandapp_adapters/adapters.dart';
import 'package:forgottenlandapp_crons/cron_scheduler.dart';
import 'package:forgottenlandapp_utils/utils.dart';

final List<EnvVar> _required = <EnvVar>[EnvVar.pathEtl];
late final Env _env;
final IHttpClient _httpClient = MyDioClient(
  baseOptions: MyDioClient.defaultBaseOptions.copyWith(
    sendTimeout: Duration(minutes: 5),
    receiveTimeout: Duration(minutes: 5),
    connectTimeout: Duration(minutes: 5),
  ),
);

Future<void> _loadEnv() async {
  Map<String, String> localMap = <String, String>{}..addAll(Platform.environment);
  final DotEnv dotEnv = DotEnv();
  dotEnv.load();
  // ignore: invalid_use_of_visible_for_testing_member
  localMap.addAll(dotEnv.map);
  _env = Env(env: localMap, required: _required);
}

void main(List<String> arguments) async {
  await _loadEnv();

  final List<CronJob> cronList = <CronJob>[
    for (final CronJobSpec spec in kCronJobs) CronJob.fromSpec(spec, _etlGet),
  ];

  // Fail fast on a bad cron expression before scheduling anything: a typo
  // must not leave the service running with a partial schedule.
  CronJob.validateAll(cronList);

  logLine('scheduling ${cronList.length} cron jobs');
  for (int i = 0; i < cronList.length; i++) {
    CronJob e = cronList[i];
    logLine('job ${i + 1}/${cronList.length} time=${e.time} name=${e.name}');
    e.start();
  }

  // Liveness signal: a heartbeat line every 5 minutes so a stuck or dead
  // scheduler is visible in the logs without waiting for users to notice
  // stale data on the site.
  Timer.periodic(const Duration(minutes: 5), (_) {
    logLine('heartbeat jobs=${cronList.length} status=alive');
  });

  // Graceful shutdown: stop scheduling and let a running job finish
  // before exiting, instead of being killed mid-request.
  bool shuttingDown = false;
  Future<void> shutdown(ProcessSignal signal) async {
    if (shuttingDown) {
      return;
    }
    shuttingDown = true;
    logLine('signal=$signal status=shutting-down');
    await closeScheduler();
    logLine('status=stopped');
    exit(0);
  }

  ProcessSignal.sigterm.watch().listen(shutdown);
  ProcessSignal.sigint.watch().listen(shutdown);
}

Future<void> _etlGet(String path) => _httpClient.get('${_env[EnvVar.pathEtl]}$path');
