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

  print('Scheduling cron jobs:');
  for (int i = 0; i < cronList.length; i++) {
    CronJob e = cronList[i];
    print('\t[${i + 1}/${cronList.length}] (${e.time}) ${e.name}');
    e.start();
  }
}

Future<void> _etlGet(String path) => _httpClient.get('${_env[EnvVar.pathEtl]}$path');
