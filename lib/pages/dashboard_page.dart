/// Dashboard Page — Stats + Charts
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _stats;
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _loading = true);
    try {
      final stats = await ApiService.getStats();
      if (mounted) setState(() { _stats = stats; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = 'Gagal memuat data: $e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    if (_error != null) return _errWidget();
    if (_stats == null) return const SizedBox.shrink();

    return RefreshIndicator(
      onRefresh: _loadStats,
      color: AppTheme.primary,
      child: LayoutBuilder(builder: (ctx, box) {
        final isWide = box.maxWidth > 900;
        final isMid = box.maxWidth > 600;
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(isWide ? 28 : 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dashboard', style: GoogleFonts.inter(fontSize: isWide ? 28 : 22, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            const SizedBox(height: 4),
            Text('Statistik data dosen program studi Ekonomi Syariah', style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary)),
            const SizedBox(height: 24),
            // Stat cards
            _statGrid(isMid, isWide),
            const SizedBox(height: 24),
            // Charts
            if (isWide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _rumpunChart()),
              const SizedBox(width: 20),
              SizedBox(width: 340, child: _genderChart()),
            ]) else ...[
              _rumpunChart(),
              const SizedBox(height: 20),
              _genderChart(),
            ],
            const SizedBox(height: 20),
            if (isWide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _jabatanChart()),
              const SizedBox(width: 20),
              Expanded(child: _pendidikanChart()),
            ]) else ...[
              _jabatanChart(),
              const SizedBox(height: 20),
              _pendidikanChart(),
            ],
          ]),
        );
      }),
    );
  }

  Widget _statGrid(bool isMid, bool isWide) {
    final total = _stats!['total_dosen'] ?? 0;
    final rumpun = _stats!['total_rumpun'] ?? 0;
    final pt = _stats!['total_pt'] ?? 0;
    final lastScrape = _stats!['last_scrape'];
    final cards = [
      _StatCard('Total Dosen', _fmtNum(total), Icons.people_rounded, AppTheme.primary, AppTheme.primaryGradient),
      _StatCard('Program Studi', _fmtNum(rumpun), Icons.school_rounded, AppTheme.accent, AppTheme.accentGradient),
      _StatCard('Perguruan Tinggi', _fmtNum(pt), Icons.business_rounded, AppTheme.info, const LinearGradient(colors: [Color(0xFF42A5F5), Color(0xFF1E88E5)])),
      _StatCard('Last Scrape', lastScrape != null ? _fmtDate(lastScrape) : 'Belum pernah', Icons.schedule_rounded, AppTheme.warning, const LinearGradient(colors: [Color(0xFFFF9800), Color(0xFFF57C00)])),
    ];
    // responsive column count handled by Wrap width calculation
    return Wrap(spacing: 16, runSpacing: 16, children: cards.map((c) => SizedBox(
      width: isWide ? ((MediaQuery.of(context).size.width - 250 - 28 * 2 - 16 * 3) / 4).clamp(180, 300)
          : isMid ? ((MediaQuery.of(context).size.width - 16 * 3) / 2).clamp(180, 400)
          : double.infinity,
      child: _buildStatCard(c),
    )).toList());
  }

  Widget _buildStatCard(_StatCard c) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(gradient: c.gradient, borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: c.color.withValues(alpha: 0.25), blurRadius: 12)]),
          child: Icon(c.icon, color: Colors.white, size: 22),
        ),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.label, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textMuted)),
          const SizedBox(height: 4),
          Text(c.value, style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        ])),
      ]),
    );
  }

  Widget _rumpunChart() {
    final Map<String, dynamic> byRumpun = Map<String, dynamic>.from(_stats!['by_rumpun'] ?? {});
    if (byRumpun.isEmpty) return _emptyChart('Distribusi Per Program Studi');
    final sorted = byRumpun.entries.toList()..sort((a, b) => (b.value as int).compareTo(a.value as int));
    final colors = [
      const Color(0xFF00BFA6), const Color(0xFF7C4DFF), const Color(0xFF42A5F5), const Color(0xFFFF9800),
      const Color(0xFFE040FB), const Color(0xFF66BB6A), const Color(0xFFEF5350), const Color(0xFF26C6DA),
      const Color(0xFFFFCA28), const Color(0xFFAB47BC), const Color(0xFF8D6E63), const Color(0xFF78909C),
    ];
    return _chartCard('Distribusi Per Program Studi', SizedBox(
      height: sorted.length * 42.0 + 20,
      child: BarChart(BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: (sorted.first.value as int).toDouble() * 1.15,
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            getTooltipItem: (g, gi, r, ri) => BarTooltipItem('${sorted[gi].key}\n${r.toY.toInt()}',
                GoogleFonts.inter(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 80,
            getTitlesWidget: (v, m) {
              final idx = v.toInt();
              if (idx >= sorted.length) return const SizedBox.shrink();
              String label = sorted[idx].key;
              if (label.length > 16) label = '${label.substring(0, 14)}..';
              return SideTitleWidget(axisSide: m.axisSide, space: 6,
                child: RotatedBox(quarterTurns: -1,
                  child: Text(label, style: GoogleFonts.inter(fontSize: 10, color: AppTheme.textMuted))));
            },
          )),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40,
            getTitlesWidget: (v, m) => Text(v.toInt().toString(), style: GoogleFonts.inter(fontSize: 10, color: AppTheme.textMuted)))),
        ),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(show: true, drawVerticalLine: false,
          getDrawingHorizontalLine: (v) => FlLine(color: AppTheme.surfaceLight.withValues(alpha: 0.3), strokeWidth: 1)),
        barGroups: sorted.asMap().entries.map((e) => BarChartGroupData(x: e.key, barRods: [
          BarChartRodData(toY: (e.value.value as int).toDouble(), width: 20,
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(6)),
            gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter,
              colors: [colors[e.key % colors.length].withValues(alpha: 0.7), colors[e.key % colors.length]]),
          ),
        ])).toList(),
      )),
    ));
  }

  Widget _genderChart() {
    final Map<String, dynamic> byGender = Map<String, dynamic>.from(_stats!['by_gender'] ?? {});
    if (byGender.isEmpty) return _emptyChart('Distribusi Gender');
    final total = byGender.values.fold<int>(0, (s, v) => s + (v as int));
    final colors = [const Color(0xFF42A5F5), const Color(0xFFE040FB), const Color(0xFF66BB6A)];
    return _chartCard('Distribusi Gender', SizedBox(
      height: 200,
      child: Row(children: [
        Expanded(child: PieChart(PieChartData(
          sectionsSpace: 3,
          centerSpaceRadius: 40,
          sections: byGender.entries.toList().asMap().entries.map((e) {
            final pct = total > 0 ? (e.value.value as int) / total * 100 : 0.0;
            return PieChartSectionData(
              color: colors[e.key % colors.length],
              value: (e.value.value as int).toDouble(),
              title: '${pct.toStringAsFixed(1)}%',
              radius: 50,
              titleStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
            );
          }).toList(),
        ))),
        const SizedBox(width: 16),
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start,
          children: byGender.entries.toList().asMap().entries.map((e) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(width: 12, height: 12, decoration: BoxDecoration(color: colors[e.key % colors.length], borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Text('${e.value.key} (${_fmtNum(e.value.value)})', style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary)),
            ]),
          )).toList(),
        ),
      ]),
    ));
  }

  Widget _jabatanChart() {
    final Map<String, dynamic> data = Map<String, dynamic>.from(_stats!['by_jabatan'] ?? {});
    if (data.isEmpty) return _emptyChart('Jabatan Fungsional');
    final sorted = data.entries.toList()..sort((a, b) => (b.value as int).compareTo(a.value as int));
    final top = sorted.take(6).toList();
    return _chartCard('Jabatan Fungsional', Column(
      children: top.map((e) => _barRow(e.key, e.value as int, (sorted.first.value as int), AppTheme.accent)).toList(),
    ));
  }

  Widget _pendidikanChart() {
    final Map<String, dynamic> data = Map<String, dynamic>.from(_stats!['by_pendidikan'] ?? {});
    if (data.isEmpty) return _emptyChart('Pendidikan Terakhir');
    final sorted = data.entries.toList()..sort((a, b) => (b.value as int).compareTo(a.value as int));
    return _chartCard('Pendidikan Terakhir', Column(
      children: sorted.map((e) => _barRow(e.key, e.value as int, (sorted.first.value as int), AppTheme.info)).toList(),
    ));
  }

  Widget _barRow(String label, int value, int max, Color color) {
    final pct = max > 0 ? value / max : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        SizedBox(width: 120, child: Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 12),
        Expanded(child: Stack(children: [
          Container(height: 20, decoration: BoxDecoration(color: AppTheme.surfaceLight, borderRadius: BorderRadius.circular(6))),
          FractionallySizedBox(widthFactor: pct.clamp(0, 1),
            child: Container(height: 20, decoration: BoxDecoration(
              gradient: LinearGradient(colors: [color.withValues(alpha: 0.6), color]),
              borderRadius: BorderRadius.circular(6),
            ))),
        ])),
        const SizedBox(width: 10),
        Text(_fmtNum(value), style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
      ]),
    );
  }

  Widget _chartCard(String title, Widget child) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
        const SizedBox(height: 16),
        child,
      ]),
    );
  }

  Widget _emptyChart(String title) => _chartCard(title, Center(child: Text('Belum ada data', style: GoogleFonts.inter(color: AppTheme.textMuted))));

  Widget _errWidget() => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
    const Icon(Icons.error_outline, size: 48, color: AppTheme.error),
    const SizedBox(height: 12),
    Text(_error!, style: GoogleFonts.inter(color: AppTheme.textSecondary)),
    const SizedBox(height: 16),
    ElevatedButton(onPressed: _loadStats, child: const Text('Coba Lagi')),
  ]));

  String _fmtNum(dynamic n) {
    final v = n is int ? n : int.tryParse(n.toString()) ?? 0;
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k';
    return v.toString();
  }

  String _fmtDate(String iso) {
    try {
      final d = DateTime.parse(iso);
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) {
      return iso;
    }
  }
}

class _StatCard {
  final String label, value;
  final IconData icon;
  final Color color;
  final LinearGradient gradient;
  _StatCard(this.label, this.value, this.icon, this.color, this.gradient);
}
