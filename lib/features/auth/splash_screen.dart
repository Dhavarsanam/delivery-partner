import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'verification_gate_screen.dart';
import '../../core/services/delivery_service.dart';

const _kOrange = Color(0xFFFF6B2C);

// ─────────────────────────────────────────────
//  SplashScreen — delivery app
//  Brief branded loading screen shown on cold start, then routes to
//  VerificationGateScreen (already logged in) or LoginScreen.
// ─────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    bool loggedIn = false;
    try {
      loggedIn = DeliveryService.isLoggedIn;
    } catch (_) {
      // Firebase not available (e.g. init failed) — send them to login.
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) =>
          loggedIn ? const VerificationGateScreen() : const LoginScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kOrange,
      body: Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 96, height: 96,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 20, offset: const Offset(0, 8))],
            ),
            child: const Icon(Icons.two_wheeler_rounded, color: _kOrange, size: 52),
          ),
          const SizedBox(height: 20),
          const Text('BF Delivery',
              style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text('Delivery Partner App',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
          const SizedBox(height: 40),
          const SizedBox(
            width: 28, height: 28,
            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
          ),
        ]),
      ),
    );
  }
}