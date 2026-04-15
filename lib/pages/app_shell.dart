/// App Shell — Sidebar navigation + responsive layout
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/scraping_state.dart';
import '../theme/app_theme.dart';
import 'dashboard_page.dart';
import 'dashboard_prodi_page.dart';
import 'scraping_page.dart';
import 'dosen_page.dart';
import 'prodi_page.dart';
import 'admin_page.dart';

class AppShell extends StatefulWidget {
  final Map<String, dynamic> userData;
  final VoidCallback onLogout;
  final VoidCallback onSessionExpired;
  const AppShell({super.key, required this.userData, required this.onLogout, required this.onSessionExpired});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _pageIdx = 0;
  bool _expanded = true;
  bool get isAdmin => widget.userData['role'] == 'admin';

  List<_NavItem> get _items {
    final list = <_NavItem>[
      _NavItem(Icons.dashboard_rounded, 'Dashboard Dosen'),
      _NavItem(Icons.pie_chart_rounded, 'Dashboard Prodi'),
      _NavItem(Icons.search_rounded, 'Scraping'),
      _NavItem(Icons.people_rounded, 'Data Dosen'),
      _NavItem(Icons.school_rounded, 'Data Prodi'),
    ];
    if (isAdmin) list.add(_NavItem(Icons.admin_panel_settings_rounded, 'Admin'));
    return list;
  }

  Widget _page() {
    switch (_pageIdx) {
      case 0: return const DashboardPage();
      case 1: return const DashboardProdiPage();
      case 2: return const ScrapingPage();
      case 3: return const DosenPage();
      case 4: return const ProdiPage();
      case 5: return isAdmin ? const AdminPage() : const DashboardPage();
      default: return const DashboardPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    return isMobile ? _mobile() : _desktop();
  }

  Widget _desktop() {
    return Scaffold(
      body: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          width: _expanded ? 250 : 72,
          decoration: BoxDecoration(
            color: AppTheme.surface,
            border: Border(right: BorderSide(color: AppTheme.surfaceLight.withValues(alpha: 0.3))),
          ),
          child: Column(children: [
            _sidebarHeader(),
            const SizedBox(height: 8),
            ..._items.asMap().entries.map((e) => _navTile(e.key, e.value)),
            const Spacer(),
            _userCard(),
          ]),
        ),
        Expanded(
          child: Column(children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: _page(),
              ),
            ),
            _footerBar(),
          ]),
        ),
      ]),
    );
  }

  Widget _mobile() {
    return Scaffold(
      appBar: AppBar(
        title: Text(_items[_pageIdx].label, style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w600)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: AppTheme.primary.withValues(alpha: 0.15),
              child: Text((widget.userData['display_name'] ?? 'U')[0].toUpperCase(),
                  style: GoogleFonts.inter(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
          IconButton(icon: const Icon(Icons.logout_rounded, size: 20), onPressed: _confirmLogout),
        ],
      ),
      body: Column(children: [Expanded(child: _page()), _footerBar()]),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          border: Border(top: BorderSide(color: AppTheme.surfaceLight.withValues(alpha: 0.3))),
        ),
        child: BottomNavigationBar(
          currentIndex: _pageIdx,
          onTap: (i) => setState(() => _pageIdx = i),
          backgroundColor: Colors.transparent,
          elevation: 0,
          selectedItemColor: AppTheme.primary,
          unselectedItemColor: AppTheme.textMuted,
          type: BottomNavigationBarType.fixed,
          selectedLabelStyle: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600),
          unselectedLabelStyle: GoogleFonts.inter(fontSize: 11),
          items: _items.map((e) => BottomNavigationBarItem(icon: Icon(e.icon), label: e.label)).toList(),
        ),
      ),
    );
  }

  Widget _sidebarHeader() {
    return Container(
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: _expanded ? 18 : 10),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(11),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 8)],
          ),
          child: Image.asset('assets/img/img-knks.png', height: 20, width: 40, fit: BoxFit.contain),
        ),
        if (_expanded) ...[
          const SizedBox(width: 12),
          Expanded(child: Text('PDDikti Explorer', overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary))),
        ],
        IconButton(
          icon: Icon(_expanded ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: AppTheme.textSecondary, size: 20),
          onPressed: () => setState(() => _expanded = !_expanded),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        ),
      ]),
    );
  }

  Widget _navTile(int idx, _NavItem item) {
    final sel = idx == _pageIdx;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: _expanded ? 10 : 8, vertical: 2),
      child: Material(
        color: sel ? AppTheme.primary.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _pageIdx = idx),
          hoverColor: AppTheme.surfaceLight.withValues(alpha: 0.4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 46,
            padding: EdgeInsets.symmetric(horizontal: _expanded ? 14 : 0),
            child: Row(
              mainAxisAlignment: _expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Icon(item.icon, size: 20, color: sel ? AppTheme.primary : AppTheme.textSecondary),
                if (_expanded) ...[
                  const SizedBox(width: 12),
                  Text(item.label, style: GoogleFonts.inter(fontSize: 13,
                      fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                      color: sel ? AppTheme.primary : AppTheme.textSecondary)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _userCard() {
    return Container(
      margin: EdgeInsets.all(_expanded ? 14 : 8),
      padding: EdgeInsets.all(_expanded ? 12 : 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: AppTheme.primary.withValues(alpha: 0.15),
          child: Text((widget.userData['display_name'] ?? 'U')[0].toUpperCase(),
              style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: AppTheme.primary, fontSize: 13)),
        ),
        if (_expanded) ...[
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.userData['display_name'] ?? '', overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            Text(isAdmin ? 'Admin' : 'User', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted)),
          ])),
          IconButton(
            icon: const Icon(Icons.logout_rounded, size: 18, color: AppTheme.textSecondary),
            tooltip: 'Logout',
            onPressed: _confirmLogout,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
        ],
      ]),
    );
  }

  Widget _footerBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.surfaceLight.withValues(alpha: 0.2))),
      ),
      child: Text(
        'Created by Akhdan Yafi W and Rayhan Jun from Al Azhar University Indonesia',
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted),
      ),
    );
  }

  void _confirmLogout() {
    final isScraping = ScrapingState.instance.isScraping;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Logout'),
        content: Text(
          isScraping
              ? 'Yakin ingin keluar dari sistem? Proses scraping yang sedang berjalan akan tetap lanjut di server sampai selesai atau dihentikan manual.'
              : 'Yakin ingin keluar dari sistem?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () { Navigator.pop(ctx); widget.onLogout(); },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  _NavItem(this.icon, this.label);
}
