import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sssbuddy/components/app_motion.dart';
import 'package:sssbuddy/core/notifications/local_notifications.dart';
import 'package:sssbuddy/core/storage/secure_storage.dart';
import 'package:sssbuddy/utils/network_utils.dart';
import 'package:sssbuddy/utils/routes/routes.dart';
import 'package:sssbuddy/utils/routes/routes_name.dart';
import 'package:sssbuddy/values/app_theme.dart';
import 'package:sssbuddy/utils/device_text_scale.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  await LocalNotifications.instance.init();

  // Uninstall doesn't clear the iOS Keychain; drop a previous install's login.
  await SecureStorage.clearIfFreshInstall();

  runApp(const AppRoot());
}

class AppRoot extends StatefulWidget  {
  const AppRoot({super.key, this.overrides = const []});

  /// Provider overrides (tests only: e.g. a fake repository).
  final List<Override> overrides;

  /// Rebuilds the app from the splash with fresh state (new ProviderScope
  /// and a new Navigator). Don't push routes on the old navigator after
  /// calling this: they would be thrown away with it.
  static void restartApp(BuildContext context) {
    context.findAncestorStateOfType<_AppRootState>()?.restartApp();
  }
  @override
  State<StatefulWidget> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> with WidgetsBindingObserver {
  Key _key = UniqueKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Samsung keyboards can leave a stale bottom inset when the app goes to the
  // background with a field focused; drop focus so the keyboard really closes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Not on `inactive`: that also fires for the notification shade and
    // permission dialogs, where the keyboard should stay up.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  void restartApp() {
    setState(() {
      _key = UniqueKey();
      appNavigatorKey = GlobalKey<NavigatorState>();
    });
  }
  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      key: _key,
      overrides: widget.overrides,
      child: const MyApp(),
    );
  }
}


class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      scrollBehavior: const AppScrollBehavior(),
      navigatorKey: appNavigatorKey,
      onGenerateRoute: Routes.generateRoutes,
      initialRoute: RoutesName.splashscreen,
      // Tapping anywhere outside a text field closes the keyboard.
      builder: (context, child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: DeviceTextScale(
          child: ConnectivityWrapper(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}