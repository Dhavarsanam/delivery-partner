import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'verification_gate_screen.dart';
import '../../core/services/push_notification_service.dart';

const _kOrange = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);

// ─────────────────────────────────────────────
//  PhoneLoginScreen — delivery app
//  Alternative to email/password. After sign-in, VerificationGateScreen
//  handles everything else (new delivery_users/{uid} doc gets created
//  there when the document form is submitted).
// ─────────────────────────────────────────────
class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});
  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _auth = FirebaseAuth.instance;
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  String _verificationId = '';
  bool _otpSent = false;
  bool _loading = false;
  String? _error;
  int? _resendToken;

  Future<void> _sendOtp() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length != 10) {
      setState(() => _error = 'Enter a valid 10-digit phone number');
      return;
    }
    setState(() { _loading = true; _error = null; });

    await _auth.verifyPhoneNumber(
      phoneNumber: '+91$phone',
      forceResendingToken: _resendToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (PhoneAuthCredential credential) async {
        await _signIn(credential);
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = e.message ?? 'Verification failed. Try again.';
        });
      },
      codeSent: (String verificationId, int? resendToken) {
        if (!mounted) return;
        setState(() {
          _verificationId = verificationId;
          _resendToken = resendToken;
          _otpSent = true;
          _loading = false;
        });
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        _verificationId = verificationId;
      },
    );
  }

  Future<void> _verifyOtp() async {
    if (_otpCtrl.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit OTP');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId,
        smsCode: _otpCtrl.text.trim(),
      );
      await _signIn(credential);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.code == 'invalid-verification-code'
            ? 'Wrong OTP. Please try again.'
            : (e.message ?? 'Verification failed.');
      });
    }
  }

  Future<void> _signIn(PhoneAuthCredential credential) async {
    try {
      await _auth.signInWithCredential(credential);
      if (!mounted) return;
      setState(() => _loading = false);
      PushNotificationService.saveToken();
      Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => const VerificationGateScreen()));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Sign-in failed: $e';
      });
    }
  }

  InputDecoration _dec(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 14),
    filled: true,
    fillColor: const Color(0xFFF8F8F8),
    counterText: '',
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _kOrange, width: 1.5)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFF1A1A1A)),
        title: const Text('Login with Phone',
            style: TextStyle(color: Color(0xFF1A1A1A), fontWeight: FontWeight.w700, fontSize: 16)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 64, height: 64,
                decoration: BoxDecoration(color: _kOrangeLight, shape: BoxShape.circle),
                child: const Icon(Icons.phone_android_rounded, color: _kOrange, size: 32)),
            const SizedBox(height: 20),
            Text(_otpSent ? 'Enter OTP' : 'Enter your phone number',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A))),
            const SizedBox(height: 6),
            Text(
              _otpSent
                  ? 'We sent a 6-digit code to +91 ${_phoneCtrl.text.trim()}'
                  : "We'll send a one-time code to verify your number",
              style: const TextStyle(fontSize: 13, color: Color(0xFF6B6B6B)),
            ),
            const SizedBox(height: 28),

            if (!_otpSent)
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                decoration: _dec('98765 43210').copyWith(
                  prefixText: '+91  ',
                  prefixStyle: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1A1A1A)),
                ),
              )
            else
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 8),
                decoration: _dec('••••••'),
              ),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Row(children: [
                const Icon(Icons.error_outline_rounded, color: Colors.red, size: 16),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13))),
              ]),
            ],

            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : (_otpSent ? _verifyOtp : _sendOtp),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kOrange, foregroundColor: Colors.white, elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _loading
                    ? const SizedBox(width: 22, height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : Text(_otpSent ? 'Verify OTP' : 'Send OTP',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),

            if (_otpSent) ...[
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: _loading ? null : () => setState(() { _otpSent = false; _otpCtrl.clear(); }),
                  child: const Text('Change phone number', style: TextStyle(color: Color(0xFF6B6B6B), fontSize: 13)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}