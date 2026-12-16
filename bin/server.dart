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

  List<CronJob> cronList = <CronJob>[
    CronJob(time: '*/5 * * * *', name: 'online', task: () => _etlGet('/online')),
    CronJob(time: '50 * * * *', name: 'exp-record', task: () => _etlGet('/exprecord')),
    CronJob(time: '50 * * * *', name: 'current-exp', task: () => _etlGet('/currentexp')),
    CronJob(time: '55 * * * *', name: 'expgain+today', task: () => _etlGet('/expgain+today')),
    CronJob(time: '57 9 * * *', name: 'expgain+yesterday', task: () => _etlGet('/expgain+yesterday')),
    CronJob(time: '57 9 * * *', name: 'expgain+last7days', task: () => _etlGet('/expgain+last7days')),
    CronJob(time: '57 9 * * *', name: 'expgain+last30days', task: () => _etlGet('/expgain+last30days')),
    CronJob(time: '57 9 * * *', name: 'expgain+last365days', task: () => _etlGet('/expgain+last365days')),
    CronJob(time: '55 * * * *', name: 'events', task: () => _etlGet('/events')),
    CronJob(time: '2 10 * * *', name: 'rookmaster', task: () => _etlGet('/rookmaster')),
  ];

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
      // Second signal while waiting for a running job: stop waiting
      // and exit now, so shutdown can never hang the process.
      logLine('signal=$signal status=force-stopped');
      exit(1);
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
