import 'dart:async';

import 'package:cron/cron.dart';

final Cron _cron = Cron();

/// Logs a line prefixed with an ISO 8601 timestamp, so job runs and the
/// heartbeat can be followed (and grepped) in the container logs.
void logLine(String message) {
  print('[${DateTime.now().toIso8601String()}] $message');
}

/// Runs currently in flight, registered by [CronJob.run] before the
/// task starts and removed when it settles (success or failure).
final Set<Future<void>> _runningJobs = <Future<void>>{};

/// Stops the shared scheduler and waits for every job already running
/// to finish before completing. `Cron.close()` alone only prevents
/// new firings; without tracking the in-flight runs, shutdown exited
/// while a job was still mid-request. Call this from a shutdown
/// signal handler before exiting. A failed job never blocks shutdown:
/// [CronJob.run] catches and logs task errors, so the tracked futures
/// always complete normally. Jobs are not retried (fire-and-forget by
/// design); this only waits for the run already in progress.
Future<void> closeScheduler() async {
  await _cron.close();
  await Future.wait<void>(List<Future<void>>.of(_runningJobs));
}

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
        await run();
      });

  /// Runs the task once, tracked in [_runningJobs] so [closeScheduler]
  /// can wait for it during graceful shutdown. Registration happens
  /// synchronously, before the first await, so a shutdown that starts
  /// after this firing always sees the run. A failed run is logged and
  /// dropped, never retried, and does not block shutdown.
  Future<void> run() async {
    final Completer<void> done = Completer<void>();
    _runningJobs.add(done.future);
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
    } finally {
      _runningJobs.remove(done.future);
      done.complete();
    }
  }
}
