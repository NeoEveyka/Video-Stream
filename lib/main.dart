import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/link_provider.dart';
import 'providers/album_provider.dart';
import 'providers/wallet_provider.dart';
import 'providers/coupon_provider.dart';
import 'providers/favourite_channels_provider.dart';
import 'providers/in_app_mini_player_provider.dart';
import 'providers/watch_party_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/direct_chat_provider.dart';
import 'providers/direct_call_provider.dart';
import 'providers/hd_movies_provider.dart';
import 'providers/study_course_provider.dart';
import 'providers/update_provider.dart';
import 'providers/plugin_provider.dart';
import 'providers/liked_videos_provider.dart';
import 'models/direct_connection_model.dart';
import 'models/call_session_model.dart';
import 'services/local_db_cache_service.dart';
import 'services/playback_settings_service.dart';
import 'services/watch_history_service.dart';
import 'services/media_notification_service.dart';
import 'services/app_notification_service.dart';
import 'services/domain_resolver_service.dart';
import 'services/chat_theme_service.dart';
import 'services/chat_privacy_service.dart';
import 'services/chat_local_storage_service.dart';
import 'services/direct_chat_service.dart';
import 'services/study_key_service.dart';
import 'services/in_app_notification_store.dart';
import 'services/app_media_kit_video_player.dart';
import 'services/global_playback_manager.dart';
import 'services/deep_link_service.dart';
import 'services/incoming_share_service.dart';
import 'services/app_sound_service.dart';
import 'views/auth/login_screen.dart';
import 'views/main_layout_screen.dart';
import 'views/splash/splash_screen.dart';
import 'views/chat/widgets/incoming_call_overlay_widget.dart';
import 'views/chat/widgets/floating_call_pip_overlay.dart';
import 'views/chat/direct_chat_screen.dart';
import 'views/chat/sub_screens/direct_call_screen.dart';
import 'providers/app_lock_provider.dart';
import 'views/auth/app_lock_screen.dart';
import 'widgets/in_app_mini_player_bar.dart';
import 'utils/constants.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class _MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

String? _pendingNotificationPayload;
bool _isMainLayoutMounted = false;

void setMainLayoutMounted(bool mounted) {
  _isMainLayoutMounted = mounted;
  if (mounted && _pendingNotificationPayload != null) {
    final payload = _pendingNotificationPayload!;
    _pendingNotificationPayload = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleNotificationPayload(payload);
    });
  }
}

