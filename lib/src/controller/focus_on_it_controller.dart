import 'package:flutter/foundation.dart';
import 'package:focus_on_it/src/models/focus_state.dart';

/// Controller that exposes reactive [FocusState] updates for a `FocusOnIt`.
class FocusOnItController extends ValueNotifier<FocusState> {
  /// Creates a [FocusOnItController] with an optional initial [value].
  // ignore: matching_super_parameters
  FocusOnItController([super.value = FocusState.initial]);

  bool _disposed = false;
  Object? _owner;

  /// Whether the tracked widget currently has focus.
  bool get isFocused => value.isFocused;

  /// Whether the tracked widget is currently visible in its route and viewport.
  bool get isVisible => value.isVisible;

  /// Whether the application is currently in the foreground.
  bool get isInForeground => value.isInForeground;

  /// The current visible fraction in `[0.0, 1.0]`.
  double get visibleFraction => value.visibleFraction;

  @override
  void dispose() {
    _disposed = true;
    _owner = null;
    super.dispose();
  }
}

/// Package-internal helper marking [owner] as the active binder of
/// [controller].
void attachFocusOnItController(
  FocusOnItController controller,
  Object owner,
) {
  if (controller._disposed) return;
  controller._owner = owner;
}

/// Package-internal helper releasing [owner] from [controller] if still bound.
void detachFocusOnItController(
  FocusOnItController controller,
  Object owner,
) {
  if (identical(controller._owner, owner)) {
    controller._owner = null;
  }
}

/// Package-internal helper checking whether [owner] still owns [controller].
bool isFocusOnItControllerOwner(
  FocusOnItController controller,
  Object owner,
) {
  return !controller._disposed && identical(controller._owner, owner);
}

/// Package-internal helper to sync [controller] when [nextState] changes.
void updateFocusOnItController(
  FocusOnItController controller,
  FocusState nextState,
) {
  if (controller._disposed) return;
  if (controller.value != nextState) {
    controller.value = nextState;
  }
}
