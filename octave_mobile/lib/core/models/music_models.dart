import '../settings/settings_controller.dart';

String upgradeArtworkUrl(String url, {String? videoId, int size = 1200}) {
  final trimmed = url.trim();
  final saver = SettingsController.isDataSaverEnabled;
  final targetSize = saver ? 240 : size;
  final quality = saver ? 'l70' : 'l90';

  if (trimmed.contains('googleusercontent.com') ||
      trimmed.contains('ggpht.com')) {
    final sizePattern = RegExp(r'=(w\d+-h\d+|s\d+)[^?]*$');
    if (sizePattern.hasMatch(trimmed)) {
      return trimmed.replaceFirst(
        sizePattern,
        '=w$targetSize-h$targetSize-$quality-rj',
      );
    }
    if (!trimmed.contains('=')) {
      return '$trimmed=w$targetSize-h$targetSize-$quality-rj';
    }
    return trimmed;
  }
  if (trimmed.contains('ytimg.com') ||
      (trimmed.isEmpty && videoId != null && videoId.isNotEmpty)) {
    final vid = (videoId != null && videoId.isNotEmpty)
        ? videoId
        : RegExp(r'/vi/([^/]+)/').firstMatch(trimmed)?.group(1);
    if (vid != null && vid.isNotEmpty) {
      return saver
          ? 'https://i.ytimg.com/vi/$vid/mqdefault.jpg'
          : 'https://i.ytimg.com/vi/$vid/maxresdefault.jpg';
    }
  }
  return trimmed;
}

class Song {
  const Song({
    required this.videoId,
    required this.title,
    required this.artist,
    this.album,
    this.albumId,
    this.duration,
    required this.thumbnailUrl,
    this.localFilePath,
  });

  final String videoId;
  final String title;
  final String artist;
  final String? album;
  final String? albumId;
  final Duration? duration;
  final String thumbnailUrl;
  final String? localFilePath;

  bool get isLocal => localFilePath != null && localFilePath!.isNotEmpty;

  String get highResThumb =>
      upgradeArtworkUrl(thumbnailUrl, videoId: videoId, size: 1200);

  List<String> get artworkFallbackUrls {
    final urls = <String>[];
    void addUnique(String candidate) {
      if (candidate.isNotEmpty && !urls.contains(candidate)) {
        urls.add(candidate);
      }
    }

    final primary = highResThumb;
    addUnique(primary);
    if (primary.contains('ytimg.com') && videoId.isNotEmpty) {
      addUnique('https://i.ytimg.com/vi/$videoId/sddefault.jpg');
      addUnique('https://i.ytimg.com/vi/$videoId/hqdefault.jpg');
    }
    addUnique(thumbnailUrl);
    return urls;
  }

  String get durationLabel {
    final d = duration;
    if (d == null || d <= Duration.zero) return '';
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
    }
    return '$minutes:$seconds';
  }

  Song copyWith({
    String? videoId,
    String? title,
    String? artist,
    String? album,
    String? albumId,
    Duration? duration,
    String? thumbnailUrl,
    String? localFilePath,
  }) {
    return Song(
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      albumId: albumId ?? this.albumId,
      duration: duration ?? this.duration,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      localFilePath: localFilePath ?? this.localFilePath,
    );
  }

  Map<String, dynamic> toJson() => {
    'videoId': videoId,
    'title': title,
    'artist': artist,
    'album': album,
    'albumId': albumId,
    'durationMs': duration?.inMilliseconds,
    'thumbnailUrl': thumbnailUrl,
    'localFilePath': localFilePath,
  };

  factory Song.fromJson(Map<String, dynamic> json) {
    final durationMs = json['durationMs'] as int?;
    return Song(
      videoId: json['videoId'] as String? ?? '',
      title: json['title'] as String? ?? 'Unknown Title',
      artist: json['artist'] as String? ?? 'Unknown Artist',
      album: json['album'] as String?,
      albumId: json['albumId'] as String?,
      duration: durationMs != null ? Duration(milliseconds: durationMs) : null,
      thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
      localFilePath: json['localFilePath'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Song && other.videoId == videoId);

  @override
  int get hashCode => videoId.hashCode;
}

enum CollectionType { album, playlist, artist }

class MusicCollection {
  const MusicCollection({
    required this.browseId,
    required this.title,
    required this.subtitle,
    required this.thumbnailUrl,
    required this.type,
  });

  final String browseId;
  final String title;
  final String subtitle;
  final String thumbnailUrl;
  final CollectionType type;

  String get highResThumb => upgradeArtworkUrl(thumbnailUrl, size: 1080);
}

class HomeChip {
  const HomeChip({
    required this.title,
    required this.browseId,
    this.params,
  });

  final String title;
  final String browseId;
  final String? params;
}

class HomeFeed {
  const HomeFeed({
    required this.chips,
    required this.sections,
  });

  final List<HomeChip> chips;
  final List<HomeSection> sections;
}

class HomeSection {
  const HomeSection({required this.title, required this.items});

  final String title;
  final List<Object> items; // Song or MusicCollection

  bool get isSongList =>
      items.isNotEmpty && items.every((item) => item is Song);
}

class CollectionDetail {
  const CollectionDetail({
    required this.browseId,
    required this.title,
    required this.subtitle,
    required this.thumbnailUrl,
    required this.songs,
  });

  final String browseId;
  final String title;
  final String subtitle;
  final String thumbnailUrl;
  final List<Song> songs;

  String get highResThumb => upgradeArtworkUrl(thumbnailUrl, size: 1080);
}
