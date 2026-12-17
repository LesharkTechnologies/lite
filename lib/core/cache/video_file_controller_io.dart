import 'dart:io';

import 'package:video_player/video_player.dart';

VideoPlayerController? createLocalVideoController(String filePath) {
  final file = File(filePath);
  if (!file.existsSync()) return null;
  return VideoPlayerController.file(
    file,
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
  );
}
