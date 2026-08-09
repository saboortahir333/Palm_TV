import 'package:palm_tv/core/constants/theme_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../../models/video_model.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../provider/player_provider.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  final VideoModel video;

  PlayerScreen({required this.video})
      : super(key: Key('player_screen'));

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  late final Player _player;
  late final VideoController _videoController;
  String? _selectedQuality;

  @override
  void initState() {
    super.initState();
    ref.read(playerStateProvider.notifier).initializePlayer(widget.video);
    _initializePlayer();
  }

  void _initializePlayer() {
    final primaryStream = widget.video.streams.isNotEmpty
        ? widget.video.streams.first
        : null;

    if (primaryStream == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No stream URL available')));
        Navigator.pop(context);
      });
      return;
    }

    _selectedQuality = primaryStream.resolution;
    _player = Player();
    _videoController = VideoController(_player);
    _player.open(Media(primaryStream.url));

    // Auto-pop when done
    _player.stream.completed.listen((completed) {
      if (completed && mounted) Navigator.pop(context);
    });
  }

  void _switchQuality(String url, String resolution) {
    setState(() => _selectedQuality = resolution);
    _player.open(Media(url));
    ref.read(playerStateProvider.notifier).switchQuality(resolution);
  }

  @override
  void dispose() {
    _player.dispose();
    ref.read(playerStateProvider.notifier).dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
          ]);
        }
      },
      child: Scaffold(
        backgroundColor: context.primaryBg,
        appBar: AppBar(
          title: Text(
            widget.video.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          backgroundColor: Colors.black,
          elevation: 0,
        ),
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Player
              Container(
                color: Colors.black,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Video(controller: _videoController),
                ),
              ),
              SizedBox(height: 16),

              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.video.title,
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text(
                      widget.video.description,
                      style: TextStyle(
                          fontSize: 14, color: context.textSecondary),
                    ),
                    SizedBox(height: 16),

                    // Quality selector
                    if (widget.video.streams.length > 1)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.quality,
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: widget.video.streams.map((stream) {
                              final isSelected =
                                  _selectedQuality == stream.resolution;
                              return ChoiceChip(
                                label: Text(stream.resolution),
                                selected: isSelected,
                                onSelected: (selected) {
                                  if (selected) {
                                    _switchQuality(
                                        stream.url, stream.resolution);
                                  }
                                },
                                selectedColor: AppColors.accentRed,
                                backgroundColor: context.tertiaryBg,
                                labelStyle: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : context.textSecondary,
                                ),
                              );
                            }).toList(),
                          ),
                          SizedBox(height: 16),
                        ],
                      ),

                    // Action buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Added ${widget.video.title} to favorites'),
                              ),
                            );
                          },
                          icon: Icon(Icons.favorite_border),
                          label: Text(AppStrings.addToFavorites),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accentRed),
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('Shared ${widget.video.title}')),
                            );
                          },
                          icon: Icon(Icons.share),
                          label: Text(AppStrings.share),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.buttonSecondaryBg),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
