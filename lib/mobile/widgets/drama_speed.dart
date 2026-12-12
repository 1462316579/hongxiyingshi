import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Playback speeds for short-drama playback.
///
/// [userDefaultSpeed] and temporary hold speed are deliberately independent:
/// ending a temporary hold restores [userDefaultSpeed], never a hard-coded 1x.
class DramaSpeedController extends ValueNotifier<DramaSpeedSnapshot> {
  DramaSpeedController({
    double userDefaultSpeed = 1.0,
    double holdSpeedMultiplier = 2.0,
  }) : _userDefaultSpeed = _validSpeed(userDefaultSpeed, 1.0),
       _holdSpeedMultiplier = _validSpeed(holdSpeedMultiplier, 2.0),
       super(
         const DramaSpeedSnapshot(
           userDefaultSpeed: 1.0,
           holdSpeedMultiplier: 2.0,
           isHolding: false,
           isSpeedLocked: false,
           currentSpeed: 1.0,
         ),
       ) {
    _emit(notifyPlayer: false);
  }

  double _userDefaultSpeed;
  final double _holdSpeedMultiplier;
  bool _isHolding = false;
  bool _isSpeedLocked = false;

  Future<void> Function(double speed)? onSpeedChanged;

  double get userDefaultSpeed => _userDefaultSpeed;
  double get holdSpeedMultiplier => _holdSpeedMultiplier;
  double get currentSpeed =>
      (_isHolding || _isSpeedLocked) ? _holdSpeedMultiplier : _userDefaultSpeed;
  bool get isHolding => _isHolding;
  bool get isSpeedLocked => _isSpeedLocked;
  bool get isBoosting => currentSpeed != _userDefaultSpeed;

  static double _validSpeed(double value, double fallback) =>
      value.isFinite && value > 0 ? value : fallback;

  void setUserDefaultSpeed(double speed) {
    _userDefaultSpeed = _validSpeed(speed, _userDefaultSpeed);
    _applySpeed();
  }

  /// Begin temporary acceleration. Locked speed cannot be interrupted.
  void startHold() {
    if (_isSpeedLocked || _isHolding) return;
    _isHolding = true;
    _applySpeed();
  }

  /// End temporary acceleration, restoring [userDefaultSpeed] unless locked.
  void endHold() {
    if (_isSpeedLocked || !_isHolding) return;
    _isHolding = false;
    _applySpeed();
  }

  /// Cancel a lost/cancelled press without discarding an already-locked speed.
  void cancelHold() {
    if (_isSpeedLocked || !_isHolding) return;
    _isHolding = false;
    _applySpeed();
  }

  /// Lock hold acceleration until explicitly toggled again.
  void lockSpeed() {
    if (_isSpeedLocked) return;
    _isSpeedLocked = true;
    _isHolding = true;
    _applySpeed();
  }

  void unlockSpeed() {
    if (!_isSpeedLocked) return;
    _isSpeedLocked = false;
    _isHolding = false;
    _applySpeed();
  }

  void toggleSpeedLock() {
    if (_isSpeedLocked) {
      unlockSpeed();
    } else {
      lockSpeed();
    }
  }

  /// Stop boosting/locking and restore [userDefaultSpeed].
  void resetSpeed() {
    if (!_isHolding && !_isSpeedLocked) return;
    _isHolding = false;
    _isSpeedLocked = false;
    _applySpeed();
  }

  void _applySpeed() => _emit();

  void _emit({bool notifyPlayer = true}) {
    value = DramaSpeedSnapshot(
      userDefaultSpeed: _userDefaultSpeed,
      holdSpeedMultiplier: _holdSpeedMultiplier,
      isHolding: _isHolding,
      isSpeedLocked: _isSpeedLocked,
      currentSpeed: currentSpeed,
    );
    if (!notifyPlayer) return;
    final callback = onSpeedChanged;
    if (callback == null) return;
    unawaited(callback(currentSpeed));
  }
}

@immutable
class DramaSpeedSnapshot {
  const DramaSpeedSnapshot({
    required this.userDefaultSpeed,
    required this.holdSpeedMultiplier,
    required this.isHolding,
    required this.isSpeedLocked,
    required this.currentSpeed,
  });

  final double userDefaultSpeed;
  final double holdSpeedMultiplier;
  final bool isHolding;
  final bool isSpeedLocked;
  final double currentSpeed;

  bool get isBoosting => currentSpeed != userDefaultSpeed;
}

/// Right-side short-drama long-press acceleration + upward speed-lock gesture.
///
/// No competing vertical-drag recognizer is registered. Long-press movement is
/// read from [LongPressMoveUpdateDetails.offsetFromOrigin], so upward locking
/// cannot race a separate pan/drag recognizer.
class DramaSideSpeedGesture extends StatefulWidget {
  const DramaSideSpeedGesture({
    super.key,
    required this.speed,
    this.upSwipeDistance = 36,
    this.hapticFeedback = true,
  });

  final DramaSpeedController speed;
  final double upSwipeDistance;
  final bool hapticFeedback;

  @override
  State<DramaSideSpeedGesture> createState() => _DramaSideSpeedGestureState();
}

class _DramaSideSpeedGestureState extends State<DramaSideSpeedGesture> {
  bool _lockTriggered = false;
  bool _wasSpeedLocked = false;

  void _haptic() {
    if (!widget.hapticFeedback) return;
    unawaited(HapticFeedback.lightImpact());
  }

  void _onLongPressStart(LongPressStartDetails details) {
    _wasSpeedLocked = widget.speed.isSpeedLocked;
    _lockTriggered = false;
    _haptic();
    if (_wasSpeedLocked) return; // Keep locked 2x; don't reset it.
    widget.speed.startHold();
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_lockTriggered) return;
    if (details.offsetFromOrigin.dy >= -widget.upSwipeDistance.abs()) return;
    _lockTriggered = true;
    _haptic();
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (_lockTriggered) {
      widget.speed
          .toggleSpeedLock(); // Lock normal → 2x; unlock locked 2x → normal.
      _showSpeedLockToast();
    } else if (!_wasSpeedLocked) {
      widget.speed.endHold(); // Ordinary temporary acceleration.
    }
    _lockTriggered = false;
    _wasSpeedLocked = false;
  }

  void _onLongPressCancel() {
    _lockTriggered = false;
    _wasSpeedLocked = false;
    widget.speed.cancelHold(); // No-op when speed is locked.
  }

  void _showSpeedLockToast() {
    final locked = widget.speed.isSpeedLocked;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(locked ? '倍速已锁定' : '倍速已解锁'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      onLongPressCancel: _onLongPressCancel,
      child: const SizedBox.expand(),
    );
  }
}

/// `AnimatedOpacity` speed badge; only this listener rebuilds on speed changes.
class DramaSpeedIndicator extends StatelessWidget {
  const DramaSpeedIndicator({super.key, required this.speed});

  final DramaSpeedController speed;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DramaSpeedSnapshot>(
      valueListenable: speed,
      builder: (context, snapshot, _) {
        final speedText = snapshot.currentSpeed.toStringAsFixed(1);
        final label = snapshot.isSpeedLocked
            ? '${speedText}x 倍速已锁定'
            : '${speedText}x 倍速播放中';
        return AnimatedOpacity(
          opacity: snapshot.isBoosting ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 180),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x66000000),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: snapshot.isSpeedLocked
                    ? Colors.white.withValues(alpha: .5)
                    : Colors.transparent,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    snapshot.isSpeedLocked
                        ? Icons.lock_rounded
                        : Icons.fast_forward_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
