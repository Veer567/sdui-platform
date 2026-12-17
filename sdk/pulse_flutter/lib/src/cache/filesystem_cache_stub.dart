import 'filesystem_cache_interface.dart';

FilesystemScreenStore createFilesystemScreenStore({
  String? directoryPath,
  bool isTemporary = false,
}) {
  throw UnsupportedError(
    'FilesystemScreenStore is not supported on this platform. Use MemoryPulseCache on Web.',
  );
}