Future<void> _navigateToDirectChat(Map<String, dynamic> data) async {
  final connectionId = data['connectionId']?.toString() ?? data['chatId']?.toString() ?? '';
  final senderId = data['senderId']?.toString() ?? data['targetUserId']?.toString() ?? '';
  final senderName = data['senderName']?.toString() ?? 'Friend';
  final senderPhoto = data['senderPhoto']?.toString() ?? '';

  if (connectionId.isEmpty && senderId.isEmpty) return;

  // 1. Ensure navigator is mounted (retry up to 30 times with 100ms delay = 3s max)
  BuildContext? navContext = appNavigatorKey.currentContext;
  for (int i = 0; i < 30; i++) {
    if (navContext != null && appNavigatorKey.currentState != null) break;
    await Future.delayed(const Duration(milliseconds: 100));
    navContext = appNavigatorKey.currentContext;
  }

  final activeCtx = appNavigatorKey.currentContext;
  if (activeCtx == null || !activeCtx.mounted || appNavigatorKey.currentState == null) {
    debugPrint("⚠️ Cannot navigate to chat: appNavigatorKey not mounted");
    return;
  }

  try {
    final chatProvider = activeCtx.read<DirectChatProvider>();
    final authProvider = activeCtx.read<AuthProvider>();
    if (authProvider.isGuest) {
      debugPrint("⚠️ Direct chat navigation skipped: User is in Guest mode.");
      return;
    }
    final myUser = authProvider.userModel;
    final myUid = myUser.uid;

    final canon = (myUid.isNotEmpty && senderId.isNotEmpty && myUid != senderId)
        ? DirectConnectionModel.getCanonicalId(myUid, senderId)
        : DirectConnectionModel.canonicalize(connectionId);

    DirectConnectionModel? targetConn = chatProvider.getConnection(canon) ??
        chatProvider.getConnection(connectionId);

    if (targetConn == null) {
      for (final c in chatProvider.connections) {
        if (c.connectionId == connectionId ||
            c.connectionId == canon ||
            c.user1Id == senderId ||
            c.user2Id == senderId ||
            (myUid.isNotEmpty && senderId.isNotEmpty &&
                DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == canon)) {
          targetConn = c;
          break;
        }
      }
    }

    if (targetConn == null) {
      try {
        final diskConns = await ChatLocalStorageService.loadLocalCachedConnections();
        for (final c in diskConns) {
          if (c.connectionId == connectionId ||
              c.connectionId == canon ||
              c.user1Id == senderId ||
              c.user2Id == senderId) {
            targetConn = c;
            break;
          }
        }
      } catch (_) {}
    }

    // Synthesize valid fallback connection so chat ALWAYS opens
    if (targetConn == null) {
      final effectiveSenderId = senderId.isNotEmpty
          ? senderId
          : (connectionId.isNotEmpty ? DirectConnectionModel.extractPeerId(connectionId, myUid) : '');
      final isUser1 = myUid.isNotEmpty && effectiveSenderId.isNotEmpty
          ? myUid.compareTo(effectiveSenderId) < 0
          : true;
      final effectiveConnId = canon.isNotEmpty
          ? canon
          : (myUid.isNotEmpty && effectiveSenderId.isNotEmpty
              ? DirectConnectionModel.getCanonicalId(myUid, effectiveSenderId)
              : connectionId);

      targetConn = DirectConnectionModel(
        connectionId: effectiveConnId,
        user1Id: isUser1 ? myUid : effectiveSenderId,
        user1Name: isUser1 ? myUser.displayName : senderName,
        user1Photo: isUser1 ? myUser.photoUrl : senderPhoto,
        user2Id: isUser1 ? effectiveSenderId : myUid,
        user2Name: isUser1 ? senderName : myUser.displayName,
        user2Photo: isUser1 ? senderPhoto : myUser.photoUrl,
        status: 'connected',
        lastMessage: '',
        lastMessageTime: DateTime.now(),
        createdAt: DateTime.now(),
      );
    }

    // Proactively sync pending messages from Cloudflare D1
    unawaited(DirectChatService.instance.syncPendingMessagesFromCloud(myUid));
    unawaited(DirectChatService.instance.syncMessagesForChat(targetConn.connectionId, myUid));

    // If user is already viewing this chat, refresh it immediately
    if (DirectChatService.instance.isCurrentlyViewingChat(targetConn.connectionId, senderId)) {
      await chatProvider.refreshActiveMessages(targetConn.connectionId);
      return;
    }

    // Push DirectChatScreen
    await appNavigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => DirectChatScreen(connection: targetConn!),
      ),
    );
  } catch (e) {
    debugPrint("_navigateToDirectChat error: $e");
  }
}

void _handleNotificationPayload(String payload) async {
  if (!_isMainLayoutMounted) {
    _pendingNotificationPayload = payload;
    return;
  }
  try {
    final data = jsonDecode(payload) as Map<String, dynamic>;
    final type = data['type'];

    if (type == 'chat') {
      final connectionId = data['connectionId']?.toString() ?? data['chatId']?.toString();
      if (connectionId != null && connectionId.isNotEmpty) {
        unawaited(AppNotificationService.clearChatNotification(connectionId));
      }
      await _navigateToDirectChat(data);
    } else if (type == 'call') {
      final navContext = appNavigatorKey.currentContext;
      if (navContext != null && navContext.mounted) {
        final callProvider = navContext.read<DirectCallProvider>();
        final incoming = callProvider.incomingCall;
        final callId = data['callId']?.toString() ?? '';
        final callerId = data['callerId']?.toString() ?? '';
        final callerName = data['callerName']?.toString() ?? 'Friend';
        final callerPhoto = data['callerPhoto']?.toString() ?? '';
        final isVideo = data['isVideo']?.toString().toLowerCase() == 'true';

        final targetCall = incoming ?? (callId.isNotEmpty
            ? CallSessionModel(
                callId: callId,
                callerId: callerId,
                callerName: callerName,
                callerPhoto: callerPhoto,
                receiverId: callProvider.currentUser?.uid ?? '',
                receiverName: callProvider.currentUser?.displayName ?? 'Me',
                callType: isVideo ? DirectCallType.video : DirectCallType.audio,
                status: DirectCallStatus.calling,
                createdAt: DateTime.now(),
              )
            : null);

        if (targetCall != null) {
          // Immediately push DirectCallScreen so the user gets instant visual feedback with smooth loading
          appNavigatorKey.currentState?.push(
            MaterialPageRoute(
              builder: (_) => DirectCallScreen(call: targetCall),
            ),
          );
          // Answer call and negotiate WebRTC asynchronously in the background
          unawaited(callProvider.answerCall(targetCall));
        }
      }
    } else if (type == 'missed_call') {
      await _navigateToDirectChat(data);
    }
  } catch (e) {
    debugPrint("handleNotificationPayload error: $e");
  }
}


