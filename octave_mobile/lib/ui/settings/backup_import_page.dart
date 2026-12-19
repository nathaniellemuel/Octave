import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/innertube/music_repository.dart';
import '../../core/library/playlist_importer.dart';
import '../../core/library/playlists_controller.dart';

class BackupImportPage extends StatelessWidget {
  const BackupImportPage({super.key});

  Future<void> _openImportSheet(
    BuildContext context,
    ImportPlatform platform,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useRootNavigator: true,
      builder: (_) => _ImportPlaylistSheet(platform: platform),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & import')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
            child: Text(
              'Playlist imports',
              style: theme.textTheme.titleSmall?.copyWith(
                color: cs.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _ImportCard(
            title: 'Spotify',
            subtitle: 'Paste a public Spotify playlist link',
            onTap: () => _openImportSheet(context, ImportPlatform.spotify),
          ),
          const SizedBox(height: 6),
          _ImportCard(
            title: 'Apple Music',
            subtitle: 'Paste a public Apple Music playlist link',
            onTap: () => _openImportSheet(context, ImportPlatform.appleMusic),
          ),
          const SizedBox(height: 6),
          _ImportCard(
            title: 'YouTube Music',
            subtitle: 'Import public playlists from YouTube or YouTube Music links',
            onTap: () => _openImportSheet(context, ImportPlatform.youtubeMusic),
          ),
        ],
      ),
    );
  }
}

class _ImportCard extends StatelessWidget {
  const _ImportCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportPlaylistSheet extends StatefulWidget {
  const _ImportPlaylistSheet({required this.platform});

  final ImportPlatform platform;

  @override
  State<_ImportPlaylistSheet> createState() => _ImportPlaylistSheetState();
}

class _ImportPlaylistSheetState extends State<_ImportPlaylistSheet> {
  final TextEditingController _urlController = TextEditingController();
  bool _importing = false;
  int _matched = 0;
  int _total = 0;
  String? _status;
  String? _error;

  String get _title => switch (widget.platform) {
        ImportPlatform.spotify => 'Spotify',
        ImportPlatform.appleMusic => 'Apple Music',
        ImportPlatform.youtubeMusic => 'YouTube Music',
      };

  String get _subtitle => switch (widget.platform) {
        ImportPlatform.spotify => 'Paste a public Spotify playlist link',
        ImportPlatform.appleMusic => 'Paste a public Apple Music playlist link',
        ImportPlatform.youtubeMusic =>
          'Paste a public YouTube or YouTube Music playlist link',
      };

  String get _hint => switch (widget.platform) {
        ImportPlatform.spotify => 'Paste Spotify playlist link',
        ImportPlatform.appleMusic => 'Paste Apple Music playlist link',
        ImportPlatform.youtubeMusic => 'Paste YouTube Music playlist link',
      };

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    setState(() {
      _urlController.text = text;
      _error = null;
    });
  }

  Future<void> _startImport() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || _importing) return;

    setState(() {
      _importing = true;
      _error = null;
      _status = 'Preparing import…';
      _matched = 0;
      _total = 0;
    });

    try {
      final repo = context.read<MusicRepository>();
      final playlists = context.read<PlaylistsController>();
      final result = await PlaylistImporter.importFromUrl(
        platform: widget.platform,
        url: url,
        repo: repo,
        onProgress: (matched, total, status) {
          if (!mounted) return;
          setState(() {
            _matched = matched;
            _total = total;
            _status = status;
          });
        },
      );

      await playlists.createPlaylist(
        result.name,
        initialSongs: result.songs,
      );

      if (!mounted) return;
      final nav = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      nav.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Imported "${result.name}" (${result.songs.length}/${result.totalSourceTracks} songs)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _status = null;
        _error = e is FormatException ? e.message : e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasUrl = _urlController.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: _importing ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _urlController,
            enabled: !_importing,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _startImport(),
            decoration: InputDecoration(
              hintText: _hint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              suffixIcon: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: TextButton(
                  onPressed: _importing ? null : _pasteFromClipboard,
                  child: const Text('Paste'),
                ),
              ),
            ),
          ),
          if (_importing) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: _total > 0 ? (_matched / _total).clamp(0.0, 1.0) : null,
              ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 8),
              Text(
                _status!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: hasUrl && !_importing ? _startImport : null,
              child: Text(_importing ? 'Importing…' : 'Start import'),
            ),
          ),
        ],
      ),
    );
  }
}
