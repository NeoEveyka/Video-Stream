import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:link_saver/models/user_model.dart';
import 'package:link_saver/services/watch_party_service.dart';
import 'package:link_saver/providers/watch_party_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  final testUser = UserModel(
    uid: 'test_user_host_1',
    email: 'host@example.com',
    displayName: 'Host Player',
    photoUrl: 'https://example.com/avatar.jpg',
    createdAt: DateTime.now(),
  );

  test('Create party in service with directPlayableUrl', () async {
    final service = WatchPartyService();
    final room = await service.createRoom(
      hostUser: testUser,
      rawUrl: 'https://example.com/movie-page',
      directPlayableUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
      customTitle: 'Big Buck Bunny Test',
    );
    expect(room.roomId.isNotEmpty, true);
    expect(room.playableUrl, 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4');
    expect(room.originalUrl, 'https://example.com/movie-page');
    expect(room.videoTitle, 'Big Buck Bunny Test');
    expect(service.publicParties.any((p) => p.roomId == room.roomId), true);
  });

  test('Create party in provider with directPlayableUrl (Video Player Switch)', () async {
    final provider = WatchPartyProvider();
    final success = await provider.createRoom(
      hostUser: testUser,
      rawUrl: 'https://vegamovies.example/watch/deadpool',
      directPlayableUrl: 'https://fastcdn.example/stream.m3u8',
      customTitle: 'Deadpool & Wolverine',
      initialPositionSeconds: 0.0,
      initialIsPlaying: true,
    );
    expect(success, true);
    expect(provider.currentRoom != null, true);
    expect(provider.currentRoom!.playableUrl, 'https://fastcdn.example/stream.m3u8');
    expect(provider.currentRoom!.originalUrl, 'https://vegamovies.example/watch/deadpool');
    expect(provider.currentRoom!.videoTitle, 'Deadpool & Wolverine');
    expect(provider.isHost, true);
    expect(provider.canControlPlayback, true);

    await provider.leaveRoom();
    expect(provider.currentRoom, null);
  });

  test('Create private room with custom PIN code and password', () async {
    final provider = WatchPartyProvider();
    final success = await provider.createRoom(
      hostUser: testUser,
      rawUrl: 'https://example.com/sample.mp4',
      customRoomCode: '889900',
      isPrivate: true,
      password: 'mypassword',
      customTitle: 'Private Party',
    );
    expect(success, true);
    expect(provider.currentRoom?.roomCode, '889900');
    expect(provider.currentRoom?.isPrivate, true);
    expect(provider.currentRoom?.password, 'mypassword');

    await provider.leaveRoom();
  });
}
