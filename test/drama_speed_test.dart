import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/widgets/drama_speed.dart';

void main() {
  test('temporary hold restores user default speed, not hard-coded 1x', () {
    final speed = DramaSpeedController(userDefaultSpeed: 1.25);
    final applied = <double>[];
    speed.onSpeedChanged = (value) async => applied.add(value);

    expect(speed.userDefaultSpeed, 1.25);
    expect(speed.currentSpeed, 1.25);

    speed.startHold();
    expect(speed.isHolding, isTrue);
    expect(speed.currentSpeed, 2.0);
    expect(applied.last, 2.0);

    speed.endHold();
    expect(speed.isHolding, isFalse);
    expect(speed.currentSpeed, 1.25); // Not 1.0.
    expect(applied.last, 1.25);
  });

  test('locked speed survives temporary press callbacks; only explicit unlock resets', () {
    final speed = DramaSpeedController(userDefaultSpeed: 1.25);

    speed.startHold();
    speed.lockSpeed();
    expect(speed.isSpeedLocked, isTrue);
    expect(speed.currentSpeed, 2.0);

    speed.endHold();
    speed.cancelHold();
    speed.startHold();
    speed.endHold();
    expect(speed.currentSpeed, 2.0);

    speed.unlockSpeed();
    expect(speed.isSpeedLocked, isFalse);
    expect(speed.currentSpeed, 1.25);
  });

  test('cancelled hold restores user default; reset clears lock + hold', () {
    final speed = DramaSpeedController(userDefaultSpeed: 1.5);

    speed.startHold();
    speed.cancelHold();
    expect(speed.currentSpeed, 1.5);

    speed.lockSpeed();
    speed.resetSpeed();
    expect(speed.isSpeedLocked, isFalse);
    expect(speed.isHolding, isFalse);
    expect(speed.currentSpeed, 1.5);
  });

  test('toggleSpeedLock switches hold speed without losing user default', () {
    final speed = DramaSpeedController(userDefaultSpeed: 1.25);

    speed.toggleSpeedLock();
    expect(speed.currentSpeed, 2.0);
    speed.toggleSpeedLock();
    expect(speed.currentSpeed, 1.25);
  });

  testWidgets(
    'right-side long-press + upward-swipe + release toggles locked 2x',
    (tester) async {
      final speed = DramaSpeedController(userDefaultSpeed: 1.25);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              height: 300,
              child: DramaSideSpeedGesture(speed: speed, hapticFeedback: false),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(DramaSideSpeedGesture));

      Future<void> longPressUp() async {
        final gesture = await tester.startGesture(center);
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 1));
        expect(speed.currentSpeed, 2.0);
        await gesture.moveBy(const Offset(0, -50));
        await tester.pump();
        await gesture.up();
        await tester.pump();
      }

      // Normal speed + long-press + upward swipe + release = locked 2x.
      await longPressUp();
      expect(speed.isSpeedLocked, isTrue);
      expect(speed.currentSpeed, 2.0);

      // Locked 2x + same gesture + release = restore user normal speed.
      await longPressUp();
      expect(speed.isSpeedLocked, isFalse);
      expect(speed.isHolding, isFalse);
      expect(speed.currentSpeed, 1.25);
    },
  );

  testWidgets('cancelled long press restores user default when not locked', (
    tester,
  ) async {
    final speed = DramaSpeedController(userDefaultSpeed: 1.25);

    await tester.pumpWidget(
      MaterialApp(
        home: DramaSideSpeedGesture(speed: speed, hapticFeedback: false),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DramaSideSpeedGesture)),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 1));
    expect(speed.isHolding, isTrue);
    await gesture.cancel();
    await tester.pump();
    expect(speed.currentSpeed, 1.25);
  });

  testWidgets(
    'speed badge uses AnimatedOpacity + ValueListenableBuilder + lock state',
    (tester) async {
      final speed = DramaSpeedController(userDefaultSpeed: 1.25);

      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: DramaSpeedIndicator(speed: speed)),
        ),
      );

      final animated = tester.widget<AnimatedOpacity>(
        find.byType(AnimatedOpacity),
      );
      expect(animated.opacity, 0.0);

      speed.lockSpeed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('2.0x 倍速已锁定'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    },
  );
}