void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // Guard against asynchronous teardown race conditions (e.g., media_kit Android surface destruction)
    final originalFlutterOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      final str = details.exceptionAsString();
      if (str.contains('[Player] has been disposed') ||
          str.contains('Check if its disposed') ||
          str.contains('MEDIA_KIT_ERROR') ||
          str.contains('VideoPlayer for textureId') ||
          str.contains('No host specified in URI')) {
        debugPrint("🛡️ Handled benign MediaKit/Image URI error: ${details.exception}");
        return;
      }
      if (originalFlutterOnError != null) {
        originalFlutterOnError(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      final str = error.toString();
      if (str.contains('[Player] has been disposed') ||
          str.contains('Check if its disposed') ||
          str.contains('MEDIA_KIT_ERROR') ||
          str.contains('VideoPlayer for textureId') ||
          str.contains('No host specified in URI')) {
        debugPrint("🛡️ Handled benign MediaKit/Image URI assertion in dispatcher: $error");
        return true; // Mark as handled to prevent crashing Flutter runner
      }
      return false;
    };

    // Enable touch event resampling to match 90Hz/120Hz display refresh rates, eliminating micro-stutters
    GestureBinding.instance.resamplingEnabled = true;

  // Initialize audio context to ambient / no-exclusive-focus so background music never pauses
  AppSoundService.init();

  // Boost image cache capacity for butter-smooth scrolling & instant rendering
  try {
    PaintingBinding.instance.imageCache.maximumSize = 1000;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 300 * 1024 * 1024; // 300 MB
  } catch (_) {}

  // Initialize Firebase & FCM Background Handler on mobile platforms
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    } catch (e) {
      debugPrint("Firebase.initializeApp in main error: $e");
    }
  }

  // Enable high-performance, hardware-accelerated video playback powered by libmpv (MediaKit)
  // This solves MKV seeking (EOF Cues index), 10-bit HEVC x265, dual audio, and smooth skipping
  try {
    if (!kIsWeb) {
      AppMediaKitVideoPlayer.ensureInitialized(
        android: true,
        windows: true,
        linux: true,
        macOS: true,
        iOS: true,
      );
    }
  } catch (e) {
    debugPrint("MediaKit initialization note: $e");
  }

  // In debug mode only, allow legacy/self-signed certificates if testing custom local CDNs
  if (kDebugMode) {
    HttpOverrides.global = _MyHttpOverrides();
  }

  final globalThemeProvider = ThemeProvider();

  // Safe fast parallel local startup initializations with error handling
  try {
    await Future.wait([
      LocalDbCacheService.instance.prewarm(),
      PlaybackSettingsService.loadSettings(),
      WatchHistoryService.loadAll(),
      ChatThemeService.instance.init(),
      ChatPrivacyService.instance.init(),
      StudyKeyService.instance.initialize(),
      globalThemeProvider.loadPrefs(),
    ]);

    // Hook real-time live profile updates across all views & feeds
    DirectChatService.onGlobalUserProfileUpdated = (userId, newName, newPhoto) {
      try {
        final navContext = appNavigatorKey.currentContext;
        if (navContext != null && navContext.mounted) {
          final linkProvider = navContext.read<LinkProvider>();
          final albumProvider = navContext.read<AlbumProvider>();
          final authProvider = navContext.read<AuthProvider>();
          final directChatProvider = navContext.read<DirectChatProvider>();

          linkProvider.updateUserProfileData(
            userId: userId,
            newName: newName,
            newAvatar: newPhoto,
          );
          albumProvider.updateUserProfileData(
            userId: userId,
            newName: newName,
            newAvatar: newPhoto,
          );
          if (authProvider.userModel.uid == userId) {
            authProvider.applyRemoteProfileUpdate(displayName: newName, photoUrl: newPhoto);
            directChatProvider.updateCurrentUser(authProvider.userModel);
          }
        }
      } catch (e) {
        debugPrint("onGlobalUserProfileUpdated sync error: $e");
      }
    };
  } catch (e) {
    debugPrint("PlaybackSettings / WatchHistory / ChatTheme / Cache error: $e");
  }

  // Non-blocking background initializations so Windows PC & Mobile render UI instantly
  Future.microtask(() async {
    try {
      await MediaNotificationService.init();
    } catch (e) {
      debugPrint("MediaNotification error: $e");
    }

    try {
      await AppNotificationService.init(
        onTapped: (payload) {
          _handleNotificationPayload(payload);
        },
      );
    } catch (e) {
      debugPrint("AppNotificationService init note: $e");
    }

    try {
      await DomainResolverService.initializeHotPicSync();
    } catch (e) {
      debugPrint("DomainResolverService init note: $e");
    }

    // 🔒 View Once security: delete any leftover temp files from previous sessions
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      unawaited(_cleanupViewOnceTempFiles());
    }
  });

  // Lock to portrait only on mobile devices (allow widescreen/resizing on PC desktop & web)
  try {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  } catch (_) {}

  // Transparent system UI overlay style
  try {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ));
  } catch (_) {}

  // Initialize App Links & Deep Linking
  DeepLinkService.init();

  // Initialize Incoming Share Intent Listener
  IncomingShareService.instance.init();

  runApp(LinkSaverApp(themeProvider: globalThemeProvider));
  }, (error, stack) {
    final str = error.toString();
    if (str.contains('[Player] has been disposed') ||
        str.contains('Check if its disposed') ||
        str.contains('MEDIA_KIT_ERROR') ||
        str.contains('VideoPlayer for textureId')) {
      debugPrint("🛡️ Handled benign async MediaKit error in root zone: $error");
      return;
    }
    debugPrint("Uncaught asynchronous zone error: $error\n$stack");
  });
}

