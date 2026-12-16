import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true, cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED);
  await _appCheck();
  runApp(const ProviderScope(child: TarteebApp()));
}

/// App Check (needed by AI Logic once it is enforced). Android: a fixed debug token registered in the
/// console, passed at build time (--dart-define-from-file=secrets.json, kept out of git).
/// Web: Fraud Defense / reCAPTCHA Enterprise (classic v3 can no longer be registered; the site key is public). A failure here never blocks the app.
const _debugToken = String.fromEnvironment('APPCHECK_DEBUG_TOKEN');
const _recaptchaKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');

Future<void> _appCheck() async {
  try {
    if (kIsWeb) {
      if (_recaptchaKey.isEmpty) return;
      await FirebaseAppCheck.instance.activate(providerWeb: ReCaptchaEnterpriseProvider(_recaptchaKey));
    } else if (_debugToken.isNotEmpty) {
      await FirebaseAppCheck.instance.activate(providerAndroid: const AndroidDebugProvider(debugToken: _debugToken));
    }
    // Diagnostic only (not awaited): tells whether the console accepts this device.
    FirebaseAppCheck.instance.getToken().then((t) => debugPrint('tarteeb.appcheck: token ${t == null ? 'none' : 'ok'}'), onError: (e) => debugPrint('tarteeb.appcheck: $e'));
  } catch (e) {
    debugPrint('tarteeb.appcheck: $e');
  }
}

ThemeData theme(Brightness b) {
  final p = Pal.of(b);
  final base = ThemeData(brightness: b, useMaterial3: true, fontFamily: 'Plex', fontFamilyFallback: const ['Figtree']);
  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: Pal.acc, brightness: b, surface: p.bg),
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink, fontFamily: 'Plex'),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
}

class TarteebApp extends StatelessWidget {
  const TarteebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ترتيب',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      locale: const Locale('ar'),
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const bool.fromEnvironment('PREVIEW') ? const Home(user: null) : StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) return const Scaffold();
          final u = snap.data;
          return u == null ? const SignIn() : Home(user: u);
        },
      ),
    );
  }
}

class SignIn extends StatefulWidget {
  const SignIn({super.key});
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  bool busy = false;
  String err = '';

  Future<void> go() async {
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final g = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(g);
      } else {
        await FirebaseAuth.instance.signInWithProvider(g);
      }
    } catch (e) {
      err = 'ما زبط الدخول: $e';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(Theme.of(context).brightness);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('ترتيب', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 8),
              Text('سجّل دخول بحساب Google لتتزامن خطتك بين الموبايل والويب',
                  textAlign: TextAlign.center, style: TextStyle(color: p.mut, fontSize: 15, height: 1.6)),
              const SizedBox(height: 24),
              SizedBox(
                height: 52,
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: p.ink, foregroundColor: p.bg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: busy ? null : go,
                  child: Text(busy ? '…' : 'الدخول بـGoogle', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
              if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(err, style: const TextStyle(color: Pal.late, fontSize: 13))),
            ]),
          ),
        ),
      ),
    );
  }
}
