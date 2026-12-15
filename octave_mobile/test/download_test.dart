import 'package:flutter_test/flutter_test.dart';
import 'package:octave_mobile/core/download/download_manager.dart';
import 'package:octave_mobile/core/engine/youtube_engine.dart';
import 'package:octave_mobile/core/library/liked_songs_controller.dart';
import 'package:octave_mobile/core/models/music_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('DownloadManager.sanitize', () {
    test('strips forbidden filename characters and trims', () {
      expect(
        DownloadManager.sanitize('  Coldplay: Yellow / Live? *2026*  '),
        'Coldplay Yellow Live 2026',
      );
    });

    test('returns fallback when empty', () {
      expect(DownloadManager.sanitize('///:::'), 'octave_track');
    });

    test('caps length to 120 characters', () {
      final longName = 'a' * 200;
      expect(DownloadManager.sanitize(longName).length, lessThanOrEqualTo(120));
    });
  });

  group('CapturedAudioStream.fromRawUrl', () {
    test('parses audio/mp4 googlevideo URL and strips transient params', () {
      const raw =
          'https://rr1---sn-test.googlevideo.com/videoplayback'
          '?expire=1999999999&itag=140&mime=audio%2Fmp4&clen=4320546'
          '&pot=VALID_PO_TOKEN&n=DECODED_N&range=0-131071&rn=3&rbuf=0';
      final stream = CapturedAudioStream.fromRawUrl(
        videoId: '9qnqYL0eNNI',
        rawUrl: raw,
      );
      expect(stream, isNotNull);
      expect(stream!.videoId, '9qnqYL0eNNI');
      expect(stream.extension, 'm4a');
      expect(stream.contentLength, 4320546);
      expect(stream.isFresh, isTrue);

      final cleanUri = Uri.parse(stream.cleanUrl);
      expect(cleanUri.queryParameters.containsKey('range'), isFalse);
      expect(cleanUri.queryParameters.containsKey('rn'), isFalse);
      expect(cleanUri.queryParameters.containsKey('rbuf'), isFalse);
      expect(cleanUri.queryParameters['pot'], 'VALID_PO_TOKEN');
      expect(cleanUri.queryParameters['n'], 'DECODED_N');
    });

    test('rejects video streams and ump=1 SABR URLs', () {
      const videoUrl =
          'https://rr1---sn-test.googlevideo.com/videoplayback'
          '?itag=137&mime=video%2Fmp4&clen=9000000';
      const sabrUrl =
          'https://rr1---sn-test.googlevideo.com/videoplayback'
          '?itag=140&mime=audio%2Fmp4&clen=4000000&ump=1';
      expect(
        CapturedAudioStream.fromRawUrl(videoId: 'x', rawUrl: videoUrl),
        isNull,
      );
      expect(
        CapturedAudioStream.fromRawUrl(videoId: 'x', rawUrl: sabrUrl),
        isNull,
      );
    });
  });

  group('LikedSongsController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('toggles liked songs and persists across reloads', () async {
      const song1 = Song(
        videoId: 'vid_1',
        title: 'Yellow',
        artist: 'Coldplay',
        thumbnailUrl: 'https://i.ytimg.com/vi/vid_1/hqdefault.jpg',
      );
      const song2 = Song(
        videoId: 'vid_2',
        title: 'Fix You',
        artist: 'Coldplay',
        thumbnailUrl: 'https://i.ytimg.com/vi/vid_2/hqdefault.jpg',
      );

      final ctrl = LikedSongsController();
      await ctrl.load();
      expect(ctrl.songs, isEmpty);

      expect(await ctrl.toggle(song1), isTrue);
      expect(await ctrl.toggle(song2), isTrue);
      expect(ctrl.isLiked('vid_1'), isTrue);
      expect(ctrl.isLiked('vid_2'), isTrue);
      expect(ctrl.songs.first.videoId, 'vid_2');

      // Reload from SharedPreferences into a fresh controller
      final reloaded = LikedSongsController();
      await reloaded.load();
      expect(reloaded.songs.length, 2);
      expect(reloaded.isLiked('vid_1'), isTrue);
      expect(reloaded.isLiked('vid_2'), isTrue);

      // Unlike song1
      expect(await reloaded.toggle(song1), isFalse);
      expect(reloaded.isLiked('vid_1'), isFalse);
      expect(reloaded.songs.length, 1);
    });
  });
}
