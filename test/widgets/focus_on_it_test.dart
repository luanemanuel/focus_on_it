import 'dart:math' as math;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_on_it/focus_on_it.dart';
import 'package:focus_on_it/src/controller/focus_on_it_controller.dart';

void main() {
  group('mount', () {
    testWidgets('triggers onFocus and onVisibilityGained on initial build',
        (tester) async {
      final events = <String>[];
      final controller = FocusOnItController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusOnIt(
            controller: controller,
            onFocus: () => events.add('focus'),
            onVisibilityGained: () => events.add('visGained'),
            child: const Text('Home'),
          ),
        ),
      );

      expect(find.text('Home'), findsOneWidget);
      expect(events, ['focus', 'visGained']);
      expect(controller.isFocused, isTrue);
      expect(controller.isVisible, isTrue);
      expect(controller.isInForeground, isTrue);
      expect(controller.visibleFraction, 1.0);
    });

    testWidgets('suppresses initial callbacks when triggerOnInit is false',
        (tester) async {
      final events = <String>[];
      final controller = FocusOnItController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusOnIt(
            controller: controller,
            triggerOnInit: false,
            onFocus: () => events.add('focus'),
            onVisibilityGained: () => events.add('visGained'),
            child: const Text('Home'),
          ),
        ),
      );

      expect(events, isEmpty);
      expect(controller.isFocused, isTrue);
    });
  });

  group('navigation & tabs', () {
    testWidgets('fires onUnfocus and onFocus on route push and pop',
        (tester) async {
      final events = <String>[];
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        WidgetsApp(
          navigatorKey: navigatorKey,
          color: const Color(0xFF000000),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => builder(context),
          ),
          home: FocusOnIt(
            onFocus: () => events.add('focus'),
            onUnfocus: () => events.add('unfocus'),
            onVisibilityGained: () => events.add('visGained'),
            onVisibilityLost: () => events.add('visLost'),
            child: const Text('First'),
          ),
        ),
      );

      expect(events, ['focus', 'visGained']);
      events.clear();

      navigatorKey.currentState!.push<void>(
        PageRouteBuilder<void>(
          pageBuilder: (_, __, ___) => const Text('Second'),
        ),
      );
      await tester.pump();

      expect(events, ['unfocus', 'visLost']);
      events.clear();

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(events, ['focus', 'visGained']);
    });

    testWidgets(
        'focuses pushed routes with HeroController without extra rebuilds',
        (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      final pushedController = FocusOnItController();
      addTearDown(pushedController.dispose);
      final pushedEvents = <String>[];

      await tester.pumpWidget(
        WidgetsApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [HeroController()],
          color: const Color(0xFFFFFFFF),
          pageRouteBuilder: <T>(settings, pageBuilder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => pageBuilder(context),
          ),
          home: const Text('Home'),
        ),
      );

      navigatorKey.currentState!.push<void>(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (_, __, ___) => FocusOnIt(
            controller: pushedController,
            onFocus: () => pushedEvents.add('focus'),
            child: Builder(
              builder: (context) =>
                  Text('focused=${FocusOnIt.isFocusedOf(context)}'),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(pushedEvents, ['focus']);
      expect(pushedController.isFocused, isTrue);
      expect(find.text('focused=true'), findsOneWidget);
    });

    testWidgets('unfocuses behind dialogs when includeDialogs is true',
        (tester) async {
      final events = <String>[];
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        WidgetsApp(
          navigatorKey: navigatorKey,
          color: const Color(0xFF000000),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => builder(context),
          ),
          home: FocusOnIt(
            onFocus: () => events.add('focus'),
            onUnfocus: () => events.add('unfocus'),
            child: const Text('Base'),
          ),
        ),
      );

      events.clear();

      navigatorKey.currentState!.push<void>(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const Text('Dialog'),
        ),
      );
      await tester.pump();
      expect(events, ['unfocus']);

      events.clear();
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(events, ['focus']);
    });

    testWidgets('keeps focus behind dialogs when includeDialogs is false',
        (tester) async {
      final events = <String>[];
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        WidgetsApp(
          navigatorKey: navigatorKey,
          color: const Color(0xFF000000),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => builder(context),
          ),
          home: FocusOnIt(
            includeDialogs: false,
            onFocus: () => events.add('focus'),
            onUnfocus: () => events.add('unfocus'),
            child: const Text('Base'),
          ),
        ),
      );

      events.clear();

      navigatorKey.currentState!.push<void>(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, __, ___) => const Text('Dialog'),
        ),
      );
      await tester.pump();
      expect(events, isEmpty);
    });

    testWidgets('tracks TickerMode and IndexedStack switches', (tester) async {
      final tab0Events = <String>[];
      final tab1Events = <String>[];
      var activeIndex = 0;
      late StateSetter setHostState;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return IndexedStack(
                index: activeIndex,
                children: [
                  FocusOnIt(
                    onFocus: () => tab0Events.add('focus'),
                    onUnfocus: () => tab0Events.add('unfocus'),
                    child: const Text('Tab 0'),
                  ),
                  FocusOnIt(
                    onFocus: () => tab1Events.add('focus'),
                    onUnfocus: () => tab1Events.add('unfocus'),
                    child: const Text('Tab 1'),
                  ),
                ],
              );
            },
          ),
        ),
      );

      expect(tab0Events, ['focus']);
      expect(tab1Events, isEmpty);

      setHostState(() => activeIndex = 1);
      await tester.pump();

      expect(tab0Events, ['focus', 'unfocus']);
      expect(tab1Events, ['focus']);
    });

    testWidgets('switches active const tabs inside IndexedStack',
        (tester) async {
      final tabTracker = _ConstTabTracker();
      addTearDown(_ConstTabTracker.reset);
      _ConstTabTracker.active = tabTracker;

      var selectedTab = 0;
      late StateSetter updateTab;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              updateTab = setState;
              return IndexedStack(
                index: selectedTab,
                children: const [
                  _ConstIndexedTab(index: 0),
                  _ConstIndexedTab(index: 1),
                  _ConstIndexedTab(index: 2),
                ],
              );
            },
          ),
        ),
      );

      expect(tabTracker.focused, [true, false, false]);
      expect(tabTracker.focusCounts, [1, 0, 0]);
      expect(tabTracker.unfocusCounts, [0, 0, 0]);

      updateTab(() => selectedTab = 1);
      await tester.pump();

      expect(tabTracker.focused, [false, true, false]);
      expect(tabTracker.focusCounts, [1, 1, 0]);
      expect(tabTracker.unfocusCounts, [1, 0, 0]);

      updateTab(() => selectedTab = 2);
      await tester.pump();

      expect(tabTracker.focused, [false, false, true]);
      expect(tabTracker.focusCounts, [1, 1, 1]);
      expect(tabTracker.unfocusCounts, [1, 1, 0]);
    });

    testWidgets('keeps IndexedStack tabs working after unmount and remount',
        (tester) async {
      final tracker = _ConstTabTracker();
      addTearDown(_ConstTabTracker.reset);
      _ConstTabTracker.active = tracker;

      var selectedTab = 0;
      late StateSetter updateTab;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              updateTab = setState;
              return IndexedStack(
                index: selectedTab,
                children: const [
                  _ConstIndexedTab(index: 0),
                  _ConstIndexedTab(index: 1),
                ],
              );
            },
          ),
        ),
      );

      expect(tracker.focusCounts, [1, 0, 0]);

      await tester.pumpWidget(const SizedBox.shrink());
      selectedTab = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              updateTab = setState;
              return IndexedStack(
                index: selectedTab,
                children: const [
                  _ConstIndexedTab(index: 0),
                  _ConstIndexedTab(index: 1),
                ],
              );
            },
          ),
        ),
      );

      expect(tracker.focusCounts, [2, 0, 0]);
      updateTab(() => selectedTab = 1);
      await tester.pump();
      expect(tracker.focusCounts, [2, 1, 0]);
      expect(tracker.focused, [false, true, false]);
    });

    testWidgets('tracks nested Navigator routes inside IndexedStack tabs',
        (tester) async {
      final tab0NavKey = GlobalKey<NavigatorState>();
      final tab1NavKey = GlobalKey<NavigatorState>();
      final tab0RootController = FocusOnItController();
      final tab1RootController = FocusOnItController();
      final tab1DetailController = FocusOnItController();
      addTearDown(tab0RootController.dispose);
      addTearDown(tab1RootController.dispose);
      addTearDown(tab1DetailController.dispose);

      var tab0FocusCount = 0;
      var tab0UnfocusCount = 0;
      var tab1FocusCount = 0;
      var tab1UnfocusCount = 0;
      var selectedTab = 0;
      late StateSetter updateTab;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              updateTab = setState;
              return IndexedStack(
                index: selectedTab,
                children: [
                  Navigator(
                    key: tab0NavKey,
                    onGenerateRoute: (_) => PageRouteBuilder<void>(
                      pageBuilder: (_, __, ___) => FocusOnIt(
                        controller: tab0RootController,
                        onFocus: () => tab0FocusCount++,
                        onUnfocus: () => tab0UnfocusCount++,
                        child: const Text('Tab 0 Root'),
                      ),
                    ),
                  ),
                  Navigator(
                    key: tab1NavKey,
                    onGenerateRoute: (_) => PageRouteBuilder<void>(
                      pageBuilder: (_, __, ___) => FocusOnIt(
                        controller: tab1RootController,
                        onFocus: () => tab1FocusCount++,
                        onUnfocus: () => tab1UnfocusCount++,
                        child: const Text('Tab 1 Root'),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
      await tester.pump();

      expect(tab0RootController.isFocused, isTrue);
      expect(tab1RootController.isFocused, isFalse);
      expect(tab0FocusCount, 1);
      expect(tab1FocusCount, 0);

      updateTab(() => selectedTab = 1);
      await tester.pump();

      expect(tab0RootController.isFocused, isFalse);
      expect(tab1RootController.isFocused, isTrue);
      expect(tab0UnfocusCount, 1);
      expect(tab1FocusCount, 1);

      tab1NavKey.currentState!.push<void>(
        PageRouteBuilder<void>(
          pageBuilder: (_, __, ___) => FocusOnIt(
            controller: tab1DetailController,
            child: const Text('Tab 1 Detail'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tab1RootController.isFocused, isFalse);
      expect(tab1DetailController.isFocused, isTrue);
      expect(tab0RootController.isFocused, isFalse);
      expect(tab1UnfocusCount, 1);

      tab1NavKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(tab1RootController.isFocused, isTrue);
      expect(tab1FocusCount, 2);

      updateTab(() => selectedTab = 0);
      await tester.pump();

      expect(tab1RootController.isFocused, isFalse);
      expect(tab0RootController.isFocused, isTrue);
      expect(tab0FocusCount, 2);
      expect(tab1UnfocusCount, 2);
    });

    testWidgets(
      'reparenting with GlobalKey between IndexedStack tabs updates focus',
      (tester) async {
        final targetKey = GlobalKey();
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        var putInActiveTab = false;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return IndexedStack(
                  children: [
                    if (putInActiveTab)
                      FocusOnIt(
                        key: targetKey,
                        controller: controller,
                        child: const Text('Moved'),
                      )
                    else
                      const SizedBox.shrink(),
                    if (!putInActiveTab)
                      FocusOnIt(
                        key: targetKey,
                        controller: controller,
                        child: const Text('Moved'),
                      )
                    else
                      const SizedBox.shrink(),
                  ],
                );
              },
            ),
          ),
        );

        expect(controller.isFocused, isFalse);

        rebuild(() => putInActiveTab = true);
        await tester.pump();

        expect(controller.isFocused, isTrue);
      },
    );

    testWidgets(
      'reparenting with GlobalKey under a covering dialog stays unfocused',
      (tester) async {
        final navigatorKey = GlobalKey<NavigatorState>();
        final targetKey = GlobalKey();
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        var moveToSecondSlot = false;
        late StateSetter rebuild;

        await tester.pumpWidget(
          WidgetsApp(
            navigatorKey: navigatorKey,
            color: const Color(0xFF000000),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Row(
                  children: [
                    if (!moveToSecondSlot)
                      FocusOnIt(
                        key: targetKey,
                        controller: controller,
                        child: const Text('Moved'),
                      ),
                    if (moveToSecondSlot)
                      FocusOnIt(
                        key: targetKey,
                        controller: controller,
                        child: const Text('Moved'),
                      ),
                  ],
                );
              },
            ),
          ),
        );

        expect(controller.isFocused, isTrue);

        navigatorKey.currentState!.push<void>(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (_, __, ___) => const Text('Dialog'),
          ),
        );
        await tester.pump();
        expect(controller.isFocused, isFalse);

        rebuild(() => moveToSecondSlot = true);
        await tester.pump();
        expect(controller.isFocused, isFalse);

        navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(controller.isFocused, isTrue);
      },
    );
  });

  group('app lifecycle', () {
    testWidgets('tracks foreground transitions and appLifecycle callbacks',
        (tester) async {
      final events = <String>[];

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusOnIt(
            onFocus: () => events.add('focus'),
            onUnfocus: () => events.add('unfocus'),
            onForegroundGained: () => events.add('fgGained'),
            onForegroundLost: () => events.add('fgLost'),
            appLifecycle: FocusAppLifecycleCallbacks(
              onHide: () => events.add('hide'),
              onShow: () => events.add('show'),
            ),
            child: const Text('App'),
          ),
        ),
      );
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );

      events.clear();

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);

      expect(events, ['unfocus', 'fgLost', 'hide']);
      events.clear();

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      expect(events, ['show', 'focus', 'fgGained']);
    });

    testWidgets('keeps route focus on inactive and unfocuses on hidden',
        (tester) async {
      final events = <String>[];
      final controller = FocusOnItController();
      addTearDown(controller.dispose);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusOnIt(
            controller: controller,
            onFocus: () => events.add('focus'),
            onUnfocus: () => events.add('unfocus'),
            appLifecycle: FocusAppLifecycleCallbacks(
              onInactive: () => events.add('inactive'),
              onHide: () => events.add('hide'),
              onShow: () => events.add('show'),
            ),
            child: const Text('Desktop Window'),
          ),
        ),
      );

      expect(controller.isFocused, isTrue);
      events.clear();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(controller.isFocused, isTrue);
      expect(events, ['inactive']);
      events.clear();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(controller.isFocused, isFalse);
      expect(events, ['unfocus', 'hide']);
      events.clear();

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(controller.isFocused, isTrue);
      expect(events, ['show', 'focus']);
    });

    testWidgets('refreshes callbacks on widget update', (tester) async {
      var firstFocusCount = 0;
      var secondFocusCount = 0;
      var firstHideCount = 0;
      var secondHideCount = 0;
      var useSecond = false;
      var enabled = true;
      late StateSetter setHostState;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return TickerMode(
                enabled: enabled,
                child: FocusOnIt(
                  onFocus: useSecond
                      ? () => secondFocusCount++
                      : () => firstFocusCount++,
                  appLifecycle: FocusAppLifecycleCallbacks(
                    onHide: useSecond
                        ? () => secondHideCount++
                        : () => firstHideCount++,
                  ),
                  child: const Text('Target'),
                ),
              );
            },
          ),
        ),
      );
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );

      expect(firstFocusCount, 1);

      setHostState(() {
        useSecond = true;
        enabled = false;
      });
      await tester.pump();

      setHostState(() => enabled = true);
      await tester.pump();

      expect(firstFocusCount, 1);
      expect(secondFocusCount, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(firstHideCount, 0);
      expect(secondHideCount, 1);
    });

    testWidgets('fires unfocus on dispose only when notifyOnDispose is true',
        (tester) async {
      var silentUnfocus = 0;
      var noisyUnfocus = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusOnIt(
            onUnfocus: () => silentUnfocus++,
            child: const Text('Silent'),
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      expect(silentUnfocus, 0);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusOnIt(
            notifyOnDispose: true,
            onUnfocus: () => noisyUnfocus++,
            child: const Text('Noisy'),
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      expect(noisyUnfocus, 1);
    });
  });

  group('controller & scope', () {
    testWidgets('isFocusedOf rebuilds child only when isFocused changes',
        (tester) async {
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);

      var focusedChildBuilds = 0;
      var stateChildBuilds = 0;
      bool? latestFocused;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 400,
            child: ListView(
              controller: scrollController,
              children: [
                FocusOnIt(
                  viewport: const FocusViewportConfig(threshold: 0.4),
                  child: SizedBox(
                    height: 300,
                    child: Column(
                      children: [
                        Builder(
                          builder: (context) {
                            focusedChildBuilds++;
                            latestFocused = FocusOnIt.isFocusedOf(context);
                            return const SizedBox.shrink();
                          },
                        ),
                        Builder(
                          builder: (context) {
                            stateChildBuilds++;
                            FocusOnIt.of(context);
                            return const SizedBox.shrink();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(latestFocused, isTrue);
      final buildsAtFull = focusedChildBuilds;
      final stateBuildsAtFull = stateChildBuilds;

      scrollController.jumpTo(60);
      await tester.pump();
      await tester.pump();

      expect(latestFocused, isTrue);
      expect(focusedChildBuilds, buildsAtFull);
      expect(stateChildBuilds, greaterThan(stateBuildsAtFull));

      scrollController.jumpTo(250);
      await tester.pump();
      await tester.pump();

      expect(latestFocused, isFalse);
      expect(focusedChildBuilds, greaterThan(buildsAtFull));
    });

    testWidgets('of and isFocusedOf throw FlutterError without ancestor',
        (tester) async {
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            expect(FocusOnIt.maybeOf(context), isNull);
            expect(FocusOnIt.maybeIsFocusedOf(context), isNull);
            expect(() => FocusOnIt.of(context), throwsFlutterError);
            expect(() => FocusOnIt.isFocusedOf(context), throwsFlutterError);
            return const SizedBox.shrink();
          },
        ),
      );
    });
  });

  group('viewport', () {
    testWidgets('tracks threshold and visibleFraction while scrolling ListView',
        (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);

      final events = <String>[];
      FocusVisibilityInfo? lastInfo;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 600,
            child: ListView(
              controller: scrollController,
              children: [
                const SizedBox(height: 600),
                FocusOnIt(
                  onFocus: () => events.add('focus'),
                  onUnfocus: () => events.add('unfocus'),
                  viewport: FocusViewportConfig(
                    onVisibilityChanged: (info) => lastInfo = info,
                  ),
                  child: const SizedBox(width: 400, height: 200),
                ),
                const SizedBox(height: 600),
              ],
            ),
          ),
        ),
      );

      expect(events, isEmpty);

      scrollController.jumpTo(80);
      await tester.pump();
      expect(events, isEmpty);
      expect(lastInfo?.visibleFraction, closeTo(0.4, 0.01));

      scrollController.jumpTo(120);
      await tester.pump();
      expect(events, ['focus']);
      expect(lastInfo?.visibleFraction, closeTo(0.6, 0.01));

      scrollController.jumpTo(900);
      await tester.pump();
      expect(events, ['focus', 'unfocus']);
    });

    testWidgets('focuses widgets taller than viewport above threshold',
        (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final events = <String>[];

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 600,
            child: ListView(
              children: [
                FocusOnIt(
                  onFocus: () => events.add('focus'),
                  viewport: const FocusViewportConfig(threshold: 0.4),
                  child: const SizedBox(width: 400, height: 1200),
                ),
              ],
            ),
          ),
        ),
      );

      // 600 / 1200 = 0.50, exceeding 0.40.
      expect(events, ['focus']);
    });

    testWidgets('waits for minFocusDuration before focusing', (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);

      final events = <String>[];

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 600,
            child: ListView(
              controller: scrollController,
              children: [
                const SizedBox(height: 600),
                FocusOnIt(
                  onFocus: () => events.add('focus'),
                  onUnfocus: () => events.add('unfocus'),
                  viewport: const FocusViewportConfig(
                    minFocusDuration: Duration(milliseconds: 300),
                  ),
                  child: const SizedBox(width: 400, height: 200),
                ),
                const SizedBox(height: 600),
              ],
            ),
          ),
        ),
      );

      scrollController.jumpTo(150);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      scrollController.jumpTo(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(events, isEmpty);

      scrollController.jumpTo(150);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(events, ['focus']);
    });

    testWidgets(
        'resumes immediately from background when applyDwellOnResume is false',
        (tester) async {
      tester.view.physicalSize = const Size(400, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scrollController = ScrollController();
      final controller = FocusOnItController();
      addTearDown(scrollController.dispose);
      addTearDown(controller.dispose);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );

      var focusCount = 0;
      var unfocusCount = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 400,
            child: ListView(
              controller: scrollController,
              children: [
                const SizedBox(height: 500),
                FocusOnIt(
                  controller: controller,
                  viewport: const FocusViewportConfig(
                    threshold: 0.6,
                    minFocusDuration: Duration(milliseconds: 250),
                  ),
                  onFocus: () => focusCount++,
                  onUnfocus: () => unfocusCount++,
                  child: const SizedBox(width: 400, height: 200),
                ),
                const SizedBox(height: 400),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(controller.isFocused, isFalse);
      expect(focusCount, 0);

      scrollController.jumpTo(350);
      await tester.pump();
      await tester.pump();

      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.isFocused, isFalse);
      expect(focusCount, 0);

      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.isFocused, isTrue);
      expect(focusCount, 1);

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();

      expect(controller.isFocused, isFalse);
      expect(unfocusCount, 1);

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(controller.isFocused, isTrue);
      expect(focusCount, 2);
    });

    testWidgets('clips visibility at ListView top below a fixed header',
        (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);

      FocusVisibilityInfo? lastInfo;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              const SizedBox(width: 400, height: 100),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  children: [
                    FocusOnIt(
                      viewport: FocusViewportConfig(
                        onVisibilityChanged: (info) => lastInfo = info,
                      ),
                      child: const SizedBox(width: 400, height: 200),
                    ),
                    const SizedBox(height: 800),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

      expect(lastInfo?.visibleFraction, closeTo(1.0, 0.01));

      // 120px scrolled past top clips 120/200px, leaving 0.40 visible.
      scrollController.jumpTo(120);
      await tester.pump();

      expect(lastInfo?.visibleFraction, closeTo(0.4, 0.01));
    });

    testWidgets('tracks visibility in NestedScrollView with pinned header',
        (tester) async {
      tester.view.physicalSize = const Size(400, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final item0Controller = FocusOnItController();
      final item1Controller = FocusOnItController();
      addTearDown(item0Controller.dispose);
      addTearDown(item1Controller.dispose);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 400,
            child: NestedScrollView(
              headerSliverBuilder: (_, __) => [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _FixedHeaderDelegate(height: 80),
                ),
              ],
              body: CustomScrollView(
                slivers: [
                  SliverList(
                    delegate: SliverChildListDelegate([
                      FocusOnIt(
                        controller: item0Controller,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox(
                          width: 400,
                          height: 260,
                          child: Text('Item 0'),
                        ),
                      ),
                      FocusOnIt(
                        controller: item1Controller,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox(
                          width: 400,
                          height: 260,
                          child: Text('Item 1'),
                        ),
                      ),
                      const SizedBox(height: 400),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(item0Controller.isFocused, isTrue);
      expect(item1Controller.isFocused, isFalse);

      await tester.drag(find.text('Item 0'), const Offset(0, -240));
      await tester.pump();
      await tester.pump();

      expect(item0Controller.isFocused, isFalse);
      expect(item1Controller.isFocused, isTrue);
    });

    testWidgets('handles MediaQuery updates without dependency loops',
        (tester) async {
      var viewInsetsBottom = 0.0;
      late StateSetter updateInsets;
      FocusVisibilityInfo? lastInfo;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              updateInsets = setState;
              return MediaQuery(
                data: MediaQueryData(
                  size: const Size(400, 600),
                  viewInsets: EdgeInsets.only(bottom: viewInsetsBottom),
                ),
                child: SizedBox(
                  width: 400,
                  height: 600,
                  child: ListView(
                    children: [
                      FocusOnIt(
                        viewport: FocusViewportConfig(
                          onVisibilityChanged: (info) => lastInfo = info,
                        ),
                        child: const SizedBox(width: 400, height: 200),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );

      expect(lastInfo?.visibleFraction, closeTo(1.0, 0.01));

      updateInsets(() => viewInsetsBottom = 200);
      await tester.pump();
      await tester.pump();

      expect(lastInfo?.visibleFraction, closeTo(1.0, 0.01));
    });

    testWidgets('re-evaluates threshold updates without scrolling',
        (tester) async {
      tester.view.physicalSize = const Size(400, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scrollController = ScrollController();
      final controller = FocusOnItController();
      addTearDown(scrollController.dispose);
      addTearDown(controller.dispose);

      var threshold = 0.8;
      late StateSetter updateThreshold;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              updateThreshold = setState;
              return SizedBox(
                width: 400,
                height: 400,
                child: ListView(
                  controller: scrollController,
                  children: [
                    FocusOnIt(
                      controller: controller,
                      viewport: FocusViewportConfig(threshold: threshold),
                      child: const SizedBox(width: 400, height: 200),
                    ),
                    const SizedBox(height: 600),
                  ],
                ),
              );
            },
          ),
        ),
      );

      // Clip top 100px so 50% stays visible (below 0.8 threshold).
      scrollController.jumpTo(100);
      await tester.pump();
      expect(controller.isFocused, isFalse);

      updateThreshold(() => threshold = 0.4);
      await tester.pump();
      expect(controller.isFocused, isTrue);
    });

    testWidgets(
      'toggling viewport updates callbacks and controller safely post-frame',
      (tester) async {
        tester.view.physicalSize = const Size(400, 400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final controller = FocusOnItController();
        addTearDown(controller.dispose);

        var useViewport = false;
        var callbackCount = 0;
        double? controllerFractionDuringCallback;
        late StateSetter rebuildHost;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuildHost = setState;
                return SizedBox(
                  width: 400,
                  height: 400,
                  child: ListView(
                    children: [
                      FocusOnIt(
                        controller: controller,
                        viewport: useViewport
                            ? FocusViewportConfig(
                                onVisibilityChanged: (_) {
                                  controllerFractionDuringCallback =
                                      controller.visibleFraction;
                                },
                              )
                            : null,
                        onFocus: () => rebuildHost(() => callbackCount++),
                        onUnfocus: () => rebuildHost(() => callbackCount++),
                        child: const SizedBox(width: 400, height: 200),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );

        expect(controller.isFocused, isTrue);

        rebuildHost(() => useViewport = true);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(controller.isFocused, isTrue);
        expect(controllerFractionDuringCallback, closeTo(1.0, 0.01));
        expect(callbackCount, 1);

        rebuildHost(() => useViewport = false);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(controller.isFocused, isTrue);
      },
    );

    testWidgets('clips visibility inside non-scrollable ClipRect',
        (tester) async {
      FocusVisibilityInfo? lastInfo;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: ClipRect(
              child: SizedBox(
                width: 100,
                height: 200,
                child: OverflowBox(
                  maxWidth: 200,
                  alignment: Alignment.centerLeft,
                  child: FocusOnIt(
                    viewport: FocusViewportConfig(
                      onVisibilityChanged: (info) => lastInfo = info,
                    ),
                    child: const SizedBox(width: 200, height: 200),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(lastInfo?.visibleFraction, closeTo(0.5, 0.01));
      expect(lastInfo?.visibleBounds.width, closeTo(100, 0.5));
    });

    testWidgets('computes exact visible area for rotated widgets',
        (tester) async {
      final controller = FocusOnItController();
      addTearDown(controller.dispose);
      FocusVisibilityInfo? lastInfo;
      final tipOffset = -50 * math.sqrt(2) * 0.5;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: ClipRect(
              child: SizedBox(
                width: 400,
                height: 200,
                child: Transform.translate(
                  offset: Offset(0, -100 + tipOffset),
                  child: Center(
                    child: Transform.rotate(
                      angle: math.pi / 4,
                      child: FocusOnIt(
                        controller: controller,
                        viewport: FocusViewportConfig(
                          threshold: 0.2,
                          onVisibilityChanged: (info) => lastInfo = info,
                        ),
                        child: const SizedBox.square(dimension: 100),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Half of the top half-diamond has area 0.125 (AABB would report 0.25).
      expect(lastInfo?.visibleFraction, closeTo(0.125, 0.01));
      expect(controller.isFocused, isFalse);
    });

    testWidgets('tracks paint-only Transform.translate animations',
        (tester) async {
      final controller = FocusOnItController();
      addTearDown(controller.dispose);
      var offsetX = 0.0;
      late StateSetter moveBox;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              height: 200,
              child: ClipRect(
                child: StatefulBuilder(
                  builder: (_, setState) {
                    moveBox = setState;
                    return Transform.translate(
                      offset: Offset(offsetX, 0),
                      child: FocusOnIt(
                        controller: controller,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox(width: 200, height: 200),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(controller.isFocused, isTrue);
      expect(controller.visibleFraction, closeTo(1.0, 0.01));

      moveBox(() => offsetX = 140);
      await tester.pumpAndSettle();

      expect(controller.isFocused, isFalse);

      moveBox(() => offsetX = 40);
      await tester.pumpAndSettle();

      expect(controller.isFocused, isTrue);
      expect(controller.visibleFraction, closeTo(0.8, 0.01));
    });

    testWidgets('normalizes visibleBounds to local coordinates under scale',
        (tester) async {
      FocusVisibilityInfo? lastInfo;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: ClipRect(
              child: SizedBox(
                width: 100,
                height: 200,
                child: OverflowBox(
                  minWidth: 0,
                  minHeight: 0,
                  maxWidth: 200,
                  maxHeight: 200,
                  alignment: Alignment.topLeft,
                  child: Transform.scale(
                    scale: 2,
                    alignment: Alignment.topLeft,
                    child: FocusOnIt(
                      viewport: FocusViewportConfig(
                        onVisibilityChanged: (info) => lastInfo = info,
                      ),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(lastInfo?.visibleFraction, closeTo(0.5, 0.01));
      expect(lastInfo?.size, const Size(100, 100));
      expect(lastInfo?.visibleBounds, const Rect.fromLTWH(0, 0, 50, 100));
    });
  });

  group('resilience & dispose safety', () {
    testWidgets(
      'notifyOnDispose with controller and ValueListenableBuilder does not '
      'throw under lockState',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        var showTarget = true;
        var unfocusCount = 0;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Column(
                  children: [
                    ValueListenableBuilder<FocusState>(
                      valueListenable: controller,
                      builder: (_, state, __) =>
                          Text('focused=${state.isFocused}'),
                    ),
                    if (showTarget)
                      FocusOnIt(
                        controller: controller,
                        notifyOnDispose: true,
                        onUnfocus: () => unfocusCount++,
                        child: const Text('Target'),
                      ),
                  ],
                );
              },
            ),
          ),
        );
        await tester.pump();

        expect(controller.isFocused, isTrue);
        expect(find.text('focused=true'), findsOneWidget);

        rebuild(() => showTarget = false);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(unfocusCount, 1);
        expect(controller.isFocused, isFalse);

        await tester.pump();
        expect(find.text('focused=false'), findsOneWidget);
      },
    );

    testWidgets(
      'notifyOnDispose skips deferred controller update when controller is '
      'disposed in the same frame',
      (tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: _OwnedControllerHost(),
          ),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'notifyOnDispose does not overwrite controller reused by new FocusOnIt '
      'in the same frame',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        var useSecond = false;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return FocusOnIt(
                  key: ValueKey(useSecond ? 'second' : 'first'),
                  controller: controller,
                  notifyOnDispose: true,
                  child: Text(useSecond ? 'Second' : 'First'),
                );
              },
            ),
          ),
        );

        expect(controller.isFocused, isTrue);

        rebuild(() => useSecond = true);
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(controller.isFocused, isTrue);
      },
    );

    testWidgets(
      'exception in sibling onFocus during route sync does not freeze other '
      'FocusOnIt widgets',
      (tester) async {
        final controllerB = FocusOnItController();
        addTearDown(controllerB.dispose);
        var bFocusCount = 0;
        var bUnfocusCount = 0;
        var enabled = true;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return TickerMode(
                  enabled: enabled,
                  child: Column(
                    children: [
                      FocusOnIt(
                        onFocus: () => throw StateError('route sync boom'),
                        child: const Text('A'),
                      ),
                      FocusOnIt(
                        controller: controllerB,
                        onFocus: () => bFocusCount++,
                        onUnfocus: () => bUnfocusCount++,
                        child: const Text('B'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );

        expect(tester.takeException(), isA<StateError>());
        expect(controllerB.isFocused, isTrue);
        expect(bFocusCount, 1);

        rebuild(() => enabled = false);
        await tester.pump();

        expect(controllerB.isFocused, isFalse);
        expect(bUnfocusCount, 1);
      },
    );

    testWidgets(
      'exception in sibling viewport callback does not freeze other viewport '
      'trackers',
      (tester) async {
        final scrollController = ScrollController();
        final controllerB = FocusOnItController();
        addTearDown(scrollController.dispose);
        addTearDown(controllerB.dispose);
        var shouldThrow = true;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 300,
              height: 400,
              child: ListView(
                controller: scrollController,
                children: [
                  FocusOnIt(
                    viewport: FocusViewportConfig(
                      onVisibilityChanged: (_) {
                        if (shouldThrow) {
                          shouldThrow = false;
                          throw StateError('viewport boom');
                        }
                      },
                    ),
                    child: const SizedBox(height: 150),
                  ),
                  FocusOnIt(
                    controller: controllerB,
                    viewport: const FocusViewportConfig(),
                    child: const SizedBox(height: 150),
                  ),
                  const SizedBox(height: 1000),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isA<StateError>());
        expect(controllerB.isFocused, isTrue);

        scrollController.jumpTo(260);
        await tester.pump();

        expect(controllerB.isFocused, isFalse);
      },
    );

    testWidgets(
      'enabling viewport while focused does not emit 0.0 visibleFraction',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        final history = <FocusState>[];
        controller.addListener(() => history.add(controller.value));

        var enableViewport = false;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Align(
                  alignment: Alignment.topLeft,
                  child: FocusOnIt(
                    controller: controller,
                    viewport:
                        enableViewport ? const FocusViewportConfig() : null,
                    child: const SizedBox(width: 200, height: 200),
                  ),
                );
              },
            ),
          ),
        );

        expect(controller.isFocused, isTrue);
        expect(controller.visibleFraction, 1.0);
        history.clear();

        rebuild(() => enableViewport = true);
        await tester.pump();

        expect(
          history.where((s) => s.isFocused && s.visibleFraction == 0.0),
          isEmpty,
        );
        expect(controller.isFocused, isTrue);
        expect(controller.visibleFraction, closeTo(1.0, 0.01));
      },
    );

    testWidgets(
      'disposing FocusOnIt inside controller listener skips onFocus callback',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        var showWidget = true;
        var focusCount = 0;
        var unfocusCount = 0;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                if (!showWidget) return const SizedBox.shrink();
                return FocusOnIt(
                  controller: controller,
                  onFocus: () => focusCount++,
                  onUnfocus: () => unfocusCount++,
                  child: const Text('Dynamic'),
                );
              },
            ),
          ),
        );

        expect(focusCount, 1);

        var unmountOnChange = false;
        controller.addListener(() {
          if (unmountOnChange) {
            unmountOnChange = false;
            rebuild(() => showWidget = false);
          }
        });

        unmountOnChange = true;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();
        addTearDown(
          () => tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );

        expect(unfocusCount, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('qa coverage gaps', () {
    testWidgets(
      'onExitRequested works on mount, didUpdateWidget add/swap/remove, and '
      'dispose',
      (tester) async {
        var firstCalls = 0;
        var secondCalls = 0;
        Future<AppExitResponse> Function()? handler = () async {
          firstCalls++;
          return AppExitResponse.cancel;
        };
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return FocusOnIt(
                  appLifecycle: handler == null
                      ? null
                      : FocusAppLifecycleCallbacks(onExitRequested: handler),
                  child: const Text('Exit'),
                );
              },
            ),
          ),
        );

        expect(
          await tester.binding.handleRequestAppExit(),
          AppExitResponse.cancel,
        );
        expect(firstCalls, 1);

        rebuild(() {
          handler = () async {
            secondCalls++;
            return AppExitResponse.cancel;
          };
        });
        await tester.pump();

        expect(
          await tester.binding.handleRequestAppExit(),
          AppExitResponse.cancel,
        );
        expect(firstCalls, 1);
        expect(secondCalls, 1);

        rebuild(() => handler = null);
        await tester.pump();

        expect(
          await tester.binding.handleRequestAppExit(),
          AppExitResponse.exit,
        );
        expect(secondCalls, 1);

        rebuild(() {
          handler = () async {
            secondCalls++;
            return AppExitResponse.cancel;
          };
        });
        await tester.pump();

        expect(
          await tester.binding.handleRequestAppExit(),
          AppExitResponse.cancel,
        );
        expect(secondCalls, 2);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(
          await tester.binding.handleRequestAppExit(),
          AppExitResponse.exit,
        );
        expect(secondCalls, 2);
      },
    );

    testWidgets(
      'tracks standalone Offstage toggle, cached checks, and unmount cleanup',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        final events = <String>[];
        var isOffstage = true;
        var rebuildToken = 0;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Offstage(
                  offstage: isOffstage,
                  child: FocusOnIt(
                    controller: controller,
                    onFocus: () => events.add('focus'),
                    onUnfocus: () => events.add('unfocus'),
                    child: Text('Item $rebuildToken'),
                  ),
                );
              },
            ),
          ),
        );

        expect(controller.isFocused, isFalse);
        expect(events, isEmpty);

        rebuild(() => rebuildToken++);
        await tester.pump();
        expect(controller.isFocused, isFalse);

        rebuild(() => isOffstage = false);
        await tester.pump();
        expect(controller.isFocused, isTrue);
        expect(events, ['focus']);

        rebuild(() => rebuildToken++);
        await tester.pump();
        expect(controller.isFocused, isTrue);
        expect(events, ['focus']);

        rebuild(() => isOffstage = true);
        await tester.pump();
        expect(controller.isFocused, isFalse);
        expect(events, ['focus', 'unfocus']);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'reuses cached IndexedStack watch state across child widget updates',
      (tester) async {
        final controller0 = FocusOnItController();
        final controller1 = FocusOnItController();
        addTearDown(controller0.dispose);
        addTearDown(controller1.dispose);
        var tick = 0;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return IndexedStack(
                  children: [
                    FocusOnIt(
                      controller: controller0,
                      child: Text('Zero $tick'),
                    ),
                    FocusOnIt(
                      controller: controller1,
                      child: Text('One $tick'),
                    ),
                  ],
                );
              },
            ),
          ),
        );

        expect(controller0.isFocused, isTrue);
        expect(controller1.isFocused, isFalse);

        rebuild(() => tick++);
        await tester.pump();

        expect(controller0.isFocused, isTrue);
        expect(controller1.isFocused, isFalse);
      },
    );

    testWidgets(
      'GlobalKey reparenting between two ListViews reattaches scroll listeners',
      (tester) async {
        final scrollA = ScrollController();
        final scrollB = ScrollController();
        final controller = FocusOnItController();
        final targetKey = GlobalKey();
        addTearDown(scrollA.dispose);
        addTearDown(scrollB.dispose);
        addTearDown(controller.dispose);

        var inListB = false;
        late StateSetter rebuild;

        Widget buildTarget() => FocusOnIt(
              key: targetKey,
              controller: controller,
              viewport: const FocusViewportConfig(),
              child: const SizedBox(height: 150, child: Text('Moved')),
            );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Row(
                  children: [
                    SizedBox(
                      width: 200,
                      height: 300,
                      child: ListView(
                        controller: scrollA,
                        children: [
                          if (!inListB) buildTarget(),
                          const SizedBox(height: 1000),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      height: 300,
                      child: ListView(
                        controller: scrollB,
                        children: [
                          if (inListB) buildTarget(),
                          const SizedBox(height: 1000),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
        await tester.pump();

        expect(controller.isFocused, isTrue);

        scrollA.jumpTo(120);
        await tester.pump();
        expect(controller.isFocused, isFalse);

        rebuild(() => inListB = true);
        await tester.pump();
        await tester.pump();
        expect(controller.isFocused, isTrue);

        scrollA.jumpTo(0);
        await tester.pump();
        expect(controller.isFocused, isTrue);

        scrollB.jumpTo(120);
        await tester.pump();
        expect(controller.isFocused, isFalse);
      },
    );

    testWidgets(
      'tracks horizontal PageView and nested orthogonal scrollables',
      (tester) async {
        final pageController = PageController();
        final outerScroll = ScrollController();
        final innerScroll = ScrollController();
        final page0Controller = FocusOnItController();
        final page1Controller = FocusOnItController();
        final nestedController = FocusOnItController();
        addTearDown(pageController.dispose);
        addTearDown(outerScroll.dispose);
        addTearDown(innerScroll.dispose);
        addTearDown(page0Controller.dispose);
        addTearDown(page1Controller.dispose);
        addTearDown(nestedController.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                SizedBox(
                  width: 300,
                  height: 150,
                  child: PageView(
                    controller: pageController,
                    children: [
                      FocusOnIt(
                        controller: page0Controller,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox.expand(),
                      ),
                      FocusOnIt(
                        controller: page1Controller,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox.expand(),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 300,
                  height: 200,
                  child: ListView(
                    controller: outerScroll,
                    children: [
                      SizedBox(
                        height: 150,
                        child: ListView(
                          controller: innerScroll,
                          scrollDirection: Axis.horizontal,
                          children: [
                            FocusOnIt(
                              controller: nestedController,
                              viewport: const FocusViewportConfig(),
                              child: const SizedBox(width: 200, height: 150),
                            ),
                            const SizedBox(width: 600, height: 150),
                          ],
                        ),
                      ),
                      const SizedBox(height: 800),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(page0Controller.isFocused, isTrue);
        expect(page1Controller.isFocused, isFalse);
        expect(nestedController.isFocused, isTrue);

        pageController.jumpTo(200);
        await tester.pump();

        expect(page0Controller.isFocused, isFalse);
        expect(page1Controller.isFocused, isTrue);

        innerScroll.jumpTo(140);
        await tester.pump();
        expect(nestedController.isFocused, isFalse);
        expect(nestedController.visibleFraction, closeTo(0.0, 0.01));

        innerScroll.jumpTo(220);
        await tester.pump();
        expect(nestedController.isFocused, isFalse);

        innerScroll.jumpTo(0);
        await tester.pump();
        expect(nestedController.isFocused, isTrue);

        outerScroll.jumpTo(120);
        await tester.pump();
        expect(nestedController.isFocused, isFalse);

        outerScroll.jumpTo(200);
        await tester.pump();
        expect(nestedController.isFocused, isFalse);
      },
    );

    testWidgets(
      'forwards detached, onDetach, onRestart, and onStateChange on FocusOnIt',
      (tester) async {
        final events = <String>[];
        final transitions = <(AppLifecycleState?, AppLifecycleState)>[];
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        addTearDown(
          () => tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: FocusOnIt(
              controller: controller,
              onFocus: () => events.add('focus'),
              onUnfocus: () => events.add('unfocus'),
              appLifecycle: FocusAppLifecycleCallbacks(
                onRestart: () => events.add('restart'),
                onDetach: () => events.add('detach'),
                onStateChange: (oldState, newState) =>
                    transitions.add((oldState, newState)),
              ),
              child: const Text('Lifecycle'),
            ),
          ),
        );

        events.clear();
        transitions.clear();

        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

        expect(events, contains('restart'));
        expect(controller.isFocused, isTrue);
        expect(transitions.last.$2, AppLifecycleState.resumed);

        events.clear();
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
          ..handleAppLifecycleStateChanged(AppLifecycleState.detached);

        expect(events, contains('detach'));
        expect(controller.isFocused, isFalse);
        expect(controller.isInForeground, isFalse);
        expect(transitions.last.$2, AppLifecycleState.detached);
      },
    );

    testWidgets(
      'computes visibleFraction and local visibleBounds under Transform.flip',
      (tester) async {
        FocusVisibilityInfo? lastInfo;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: ClipRect(
                child: SizedBox(
                  width: 100,
                  height: 100,
                  child: OverflowBox(
                    minWidth: 0,
                    minHeight: 0,
                    maxWidth: 200,
                    maxHeight: 200,
                    alignment: Alignment.topLeft,
                    child: Transform.flip(
                      flipX: true,
                      flipY: true,
                      child: FocusOnIt(
                        viewport: FocusViewportConfig(
                          onVisibilityChanged: (info) => lastInfo = info,
                        ),
                        child: const SizedBox(width: 200, height: 200),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(lastInfo?.visibleFraction, closeTo(0.25, 0.01));
        expect(lastInfo?.size, const Size(200, 200));
        expect(
          lastInfo?.visibleBounds,
          const Rect.fromLTWH(100, 100, 100, 100),
        );
      },
    );

    testWidgets(
      'tracks 0x0 SizedBox.shrink transitioning to non-zero size in viewport '
      'mode',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        final sizes = <Size>[];
        var expanded = false;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: StatefulBuilder(
                builder: (_, setState) {
                  rebuild = setState;
                  return FocusOnIt(
                    controller: controller,
                    viewport: FocusViewportConfig(
                      onVisibilityChanged: (info) => sizes.add(info.size),
                    ),
                    child: expanded
                        ? const SizedBox(width: 120, height: 80)
                        : const SizedBox.shrink(),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump();

        expect(controller.isFocused, isFalse);
        expect(sizes, [Size.zero]);

        rebuild(() => expanded = false);
        await tester.pump();
        expect(sizes, [Size.zero]);

        rebuild(() => expanded = true);
        await tester.pump();

        expect(controller.isFocused, isTrue);
        expect(controller.visibleFraction, closeTo(1.0, 0.01));
        expect(sizes.last, const Size(120, 80));
      },
    );

    testWidgets(
      'prunes >= 16 dependents and ignores descendant reparented outside '
      'FocusOnIt',
      (tester) async {
        final movedKey = GlobalKey();
        var movedBuilds = 0;
        var moveOutside = false;
        var active = true;
        var extraCount = 18;
        late StateSetter rebuildOuter;
        late StateSetter rebuildTicker;

        Widget buildMovedChild() => Builder(
              key: movedKey,
              builder: (context) {
                movedBuilds++;
                final focused = FocusOnIt.maybeIsFocusedOf(context);
                return Text('moved=$focused');
              },
            );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setOuterState) {
                rebuildOuter = setOuterState;
                return Column(
                  children: [
                    StatefulBuilder(
                      builder: (_, setTickerState) {
                        rebuildTicker = setTickerState;
                        return TickerMode(
                          enabled: active,
                          child: FocusOnIt(
                            child: Column(
                              children: [
                                if (!moveOutside) buildMovedChild(),
                                for (var i = 0; i < extraCount; i++)
                                  Builder(
                                    key: ValueKey('dep-$i'),
                                    builder: (context) {
                                      FocusOnIt.of(context);
                                      return const SizedBox.shrink();
                                    },
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    if (moveOutside) buildMovedChild(),
                  ],
                );
              },
            ),
          ),
        );
        await tester.pump();

        expect(find.text('moved=true'), findsOneWidget);

        rebuildOuter(() {
          moveOutside = true;
          extraCount = 1;
        });
        await tester.pump();
        expect(find.text('moved=null'), findsOneWidget);

        final buildsAfterMove = movedBuilds;
        rebuildTicker(() => active = false);
        await tester.pump();
        await tester.pump();

        expect(movedBuilds, buildsAfterMove);

        rebuildOuter(() {
          extraCount = 20;
          active = true;
        });
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'handles dynamic didUpdateWidget swaps for controller, includeDialogs, '
      'minFocusDuration, applyDwellOnResume, and window resize',
      (tester) async {
        final navigatorKey = GlobalKey<NavigatorState>();
        final controllerA = FocusOnItController();
        final controllerB = FocusOnItController();
        addTearDown(controllerA.dispose);
        addTearDown(controllerB.dispose);

        var useControllerB = false;
        var includeDialogs = true;
        late StateSetter rebuild;

        await tester.pumpWidget(
          WidgetsApp(
            navigatorKey: navigatorKey,
            color: const Color(0xFF000000),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return FocusOnIt(
                  controller: useControllerB ? controllerB : controllerA,
                  includeDialogs: includeDialogs,
                  child: const Text('Base'),
                );
              },
            ),
          ),
        );

        expect(controllerA.isFocused, isTrue);
        expect(controllerB.isFocused, isFalse);

        rebuild(() => useControllerB = true);
        await tester.pump();
        expect(controllerB.isFocused, isTrue);

        navigatorKey.currentState!.push<void>(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (_, __, ___) => const Text('Dialog'),
          ),
        );
        await tester.pump();
        expect(controllerB.isFocused, isFalse);

        rebuild(() => includeDialogs = false);
        await tester.pump();
        expect(controllerB.isFocused, isTrue);

        rebuild(() => includeDialogs = true);
        await tester.pump();
        expect(controllerB.isFocused, isFalse);

        navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
        expect(controllerB.isFocused, isTrue);
      },
    );

    testWidgets(
      'applies dwell on resume and live dwell config updates in widget tree',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        addTearDown(
          () => tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );

        final events = <String>[];
        var minDuration = const Duration(milliseconds: 300);
        var applyDwellOnResume = true;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return FocusOnIt(
                  controller: controller,
                  viewport: FocusViewportConfig(
                    minFocusDuration: minDuration,
                    applyDwellOnResume: applyDwellOnResume,
                  ),
                  onFocus: () => events.add('focus'),
                  onForegroundGained: () => events.add('fgGained'),
                  child: const SizedBox(width: 100, height: 100),
                );
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          controller.value,
          const FocusState(
            isFocused: true,
            isVisible: true,
            isInForeground: true,
            visibleFraction: 1,
          ),
        );
        events.clear();

        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(controller.isFocused, isFalse);
        expect(events, isEmpty);

        await tester.pump(const Duration(milliseconds: 300));
        expect(controller.isFocused, isTrue);
        expect(events, ['focus', 'fgGained']);

        events.clear();
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(controller.isFocused, isFalse);
        expect(events, isEmpty);

        rebuild(() => applyDwellOnResume = false);
        await tester.pump();
        expect(controller.isFocused, isTrue);
        expect(events, ['focus', 'fgGained']);

        events.clear();
        rebuild(() {
          applyDwellOnResume = true;
          minDuration = const Duration(milliseconds: 400);
        });
        await tester.pump();

        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump(const Duration(milliseconds: 100));
        expect(controller.isFocused, isFalse);

        rebuild(() => minDuration = Duration.zero);
        await tester.pump();
        expect(controller.isFocused, isTrue);
        expect(events, ['focus', 'fgGained']);
      },
    );

    testWidgets(
      're-measures viewport visibility on window resize (didChangeMetrics)',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);

        tester.view.physicalSize = const Size(400, 400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: OverflowBox(
                minWidth: 0,
                maxWidth: 400,
                minHeight: 0,
                maxHeight: 500,
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 250),
                  child: RepaintBoundary(
                    child: FocusOnIt(
                      controller: controller,
                      viewport: const FocusViewportConfig(),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(controller.isFocused, isTrue);
        expect(controller.visibleFraction, closeTo(1.0, 0.01));

        tester.view.physicalSize = const Size(400, 270);
        await tester.pump();

        expect(controller.isFocused, isFalse);
        expect(controller.visibleFraction, closeTo(0.0, 0.01));

        tester.view.physicalSize = const Size(400, 400);
        await tester.pump();

        expect(controller.isFocused, isTrue);
        expect(controller.visibleFraction, closeTo(1.0, 0.01));
      },
    );

    testWidgets(
      'handles direct paint clips, empty ancestor clips, rotated offscreen, '
      'and homogeneous scale',
      (tester) async {
        final directController = FocusOnItController();
        final emptyParentController = FocusOnItController();
        final emptyAncestorController = FocusOnItController();
        final disjointParentController = FocusOnItController();
        final rotatedOutController = FocusOnItController();
        final homogeneousController = FocusOnItController();
        addTearDown(directController.dispose);
        addTearDown(emptyParentController.dispose);
        addTearDown(emptyAncestorController.dispose);
        addTearDown(disjointParentController.dispose);
        addTearDown(rotatedOutController.dispose);
        addTearDown(homogeneousController.dispose);

        final homogeneous = Matrix4.identity()..setEntry(3, 3, 2);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: const Rect.fromLTWH(0, 0, 50, 100),
                    child: FocusOnIt(
                      controller: directController,
                      viewport: const FocusViewportConfig(threshold: 0.4),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 120,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: Rect.zero,
                    child: FocusOnIt(
                      controller: emptyParentController,
                      viewport: const FocusViewportConfig(),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
                Positioned(
                  left: 120,
                  top: 120,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: Rect.zero,
                    child: Padding(
                      padding: EdgeInsets.zero,
                      child: FocusOnIt(
                        controller: emptyAncestorController,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox(width: 100, height: 100),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: const Rect.fromLTWH(-500, -500, 10, 10),
                    child: FocusOnIt(
                      controller: disjointParentController,
                      viewport: const FocusViewportConfig(),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 240,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: const Rect.fromLTWH(0, 0, 10, 10),
                    child: Transform.translate(
                      offset: const Offset(200, 200),
                      child: Transform.rotate(
                        angle: math.pi / 4,
                        child: FocusOnIt(
                          controller: rotatedOutController,
                          viewport: const FocusViewportConfig(),
                          child: const SizedBox(width: 40, height: 40),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 150,
                  top: 0,
                  width: 100,
                  height: 100,
                  child: Transform(
                    transform: homogeneous,
                    child: FocusOnIt(
                      controller: homogeneousController,
                      viewport: const FocusViewportConfig(),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(directController.isFocused, isTrue);
        expect(directController.visibleFraction, closeTo(0.5, 0.01));
        expect(emptyParentController.isFocused, isFalse);
        expect(emptyAncestorController.isFocused, isFalse);
        expect(disjointParentController.isFocused, isFalse);
        expect(rotatedOutController.isFocused, isFalse);
        expect(homogeneousController.isFocused, isTrue);
        expect(homogeneousController.visibleFraction, closeTo(1.0, 0.01));
      },
    );

    testWidgets(
      'handles zero-scale transform, offscreen ListView, nested empty/disjoint '
      'ancestor clips, and duplicate flush queue entries',
      (tester) async {
        final zeroScaleController = FocusOnItController();
        final offscreenListController = FocusOnItController();
        final disjointAncestorController = FocusOnItController();
        final deepEmptyAncestorController = FocusOnItController();
        final movedController = FocusOnItController();
        final movedKey = GlobalKey();
        addTearDown(zeroScaleController.dispose);
        addTearDown(offscreenListController.dispose);
        addTearDown(disjointAncestorController.dispose);
        addTearDown(deepEmptyAncestorController.dispose);
        addTearDown(movedController.dispose);

        var moveToSecondSlot = false;
        var threshold = 0.5;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(
              children: [
                Positioned(
                  left: 20,
                  top: 20,
                  width: 100,
                  height: 100,
                  child: Transform.scale(
                    scaleX: 0,
                    scaleY: 1,
                    child: FocusOnIt(
                      controller: zeroScaleController,
                      viewport: const FocusViewportConfig(),
                      child: const SizedBox(width: 100, height: 100),
                    ),
                  ),
                ),
                Positioned(
                  left: 1200,
                  top: 0,
                  width: 200,
                  height: 200,
                  child: ListView(
                    children: [
                      FocusOnIt(
                        controller: offscreenListController,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox(height: 100),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: const Rect.fromLTWH(-500, -500, 10, 10),
                    child: Padding(
                      padding: EdgeInsets.zero,
                      child: FocusOnIt(
                        controller: disjointAncestorController,
                        viewport: const FocusViewportConfig(),
                        child: const SizedBox(width: 100, height: 100),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: 100,
                  height: 100,
                  child: _PaintClipBox(
                    clip: Rect.zero,
                    child: Padding(
                      padding: EdgeInsets.zero,
                      child: Padding(
                        padding: EdgeInsets.zero,
                        child: FocusOnIt(
                          controller: deepEmptyAncestorController,
                          viewport: const FocusViewportConfig(),
                          child: const SizedBox(width: 100, height: 100),
                        ),
                      ),
                    ),
                  ),
                ),
                StatefulBuilder(
                  builder: (_, setState) {
                    rebuild = setState;
                    Widget buildMoved() => FocusOnIt(
                          key: movedKey,
                          controller: movedController,
                          viewport: FocusViewportConfig(threshold: threshold),
                          child: const SizedBox(width: 80, height: 80),
                        );
                    return Row(
                      children: [
                        if (!moveToSecondSlot) buildMoved(),
                        if (moveToSecondSlot) buildMoved(),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        expect(zeroScaleController.isFocused, isFalse);
        expect(offscreenListController.isFocused, isFalse);
        expect(disjointAncestorController.isFocused, isFalse);
        expect(deepEmptyAncestorController.isFocused, isFalse);
        expect(movedController.isFocused, isTrue);

        rebuild(() {
          threshold = 0.6;
          moveToSecondSlot = true;
        });
        await tester.pump();

        expect(movedController.isFocused, isTrue);
      },
    );
  });

  group('mutation hardening', () {
    testWidgets(
      'tracks true paint-only SlideTransition without rebuilding FocusOnIt',
      (tester) async {
        final controller = FocusOnItController();
        final anim = AnimationController(
          vsync: const TestVSync(),
          duration: const Duration(milliseconds: 200),
        );
        addTearDown(controller.dispose);
        addTearDown(anim.dispose);

        final trackedChild = FocusOnIt(
          controller: controller,
          viewport: const FocusViewportConfig(),
          child: const SizedBox(width: 200, height: 200),
        );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 200,
                height: 200,
                child: ClipRect(
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Offset.zero,
                      end: const Offset(0.8, 0),
                    ).animate(anim),
                    child: trackedChild,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(controller.isFocused, isTrue);

        anim.value = 1.0;
        await tester.pump();
        expect(controller.isFocused, isFalse);
      },
    );

    testWidgets(
      'triggers layout-only measurement inside Opacity(0) without painting',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        var boxSize = 0.0;
        late StateSetter rebuild;

        final cachedFocus = FocusOnIt(
          controller: controller,
          viewport: const FocusViewportConfig(),
          child: const SizedBox.expand(),
        );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: Opacity(
                opacity: 0,
                child: StatefulBuilder(
                  builder: (_, setState) {
                    rebuild = setState;
                    return SizedBox(
                      width: boxSize,
                      height: boxSize,
                      child: cachedFocus,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(controller.isFocused, isFalse);

        rebuild(() => boxSize = 100);
        await tester.pump();
        expect(controller.isFocused, isTrue);
      },
    );

    testWidgets(
      'deduplicates identical FocusVisibilityInfo emissions across rebuilds',
      (tester) async {
        var emissions = 0;
        var tick = 0;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: StatefulBuilder(
                builder: (_, setState) {
                  rebuild = setState;
                  return FocusOnIt(
                    viewport: FocusViewportConfig(
                      onVisibilityChanged: (_) => emissions++,
                    ),
                    child: SizedBox(
                      width: 100,
                      height: 100,
                      child: Text('$tick'),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump();
        expect(emissions, 1);

        rebuild(() => tick++);
        await tester.pump();
        expect(emissions, 1);
      },
    );

    testWidgets(
      'reattaches scroll listener on activate when reparented inside the same '
      'ListView',
      (tester) async {
        final scrollController = ScrollController();
        final controller = FocusOnItController();
        final targetKey = GlobalKey();
        addTearDown(scrollController.dispose);
        addTearDown(controller.dispose);

        var useSecondSlot = false;
        late StateSetter rebuild;

        Widget buildTarget() => RepaintBoundary(
              key: targetKey,
              child: FocusOnIt(
                controller: controller,
                viewport: const FocusViewportConfig(),
                child: const SizedBox(height: 150),
              ),
            );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 300,
              height: 300,
              child: StatefulBuilder(
                builder: (_, setState) {
                  rebuild = setState;
                  return ListView(
                    controller: scrollController,
                    children: [
                      if (!useSecondSlot) buildTarget(),
                      const SizedBox(height: 10),
                      if (useSecondSlot) buildTarget(),
                      const SizedBox(height: 1000),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump();
        expect(controller.isFocused, isTrue);

        rebuild(() => useSecondSlot = true);
        await tester.pump();
        expect(controller.isFocused, isTrue);

        scrollController.jumpTo(140);
        await tester.pump();
        expect(controller.isFocused, isFalse);
      },
    );

    testWidgets(
      'clips via outer scrollable even when outer ListView has Clip.none',
      (tester) async {
        final outerScroll = ScrollController();
        final controller = FocusOnItController();
        addTearDown(outerScroll.dispose);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 100),
                child: SizedBox(
                  width: 300,
                  height: 200,
                  child: ListView(
                    controller: outerScroll,
                    clipBehavior: Clip.none,
                    children: [
                      SizedBox(
                        height: 150,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            FocusOnIt(
                              controller: controller,
                              viewport: const FocusViewportConfig(),
                              child: const SizedBox(width: 200, height: 150),
                            ),
                            const SizedBox(width: 400, height: 150),
                          ],
                        ),
                      ),
                      const SizedBox(height: 600),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(controller.isFocused, isTrue);

        outerScroll.jumpTo(100);
        await tester.pump();
        expect(controller.isFocused, isFalse);
      },
    );

    testWidgets(
      'invalidates scrollable, clip, outer-scrollable, and ancestor-scan '
      'caches across frames',
      (tester) async {
        final resizeController = FocusOnItController();
        final clipController = FocusOnItController();
        final outerMoveController = FocusOnItController();
        final scanController = FocusOnItController();
        final outerScrollA = ScrollController();
        final outerScrollB = ScrollController();
        final innerListKey = GlobalKey();
        final scanInnerKey = GlobalKey();
        addTearDown(resizeController.dispose);
        addTearDown(clipController.dispose);
        addTearDown(outerMoveController.dispose);
        addTearDown(scanController.dispose);
        addTearDown(outerScrollA.dispose);
        addTearDown(outerScrollB.dispose);

        var listHeight = 300.0;
        var clipWidth = 100.0;
        var moveInnerToB = false;
        var wrapInOffstage = false;
        late StateSetter rebuild;

        Widget buildInnerList() => SizedBox(
              key: innerListKey,
              height: 150,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  FocusOnIt(
                    controller: outerMoveController,
                    viewport: const FocusViewportConfig(),
                    child: const SizedBox(width: 150, height: 150),
                  ),
                  const SizedBox(width: 300, height: 150),
                ],
              ),
            );

        Widget buildScanSubtree() => Padding(
              key: scanInnerKey,
              padding: EdgeInsets.zero,
              child: FocusOnIt(
                controller: scanController,
                child: const Text('Scanned'),
              ),
            );

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      width: 200,
                      height: listHeight,
                      child: ListView(
                        clipBehavior: Clip.none,
                        children: [
                          const SizedBox(height: 120),
                          FocusOnIt(
                            controller: resizeController,
                            viewport: const FocusViewportConfig(),
                            child: const SizedBox(height: 100),
                          ),
                          const SizedBox(height: 400),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 220,
                      top: 0,
                      width: 100,
                      height: 100,
                      child: _PaintClipBox(
                        clip: Rect.fromLTWH(0, 0, clipWidth, 100),
                        child: Padding(
                          padding: EdgeInsets.zero,
                          child: FocusOnIt(
                            controller: clipController,
                            viewport: const FocusViewportConfig(),
                            child: const SizedBox(width: 100, height: 100),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 340,
                      top: 100,
                      width: 200,
                      height: 200,
                      child: ListView(
                        controller: outerScrollA,
                        clipBehavior: Clip.none,
                        children: [
                          if (!moveInnerToB) buildInnerList(),
                          const SizedBox(height: 500),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 560,
                      top: 100,
                      width: 200,
                      height: 200,
                      child: ListView(
                        controller: outerScrollB,
                        clipBehavior: Clip.none,
                        children: [
                          if (moveInnerToB) buildInnerList(),
                          const SizedBox(height: 500),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 400,
                      child: wrapInOffstage
                          ? Offstage(child: buildScanSubtree())
                          : buildScanSubtree(),
                    ),
                  ],
                );
              },
            ),
          ),
        );
        await tester.pump();

        expect(resizeController.isFocused, isTrue);
        expect(clipController.isFocused, isTrue);
        expect(outerMoveController.isFocused, isTrue);
        expect(scanController.isFocused, isTrue);

        rebuild(() {
          listHeight = 140;
          clipWidth = 20;
          moveInnerToB = true;
          wrapInOffstage = true;
        });
        await tester.pump();

        expect(resizeController.isFocused, isFalse);
        expect(clipController.isFocused, isFalse);
        expect(scanController.isFocused, isFalse);
        expect(outerMoveController.isFocused, isTrue);

        outerScrollB.jumpTo(100);
        await tester.pump();
        expect(outerMoveController.isFocused, isFalse);
      },
    );

    testWidgets(
      'focuses at exact threshold boundary, hides IndexedStack with null '
      'index, and respects controller ownership takeover before post-frame',
      (tester) async {
        final exactThresholdController = FocusOnItController();
        final nullStackController = FocusOnItController();
        final takeoverController = FocusOnItController();
        addTearDown(exactThresholdController.dispose);
        addTearDown(nullStackController.dispose);
        addTearDown(takeoverController.dispose);

        var showTakeover = true;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      width: 100,
                      height: 100,
                      child: _PaintClipBox(
                        clip: const Rect.fromLTWH(0, 0, 50, 100),
                        child: FocusOnIt(
                          controller: exactThresholdController,
                          viewport: const FocusViewportConfig(),
                          child: const SizedBox(width: 100, height: 100),
                        ),
                      ),
                    ),
                    IndexedStack(
                      index: null,
                      children: [
                        FocusOnIt(
                          controller: nullStackController,
                          child: const Text('Hidden'),
                        ),
                      ],
                    ),
                    if (showTakeover)
                      FocusOnIt(
                        controller: takeoverController,
                        notifyOnDispose: true,
                        child: const Text('Takeover'),
                      ),
                  ],
                );
              },
            ),
          ),
        );
        await tester.pump();

        expect(exactThresholdController.isFocused, isTrue);
        expect(exactThresholdController.visibleFraction, closeTo(0.5, 1e-6));
        expect(nullStackController.isFocused, isFalse);
        expect(takeoverController.isFocused, isTrue);

        WidgetsBinding.instance.addPostFrameCallback((_) {
          attachFocusOnItController(takeoverController, Object());
        });
        rebuild(() => showTakeover = false);
        await tester.pump();

        expect(takeoverController.isFocused, isTrue);
      },
    );

    testWidgets(
      'notifies FocusOnIt.isFocusedOf dependents even when a controller '
      'listener throws',
      (tester) async {
        final controller = FocusOnItController();
        addTearDown(controller.dispose);
        controller.addListener(() => throw StateError('controller boom'));

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: FocusOnIt(
              controller: controller,
              child: Builder(
                builder: (context) =>
                    Text('focused=${FocusOnIt.isFocusedOf(context)}'),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isA<StateError>());
        await tester.pump();
        expect(find.text('focused=true'), findsOneWidget);
      },
    );

    testWidgets(
      'updates focus when IndexedStack children reorder without changing index',
      (tester) async {
        final tracker = _ConstTabTracker();
        addTearDown(_ConstTabTracker.reset);
        _ConstTabTracker.active = tracker;

        final key0 = GlobalKey();
        final key1 = GlobalKey();
        var reversed = false;
        late StateSetter rebuild;

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return IndexedStack(
                  children: reversed
                      ? [
                          _ConstIndexedTab(key: key1, index: 1),
                          _ConstIndexedTab(key: key0, index: 0),
                        ]
                      : [
                          _ConstIndexedTab(key: key0, index: 0),
                          _ConstIndexedTab(key: key1, index: 1),
                        ],
                );
              },
            ),
          ),
        );

        expect(tracker.focused[0], isTrue);
        expect(tracker.focused[1], isFalse);

        rebuild(() => reversed = true);
        await tester.pump();

        expect(tracker.focused[0], isFalse);
        expect(tracker.focused[1], isTrue);
      },
    );
  });
}

class _PaintClipBox extends SingleChildRenderObjectWidget {
  const _PaintClipBox({
    required this.clip,
    super.child,
  });

  final Rect clip;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPaintClipBox(clip);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderPaintClipBox renderObject,
  ) {
    renderObject.clip = clip;
  }
}

class _RenderPaintClipBox extends RenderProxyBox {
  _RenderPaintClipBox(this.clip);

  Rect clip;

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => clip;
}

class _OwnedControllerHost extends StatefulWidget {
  const _OwnedControllerHost();

  @override
  State<_OwnedControllerHost> createState() => _OwnedControllerHostState();
}

class _OwnedControllerHostState extends State<_OwnedControllerHost> {
  final _controller = FocusOnItController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusOnIt(
      controller: _controller,
      notifyOnDispose: true,
      child: const Text('Owned'),
    );
  }
}

class _ConstTabTracker {
  static _ConstTabTracker? active;

  final List<bool> focused = [false, false, false];
  final List<int> focusCounts = [0, 0, 0];
  final List<int> unfocusCounts = [0, 0, 0];

  static void reset() {
    active = null;
  }
}

class _ConstIndexedTab extends StatelessWidget {
  const _ConstIndexedTab({required this.index, super.key});

  final int index;

  @override
  Widget build(BuildContext context) {
    return FocusOnIt(
      onFocus: () {
        final tracker = _ConstTabTracker.active;
        if (tracker == null) return;
        tracker.focused[index] = true;
        tracker.focusCounts[index]++;
      },
      onUnfocus: () {
        final tracker = _ConstTabTracker.active;
        if (tracker == null) return;
        tracker.focused[index] = false;
        tracker.unfocusCounts[index]++;
      },
      child: Text('Tab $index'),
    );
  }
}

class _FixedHeaderDelegate extends SliverPersistentHeaderDelegate {
  _FixedHeaderDelegate({required this.height});

  final double height;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox(height: height, child: const Text('Header'));
  }

  @override
  bool shouldRebuild(_FixedHeaderDelegate oldDelegate) =>
      oldDelegate.height != height;
}
