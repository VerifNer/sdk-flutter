// Kept identical to @verifner/web (src/liveness.ts) and the React Native SDK
// (src/core/liveness.ts).
//
// Active liveness: after the frontal selfie, the person is asked to turn
// their head in a random order while small frames are taken. The phone only
// paces the challenge and collects; the server reads the head pose on each
// frame against the selfie and judges the sequence (the `liveness` check).
// This file is the pure part: the challenge and its timing.
import 'dart:math' as math;

/// The person's own directions: [left] is towards their left shoulder.
enum Direction {
  /// Towards the person's left shoulder.
  left,

  /// Towards the person's right shoulder.
  right,

  /// Chin up.
  up,
}

/// How long each direction is shown. A person needs about a second to read
/// the arrow, come back from the previous turn and turn the other way: with
/// 1.6 s per direction the second turn was reached only as the burst ended.
const Duration directionTime = Duration(milliseconds: 2200);

/// How often a frame is taken.
const Duration frameInterval = Duration(milliseconds: 450);

/// The API accepts up to 12 frames: (lead + 2 × direction + tail) / frame is 12.
const int maxFrames = 12;

/// The API wants at least three frames; a burst cut short (a very slow
/// phone) is simply not sent.
const int minFrames = 3;

/// A moment before the first instruction, so the first frames are neutral.
const Duration leadTime = Duration(milliseconds: 400);

/// Frames keep coming this long after the last arrow: the last turn is
/// usually still in progress.
const Duration tailTime = Duration(milliseconds: 700);

/// A random order of left and right. `up` is reserved.
List<Direction> pickChallenge([double Function()? random]) =>
    (random ?? math.Random().nextDouble)() < 0.5
        ? const [Direction.left, Direction.right]
        : const [Direction.right, Direction.left];

/// What the challenge screen shows at one moment.
final class BurstState {
  /// What the challenge screen shows at one moment.
  const BurstState({
    required this.direction,
    required this.progress,
    required this.capture,
    required this.done,
  });

  /// The direction to show now; null before the first and after the last.
  final Direction? direction;

  /// 0..1 within the current direction.
  final double progress;

  /// A frame is due now.
  final bool capture;

  /// The burst is over.
  final bool done;
}

/// Paces a challenge from [start]; [tick] says what to show and whether to
/// take a frame.
class Burst {
  /// Paces [challenge] from [start].
  Burst(this.challenge, this.start);

  /// The directions, in order.
  final List<Direction> challenge;

  /// When the burst began.
  final Duration start;

  Duration? _lastFrameAt;
  int _frames = 0;

  /// What to show at [now], on the same clock as [start].
  BurstState tick(Duration now) {
    final t = (now - start).inMicroseconds;
    final lead = leadTime.inMicroseconds;
    final each = directionTime.inMicroseconds;
    final shown = lead + challenge.length * each;
    final done = t >= shown + tailTime.inMicroseconds;
    final i = ((t - lead) / each).floor();
    // The last arrow stays up through the tail, so the person holds the turn
    // while the last frames are taken.
    final direction = t < lead || done || challenge.isEmpty
        ? null
        : challenge[math.min(i, challenge.length - 1)];
    final double progress;
    if (done) {
      progress = 1;
    } else if (t < lead) {
      progress = 0;
    } else {
      progress = math.min(
        1,
        ((t - lead) % each) / each + (i >= challenge.length ? 1 : 0),
      );
    }
    var capture = false;
    final last = _lastFrameAt;
    if (!done &&
        (last == null || now - last >= frameInterval) &&
        _frames < maxFrames) {
      capture = true;
      _lastFrameAt = now;
      _frames++;
    }
    return BurstState(
      direction: direction,
      progress: progress,
      capture: capture,
      done: done,
    );
  }
}

/// The arrow for [direction] on a mirrored preview: the person's left is on
/// their left.
String arrowFor(Direction direction) => switch (direction) {
      Direction.left => '←',
      Direction.right => '→',
      Direction.up => '↑',
    };

/// The challenge as the frames show it. The API reads each turn in image
/// coordinates of an unmirrored picture, like the selfie; frames copied from
/// a mirrored preview show every left turn as a right one, so the directions
/// sent are swapped to match them.
List<Direction> asSeen(List<Direction> challenge, {required bool mirrored}) {
  if (!mirrored) return challenge;
  return [
    for (final d in challenge)
      switch (d) {
        Direction.left => Direction.right,
        Direction.right => Direction.left,
        Direction.up => Direction.up,
      },
  ];
}

/// What goes up with the selfie as the `liveness` field.
final class LivenessBurst {
  /// The challenge shown and the frames taken meanwhile.
  const LivenessBurst({required this.challenge, required this.frames});

  /// The directions, as the frames show them (see [asSeen]).
  final List<Direction> challenge;

  /// Small JPEGs, base64, in the order they were taken.
  final List<String> frames;

  /// The API's `liveness` field.
  Map<String, Object> toJson() => {
        'challenge': [for (final d in challenge) d.name],
        'frames': frames,
      };
}
