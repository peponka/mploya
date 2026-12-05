import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'package:mploya/models/models.dart';
import 'package:mploya/navigation/main_navigation.dart';
import 'package:mploya/services/video_preload_manager.dart';
import 'package:mploya/widgets/premium_feed_reel_card.dart';

class _FakeVideoPlatform extends VideoPlayerPlatform {
  final urls = <int, String>{};
  final playing = <int>{};
  final initializing = <String, Completer<void>>{};
  int nextId = 0;

  @override
  Future<void> init() async {}
  @override
  Future<int?> create(DataSource source) async {
    final id = nextId++;
    urls[id] = source.uri!;
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) async* {
    final gate = initializing[urls[playerId]];
    if (gate != null) await gate.future;
    yield VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 30),
      size: const Size(360, 640),
    );
  }

  @override
  Future<void> play(int playerId) async {
    playing.add(playerId);
  }

  @override
  Future<void> pause(int playerId) async {
    playing.remove(playerId);
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> dispose(int playerId) async {
    playing.remove(playerId);
  }

  @override
  Widget buildView(int playerId) =>
      ColoredBox(key: ValueKey('video-$playerId'), color: Colors.black);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-anon-key',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });
  late _FakeVideoPlatform fake;
  tearDown(VideoPreloadManager.instance.disposeAll);
  setUp(() {
    fake = _FakeVideoPlatform();
    VideoPlayerPlatform.instance = fake;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    currentMainTabNotifier.value = 0;
  });
  const urls = ['https://example.test/one.mp4', 'https://example.test/two.mp4'];
  Post post(int i) => Post(
    id: 'post-$i',
    author: NexUser(
      id: 'user-$i',
      name: 'Prueba',
      headline: 'Talento',
      videoUrl: urls[i],
    ),
    videoUrl: urls[i],
    content: '',
    timeAgo: '',
  );
  testWidgets('sólo se reproduce el reel activo y se pausa al salir del feed', (
    tester,
  ) async {
    var active = 0;
    late StateSetter rebuild;
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [feedRouteObserver],
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Stack(
                children: [
                  for (var i = 0; i < 2; i++)
                    PremiumFeedReelCard(
                      key: ValueKey(i),
                      post: post(i),
                      isActive: active == i,
                      viewerAccountType: 'empresa',
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(fake.urls.length, 2);
    expect(fake.playing.map((id) => fake.urls[id]), [urls[0]]);
    expect(find.byIcon(CupertinoIcons.play_fill), findsNothing);

    rebuild(() => active = 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(fake.playing.map((id) => fake.urls[id]), [urls[1]]);

    currentMainTabNotifier.value = 1;
    await tester.pump();
    expect(fake.playing, isEmpty);
    currentMainTabNotifier.value = 0;
    await tester.pump();
    expect(fake.playing.map((id) => fake.urls[id]), [urls[1]]);

    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const ColoredBox(color: Colors.white),
      ),
    );
    await tester.pumpAndSettle();
    expect(fake.playing, isEmpty);
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(fake.playing.map((id) => fake.urls[id]), [urls[1]]);

    await tester.pumpWidget(const SizedBox());
    VideoPreloadManager.instance.disposeAll();
    await tester.pump();
  });

  Future<void> mountCard(
    WidgetTester tester,
    ValueNotifier<int?> current,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          navigatorObservers: [feedRouteObserver],
          home: ValueListenableBuilder<int?>(
            valueListenable: current,
            builder: (_, index, _) => index == null
                ? const SizedBox.shrink()
                : PremiumFeedReelCard(
                    post: post(index),
                    viewerAccountType: 'empresa',
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final alreadyPlaying in [true, false]) {
    testWidgets(
      'refrescar la tarjeta sin key reemplaza el video ${alreadyPlaying ? 'en reproducción' : 'aún cargando'}',
      (tester) async {
        final current = ValueNotifier<int?>(0);
        addTearDown(current.dispose);
        final oldGate = Completer<void>();
        if (!alreadyPlaying) fake.initializing[urls[0]] = oldGate;
        final newGate = fake.initializing[urls[1]] = Completer<void>();
        await mountCard(tester, current);
        expect(fake.urls.values, [urls[0]]);
        final oldId = fake.urls.keys.single;
        expect(fake.playing.contains(oldId), alreadyPlaying);

        current.value = 1;
        await tester.pump();
        expect(fake.playing, isEmpty);
        expect(fake.urls.values, urls);
        newGate.complete();
        await tester.pump();
        await tester.pump();
        final newId = fake.urls.keys.last;
        expect(fake.playing, {newId});
        expect(find.byKey(ValueKey('video-$newId')), findsOneWidget);

        if (!alreadyPlaying) {
          oldGate.complete();
          await tester.pump();
          await tester.pump();
          expect(fake.playing, {newId});
          expect(find.byKey(ValueKey('video-$newId')), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
        VideoPreloadManager.instance.disposeAll();
        await tester.pump();
      },
    );
  }

  testWidgets('quitar la tarjeta pausa el video y al volver se reutiliza', (
    tester,
  ) async {
    final current = ValueNotifier<int?>(0);
    addTearDown(current.dispose);
    await mountCard(tester, current);
    final id = fake.urls.keys.single;
    expect(fake.playing, {id});
    current.value = null;
    await tester.pump();
    expect(fake.playing, isEmpty);
    current.value = 0;
    await tester.pump();
    await tester.pump();
    expect(fake.urls.keys, [id]);
    expect(fake.playing, {id});
    expect(find.byKey(ValueKey('video-$id')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    VideoPreloadManager.instance.disposeAll();
    await tester.pump();
  });
}
