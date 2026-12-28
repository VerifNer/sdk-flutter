// Kept in step with the React Native SDK's src/__tests__/liveness.test.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/liveness.dart';

Duration ms(num n) => Duration(microseconds: (n * 1000).round());

void main() {
  test('the challenge is left and right in a random order', () {
    expect(pickChallenge(() => 0.2), [Direction.left, Direction.right]);
    expect(pickChallenge(() => 0.9), [Direction.right, Direction.left]);
  });

  test(
      'the burst shows each direction in turn, takes a frame every '
      'frameInterval and ends', () {
    final lead = leadTime.inMilliseconds;
    final each = directionTime.inMilliseconds;
    final tailMs = tailTime.inMilliseconds;
    final b = Burst(const [Direction.right, Direction.left], ms(1000));
    final start = b.tick(ms(1000));
    expect(start.direction, isNull);
    expect(start.progress, 0);
    expect(start.capture, isTrue);
    expect(start.done, isFalse);
    expect(b.tick(ms(1000 + 100)).capture, isFalse,
        reason: 'too soon for another frame');
    final first = b.tick(ms(1000 + lead + 10));
    expect(first.direction, Direction.right);
    expect(first.progress, lessThan(0.05));
    final mid = b.tick(ms(1000 + lead + each / 2));
    expect(mid.direction, Direction.right);
    expect(mid.progress, closeTo(0.5, 0.01));
    expect(b.tick(ms(1000 + lead + each + 10)).direction, Direction.left);
    // The last arrow stays through the tail, and frames keep coming.
    final tail = b.tick(ms(1000 + lead + 2 * each + tailMs / 2));
    expect(tail.direction, Direction.left);
    expect(tail.done, isFalse);
    final end = b.tick(ms(1000 + lead + 2 * each + tailMs));
    expect(end.done, isTrue);
    expect(end.direction, isNull);
    expect(end.capture, isFalse, reason: 'no frame once done');
  });

  test('frames are capped at what the API accepts', () {
    final lead = leadTime.inMilliseconds;
    final each = directionTime.inMilliseconds;
    final tailMs = tailTime.inMilliseconds;
    final frame = frameInterval.inMilliseconds;
    final b = Burst(
        const [Direction.left, Direction.right, Direction.up], Duration.zero);
    var n = 0;
    for (var t = 0.0; t < lead + 3 * each + tailMs; t += frame / 2) {
      if (b.tick(ms(t)).capture) n++;
    }
    expect(n, lessThanOrEqualTo(maxFrames));
    expect(n, greaterThanOrEqualTo(9));
    // Two directions: the whole burst fits in the cap, with frames into the
    // tail.
    final two = Burst(const [Direction.left, Direction.right], Duration.zero);
    var last = 0;
    var m = 0;
    for (var t = 0; t < lead + 2 * each + tailMs; t += 50) {
      if (two.tick(ms(t)).capture) {
        m++;
        last = t;
      }
    }
    expect(m, maxFrames);
    expect(last, greaterThan(lead + 2 * each));
  });

  test('frames from a mirrored preview are sent with the directions they show',
      () {
    const lr = [Direction.left, Direction.right];
    expect(asSeen(lr, mirrored: false), lr);
    expect(asSeen(lr, mirrored: true), [Direction.right, Direction.left]);
    expect(asSeen(const [Direction.up, Direction.left], mirrored: true),
        [Direction.up, Direction.right]);
  });

  test('the burst goes up as the API expects it', () {
    expect(
      const LivenessBurst(challenge: [Direction.left], frames: ['a']).toJson(),
      {
        'challenge': ['left'],
        'frames': ['a'],
      },
    );
  });
}
