import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_on_it/src/engine/shared_lifecycle_hub.dart';
import 'package:focus_on_it/src/models/focus_app_lifecycle_callbacks.dart';

class _TestLifecycleClient implements SharedLifecycleClient {
  _TestLifecycleClient({
    this.lifecycleCallbacks,
    this.onForeground,
    this.onAncestorChange,
  });

  @override
  FocusAppLifecycleCallbacks? lifecycleCallbacks;

  void Function(bool isInForeground)? onForeground;
  VoidCallback? onAncestorChange;

  @override
  void onForegroundChanged(bool isInForeground) =>
      onForeground?.call(isInForeground);

  @override
  void onRouteSyncFlush() {}

  @override
  void onAncestorVisibilityChanged() => onAncestorChange?.call();
}

void main() {
  group('SharedLifecycleHub', () {
    testWidgets('tracks mobile foreground transitions without duplicates',
        (tester) async {
      final hub = SharedLifecycleHub(tester.binding);
      final foregroundEvents = <bool>[];
      final stateHistory = <(AppLifecycleState?, AppLifecycleState)>[];
      var hideCount = 0;
      var showCount = 0;
      var inactiveCount = 0;
      var restartCount = 0;

      final client = _TestLifecycleClient(
        onForeground: foregroundEvents.add,
        lifecycleCallbacks: FocusAppLifecycleCallbacks(
          onHide: () => hideCount++,
          onShow: () => showCount++,
          onInactive: () => inactiveCount++,
          onRestart: () => restartCount++,
          onStateChange: (oldState, newState) =>
              stateHistory.add((oldState, newState)),
        ),
      );
      hub.subscribeClient(client);
      addTearDown(() {
        hub.unsubscribeClient(client);
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      });

      expect(hub.isInForeground, isTrue);

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);

      expect(foregroundEvents, [false]);
      expect(hub.isInForeground, isFalse);
      expect(inactiveCount, 1);
      expect(hideCount, 1);

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      expect(foregroundEvents, [false, true]);
      expect(hub.isInForeground, isTrue);
      expect(showCount, 1);
      expect(restartCount, 1);
      expect(stateHistory.last.$2, AppLifecycleState.resumed);
    });

    testWidgets('tracks desktop/web hide transitions without paused state',
        (tester) async {
      final hub = SharedLifecycleHub(tester.binding);
      final foregroundEvents = <bool>[];
      final client = _TestLifecycleClient(onForeground: foregroundEvents.add);
      hub.subscribeClient(client);
      addTearDown(() {
        hub.unsubscribeClient(client);
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      });

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);

      expect(foregroundEvents, [false]);
      expect(hub.isInForeground, isFalse);

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      expect(foregroundEvents, [false, true]);
      expect(hub.isInForeground, isTrue);
    });

    testWidgets('uses updated lifecycleCallbacks from client cleanly',
        (tester) async {
      final hub = SharedLifecycleHub(tester.binding);
      final foregroundEvents = <bool>[];
      var firstHideCount = 0;
      var secondHideCount = 0;

      final client = _TestLifecycleClient(
        onForeground: foregroundEvents.add,
        lifecycleCallbacks: FocusAppLifecycleCallbacks(
          onHide: () => firstHideCount++,
        ),
      );
      hub.subscribeClient(client);
      addTearDown(() {
        hub.unsubscribeClient(client);
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      });

      client.lifecycleCallbacks = FocusAppLifecycleCallbacks(
        onHide: () => secondHideCount++,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(firstHideCount, 0);
      expect(secondHideCount, 1);
      expect(foregroundEvents, [false]);
    });

    testWidgets(
      'isolates exceptions across clients on foreground and lifecycle dispatch',
      (tester) async {
        final hub = SharedLifecycleHub(tester.binding);
        final receivedForeground = <bool>[];
        var siblingHideCount = 0;

        final throwingClient = _TestLifecycleClient(
          onForeground: (_) => throw StateError('foreground boom'),
          lifecycleCallbacks: FocusAppLifecycleCallbacks(
            onHide: () => throw StateError('hide boom'),
          ),
        );
        final healthyClient = _TestLifecycleClient(
          onForeground: receivedForeground.add,
          lifecycleCallbacks: FocusAppLifecycleCallbacks(
            onHide: () => siblingHideCount++,
          ),
        );

        hub
          ..subscribeClient(throwingClient)
          ..subscribeClient(healthyClient);
        addTearDown(() {
          hub
            ..unsubscribeClient(throwingClient)
            ..unsubscribeClient(healthyClient);
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        });

        final reported = <Object>[];
        final previousOnError = FlutterError.onError;
        FlutterError.onError = (details) => reported.add(details.exception);
        addTearDown(() => FlutterError.onError = previousOnError);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);

        expect(reported, hasLength(2));
        expect(reported.first, isA<StateError>());
        expect(reported.last, isA<StateError>());
        expect(receivedForeground, [false]);
        expect(siblingHideCount, 1);
      },
    );

    testWidgets(
      'retains binding instance across full unmount and resubscribe without '
      'leaking persistent frame callbacks',
      (tester) async {
        final hubA = SharedLifecycleHub(tester.binding);
        final offstageA = RenderOffstage(offstage: false);
        var watchCallsA = 0;

        final clientA = _TestLifecycleClient(
          onAncestorChange: () => watchCallsA++,
        );
        hubA
          ..subscribeClient(clientA)
          ..watchOffstage(offstageA, clientA);

        SchedulerBinding.instance.scheduleFrame();
        await tester.pump();
        expect(watchCallsA, 1);

        hubA
          ..unwatchOffstage(offstageA, clientA)
          ..unsubscribeClient(clientA);

        final hubB = SharedLifecycleHub(tester.binding);
        expect(identical(hubA, hubB), isTrue);

        final offstageB = RenderOffstage(offstage: false);
        var watchCallsB = 0;
        final clientB = _TestLifecycleClient(
          onAncestorChange: () => watchCallsB++,
        );
        hubB
          ..subscribeClient(clientB)
          ..watchOffstage(offstageB, clientB);
        addTearDown(() {
          hubB
            ..unwatchOffstage(offstageB, clientB)
            ..unsubscribeClient(clientB);
        });

        SchedulerBinding.instance.scheduleFrame();
        await tester.pump();
        expect(watchCallsA, 1);
        expect(watchCallsB, 1);
      },
    );

    testWidgets(
      'handles detached state and swap-remove when unwatching first node',
      (tester) async {
        final hub = SharedLifecycleHub(tester.binding);
        var detachCount = 0;
        var ancestorChanges = 0;
        final offstage1 = RenderOffstage(offstage: false);
        final offstage2 = RenderOffstage(offstage: false);
        final client = _TestLifecycleClient(
          onAncestorChange: () => ancestorChanges++,
          lifecycleCallbacks: FocusAppLifecycleCallbacks(
            onDetach: () => detachCount++,
          ),
        );

        hub
          ..subscribeClient(client)
          ..watchOffstage(offstage1, client)
          ..watchOffstage(offstage2, client)
          ..unwatchOffstage(offstage1, client);
        addTearDown(() {
          hub
            ..unwatchOffstage(offstage2, client)
            ..unsubscribeClient(client);
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        });

        SchedulerBinding.instance.scheduleFrame();
        await tester.pump();
        expect(ancestorChanges, 1);

        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
          ..handleAppLifecycleStateChanged(AppLifecycleState.detached);

        expect(detachCount, 1);
        expect(hub.isInForeground, isFalse);
      },
    );

    testWidgets(
      'initializes isInForeground accurately from inactive, hidden, and '
      'detached binding states',
      (tester) async {
        final hub = SharedLifecycleHub(tester.binding);
        addTearDown(
          () => tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );

        final client = _TestLifecycleClient();

        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        hub.subscribeClient(client);
        expect(hub.isInForeground, isTrue);
        hub.unsubscribeClient(client);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        hub.subscribeClient(client);
        expect(hub.isInForeground, isFalse);
        hub.unsubscribeClient(client);

        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.detached);
        hub.subscribeClient(client);
        expect(hub.isInForeground, isFalse);
        hub.unsubscribeClient(client);
      },
    );
  });
}
