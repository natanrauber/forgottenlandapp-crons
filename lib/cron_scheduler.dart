import 'dart:async';

import 'package:cron/cron.dart';

final Cron _cron = Cron();

/// Logs a line prefixed with an ISO 8601 timestamp, so job runs and the
/// heartbeat can be followed (and grepped) in the container logs.
void logLine(String message) {
  print('[${DateTime.now().toIso8601String()}] $message');
}

/// Stops the shared scheduler, waiting for a running job to finish.
/// Call this from a shutdown signal handler before exiting.
Future<void> closeScheduler() => _cron.close();

class CronJob {
  CronJob({
    required this.name,
    required this.time,
    required this.task,
  });

  String name;
  String time;
  Future<void> Function() task;

  ScheduledTask start() => _cron.schedule(Schedule.parse(time), () async {
        final Stopwatch stopwatch = Stopwatch()..start();
        logLine('job=$name status=started');
        try {
          await task();
          logLine('job=$name status=finished duration=${stopwatch.elapsed}');
        } catch (error) {
          // Log the failure and keep the scheduler alive: a failing ETL
          // run must not take the whole daemon down with it.
          logLine(
            'job=$name status=failed duration=${stopwatch.elapsed} error=$error',
          );
        }
      });
}
