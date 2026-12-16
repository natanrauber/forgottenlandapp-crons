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

  /// Tail of the queue shared by every job. Jobs run one at a time, in
  /// the order they fired, instead of concurrently: the ETL endpoints
  /// are not safe to overlap (a second snapshot insert can duplicate
  /// rows), and dependent jobs must not overtake the jobs they read
  /// from. For example, the :55 expgain/events jobs queue behind a
  /// slow :50 exp-record/current-exp run and start only after it
  /// finishes, instead of reading a half-written snapshot. The HTTP
  /// client's timeouts bound how long one job can hold the queue.
  static Future<void> _queueTail = Future<void>.value();

  /// Names of jobs currently running or waiting in the queue. A job
  /// that fires again while it is still running or queued is skipped
  /// (coalesced), never queued a second time, so a slow job cannot
  /// build up a backlog of stale duplicate runs.
  static final Set<String> _runningOrQueued = <String>{};

  ScheduledTask start() => _cron.schedule(Schedule.parse(time), () async {
        await run();
      });

  /// Queues one run of this job behind any job already running or
  /// queued, and completes when that run finishes (or immediately if
  /// this firing was skipped as a duplicate). A failed run is logged
  /// and dropped, never retried, and does not block the queue.
  Future<void> run() {
    if (!_runningOrQueued.add(name)) {
      logLine('job=$name status=skipped reason=already-running-or-queued');
      return Future<void>.value();
    }
    final Future<void> queuedRun = _queueTail.then((_) async {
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
        _runningOrQueued.remove(name);
      }
    });
    // queuedRun never completes with an error (task failures are caught
    // above), so it is safe to chain the next job onto it.
    _queueTail = queuedRun;
    return queuedRun;
  }
}
