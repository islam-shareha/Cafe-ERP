import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'app_router.dart';
import 'state/app_prefs_state.dart';
import 'state/auth_state.dart';
import 'state/cafe_state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  try {
    await initializeDateFormatting('ar', null);
    await initializeDateFormatting('en', null);
  } catch (_) {}
  final auth = AuthState();
  final cafe = CafeState();
  final prefs = AppPrefsState();
  auth.addListener(() {
    if (!auth.loggedIn) cafe.reset();
  });
  await Future.wait([auth.restore(), prefs.restore()]);
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthState>.value(value: auth),
      ChangeNotifierProvider<CafeState>.value(value: cafe),
      ChangeNotifierProvider<AppPrefsState>.value(value: prefs),
    ],
    child: CafeApp(auth: auth, prefs: prefs),
  ));
}

class CafeApp extends StatefulWidget {
  final AuthState auth;
  final AppPrefsState? prefs;
  const CafeApp({super.key, required this.auth, this.prefs});

  @override
  State<CafeApp> createState() => _CafeAppState();
}

class _CafeAppState extends State<CafeApp> {
  late final GoRouter _router = buildRouter(widget.auth);
  late final AppPrefsState _fallbackPrefs = widget.prefs ?? AppPrefsState();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fallbackPrefs,
      builder: (context, _) {
        return MaterialApp.router(
          title: 'ASCS Cafe',
          debugShowCheckedModeBanner: false,
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: _fallbackPrefs.themeMode,
          locale: _fallbackPrefs.locale,
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: _fallbackPrefs.textDirection,
            child: child ?? const SizedBox(),
          ),
          routerConfig: _router,
        );
      },
    );
  }
}
