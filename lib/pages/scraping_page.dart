/// Scraping Page — Search prodi + live log viewer + job history
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_service.dart';
import '../services/scraping_state.dart';
import '../theme/app_theme.dart';

class ScrapingPage extends StatefulWidget {
  const ScrapingPage({super.key});
  @override
  State<ScrapingPage> createState() => _ScrapingPageState();
}

class _ScrapingPageState extends State<ScrapingPage> with AutomaticKeepAliveClientMixin {
  // Rumpun selection
  List<String> _rumpunOptions = [];
  final Set<String> _selectedRumpun = {};
  final _searchCtl = TextEditingController();
  final _ptFilterCtl = TextEditingController();
  String _searchQuery = '';

  final _state = ScrapingState.instance;

  // Job history
  List<dynamic> _jobs = [];
  bool _loadingJobs = true;

  // Loading
  bool _loadingRumpun = true;
  bool _starting = false;

  final _logScrollCtl = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _state.addListener(_onStateChanged);
    _state.onJobFinished = _loadJobs;
    _loadRumpun();
    _loadJobs();
    if (!_state.isScraping) _state.checkActiveJob();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollLogToBottom());
  }

  @override
  void dispose() {
    _state.removeListener(_onStateChanged);
    _searchCtl.dispose();
    _ptFilterCtl.dispose();
    _logScrollCtl.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) {
      setState(() {});
      _scrollLogToBottom();
    }
  }

  Future<void> _loadRumpun() async {
    try {
      final r = await ApiService.getRumpunOptions();
      if (mounted) setState(() {
        _rumpunOptions = List<String>.from(r['rumpun'] ?? []);
        _loadingRumpun = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRumpun = false);
    }
  }

  Future<void> _loadJobs() async {
    try {
      final r = await ApiService.getScrapeJobs();
      if (mounted) setState(() {
        _jobs = r['jobs'] ?? [];
        _loadingJobs = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingJobs = false);
    }
  }



  List<String> get _filteredRumpun {
    if (_searchQuery.isEmpty) return _rumpunOptions;
    final q = _searchQuery.toUpperCase();
    return _rumpunOptions.where((r) => r.toUpperCase().contains(q)).toList();
  }

  Future<void> _startScraping() async {
    if (_selectedRumpun.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih minimal 1 program studi untuk scraping'), backgroundColor: AppTheme.warning),
      );
      return;
    }
    setState(() => _starting = true);
    try {
      final r = await ApiService.startScraping(
        _selectedRumpun.toList(),
        ptFilter: _ptFilterCtl.text,
      );
      _state.startJob(r['job_id']);
      setState(() => _starting = false);
    } on ApiException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message), backgroundColor: AppTheme.error));
      setState(() => _starting = false);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gagal memulai scraping'), backgroundColor: AppTheme.error));
      setState(() => _starting = false);
    }
  }

  void _scrollLogToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollCtl.hasClients) {
        _logScrollCtl.animateTo(_logScrollCtl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 150), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LayoutBuilder(builder: (ctx, box) {
      final isWide = box.maxWidth > 900;
      final pad = isWide ? 28.0 : 16.0;
      return SingleChildScrollView(
        padding: EdgeInsets.all(pad),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Scraping Manager', style: GoogleFonts.inter(fontSize: isWide ? 28 : 22, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 4),
          Text('Cari dan pilih rumpun prodi untuk scraping data dosen', style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary)),
          const SizedBox(height: 24),
          // Main layout
          if (isWide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: Column(children: [_prodiSelector(), const SizedBox(height: 20), _liveProgress()])),
            const SizedBox(width: 20),
            Expanded(flex: 2, child: _jobHistory()),
          ]) else ...[
            _prodiSelector(),
            const SizedBox(height: 20),
            _liveProgress(),
            const SizedBox(height: 20),
            _jobHistory(),
          ],
        ]),
      );
    });
  }

  Widget _prodiSelector() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.search_rounded, color: AppTheme.primary, size: 22),
          const SizedBox(width: 10),
          Text('Pilih Program Studi', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
          const Spacer(),
          if (_selectedRumpun.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
              child: Text('${_selectedRumpun.length} dipilih', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary)),
            ),
        ]),
        const SizedBox(height: 16),
        // Search box
        TextField(
          controller: _searchCtl,
          onChanged: (v) => setState(() => _searchQuery = v),
          decoration: InputDecoration(
            hintText: 'Cari nama program studi... (contoh: "Ekonomi Syariah")',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _searchQuery.isNotEmpty ? IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () { _searchCtl.clear(); setState(() => _searchQuery = ''); },
            ) : null,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _ptFilterCtl,
          enabled: !_state.isScraping,
          decoration: InputDecoration(
            hintText: 'Filter universitas/kampus... (contoh: "IAIN KENDARI")',
            prefixIcon: const Icon(Icons.account_balance_rounded, size: 20),
            suffixIcon: _ptFilterCtl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _ptFilterCtl.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        // Rumpun chips
        if (_loadingRumpun)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2)))
        else
          Wrap(spacing: 8, runSpacing: 8, children: _filteredRumpun.map((r) {
            final selected = _selectedRumpun.contains(r);
            return AnimatedScale(
              scale: selected ? 1.02 : 1,
              duration: const Duration(milliseconds: 150),
              child: FilterChip(
                selected: selected,
                label: Text(r, style: GoogleFonts.inter(fontSize: 12, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                onSelected: _state.isScraping ? null : (v) => setState(() {
                  if (v) { _selectedRumpun.add(r); } else { _selectedRumpun.remove(r); }
                }),
                avatar: selected ? const Icon(Icons.check_circle, size: 16, color: AppTheme.primary) : null,
                backgroundColor: AppTheme.surfaceLight,
                selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                checkmarkColor: AppTheme.primary,
                side: BorderSide(color: selected ? AppTheme.primary.withValues(alpha: 0.4) : AppTheme.surfaceLighter),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                showCheckmark: false,
              ),
            );
          }).toList()),
        if (_filteredRumpun.isEmpty && !_loadingRumpun)
          Padding(padding: const EdgeInsets.all(20),
            child: Text('Tidak ditemukan prodi "$_searchQuery"', style: GoogleFonts.inter(color: AppTheme.textMuted, fontSize: 13))),
        const SizedBox(height: 20),
        // Action buttons
        Row(children: [
          if (_selectedRumpun.isNotEmpty && !_state.isScraping)
            TextButton.icon(
              onPressed: () => setState(() {
                _selectedRumpun.clear();
                _ptFilterCtl.clear();
              }),
              icon: const Icon(Icons.clear_all, size: 18),
              label: const Text('Hapus Semua'),
              style: TextButton.styleFrom(foregroundColor: AppTheme.textSecondary),
            ),
          const Spacer(),
            if (_state.isScraping)
            OutlinedButton.icon(
              onPressed: _state.cancelJob,
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: const Text('Stop Scraping'),
              style: OutlinedButton.styleFrom(foregroundColor: AppTheme.error, side: const BorderSide(color: AppTheme.error)),
            )
          else
            ElevatedButton.icon(
              onPressed: _starting || _selectedRumpun.isEmpty || _state.isScraping ? null : _startScraping,
              icon: _starting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.rocket_launch_rounded, size: 18),
              label: Text(_starting ? 'Memulai...' : 'Mulai Scraping'),
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
            ),
        ]),
      ]),
    );
  }

  Widget _liveProgress() {
    if (_state.logs.isEmpty && !_state.isScraping) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (_state.isScraping) ...[
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary)),
            const SizedBox(width: 10),
          ],
          Text(_state.isScraping ? 'Live Progress' : 'Scraping Selesai',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
        ]),
        const SizedBox(height: 16),
        // Progress bar
        if (_state.progressLabel.isNotEmpty) ...[
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Expanded(child: Text(_state.progressLabel, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis)),
            Text('${(_state.progress * 100).toStringAsFixed(0)}%', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: _state.progress, minHeight: 8,
              backgroundColor: AppTheme.surfaceLight,
              valueColor: AlwaysStoppedAnimation<Color>(
                _state.progress >= 1 ? AppTheme.success : AppTheme.primary,
              ))),
          const SizedBox(height: 16),
        ],
        // Log viewer
        Container(
          height: 300,
          decoration: BoxDecoration(
            color: const Color(0xFF0D1117),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.2)),
          ),
          child: ListView.builder(
            controller: _logScrollCtl,
            padding: const EdgeInsets.all(14),
            itemCount: _state.logs.length,
            itemBuilder: (ctx, i) {
              final log = _state.logs[i];
              final color = {
                'success': AppTheme.success,
                'error': AppTheme.error,
                'warning': AppTheme.warning,
                'info': AppTheme.textSecondary,
              }[log.level] ?? AppTheme.textSecondary;
              final time = '${log.time.hour.toString().padLeft(2, '0')}:${log.time.minute.toString().padLeft(2, '0')}:${log.time.second.toString().padLeft(2, '0')}';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: RichText(text: TextSpan(children: [
                  TextSpan(text: '[$time] ', style: GoogleFonts.jetBrainsMono(fontSize: 11, color: AppTheme.textMuted)),
                  TextSpan(text: log.message, style: GoogleFonts.jetBrainsMono(fontSize: 11, color: color)),
                ])),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _jobHistory() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.history_rounded, color: AppTheme.textSecondary, size: 20),
          const SizedBox(width: 8),
          Text('Riwayat Scraping', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
          const Spacer(),
          IconButton(icon: const Icon(Icons.refresh, size: 18, color: AppTheme.textSecondary), onPressed: _loadJobs),
        ]),
        const SizedBox(height: 12),
        if (_loadingJobs)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary)))
        else if (_jobs.isEmpty)
          Center(child: Padding(padding: const EdgeInsets.all(30),
            child: Text('Belum ada riwayat', style: GoogleFonts.inter(color: AppTheme.textMuted, fontSize: 13))))
        else
          ..._jobs.take(10).map((j) => _jobTile(j)),
      ]),
    );
  }

  Widget _jobTile(dynamic j) {
    final status = j['status'] ?? '';
    final icon = {
      'completed': Icons.check_circle, 'failed': Icons.error, 'running': Icons.sync,
      'cancelled': Icons.cancel, 'pending': Icons.hourglass_empty,
    }[status] ?? Icons.help;
    final color = {
      'completed': AppTheme.success, 'failed': AppTheme.error, 'running': AppTheme.info,
      'cancelled': AppTheme.warning, 'pending': AppTheme.textMuted,
    }[status] ?? AppTheme.textMuted;
    final filters = (j['prodi_filter'] as List?)?.take(2).join(', ') ?? '';
    final dosen = j['total_dosen'] ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('#${j['id']}  $status', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
          if (filters.isNotEmpty) Text(filters, style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted), overflow: TextOverflow.ellipsis),
        ])),
        Text('$dosen dosen', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textSecondary)),
      ]),
    );
  }
}
