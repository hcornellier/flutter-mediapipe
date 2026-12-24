// Throwaway checks for google/flutter-mediapipe#103. Not for merge.
//
// Each test states one claim made in the review of that pull request. The
// file passes with and without the pull request's change, so a run on both
// shows what the change does and does not alter.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:mediapipe_core/mediapipe_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  final good = utf8.encode('small verified model');
  final digest = sha256.convert(good).toString();
  final pin = DownloadAsset(
    url: 'https://example.invalid/good',
    sha256: digest,
  );
  File claim() => File('${root.path}/${digest.substring(0, 16)}.lock');
  ModelStore store() => ModelStore(cacheDirectory: root.path);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mediapipe-pr103-verify-');
  });

  tearDown(() async {
    ModelStore.debugBundledModels = null;
    await root.delete(recursive: true);
  });

  test('CLAIM 1: a live owner keeps its claim for 40 s (the heartbeat '
      'refreshes the file on this platform, and a waiter waits)', () async {
    final ownerIn = Completer<void>();
    final events = <String>[];
    late DateTime created;
    late DateTime refreshed;
    var call = 0;
    ModelStore.debugBundledModels = (_) async {
      if (++call == 1) {
        created = await claim().lastModified();
        ownerIn.complete();
        await Future<void>.delayed(const Duration(seconds: 40));
        refreshed = await claim().lastModified();
        events.add('owner done');
        return null;
      }
      events.add('waiter in');
      return good;
    };
    final owner = store().find(pin);
    await ownerIn.future;
    await Future<void>.delayed(const Duration(seconds: 1));
    final waiter = store().find(pin);
    expect(await owner, isNull);
    expect(await waiter, isNotNull);
    print('claim refreshed by ${refreshed.difference(created)} in 40 s');
    expect(events, ['owner done', 'waiter in']);
    expect(
      refreshed.difference(created),
      greaterThanOrEqualTo(const Duration(seconds: 20)),
    );
  });

  test('CLAIM 2: a claim refreshed 15 s ago is not taken over', () async {
    await claim().create();
    await claim().setLastModified(
      DateTime.now().subtract(const Duration(seconds: 15)),
    );
    ModelStore.debugBundledModels = (_) async => good;
    var finished = false;
    final waiter = store().find(pin).whenComplete(() => finished = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(finished, isFalse);
    await claim().delete();
    expect(await waiter.timeout(const Duration(seconds: 10)), isNotNull);
  });

  test('CLAIM 3: an owner whose claim was taken over removes the new '
      "owner's claim when it finishes, and a third caller then runs beside "
      'the new owner', () async {
    final aIn = Completer<void>(), aGo = Completer<void>();
    final bIn = Completer<void>(), bGo = Completer<void>();
    final cIn = Completer<void>();
    var call = 0;
    ModelStore.debugBundledModels = (_) async {
      switch (++call) {
        case 1:
          // A stops refreshing: its claim now looks 11 minutes old, which is
          // stale with the pull request (30 s) and without it (10 minutes).
          await claim().setLastModified(
            DateTime.now().subtract(const Duration(minutes: 11)),
          );
          aIn.complete();
          await aGo.future;
          return null;
        case 2:
          bIn.complete();
          await bGo.future;
          return good;
        default:
          cIn.complete();
          return null;
      }
    };
    final a = store().find(pin);
    await aIn.future;
    final b = store().find(pin);
    await bIn.future;
    expect(claim().existsSync(), isTrue, reason: 'B holds a claim');

    aGo.complete();
    await a;
    final claimAfterA = claim().existsSync();
    print('B still working; its claim exists after A finished: $claimAfterA');
    expect(claimAfterA, isFalse);

    final c = store().find(pin);
    await cIn.future.timeout(const Duration(seconds: 10));
    print('C entered the locked section while B was still inside it');
    expect(bGo.isCompleted, isFalse);
    await c;

    bGo.complete();
    Object? bError;
    try {
      await b;
    } on PathNotFoundException catch (error) {
      bError = error;
    }
    print('B finished with: ${bError ?? 'no error'}');
  });

  test('CLAIM 4: hashing a cached file as a stream leaves timers running; '
      'hashing bytes in one call does not', () async {
    const megabyte = 1024 * 1024;
    final file = File('${root.path}/big');
    final sink = file.openWrite();
    final chunk = Uint8List(megabyte);
    for (var i = 0; i < 256; i++) {
      sink.add(chunk);
    }
    await sink.close();

    Future<(Duration, Duration)> timed(Future<void> Function() body) async {
      final watch = Stopwatch()..start();
      var last = Duration.zero, gap = Duration.zero;
      void tick() {
        final now = watch.elapsed;
        if (now - last > gap) gap = now - last;
        last = now;
      }

      final timer = Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => tick(),
      );
      await body();
      final elapsed = watch.elapsed;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      timer.cancel();
      return (elapsed, gap);
    }

    final (streamed, streamedGap) = await timed(() async {
      await sha256.bind(file.openRead()).first;
    });
    print(
      'stream: 256 MB in ${streamed.inMilliseconds} ms '
      '(${(256000 / streamed.inMilliseconds).toStringAsFixed(0)} MB/s), '
      'longest timer gap ${streamedGap.inMilliseconds} ms',
    );
    expect(streamedGap, lessThan(const Duration(seconds: 5)));

    final bytes = Uint8List(64 * megabyte);
    final (whole, wholeGap) = await timed(() async {
      sha256.convert(bytes);
    });
    print(
      'one call: 64 MB in ${whole.inMilliseconds} ms '
      '(${(64000 / whole.inMilliseconds).toStringAsFixed(0)} MB/s), '
      'longest timer gap ${wholeGap.inMilliseconds} ms',
    );
    expect(wholeGap.inMilliseconds, greaterThanOrEqualTo(whole.inMilliseconds));
  });
}
