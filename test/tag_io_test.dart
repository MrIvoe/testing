import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ivoe_music/core/service/tag_io.dart';

void main() {
  test('writeTags persists mood values in sidecar metadata', () async {
    final tempDir = await Directory.systemTemp.createTemp('ivoe_music_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final audioFile = File(path.join(tempDir.path, 'song.mp3'));
    await audioFile.writeAsBytes([1, 2, 3]);

    final tagIo = TagIO();
    final success = await tagIo.writeTags(
      filePath: audioFile.path,
      tagsToWrite: {
        TagField.mood: 'happy, energetic',
      },
      description: 'mood test',
    );

    expect(success, isTrue);

    final sidecar = File('${audioFile.path}.ivoe_meta.json');
    expect(await sidecar.exists(), isTrue);

    final contents = await sidecar.readAsString();
    expect(contents, contains('happy'));
    expect(contents, contains('energetic'));
  });
}
