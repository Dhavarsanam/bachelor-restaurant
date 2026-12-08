import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';
import 'verification_gate_screen.dart';
import 'phone_login_screen.dart';
import 'push_notification_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _loading = false, _obscure = true;
  String? _error;

  Future<void> _login() async {
    setState(() { _loading = true; _error = null; });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _emailCtrl.text.trim(), password: _passCtrl.text);
      if (mounted) {
        PushNotificationService.saveToken();
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (_) => const VerificationGateScreen()));
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message);
    } finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _register() async {
    if (_emailCtrl.text.isEmpty || _passCtrl.text.isEmpty) {
      setState(() => _error = 'Email and password required');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _emailCtrl.text.trim(), password: _passCtrl.text);
      if (mounted) {
        PushNotificationService.saveToken();
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (_) => const VerificationGateScreen()));
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message);
    } finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
        width: 420,
        constraints: BoxConstraints(maxWidth: screenW - 32),
        padding: EdgeInsets.all(screenW < 420 ? 24 : 40),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 24, offset: const Offset(0, 8))]),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 64, height: 64,
              decoration: BoxDecoration(color: kOrange, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.restaurant_menu_rounded, color: Colors.white, size: 32)),
          const SizedBox(height: 20),
          const Text('BF Restaurant', style: TextStyle(fontSize: 24,
              fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A))),
          const SizedBox(height: 4),
          Text('Restaurant Management Panel',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          const SizedBox(height: 32),
          if (_error != null) ...[
            Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.shade200)),
                child: Row(children: [
                  Icon(Icons.error_outline, color: Colors.red.shade700, size: 16),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: TextStyle(
                      color: Colors.red.shade700, fontSize: 13))),
                ])),
            const SizedBox(height: 16),
          ],
          _field(_emailCtrl, 'Email', Icons.email_outlined, false),
          const SizedBox(height: 14),
          _field(_passCtrl, 'Password', Icons.lock_outline_rounded, _obscure,
              suffix: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                  onPressed: () => setState(() => _obscure = !_obscure))),
          const SizedBox(height: 24),
          // Sign In button
          SizedBox(width: double.infinity, height: 48,
              child: ElevatedButton(
                  onPressed: _loading ? null : _login,
                  style: ElevatedButton.styleFrom(backgroundColor: kOrange,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: _loading
                      ? const SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Sign In', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)))),
          const SizedBox(height: 12),
          // Create Account button
          SizedBox(width: double.infinity, height: 48,
              child: OutlinedButton(
                  onPressed: _loading ? null : _register,
                  style: OutlinedButton.styleFrom(foregroundColor: kOrange,
                      side: const BorderSide(color: kOrange),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: const Text('Create Account', style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)))),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Divider(color: Colors.grey.shade300)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text('OR', style: TextStyle(color: Colors.grey.shade400, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            Expanded(child: Divider(color: Colors.grey.shade300)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity, height: 48,
            child: OutlinedButton.icon(
              onPressed: _loading ? null : () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PhoneLoginScreen())),
              icon: const Icon(Icons.phone_android_rounded, color: kOrange, size: 18),
              label: const Text('Continue with Phone Number',
                  style: TextStyle(color: kOrange, fontWeight: FontWeight.w700, fontSize: 14)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: kOrange, width: 1.3),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ]),
      )))),
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon, bool obscure,
      {Widget? suffix}) =>
      TextFormField(
          controller: ctrl, obscureText: obscure,
          decoration: InputDecoration(
              prefixIcon: Icon(icon, size: 18), suffixIcon: suffix,
              labelText: label,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kOrange, width: 1.5))));
}