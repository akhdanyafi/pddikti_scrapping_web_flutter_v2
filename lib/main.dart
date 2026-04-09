import 'dart:async';
import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'services/api_service.dart';
import 'pages/login_page.dart';
import 'pages/app_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiService.init();
  runApp(const PddiktiExplorerApp());
}

class PddiktiExplorerApp extends StatelessWidget {
  const PddiktiExplorerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PDDikti Dosen Explorer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _loading = true;
  bool _authenticated = false;
  Map<String, dynamic>? _userData;
  Timer? _heartbeatTimer;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkAuth() async {
    if (ApiService.isLoggedIn) {
      try {
        final me = await ApiService.getMe();
        setState(() {
          _authenticated = true;
          _userData = me['user'];
          _loading = false;
        });
        _startHeartbeat();
        return;
      } on ApiException catch (e) {
        if (e.isUnauthorized) await ApiService.clearToken();
      } catch (_) {}
    }
    setState(() {
      _loading = false;
      _authenticated = false;
    });
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(minutes: 2), (_) async {
      try {
        await ApiService.heartbeat();
      } on ApiException catch (e) {
        if (e.isUnauthorized) _onSessionExpired();
      } catch (_) {}
    });
  }

  void _onSessionExpired() {
    _heartbeatTimer?.cancel();
    ApiService.clearToken();
    if (mounted) {
      setState(() {
        _authenticated = false;
        _userData = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sesi telah berakhir karena tidak ada aktivitas.'),
          backgroundColor: AppTheme.warning,
        ),
      );
    }
  }

  void _onLoginSuccess(Map<String, dynamic> userData) {
    setState(() {
      _authenticated = true;
      _userData = userData;
    });
    _startHeartbeat();
  }

  Future<void> _onLogout() async {
    _heartbeatTimer?.cancel();
    try {
      await ApiService.logout();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _authenticated = false;
        _userData = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }
    if (!_authenticated) {
      return LoginPage(onLoginSuccess: _onLoginSuccess);
    }
    return AppShell(
      userData: _userData!,
      onLogout: _onLogout,
      onSessionExpired: _onSessionExpired,
    );
  }
}
