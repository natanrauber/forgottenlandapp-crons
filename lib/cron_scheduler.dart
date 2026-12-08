import 'dart:async';

import 'package:cron/cron.dart';

final Cron _cron = Cron();

/// The static description of one scheduled job: its name, its cron
/// expression and the ETL endpoint it calls. The list in [kCronJobs] is the
/// single source of truth for the job list, so tests can verify it directly
/// instead of duplicating the schedule strings.
class CronJobSpec {
  const CronJobSpec({
    required this.name,
    required this.time,
    required this.path,
  });

  final String name;
  final String time;
  final String path;
}

/// Every job this service runs, in scheduling order.
const List<CronJobSpec> kCronJobs = <CronJobSpec>[
  CronJobSpec(name: 'online', time: '*/5 * * * *', path: '/online'),
  CronJobSpec(name: 'exp-record', time: '50 * * * *', path: '/exprecord'),
  CronJobSpec(name: 'current-exp', time: '50 * * * *', path: '/currentexp'),
  CronJobSpec(
      name: 'expgain+today', time: '55 * * * *', path: '/expgain+today'),
  CronJobSpec(
      name: 'expgain+yesterday',
      time: '55 * * * *',
      path: '/expgain+yesterday'),
  CronJobSpec(
      name: 'expgain+last7days',
      time: '55 * * * *',
      path: '/expgain+last7days'),
  CronJobSpec(
      name: 'expgain+last30days',
      time: '55 * * * *',
      path: '/expgain+last30days'),
  CronJobSpec(
      name: 'expgain+last365days',
      time: '55 * * * *',
      path: '/expgain+last365days'),
  CronJobSpec(name: 'rookmaster', time: '0 * * * *', path: '/rookmaster'),
];

class CronJob {
  CronJob({
    required this.name,
    required this.time,
    required this.task,
  });

  /// Builds a job from its spec, wiring the spec's ETL path to [get].
  factory CronJob.fromSpec(
          CronJobSpec spec, Future<void> Function(String path) get) =>
      CronJob(name: spec.name, time: spec.time, task: () => get(spec.path));

  String name;
  String time;
  Future<void> Function() task;

  ScheduledTask start() => _cron.schedule(Schedule.parse(time), task);

  /// Parses every job's cron expression without scheduling anything.
  /// Throws a [FormatException] naming the first job whose expression is
  /// invalid, so a typo fails startup fast instead of crashing `main()`
  /// after the earlier jobs were already scheduled.
  static void validateAll(Iterable<CronJob> jobs) {
    for (final CronJob job in jobs) {
      try {
        Schedule.parse(job.time);
      } on Object catch (error) {
        // Schedule.parse throws ScheduleParseException for bad values, but
        // a wrong field count trips an assert instead, so catch broadly:
        // any failure here means the expression is not usable.
        throw FormatException(
          'Invalid cron expression for job "${job.name}": "${job.time}" ($error)',
        );
      }
    }
  }
}
