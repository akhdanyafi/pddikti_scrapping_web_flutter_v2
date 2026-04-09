/// Admin Page — User CRUD + Activity Monitoring + Online Status
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> with SingleTickerProviderStateMixin {
  late TabController _tabCtl;
  List<dynamic> _users = [];
  List<dynamic> _activities = [];
  bool _loadingUsers = true;
  bool _loadingActs = true;
  int _actPage = 1;
  int _actTotalPages = 0;

  @override
  void initState() {
    super.initState();
    _tabCtl = TabController(length: 2, vsync: this);
    _loadUsers();
    _loadActivities();
  }

  @override
  void dispose() {
    _tabCtl.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    try {
      final r = await ApiService.getUsers();
      if (mounted) setState(() { _users = r['users'] ?? []; _loadingUsers = false; });
    } catch (_) {
      if (mounted) setState(() => _loadingUsers = false);
    }
  }

  Future<void> _loadActivities() async {
    setState(() => _loadingActs = true);
    try {
      final r = await ApiService.getActivities(page: _actPage);
      if (mounted) setState(() {
        _activities = r['activities'] ?? [];
        _actTotalPages = r['pagination']?['total_pages'] ?? 0;
        _loadingActs = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingActs = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (ctx, box) {
      final isWide = box.maxWidth > 900;
      final pad = isWide ? 28.0 : 16.0;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Panel Admin', style: GoogleFonts.inter(fontSize: isWide ? 28 : 22, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            const SizedBox(height: 4),
            Text('Manajemen user & monitoring aktivitas', style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary)),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(color: AppTheme.surfaceLight.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(12)),
              child: TabBar(controller: _tabCtl, indicator: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                labelColor: AppTheme.primary, unselectedLabelColor: AppTheme.textSecondary,
                labelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
                dividerColor: Colors.transparent,
                tabs: const [Tab(text: '👥 User Management'), Tab(text: '📋 Activity Log')],
              ),
            ),
          ]),
        ),
        Expanded(child: TabBarView(controller: _tabCtl, children: [
          _usersTab(pad, isWide),
          _activitiesTab(pad),
        ])),
      ]);
    });
  }

  // ── Users Tab ──
  Widget _usersTab(double pad, bool isWide) {
    return Column(children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
        child: Row(children: [
          Text('${_users.length} user terdaftar', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textSecondary)),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: () => _showUserDialog(),
            icon: const Icon(Icons.person_add_rounded, size: 18),
            label: const Text('Tambah User'),
          ),
          const SizedBox(width: 8),
          IconButton(icon: const Icon(Icons.refresh, size: 18, color: AppTheme.textSecondary), onPressed: _loadUsers),
        ]),
      ),
      Expanded(
        child: _loadingUsers
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : ListView.builder(
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: _users.length,
                itemBuilder: (ctx, i) => _userCard(_users[i], isWide),
              ),
      ),
    ]);
  }

  Widget _userCard(Map<String, dynamic> u, bool isWide) {
    final isOnline = u['is_online'] == true;
    final isActive = u['is_active'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        // Avatar with status dot
        Stack(children: [
          CircleAvatar(radius: 22, backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
            child: Text((u['display_name'] ?? 'U')[0].toUpperCase(),
                style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: AppTheme.primary, fontSize: 16))),
          Positioned(bottom: 0, right: 0, child: Container(
            width: 14, height: 14,
            decoration: BoxDecoration(
              color: isOnline ? AppTheme.success : AppTheme.textMuted,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.cardBg, width: 2),
            ),
          )),
        ]),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(u['display_name'] ?? '', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: u['role'] == 'admin' ? AppTheme.accent.withValues(alpha: 0.15) : AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(u['role'] ?? '', style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600,
                  color: u['role'] == 'admin' ? AppTheme.accent : AppTheme.textMuted)),
            ),
            const SizedBox(width: 6),
            if (!isActive) Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AppTheme.error.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
              child: Text('Nonaktif', style: GoogleFonts.inter(fontSize: 10, color: AppTheme.error)),
            ),
          ]),
          const SizedBox(height: 2),
          Text('@${u['username']} • ${isOnline ? '🟢 Online' : '⚫ Offline'}',
              style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary)),
          if (u['last_activity'] != null)
            Text('Aktivitas terakhir: ${_fmtDateTime(u['last_activity'])}',
                style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted)),
        ])),
        // Actions
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, size: 18, color: AppTheme.textSecondary),
          color: AppTheme.surface,
          onSelected: (v) async {
            if (v == 'edit') _showUserDialog(user: u);
            if (v == 'toggle') await _toggleActive(u);
            if (v == 'force_logout') await _forceLogout(u);
            if (v == 'delete') await _deleteUser(u);
          },
          itemBuilder: (ctx) => [
            const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 16), SizedBox(width: 8), Text('Edit')])),
            if (isOnline) const PopupMenuItem(value: 'force_logout', child: Row(children: [Icon(Icons.logout, size: 16, color: AppTheme.warning), SizedBox(width: 8), Text('Force Logout')])),
            PopupMenuItem(value: 'toggle', child: Row(children: [
              Icon(isActive ? Icons.block : Icons.check_circle, size: 16, color: isActive ? AppTheme.error : AppTheme.success),
              const SizedBox(width: 8),
              Text(isActive ? 'Nonaktifkan' : 'Aktifkan'),
            ])),
            if (u['username'] != 'admin') const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, size: 16, color: AppTheme.error), SizedBox(width: 8), Text('Hapus')])),
          ],
        ),
      ]),
    );
  }

  Future<void> _toggleActive(Map<String, dynamic> u) async {
    try {
      await ApiService.updateUser(u['id'], {'is_active': !(u['is_active'] == true)});
      _loadUsers();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: AppTheme.error));
    }
  }

  Future<void> _forceLogout(Map<String, dynamic> u) async {
    try {
      await ApiService.forceLogout(u['id']);
      _loadUsers();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User berhasil di-logout'), backgroundColor: AppTheme.success));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: AppTheme.error));
    }
  }

  Future<void> _deleteUser(Map<String, dynamic> u) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Hapus User'),
      content: Text('Hapus user "${u['display_name']}"?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error), child: const Text('Hapus')),
      ],
    ));
    if (confirmed == true) {
      try {
        await ApiService.deleteUser(u['id']);
        _loadUsers();
      } on ApiException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: AppTheme.error));
      }
    }
  }

  void _showUserDialog({Map<String, dynamic>? user}) {
    final isEdit = user != null;
    final nameCtl = TextEditingController(text: user?['display_name'] ?? '');
    final usernameCtl = TextEditingController(text: user?['username'] ?? '');
    final passCtl = TextEditingController();
    String role = user?['role'] ?? 'user';

    showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDlg) => AlertDialog(
      title: Text(isEdit ? 'Edit User' : 'Tambah User'),
      content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameCtl, decoration: const InputDecoration(labelText: 'Nama Lengkap')),
        const SizedBox(height: 12),
        TextField(controller: usernameCtl, decoration: const InputDecoration(labelText: 'Username')),
        const SizedBox(height: 12),
        TextField(controller: passCtl, obscureText: true,
          decoration: InputDecoration(labelText: isEdit ? 'Password (kosongkan jika tidak diubah)' : 'Password')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: role,
          decoration: const InputDecoration(labelText: 'Role'),
          items: const [
            DropdownMenuItem(value: 'user', child: Text('User')),
            DropdownMenuItem(value: 'admin', child: Text('Admin')),
          ],
          onChanged: (v) => setDlg(() => role = v!),
          dropdownColor: AppTheme.surface,
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
        ElevatedButton(
          onPressed: () async {
            final data = <String, dynamic>{
              'display_name': nameCtl.text.trim(),
              'username': usernameCtl.text.trim(),
              'role': role,
            };
            if (passCtl.text.isNotEmpty) data['password'] = passCtl.text;

            try {
              if (isEdit) {
                await ApiService.updateUser(user['id'], data);
              } else {
                data['password'] = passCtl.text;
                await ApiService.createUser(data);
              }
              Navigator.pop(ctx);
              _loadUsers();
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(isEdit ? 'User diupdate' : 'User dibuat'), backgroundColor: AppTheme.success));
            } on ApiException catch (e) {
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: AppTheme.error));
            }
          },
          child: Text(isEdit ? 'Simpan' : 'Buat'),
        ),
      ],
    )));
  }

  // ── Activities Tab ──
  Widget _activitiesTab(double pad) {
    return Column(children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
        child: Row(children: [
          Text('Log aktivitas user', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textSecondary)),
          const Spacer(),
          IconButton(icon: const Icon(Icons.refresh, size: 18, color: AppTheme.textSecondary), onPressed: _loadActivities),
        ]),
      ),
      Expanded(
        child: _loadingActs
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : ListView.builder(
                padding: EdgeInsets.symmetric(horizontal: pad),
                itemCount: _activities.length,
                itemBuilder: (ctx, i) => _activityTile(_activities[i]),
              ),
      ),
      if (_actTotalPages > 1) Padding(
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: _actPage > 1 ? () { _actPage--; _loadActivities(); } : null),
          Text('Hal $_actPage/$_actTotalPages', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textSecondary)),
          IconButton(icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: _actPage < _actTotalPages ? () { _actPage++; _loadActivities(); } : null),
        ]),
      ),
    ]);
  }

  Widget _activityTile(Map<String, dynamic> a) {
    final actionIcons = {
      'login': Icons.login, 'logout': Icons.logout, 'scrape_start': Icons.sync,
      'scrape_cancel': Icons.cancel, 'export_excel': Icons.download,
      'create_user': Icons.person_add, 'update_user': Icons.edit,
      'delete_user': Icons.delete, 'force_logout': Icons.logout,
    };
    final actionColors = {
      'login': AppTheme.success, 'logout': AppTheme.textSecondary, 'scrape_start': AppTheme.info,
      'scrape_cancel': AppTheme.warning, 'export_excel': AppTheme.primary,
      'create_user': AppTheme.accent, 'update_user': AppTheme.info,
      'delete_user': AppTheme.error, 'force_logout': AppTheme.warning,
    };
    final icon = actionIcons[a['action']] ?? Icons.info;
    final color = actionColors[a['action']] ?? AppTheme.textSecondary;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.2)),
      ),
      child: Row(children: [
        Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: color)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(a['display_name'] ?? '', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(width: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
              child: Text(a['action'] ?? '', style: GoogleFonts.inter(fontSize: 10, color: color, fontWeight: FontWeight.w500))),
          ]),
          if (a['detail'] != null) Text(a['detail'], style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
        ])),
        Text(_fmtDateTime(a['created_at'] ?? ''), style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted)),
      ]),
    );
  }

  String _fmtDateTime(String iso) {
    try {
      final d = DateTime.parse(iso);
      return '${d.day}/${d.month} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    } catch (_) { return iso; }
  }
}
