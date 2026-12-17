import 'package:video_player/video_player.dart';

import 'video_file_controller_stub.dart'
    if (dart.library.io) 'video_file_controller_io.dart'
    as impl;

VideoPlayerController? createLocalVideoController(String filePath) =>
    impl.createLocalVideoController(filePath);
