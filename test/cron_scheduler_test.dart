import 'package:cron/cron.dart';
import 'package:forgottenlandapp_crons/cron_scheduler.dart';
import 'package:test/test.dart';

void main() {
  group('kCronJobs', () {
    test('every job has a valid cron expression', () {
      for (final CronJobSpec spec in kCronJobs) {
        expect(
          () => Schedule.parse(spec.time),
          returnsNormally,
          reason:
              'job "${spec.name}" has an invalid expression: "${spec.time}"',
        );
      }
    });

    test('one job per expected name, no duplicates', () {
      const List<String> expectedNames = <String>[
        'online',
        'exp-record',
        'current-exp',
        'expgain+today',
        'expgain+yesterday',
        'expgain+last7days',
        'expgain+last30days',
        'expgain+last365days',
        'events',
        'rookmaster',
      ];
      final List<String> names =
          kCronJobs.map((CronJobSpec spec) => spec.name).toList();
      expect(names, unorderedEquals(expectedNames));
      expect(names.toSet().length, names.length);
    });
  });

  group('CronJob.validateAll', () {
    test('accepts the real job list', () {
      final List<CronJob> jobs = kCronJobs
          .map((CronJobSpec spec) => CronJob.fromSpec(spec, (_) async {}))
          .toList();
      expect(() => CronJob.validateAll(jobs), returnsNormally);
    });

    test('throws naming the job with the bad expression', () {
      final List<CronJob> jobs = <CronJob>[
        CronJob(name: 'good', time: '0 * * * *', task: () async {}),
        CronJob(
            name: 'broken', time: 'not a cron expression', task: () async {}),
      ];
      expect(
        () => CronJob.validateAll(jobs),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.message,
            'message',
            contains('broken'),
          ),
        ),
      );
    });

    test('throws naming the job for an invalid interval', () {
      final List<CronJob> jobs = <CronJob>[
        CronJob(name: 'bad-interval', time: '*/0 * * * *', task: () async {}),
      ];
      expect(
        () => CronJob.validateAll(jobs),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.message,
            'message',
            contains('bad-interval'),
          ),
        ),
      );
    });
  });
}
