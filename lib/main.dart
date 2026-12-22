import 'dart:async';
import 'package:flutter/material.dart';
import 'core/app_controller.dart';
import 'core/biometric_auth.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'widgets/ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KhalidNetworksStaffApp());
}

class KhalidNetworksStaffApp extends StatefulWidget {
  const KhalidNetworksStaffApp({super.key});
  @override
  State<KhalidNetworksStaffApp> createState() => _KhalidNetworksStaffAppState();
}

class _KhalidNetworksStaffAppState extends State<KhalidNetworksStaffApp> with WidgetsBindingObserver {
  late final AppController controller;
  bool starting = true;
  bool locked = false;
  bool _wasSignedIn = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  Timer? _keepAlive;

  Future<void> _initialize() async {
    await Future.wait([controller.initialize(), Future<void>.delayed(const Duration(milliseconds: 1400))]);
    if (!mounted) return;
    setState(() {
      locked = controller.signedIn && controller.biometricEnabled;
      starting = false;
    });
  }

  Future<void> _passwordFallback() async {
    // The queue remains on disk; password re-authentication restores the same account.
    await controller.logout(localOnly: true);
    if (mounted) setState(() => locked = false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller = AppController()..addListener(_refresh);
    _initialize();
    _keepAlive = Timer.periodic(const Duration(minutes: 5), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(controller.maintainSession());
      }
    });
  }

  void _refresh() {
    if (!mounted) return;
    final signedIn = controller.signedIn;
    if (_wasSignedIn && !signedIn) {
      // Close any collection form/route on genuine authentication loss so
      // the user can sign in again rather than being stuck in a bottom sheet.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !controller.signedIn) {
          _navigatorKey.currentState?.popUntil((route) => route.isFirst);
        }
      });
    }
    _wasSignedIn = signedIn;
    setState(() { if (!signedIn && !controller.booting) locked = false; });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && controller.signedIn) {
      unawaited(controller.refresh());
    }
  }

  @override
  void dispose() {
    _keepAlive?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_refresh);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Khalid Networks Staff',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF1F5FA),
        colorScheme: ColorScheme.fromSeed(
          seedColor: blue,
          brightness: Brightness.light,
          primary: blue,
          secondary: purple,
          surface: Colors.white,
        ),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF1F5FA), foregroundColor: navy,
          elevation: 0, centerTitle: false, titleTextStyle: TextStyle(color: navy, fontSize: 21, fontWeight: FontWeight.w800)),
        bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Color(0xFFF7FAFE),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
          foregroundColor: blue, side: const BorderSide(color: Color(0xFFB7CFF0)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)))),
        chipTheme: ChipThemeData(backgroundColor: const Color(0xFFE9F1FD),
          labelStyle: const TextStyle(color: navy, fontWeight: FontWeight.w600),
          side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: blue,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          height: 70,
          backgroundColor: Colors.white,
          indicatorColor: Color(0xFFEAF1FF),
          labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        ),
      ),
      home: starting || controller.booting
          ? const _SplashScreen()
          : controller.signedIn
              ? (locked ? _BiometricLock(name: controller.name, offline: controller.isOffline, onUnlock: () => setState(() => locked = false), onPassword: _passwordFallback) : HomeShell(controller: controller))
              : LoginScreen(controller: controller),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: NetworkBackdrop(child: SafeArea(child: Center(child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1), duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 1050),
          builder: (_, v, __) => SizedBox(width: 100, height: 80,
            child: CustomPaint(painter: _WifiSignalPainter(v)))),
        const SizedBox(height: 12),
        EntryMotion(milliseconds: 1250, child: Image.asset('assets/khalid-networks-logo.png', width: 250)),
        const SizedBox(height: 24),
        const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)),
      ],
    )))),
  );
}

class _WifiSignalPainter extends CustomPainter {
  final double progress;
  _WifiSignalPainter(this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = blue..strokeWidth = 5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    final center = Offset(size.width/2, size.height*.86);
    for (var i = 0; i < 3; i++) {
      final opacity = ((progress - i*.22)*3).clamp(0.0, 1.0).toDouble();
      paint.color = blue.withValues(alpha: opacity);
      final radius = 17.0 + i*16;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -2.35, 1.56, false, paint);
    }
    canvas.drawCircle(center, 4, Paint()..color = blue.withValues(alpha: progress));
  }
  @override bool shouldRepaint(covariant _WifiSignalPainter oldDelegate) => oldDelegate.progress != progress;
}

class _BiometricLock extends StatefulWidget {
  final String name;
  final bool offline;
  final VoidCallback onUnlock;
  final Future<void> Function() onPassword;
  const _BiometricLock({required this.name, required this.offline, required this.onUnlock, required this.onPassword});
  @override State<_BiometricLock> createState() => _BiometricLockState();
}
class _BiometricLockState extends State<_BiometricLock> {
  bool busy = false;
  String? error;
  Future<void> unlock() async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    final verified = await BiometricAuth.verify();
    if (!mounted) return;
    if (verified) { widget.onUnlock(); return; }
    setState(() { busy = false; error = 'Biometric verification was not completed. Try again or sign in with your password.'; });
  }
  @override Widget build(BuildContext context) => Scaffold(body: NetworkBackdrop(child: SafeArea(
    child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430), child: AppCard(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Image.asset('assets/khalid-networks-logo.png', height: 70), const SizedBox(height: 20),
          const Icon(Icons.fingerprint_rounded, color: blue, size: 60),
          const SizedBox(height: 12),
          Text('Welcome back, ${widget.name}', textAlign: TextAlign.center,
            style: const TextStyle(color: navy, fontWeight: FontWeight.w900, fontSize: 23)),
          const SizedBox(height: 8),
          const Text('Verify your identity to open your saved session.', textAlign: TextAlign.center),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: red))),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: busy ? null : unlock, icon: const Icon(Icons.fingerprint), label: Text(busy ? 'Verifying…' : 'Unlock with biometrics')),
          if (widget.offline) const Text('Password sign-in requires internet. Use biometrics for offline access.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF51647F), fontSize: 12)),
          TextButton(onPressed: busy || widget.offline ? null : () async {
            setState(() => busy = true);
            await widget.onPassword();
          }, child: const Text('Sign in with password instead')),
        ],
      )),
    ))),
  )));
}
