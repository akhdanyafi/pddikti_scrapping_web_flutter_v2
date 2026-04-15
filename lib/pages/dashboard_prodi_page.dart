/// Dashboard Prodi — Stats + Charts for Program Studi data
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/indonesia_map_widget.dart';

class DashboardProdiPage extends StatefulWidget {
  const DashboardProdiPage({super.key});
  @override
  State<DashboardProdiPage> createState() => _DashboardProdiPageState();
}

class _DashboardProdiPageState extends State<DashboardProdiPage> with AutomaticKeepAliveClientMixin {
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
      final stats = await ApiService.getProdiDetailStats();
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
            Text('Dashboard Program Studi',
                style: GoogleFonts.inter(fontSize: isWide ? 28 : 22, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            const SizedBox(height: 4),
            Text('Statistik data program studi rumpun Ekonomi Syariah',
                style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary)),
            const SizedBox(height: 24),
            _statGrid(isMid, isWide),
            const SizedBox(height: 24),
            // Row 1: PTN/PTS pie + PTKIN pie
            if (isWide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _pieSection('Distribusi PTN / PTS', _stats!['by_ptn_pts'])),
                const SizedBox(width: 20),
                Expanded(child: _pieSection('PTKIN / NON PTKIN', _stats!['by_ptkin'])),
              ])
            else ...[
              _pieSection('Distribusi PTN / PTS', _stats!['by_ptn_pts']),
              const SizedBox(height: 20),
              _pieSection('PTKIN / NON PTKIN', _stats!['by_ptkin']),
            ],
            const SizedBox(height: 20),
            // Row 2: Akreditasi bar + Jenjang bar
            if (isWide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _barSection('Distribusi Akreditasi', _stats!['by_akreditasi'])),
                const SizedBox(width: 20),
                Expanded(child: _barSection('Distribusi Jenjang', _stats!['by_jenjang'])),
              ])
            else ...[
              _barSection('Distribusi Akreditasi', _stats!['by_akreditasi']),
              const SizedBox(height: 20),
              _barSection('Distribusi Jenjang', _stats!['by_jenjang']),
            ],
            const SizedBox(height: 20),
            // Row 3: DIKTI/DIKTIS pie + Keterangan pie
            if (isWide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _pieSection('DIKTI / DIKTIS', _stats!['by_dikti'])),
                const SizedBox(width: 20),
                Expanded(child: _barSection('Status Keterangan', _stats!['by_keterangan'])),
              ])
            else ...[
              _pieSection('DIKTI / DIKTIS', _stats!['by_dikti']),
              const SizedBox(height: 20),
              _barSection('Status Keterangan', _stats!['by_keterangan']),
            ],
            const SizedBox(height: 20),
            // Indonesia Map
            IndonesiaMapWidget(provinceData: _getProvinceIntMap()),
            const SizedBox(height: 20),
            // Row 4: Provinsi top-10 bar
            _barSection('Distribusi Per Provinsi (Top 15)', _stats!['by_provinsi'], take: 15),
            const SizedBox(height: 20),
            // Row 5: Cross-tabulation tables
            if (isWide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _crossTable('Akreditasi × DIKTI/DIKTIS', _stats!['akreditasi_cross_dikti'])),
                const SizedBox(width: 20),
                Expanded(child: _crossTable('Akreditasi × PTN/PTS', _stats!['akreditasi_cross_ptn'])),
              ])
            else ...[
              _crossTable('Akreditasi × DIKTI/DIKTIS', _stats!['akreditasi_cross_dikti']),
              const SizedBox(height: 20),
              _crossTable('Akreditasi × PTN/PTS', _stats!['akreditasi_cross_ptn']),
            ],
            const SizedBox(height: 20),
            // Rumpun distribution
            _barSection('Distribusi Per Rumpun', _stats!['by_rumpun']),
          ]),
        );
      }),
    );
  }

  Widget _statGrid(bool isMid, bool isWide) {
    final totalProdi = _stats!['total_prodi'] ?? 0;
    final totalPt = _stats!['total_pt'] ?? 0;
    final totalRumpun = _stats!['total_rumpun'] ?? 0;
    final lastScrape = _stats!['last_scrape'];
    final cards = [
      _StatCard('Total Prodi', _fmtNum(totalProdi), Icons.school_rounded, AppTheme.primary, AppTheme.primaryGradient),
      _StatCard('Perguruan Tinggi', _fmtNum(totalPt), Icons.business_rounded, AppTheme.info, const LinearGradient(colors: [Color(0xFF42A5F5), Color(0xFF1E88E5)])),
      _StatCard('Rumpun', _fmtNum(totalRumpun), Icons.category_rounded, AppTheme.accent, AppTheme.accentGradient),
      _StatCard('Last Scrape', lastScrape != null ? _fmtDate(lastScrape) : 'Belum pernah', Icons.schedule_rounded, AppTheme.warning, const LinearGradient(colors: [Color(0xFFFF9800), Color(0xFFF57C00)])),
    ];
    return Wrap(spacing: 16, runSpacing: 16, children: cards.map((c) => SizedBox(
      width: isWide
          ? ((MediaQuery.of(context).size.width - 250 - 28 * 2 - 16 * 3) / 4).clamp(180, 300)
          : isMid
              ? ((MediaQuery.of(context).size.width - 16 * 3) / 2).clamp(180, 400)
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

  // ── Pie Chart Section ──
  Widget _pieSection(String title, dynamic data) {
    final Map<String, dynamic> map = Map<String, dynamic>.from(data ?? {});
    if (map.isEmpty) return _emptyChart(title);
    final total = map.values.fold<int>(0, (s, v) => s + (v as int));
    final colors = _chartColors;
    return _chartCard(title, SizedBox(
      height: 200,
      child: Row(children: [
        Expanded(child: PieChart(PieChartData(
          sectionsSpace: 3,
          centerSpaceRadius: 40,
          sections: map.entries.toList().asMap().entries.map((e) {
            final pct = total > 0 ? (e.value.value as int) / total * 100 : 0.0;
            return PieChartSectionData(
              color: colors[e.key % colors.length],
              value: (e.value.value as int).toDouble(),
              title: '${pct.toStringAsFixed(1)}%',
              radius: 50,
              titleStyle: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
            );
          }).toList(),
        ))),
        const SizedBox(width: 16),
        Flexible(child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: map.entries.toList().asMap().entries.map((e) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(width: 12, height: 12, decoration: BoxDecoration(
                  color: colors[e.key % colors.length], borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Expanded(child: Text('${e.value.key} (${_fmtNum(e.value.value)})',
                  style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary),
                  overflow: TextOverflow.ellipsis)),
            ]),
          )).toList(),
        )),
      ]),
    ));
  }

  // ── Bar Section ──
  Widget _barSection(String title, dynamic data, {int take = 0}) {
    final Map<String, dynamic> map = Map<String, dynamic>.from(data ?? {});
    if (map.isEmpty) return _emptyChart(title);
    final sorted = map.entries.toList()..sort((a, b) => (b.value as int).compareTo(a.value as int));
    final top = take > 0 ? sorted.take(take).toList() : sorted;
    final max = top.isNotEmpty ? (top.first.value as int) : 1;
    return _chartCard(title, Column(
      children: top.map((e) => _barRow(e.key, e.value as int, max, AppTheme.primary)).toList(),
    ));
  }

  // ── Cross-tabulation Table ──
  Widget _crossTable(String title, dynamic data) {
    final Map<String, dynamic> cross = Map<String, dynamic>.from(data ?? {});
    if (cross.isEmpty) return _emptyChart(title);

    // Collect all sub-keys (column headers)
    final colSet = <String>{};
    for (final row in cross.values) {
      final rowMap = Map<String, dynamic>.from(row as Map);
      colSet.addAll(rowMap.keys);
    }
    final cols = colSet.toList()..sort();
    final rows = cross.keys.toList()..sort();

    return _chartCard(title, SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: WidgetStateProperty.all(AppTheme.surfaceLight.withValues(alpha: 0.3)),
        columnSpacing: 16,
        columns: [
          const DataColumn(label: Text('Akreditasi')),
          ...cols.map((c) => DataColumn(label: Text(c.isEmpty ? '(kosong)' : c), numeric: true)),
          const DataColumn(label: Text('Total'), numeric: true),
        ],
        rows: [
          ...rows.map((rowKey) {
            final rowData = Map<String, dynamic>.from(cross[rowKey] as Map);
            final rowTotal = cols.fold<int>(0, (s, c) => s + ((rowData[c] ?? 0) as int));
            return DataRow(cells: [
              DataCell(Text(rowKey, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500))),
              ...cols.map((c) => DataCell(Text('${rowData[c] ?? 0}', style: GoogleFonts.inter(fontSize: 12)))),
              DataCell(Text('$rowTotal', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600))),
            ]);
          }),
          // Total row
          DataRow(cells: [
            DataCell(Text('Total', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primary))),
            ...cols.map((c) {
              final colTotal = rows.fold<int>(0, (s, rowKey) {
                final rowData = Map<String, dynamic>.from(cross[rowKey] as Map);
                return s + ((rowData[c] ?? 0) as int);
              });
              return DataCell(Text('$colTotal', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary)));
            }),
            DataCell(Text(
              '${rows.fold<int>(0, (s, rowKey) { final rowData = Map<String, dynamic>.from(cross[rowKey] as Map); return s + cols.fold<int>(0, (s2, c) => s2 + ((rowData[c] ?? 0) as int)); })}',
              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primary),
            )),
          ]),
        ],
      ),
    ));
  }

  // ── Shared widgets ──
  Widget _barRow(String label, int value, int max, Color color) {
    final pct = max > 0 ? value / max : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        SizedBox(width: 150, child: Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary), overflow: TextOverflow.ellipsis)),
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

  List<Color> get _chartColors => const [
    Color(0xFF00BFA6), Color(0xFF7C4DFF), Color(0xFF42A5F5), Color(0xFFFF9800),
    Color(0xFFE040FB), Color(0xFF66BB6A), Color(0xFFEF5350), Color(0xFF26C6DA),
    Color(0xFFFFCA28), Color(0xFFAB47BC), Color(0xFF8D6E63), Color(0xFF78909C),
  ];

  String _fmtNum(dynamic n) {
    final v = n is int ? n : int.tryParse(n.toString()) ?? 0;
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k';
    return v.toString();
  }

  String _fmtDate(String iso) {
    try {
      final d = DateTime.parse(iso);
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) { return iso; }
  }

  Map<String, int> _getProvinceIntMap() {
    final raw = _stats!['by_provinsi'] as Map<String, dynamic>? ?? {};
    return raw.map((k, v) => MapEntry(k, v is int ? v : int.tryParse(v.toString()) ?? 0));
  }
}

class _StatCard {
  final String label, value;
  final IconData icon;
  final Color color;
  final LinearGradient gradient;
  _StatCard(this.label, this.value, this.icon, this.color, this.gradient);
}