/// 🔒 View Once Security: Delete any leftover in-memory temp files from previous sessions.
/// View Once media should NEVER persist on disk. This runs silently at startup.
Future<void> _cleanupViewOnceTempFiles() async {
  try {
    final dirs = await Future.wait([
      getTemporaryDirectory(),
      getApplicationDocumentsDirectory(),
    ]);
    for (final dir in dirs) {
      // Clean up view_once_temp folder if it exists
      final voTempDir = Directory('${dir.path}/view_once_temp');
      if (await voTempDir.exists()) {
        await voTempDir.delete(recursive: true);
        debugPrint("🔒 Cleaned up view_once_temp folder: ${voTempDir.path}");
      }
      // Also scrub any stray view_once files in root temp
      final entities = dir.listSync(followLinks: false);
      for (final e in entities) {
        if (e is File && e.path.contains('view_once')) {
          try {
            await e.delete();
            debugPrint("🔒 Deleted stray view_once file: ${e.path}");
          } catch (_) {}
        }
      }
    }
  } catch (e) {
    debugPrint("_cleanupViewOnceTempFiles error (non-critical): $e");
  }
}

/// Global bouncy scroll everywhere with desktop mouse & trackpad dragging support
class _AppScrollBehavior extends ScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child; // Use custom scrollbar from theme
}

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
final RouteObserver<ModalRoute<void>> appRouteObserver = RouteObserver<ModalRoute<void>>();

class LinkSaverApp extends StatelessWidget {
  final ThemeProvider themeProvider;
  const LinkSaverApp({super.key, required this.themeProvider});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeProvider),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => LinkProvider()),
        ChangeNotifierProvider(create: (_) => AlbumProvider()),
        ChangeNotifierProvider(create: (_) => WalletProvider()),
        ChangeNotifierProvider(create: (_) => CouponProvider()),
        ChangeNotifierProvider(create: (_) => FavouriteChannelsProvider()),
        ChangeNotifierProvider(create: (_) => AppLockProvider()),
        ChangeNotifierProvider(create: (_) => InAppMiniPlayerProvider()),
        ChangeNotifierProvider(create: (_) => WatchPartyProvider()),
        ChangeNotifierProvider(create: (_) => DirectChatProvider()),
        ChangeNotifierProvider(create: (_) => DirectCallProvider()),
        ChangeNotifierProvider(create: (_) => HdMoviesProvider()),
        ChangeNotifierProvider(create: (_) => StudyCourseProvider()),
        ChangeNotifierProvider(create: (_) => UpdateProvider()),
        ChangeNotifierProvider(create: (_) => PluginProvider()),
        ChangeNotifierProvider(create: (_) => LikedVideosProvider()),
        ChangeNotifierProvider(create: (_) => InAppNotificationStore.instance),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            navigatorObservers: [appRouteObserver],
            title: 'CNEVOZ',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.lightThemeData,
            darkTheme: themeProvider.darkThemeData,
            themeMode: themeProvider.themeMode,
            scrollBehavior: const _AppScrollBehavior(),
            builder: (context, child) {
              return AppLockLifecycleWrapper(
                child: Stack(
                  children: [
                    ?child,
                    const Positioned.fill(
                      child: InAppMiniPlayerBar(),
                    ),
                    const IncomingCallOverlayWidget(),
                    const FloatingCallPipOverlay(),
                  ],
                ),
              );
            },
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}

