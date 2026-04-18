/// Login Page — Premium UI with lock status indicator
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class LoginPage extends StatefulWidget {
  final Function(Map<String, dynamic> userData) onLoginSuccess;
  const LoginPage({super.key, required this.onLoginSuccess});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  final _usernameCtl = TextEditingController();
  final _passwordCtl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  bool _obscure = true;
  String? _error;
  bool _isLocked = false;
  String? _lockedBy;
  Timer? _lockTimer;
  late AnimationController _animCtl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animCtl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _fadeAnim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _animCtl, curve: const Interval(0, 0.6, curve: Curves.easeOut)),
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(
      CurvedAnimation(parent: _animCtl, curve: const Interval(0.1, 0.7, curve: Curves.easeOutCubic)),
    );
    _animCtl.forward();
    _checkLock();
    _lockTimer = Timer.periodic(const Duration(seconds: 15), (_) => _checkLock());
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _animCtl.dispose();
    _usernameCtl.dispose();
    _passwordCtl.dispose();
    super.dispose();
  }

  Future<void> _checkLock() async {
    try {
      final r = await ApiService.checkLock();
      if (mounted) setState(() {
        _isLocked = r['is_locked'] ?? false;
        _lockedBy = r['locked_by'];
      });
    } catch (_) {}
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await ApiService.login(_usernameCtl.text.trim(), _passwordCtl.text);
      await ApiService.setToken(result['token']);
      await ApiService.saveUserData(result['user']);
      widget.onLoginSuccess(result['user']);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Tidak dapat terhubung ke server');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final isWide = w > 900;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF080B16), Color(0xFF0E1525), Color(0xFF0A1020)],
          ),
        ),
        child: Stack(
          children: [
            // Decorative circles
            Positioned(top: -120, right: -80, child: _decorCircle(300, AppTheme.primary.withValues(alpha: 0.04))),
            Positioned(bottom: -100, left: -60, child: _decorCircle(250, AppTheme.accent.withValues(alpha: 0.04))),
            Positioned(top: 200, left: 100, child: _decorCircle(80, AppTheme.primary.withValues(alpha: 0.03))),
            // Content
            Center(
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: isWide ? _wideLayout() : _narrowLayout(),
                  ),
                ),
              ),
            ),
            // Footer watermark
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Text(
                'created by Akhdan Yafi W and Rayhan Jun from Al Azhar University Indonesia',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 11, color: Colors.white.withValues(alpha: 0.3)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wideLayout() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: 420, child: _brandingPanel()),
        const SizedBox(width: 80),
        SizedBox(width: 440, child: _loginCard()),
      ],
    );
  }

  Widget _narrowLayout() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _loginCard(showBranding: true),
      ),
    );
  }

  Widget _brandingPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: Image.asset('assets/img/img-knks.png', height: 52),
        ),
        const SizedBox(height: 36),
        Text('PDDikti\nDosen Explorer', style: GoogleFonts.inter(fontSize: 44, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15, letterSpacing: -0.5)),
        const SizedBox(height: 18),
        Text('Scraping & analisis data dosen\nprogram studi Ekonomi Syariah', style: GoogleFonts.inter(fontSize: 17, color: AppTheme.textSecondary, height: 1.6)),
        const SizedBox(height: 40),
        _featureItem(Icons.search_rounded, 'Cari Prodi', 'Search & pilih prodi untuk scraping'),
        const SizedBox(height: 18),
        _featureItem(Icons.bolt_rounded, 'Live Progress', 'Monitor scraping secara realtime'),
        const SizedBox(height: 18),
        _featureItem(Icons.table_chart_rounded, 'Export Data', 'Download hasil ke spreadsheet'),
      ],
    );
  }

  Widget _featureItem(IconData icon, String title, String desc) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: AppTheme.primary, size: 20),
      ),
      const SizedBox(width: 14),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: AppTheme.textPrimary, fontSize: 14)),
        Text(desc, style: GoogleFonts.inter(color: AppTheme.textMuted, fontSize: 12)),
      ]),
    ]);
  }

  Widget _loginCard({bool showBranding = false}) {
    return Container(
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.4)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 50, offset: const Offset(0, 20))],
      ),
      child: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (showBranding) ...[
            Center(child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 16)],
              ),
              child: Image.asset('assets/img/img-knks.png', height: 36),
            )),
            const SizedBox(height: 20),
            Text('PDDikti Dosen Explorer', textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            const SizedBox(height: 8),
          ],
          Text('Selamat Datang', style: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 4),
          Text('Masuk untuk melanjutkan', style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary)),
          const SizedBox(height: 28),
          if (_isLocked) _banner(AppTheme.warning, Icons.lock_rounded, 'Sistem digunakan oleh $_lockedBy.\nAdmin tetap bisa login.'),
          if (_error != null) _banner(AppTheme.error, Icons.error_outline, _error!),
          _label('Username'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _usernameCtl,
            decoration: const InputDecoration(hintText: 'Masukkan username', prefixIcon: Icon(Icons.person_outline, size: 20)),
            validator: (v) => v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 20),
          _label('Password'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _passwordCtl,
            obscureText: _obscure,
            decoration: InputDecoration(
              hintText: 'Masukkan password',
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            validator: (v) => v == null || v.isEmpty ? 'Wajib diisi' : null,
            onFieldSubmitted: (_) => _login(),
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _loading ? null : _login,
              style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: _loading
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text('Masuk', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 18),
          Text('Hubungi admin untuk akun baru', textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textMuted)),
        ]),
      ),
    );
  }

  Widget _label(String t) => Text(t, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: AppTheme.textSecondary));

  Widget _banner(Color c, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: 0.25))),
      child: Row(children: [
        Icon(icon, color: c, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: GoogleFonts.inter(fontSize: 13, color: c, height: 1.4))),
      ]),
    );
  }

  Widget _decorCircle(double size, Color color) {
    return Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: color));
  }
}
