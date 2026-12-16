import 'dart:async';

import 'package:forgottenlandapp_crons/cron_scheduler.dart';
import 'package:test/test.dart';

void main() {
  test('jobs run one at a time, in firing order', () async {
    final List<String> events = <String>[];
    final Completer<void> gate = Completer<void>();
    final CronJob slow = CronJob(
      name: 'slow',
      time: '* * * * *',
      task: () async {
        events.add('slow started');
        await gate.future;
        events.add('slow finished');
      },
    );
    final CronJob dependent = CronJob(
      name: 'dependent',
      time: '* * * * *',
      task: () async {
        events.add('dependent ran');
      },
    );

    final Future<void> slowRun = slow.run();
    final Future<void> dependentRun = dependent.run();
    // Let the queue start the first job; the dependent job must wait.
    await Future<void>.delayed(Duration.zero);
    expect(events, <String>['slow started']);

    gate.complete();
    await Future.wait(<Future<void>>[slowRun, dependentRun]);
    expect(
      events,
      <String>['slow started', 'slow finished', 'dependent ran'],
    );
  });

  test('a job firing while running or queued is skipped, not duplicated',
      () async {
    int runs = 0;
    final Completer<void> gate = Completer<void>();
    final CronJob job = CronJob(
      name: 'coalesced',
      time: '* * * * *',
      task: () async {
        runs++;
        await gate.future;
      },
    );

    final Future<void> firstRun = job.run();
    await job.run();
    gate.complete();
    await firstRun;
    expect(runs, 1);

    // Once finished, the job can run again on its next firing.
    await job.run();
    expect(runs, 2);
  });

  test('a failed job is dropped without retry and unblocks the queue',
      () async {
    int attempts = 0;
    bool nextRan = false;
    final CronJob failing = CronJob(
      name: 'failing',
      time: '* * * * *',
      task: () async {
        attempts++;
        throw StateError('boom');
      },
    );
    final CronJob next = CronJob(
      name: 'next',
      time: '* * * * *',
      task: () async {
        nextRan = true;
      },
    );

    await Future.wait(<Future<void>>[failing.run(), next.run()]);
    expect(attempts, 1);
    expect(nextRan, isTrue);
  });
}