class AppLockLifecycleWrapper extends StatefulWidget {
  final Widget child;
  const AppLockLifecycleWrapper({super.key, required this.child});

  @override
  State<AppLockLifecycleWrapper> createState() => _AppLockLifecycleWrapperState();
}

class _AppLockLifecycleWrapperState extends State<AppLockLifecycleWrapper> with WidgetsBindingObserver {
  bool _isBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GlobalPlaybackManager.instance.registerMiniPlayerDismissCallback(() {
      final ctx = appNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        try {
          ctx.read<InAppMiniPlayerProvider>().dismissMiniPlayer();
        } catch (_) {}
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lockProvider = context.read<AppLockProvider>();

    // Only lock when app is truly sent to background / paused, not on transient system dialogs (inactive)
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      DirectChatService.instance.setAppInForeground(false);
      if (!_isBackgrounded) {
        setState(() {
          _isBackgrounded = true;
        });
      }

      // 1. Timed or Instant App Lock on pause/minimize
      lockProvider.onAppPaused();

      // 2. Manage mini-player background play or pause hidden audio
      try {
        final miniPlayer = context.read<InAppMiniPlayerProvider>();
        if (miniPlayer.isVisible) {
          miniPlayer.onAppPaused();
        } else {
          miniPlayer.forcePauseIfInvisible();
        }
      } catch (_) {}

      // 3. If there is an incoming call ringing while user leaves the app,
      // present the system notification so they can answer from outside the app.
      try {
        final callProvider = context.read<DirectCallProvider>();
        final incoming = callProvider.incomingCall;
        if (incoming != null && !callProvider.isInCall) {
          AppNotificationService.showIncomingCallNotification(
            callId: incoming.callId,
            callerName: incoming.callerName,
            isVideo: incoming.callType == DirectCallType.video,
          );
        }
      } catch (_) {}
    } else if (state == AppLifecycleState.resumed) {
      DirectChatService.instance.setAppInForeground(true);
      if (_isBackgrounded) {
        setState(() {
          _isBackgrounded = false;
        });
      }

      // Check background elapsed time against configured lock delay
      lockProvider.onAppResumed();

      try {
        context.read<InAppMiniPlayerProvider>().onAppResumed();
      } catch (_) {}

      // Dismiss system incoming call notification upon returning to foreground
      // because the interactive in-app overlay takes over.
      try {
        final callProvider = context.read<DirectCallProvider>();
        if (callProvider.incomingCall != null) {
          AppNotificationService.dismissIncomingCallNotification();
        }
      } catch (_) {}

      // Live-sync user profile changes from other devices upon resuming app
      try {
        context.read<AuthProvider>().refreshUserData();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockProvider = context.watch<AppLockProvider>();

    if (!lockProvider.isInitialized) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator(color: AppColors.primaryLight)),
      );
    }

    final isLocked = lockProvider.isLockEnabled && !lockProvider.isUnlocked;
    final showBlackCurtain = _isBackgrounded && lockProvider.isLockEnabled && lockProvider.isBlackScreenOnMinimize;

    return Stack(
      children: [
        widget.child,
        if (showBlackCurtain)
          const Positioned.fill(
            child: ColoredBox(
              color: Colors.black,
            ),
          ),
        if (isLocked && !showBlackCurtain)
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: AppLockScreen(
                mode: AppLockMode.unlock,
                onSuccess: () {
                  lockProvider.setUnlocked(true);
                },
              ),
            ),
          ),
      ],
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!auth.isAuthInitialized) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primaryLight),
        ),
      );
    }

    if (auth.isAuthenticated) {
      // Load favourite channels for this user once
      final favs = context.read<FavouriteChannelsProvider>();
      if (!favs.isLoaded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          favs.load(auth.userModel.uid);
        });
      }
      final liked = context.read<LikedVideosProvider>();
      if (!liked.isLoaded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          liked.load(auth.userModel.uid);
        });
      }
      return const MainLayoutScreen();
    }
    return const LoginScreen();
  }
}