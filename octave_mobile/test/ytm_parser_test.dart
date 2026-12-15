import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:octave_mobile/core/innertube/ytm_parser.dart';

Map<String, dynamic> _loadFixture(String name) {
  final raw = File('test/fixtures/$name').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  test('parseHome returns non-empty sections with items', () {
    final sections = YtmParser.parseHome(_loadFixture('home.json'));
    expect(sections, isNotEmpty);
    for (final section in sections) {
      expect(section.title, isNotEmpty);
      expect(section.items, isNotEmpty);
    }
  });

  test('parseHomeChips returns mood filter chips with params', () {
    final chips = YtmParser.parseHomeChips(_loadFixture('home.json'));
    expect(chips, isNotEmpty);
    for (final chip in chips) {
      expect(chip.title, isNotEmpty);
      expect(chip.browseId, isNotEmpty);
    }
  });

  test('parseHome parses explore feed (Trending & New albums)', () {
    final sections = YtmParser.parseHome(_loadFixture('explore.json'));
    expect(sections, isNotEmpty);
    expect(sections.any((s) => s.isSongList), isTrue);
  });

  test('parseSearchSongs returns songs with videoId, title, and artist', () {
    final songs = YtmParser.parseSearchSongs(_loadFixture('search_songs.json'));
    expect(songs, isNotEmpty);
    for (final s in songs) {
      expect(s.videoId, isNotEmpty);
      expect(s.title, isNotEmpty);
      expect(s.artist, isNotEmpty);
    }
  });

  test('parseSearchCollections parses albums', () {
    final albums = YtmParser.parseSearchCollections(
      _loadFixture('search_albums.json'),
    );
    expect(albums, isNotEmpty);
    for (final a in albums) {
      expect(a.browseId, isNotEmpty);
      expect(a.title, isNotEmpty);
    }
  });

  test('parseSearchCollections parses playlists', () {
    final playlists = YtmParser.parseSearchCollections(
      _loadFixture('search_playlists.json'),
    );
    expect(playlists, isNotEmpty);
    for (final p in playlists) {
      expect(p.browseId, isNotEmpty);
      expect(p.title, isNotEmpty);
    }
  });

  test('parseSuggestions returns non-empty suggestion strings', () {
    final suggestions = YtmParser.parseSuggestions(
      _loadFixture('suggestions.json'),
    );
    expect(suggestions, isNotEmpty);
    for (final s in suggestions) {
      expect(s, isNotEmpty);
    }
  });

  test('parseCollection parses album header and tracks', () {
    final detail = YtmParser.parseCollection(
      'MPREb_oBucXyijinj',
      _loadFixture('album.json'),
    );
    expect(detail.title, isNotEmpty);
    expect(detail.songs, isNotEmpty);
    for (final s in detail.songs) {
      expect(s.videoId, isNotEmpty);
      expect(s.title, isNotEmpty);
    }
  });

  test('parseCollection parses playlist header and tracks', () {
    final detail = YtmParser.parseCollection(
      'VLRDCLAK5uy_lmztFiBPwa16-qz6nwMaNrtVFPzCYNOkA',
      _loadFixture('playlist.json'),
    );
    expect(detail.title, isNotEmpty);
    expect(detail.songs, isNotEmpty);
    for (final s in detail.songs) {
      expect(s.videoId, isNotEmpty);
      expect(s.title, isNotEmpty);
    }
  });

  test('parseRadio returns up-next tracks', () {
    final radio = YtmParser.parseRadio(_loadFixture('radio.json'));
    expect(radio, isNotEmpty);
    for (final s in radio) {
      expect(s.videoId, isNotEmpty);
      expect(s.title, isNotEmpty);
    }
  });
}
