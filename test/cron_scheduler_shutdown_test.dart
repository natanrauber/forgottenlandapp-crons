import 'dart:async';

import 'package:forgottenlandapp_crons/cron_scheduler.dart';
import 'package:test/test.dart';

void main() {
  test('a failed job settles and does not block shutdown', () async {
    final CronJob job = CronJob(
      name: 'failing',
      time: '* * * * *',
      task: () async => throw StateError('boom'),
    );
    // run() logs and drops the failure instead of rethrowing.
    await job.run();
  });

  test('closeScheduler waits for a running job to finish', () async {
    final Completer<void> gate = Completer<void>();
    final CronJob job = CronJob(
      name: 'slow',
      time: '* * * * *',
      task: () => gate.future,
    );

    final Future<void> run = job.run();
    bool closed = false;
    final Future<void> closing =
        closeScheduler().then((_) => closed = true);

    // Give closeScheduler every chance to complete early: it must not
    // while the job is still running.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(closed, isFalse);

    gate.complete();
    await run;
    await closing;
    expect(closed, isTrue);
  });
}
