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
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 30),
        size: const Size(360, 640),
      ));
  @override
  Future<void> play(int playerId) async { playing.add(playerId); }
  @override
  Future<void> pause(int playerId) async { playing.remove(playerId); }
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
  Future<void> dispose(int playerId) async { playing.remove(playerId); }
  @override
  Widget buildView(int playerId) => const ColoredBox(color: Colors.black);
}

void main() {
  testWidgets('sólo se reproduce el reel activo y se pausa al salir del feed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-anon-key',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
    final fake = _FakeVideoPlatform();
    VideoPlayerPlatform.instance = fake;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    currentMainTabNotifier.value = 0;

    const urls = ['https://example.test/one.mp4', 'https://example.test/two.mp4'];
    Post post(int i) => Post(
      id: 'post-$i',
      author: NexUser(id: 'user-$i', name: 'Prueba', headline: 'Talento', videoUrl: urls[i]),
      videoUrl: urls[i], content: '', timeAgo: '',
    );
    var active = 0;
    late StateSetter rebuild;
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(child: MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [feedRouteObserver],
      home:
      StatefulBuilder(builder: (context, setState) {
        rebuild = setState;
        return Stack(children: [
          for (var i = 0; i < 2; i++)
            PremiumFeedReelCard(
              key: ValueKey(i), post: post(i), isActive: active == i,
              viewerAccountType: 'empresa',
            ),
        ]);
      }),
    )));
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

    navigatorKey.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const ColoredBox(color: Colors.white),
    ));
    await tester.pumpAndSettle();
    expect(fake.playing, isEmpty);
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(fake.playing.map((id) => fake.urls[id]), [urls[1]]);

    await tester.pumpWidget(const SizedBox());
    VideoPreloadManager.instance.disposeAll();
    await tester.pump();
  });
}
