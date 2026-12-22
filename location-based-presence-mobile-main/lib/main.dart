import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

part 'core/presentation/splash_screen.dart';
part 'features/auth/data/auth_repository.dart';
part 'features/auth/presentation/login_page.dart';
part 'features/shell/presentation/authenticated_shell.dart';
part 'features/presence/data/presence_repository.dart';
part 'features/presence/presentation/home_page.dart';
part 'features/presence/presentation/qr_scanner_page.dart';
part 'features/leave/data/leave_repository.dart';
part 'features/leave/presentation/leave_page.dart';
part 'features/history/data/history_repository.dart';
part 'features/history/presentation/history_page.dart';
part 'features/profile/data/profile_repository.dart';
part 'features/profile/presentation/profile_page.dart';
part 'core/presentation/shared_widgets.dart';
part 'core/domain/platform_models.dart';
part 'core/data/api_client.dart';
part 'core/platform/platform_bridge.dart';
part 'core/platform/reminder_service.dart';
part 'core/presentation/ui_helpers.dart';

const _apiBaseEnvKey = 'API_BASE_URL';
const _fallbackApiBase = 'http://10.0.2.2:8000/api/mobile';

const _warnaPrimer = Color(0xFF0F766E);
const _warnaPrimerGelap = Color(0xFF134E4A);
const _warnaAksen = Color(0xFFF59E0B);
const _warnaBiru = Color(0xFF2563EB);
const _warnaLatar = Color(0xFFF1F5F9);
const _warnaPanel = Color(0xFFFFFFFF);
const _warnaTeksUtama = Color(0xFF0F172A);
const _warnaTeksRedup = Color(0xFF64748B);
const _warnaGaris = Color(0xFFDDE7EF);
const _radiusKartu = 8.0;
const _assetLogoAplikasi = 'assets/images/app_logo.png';
const _assetAvatarPlaceholder = 'assets/images/avatar_placeholder.png';
final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalReminderService.initialize();
  await dotenv.load(fileName: '.env');
  runApp(PresensiApp(apiBase: apiBaseDariEnv()));
}

class PresensiApp extends StatefulWidget {
  const PresensiApp({super.key, this.apiBase = _fallbackApiBase});

  final String apiBase;

  @override
  State<PresensiApp> createState() => _PresensiAppState();
}

class _PresensiAppState extends State<PresensiApp> with WidgetsBindingObserver {
  String? _token;
  Map<String, dynamic>? _user;
  String? _sessionError;
  bool _booting = true;

  String get _apiBase => widget.apiBase;

  ApiClient get _client => ApiClient(baseUrl: _apiBase, token: _token);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _token != null && _user != null) {
      unawaited(
        LocalReminderService.sync(_client, _notificationsEnabled(_user)),
      );
    }
  }

  Future<void> _bootstrap() async {
    _sessionError = null;
    String? storedToken;
    try {
      storedToken = await PlatformBridge.readValue('token');
    } catch (_) {
      storedToken = null;
    }
    _token = storedToken;

    if (_token != null) {
      try {
        final profile = await _client.get('/profil') as Map<String, dynamic>;
        _user = Map<String, dynamic>.from(profile['pengguna'] as Map);
      } on ApiException catch (error) {
        if (error.statusCode == 401) {
          try {
            await PlatformBridge.clearValue('token');
          } catch (_) {}
          _token = null;
        } else {
          _sessionError =
              'Sesi tidak dapat dipulihkan. Periksa koneksi lalu coba lagi.';
        }
      } catch (_) {
        _sessionError =
            'Sesi tidak dapat dipulihkan. Periksa koneksi lalu coba lagi.';
      }
    }

    if (_token != null && _user != null) {
      unawaited(
        LocalReminderService.sync(_client, _notificationsEnabled(_user)),
      );
    }

    if (mounted) setState(() => _booting = false);
  }

  Future<void> _authenticate(String token, Map<String, dynamic> user) async {
    await PlatformBridge.saveValue('token', token);
    setState(() {
      _token = token;
      _user = user;
    });
    unawaited(LocalReminderService.sync(_client, _notificationsEnabled(user)));
  }

  Future<void> _retryBootstrap() async {
    setState(() {
      _booting = true;
      _sessionError = null;
    });
    await _bootstrap();
  }

  Future<void> _logout() async {
    try {
      await _client.post('/autentikasi/keluar');
    } catch (_) {
      // Token lokal tetap dibersihkan walaupun server tidak terjangkau.
    }
    try {
      await PlatformBridge.clearValue('token');
    } catch (_) {}
    try {
      await LocalReminderService.cancelAll();
    } catch (_) {}
    setState(() {
      _token = null;
      _user = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: _scaffoldMessengerKey,
      title: 'Presensi Murid',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme:
            ColorScheme.fromSeed(
              seedColor: _warnaPrimer,
              brightness: Brightness.light,
            ).copyWith(
              primary: _warnaPrimer,
              secondary: _warnaAksen,
              tertiary: _warnaBiru,
              surface: _warnaPanel,
            ),
        scaffoldBackgroundColor: _warnaLatar,
        appBarTheme: const AppBarTheme(
          backgroundColor: _warnaLatar,
          foregroundColor: _warnaTeksUtama,
          elevation: 0,
          centerTitle: false,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: _warnaTeksUtama,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(_radiusKartu)),
            borderSide: BorderSide(color: _warnaGaris),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(_radiusKartu)),
            borderSide: BorderSide(color: _warnaGaris),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(_radiusKartu)),
            borderSide: BorderSide(color: _warnaPrimer, width: 1.4),
          ),
          isDense: true,
          labelStyle: TextStyle(color: _warnaTeksRedup),
          prefixIconColor: _warnaPrimer,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_radiusKartu),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            foregroundColor: _warnaPrimerGelap,
            side: const BorderSide(color: _warnaGaris),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_radiusKartu),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(_radiusKartu)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: _warnaPrimer.withValues(alpha: 0.12),
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.black.withValues(alpha: 0.10),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.selected)
                  ? _warnaPrimerGelap
                  : _warnaTeksRedup,
              fontSize: 11,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w600,
            ),
          ),
        ),
        cardTheme: const CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(_radiusKartu)),
            side: BorderSide(color: _warnaGaris),
          ),
        ),
      ),
      home: _booting
          ? const SplashScreen()
          : _token == null
          ? LoginPage(apiBase: _apiBase, onAuthenticated: _authenticate)
          : _user == null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 44),
                      const SizedBox(height: 12),
                      Text(
                        _sessionError ?? 'Sesi belum dapat dipulihkan.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _retryBootstrap,
                        child: const Text('Coba Lagi'),
                      ),
                      TextButton(
                        onPressed: _logout,
                        child: const Text('Keluar'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : AuthenticatedShell(
              client: _client,
              user: _user ?? const {},
              onLogout: _logout,
              onUserChanged: (user) => setState(() => _user = user),
            ),
    );
  }

  bool _notificationsEnabled(Map<String, dynamic>? user) {
    final murid = user?['murid'];
    return murid is Map ? murid['notifikasi_aktif'] != false : false;
  }
}
