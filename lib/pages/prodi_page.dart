// Prodi Page — Data table with search, filters, pagination, export
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class ProdiPage extends StatefulWidget {
  const ProdiPage({super.key});
  @override
  State<ProdiPage> createState() => _ProdiPageState();
}

class _ProdiPageState extends State<ProdiPage> with AutomaticKeepAliveClientMixin {
  List<dynamic> _prodi = [];
  int _page = 1;
  int _totalPages = 0;
  int _total = 0;
  bool _loading = true;
  bool _loadingStats = true;
  String? _error;
  final Map<String, Set<String>> _columnFilters = {};

  final _searchCtl = TextEditingController();
  final _tableVerticalCtl = ScrollController();
  final _tableHorizontalCtl = ScrollController();

  String? _selRumpun;
  String? _selJenjang;
  String? _selAkreditasi;
  String? _selPtnPts;
  String? _selPtkin;
  String? _selDikti;
  String? _selProvinsi;
  String? _selKeterangan;

  Map<String, dynamic>? _filterOpts;
  Map<String, dynamic>? _stats;
  bool _filtersOpen = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadFilters();
    _loadSummary();
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    _tableVerticalCtl.dispose();
    _tableHorizontalCtl.dispose();
    super.dispose();
  }

  Future<void> _loadFilters() async {
    try {
      final r = await ApiService.getProdiDetailFilters();
      if (mounted) setState(() => _filterOpts = r);
    } catch (_) {}
  }

  Future<void> _loadSummary() async {
    if (mounted) setState(() => _loadingStats = true);
    try {
      final stats = await ApiService.getProdiDetailStats();
      if (mounted) setState(() { _stats = stats; _loadingStats = false; });
    } catch (_) {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final r = await ApiService.getProdiDetail(
        page: _page,
        search: _searchCtl.text.isNotEmpty ? _searchCtl.text : null,
        rumpun: _selRumpun != null ? [_selRumpun!] : null,
        jenjang: _selJenjang,
        akreditasi: _selAkreditasi,
        ptnPts: _selPtnPts,
        ptkin: _selPtkin,
        dikti: _selDikti,
        provinsi: _selProvinsi,
        keterangan: _selKeterangan,
      );
      if (mounted) {
        setState(() {
          _prodi = r['data'] ?? [];
          final pag = r['pagination'] ?? {};
          _page = pag['page'] ?? 1;
          _totalPages = pag['total_pages'] ?? 0;
          _total = pag['total'] ?? 0;
          _loading = false;
          _error = null;
          _columnFilters.clear();
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'Gagal memuat data'; _loading = false; });
    }
  }

  Future<void> _reloadAll() async {
    await _loadData();
    await _loadFilters();
    await _loadSummary();
  }

  void _search() { _page = 1; _loadData(); }

  void _resetFilters() {
    setState(() {
      _selRumpun = null;
      _selJenjang = null;
      _selAkreditasi = null;
      _selPtnPts = null;
      _selPtkin = null;
      _selDikti = null;
      _selProvinsi = null;
      _selKeterangan = null;
      _columnFilters.clear();
      _searchCtl.clear();
    });
    _search();
  }

  bool get _hasColumnFilters => _columnFilters.isNotEmpty;

  List<dynamic> get _visibleProdi {
    if (!_hasColumnFilters) return _prodi;
    return _prodi.where((row) {
      for (final entry in _columnFilters.entries) {
        final value = (row[entry.key] ?? '').toString();
        if (!entry.value.contains(value)) return false;
      }
      return true;
    }).toList();
  }

  bool get _hasFilters {
    return _selRumpun != null || _selJenjang != null || _selAkreditasi != null ||
        _selPtnPts != null || _selPtkin != null || _selDikti != null ||
        _selProvinsi != null || _selKeterangan != null || _hasColumnFilters;
  }

  Widget _columnHeader(String label, String field) {
    final active = _columnFilters[field]?.isNotEmpty ?? false;
    return InkWell(
      onTap: () => _showColumnFilter(field, label),
      borderRadius: BorderRadius.circular(4),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label),
        const SizedBox(width: 4),
        Icon(active ? Icons.filter_alt_rounded : Icons.filter_alt_outlined, size: 14,
            color: active ? AppTheme.primary : AppTheme.textMuted),
      ]),
    );
  }

  void _showColumnFilter(String field, String label) {
    final uniqueValues = _prodi.map((d) => (d[field] ?? '').toString()).toSet().toList()..sort();
    if (uniqueValues.isEmpty) return;
    Set<String> selected = Set<String>.from(_columnFilters[field] ?? {});
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('Filter: $label'),
        content: StatefulBuilder(builder: (ctx2, setLocal) {
          return SizedBox(width: 320, height: 380, child: Column(children: [
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => setLocal(() => selected = Set<String>.from(uniqueValues)),
                child: const Text('Pilih Semua'),
              )),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(
                onPressed: () => setLocal(() => selected = <String>{}),
                child: const Text('Kosongkan'),
              )),
            ]),
            const SizedBox(height: 8),
            Expanded(child: ListView.builder(
              itemCount: uniqueValues.length,
              itemBuilder: (_, i) {
                final val = uniqueValues[i];
                return CheckboxListTile(
                  dense: true,
                  value: selected.contains(val),
                  onChanged: (checked) {
                    setLocal(() { if (checked == true) selected.add(val); else selected.remove(val); });
                  },
                  title: Text(val.isEmpty ? '(kosong)' : val, style: GoogleFonts.inter(fontSize: 13)),
                );
              },
            )),
          ]));
        }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () {
              setState(() {
                if (selected.isEmpty || selected.length == uniqueValues.length) {
                  _columnFilters.remove(field);
                } else {
                  _columnFilters[field] = selected;
                }
              });
              Navigator.pop(ctx);
            },
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
  }

  void _export() {
    final url = ApiService.getProdiDetailExportUrl(
      search: _searchCtl.text.isNotEmpty ? _searchCtl.text : null,
      rumpun: _selRumpun != null ? [_selRumpun!] : null,
      jenjang: _selJenjang,
      akreditasi: _selAkreditasi,
      ptnPts: _selPtnPts,
      ptkin: _selPtkin,
      dikti: _selDikti,
      provinsi: _selProvinsi,
    );
    final authUrl = '${url}${url.contains('?') ? '&' : '?'}token=${ApiService.token ?? ''}';
    _launchUrl(authUrl);
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return LayoutBuilder(builder: (ctx, box) {
      final isWide = box.maxWidth > 900;
      final pad = isWide ? 28.0 : 16.0;
      final tableHeight = _resolveTableHeight(box.maxHeight, isWide);

      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(children: [
            Container(
              padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (isWide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: _buildHeaderText(isWide)),
                    const SizedBox(width: 16),
                    _buildHeaderActions(isWide),
                  ])
                else ...[
                  _buildHeaderText(isWide),
                  const SizedBox(height: 12),
                  _buildHeaderActions(isWide),
                ],
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtl,
                      decoration: InputDecoration(
                        hintText: 'Cari nama prodi atau kode...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchCtl.text.isNotEmpty
                            ? IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () { _searchCtl.clear(); _search(); })
                            : null,
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    icon: Icon(_filtersOpen ? Icons.filter_list_off : Icons.filter_list_rounded,
                        color: _hasFilters ? AppTheme.primary : AppTheme.textSecondary),
                    tooltip: 'Filter',
                    onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                  ),
                  if (_hasFilters) TextButton(onPressed: _resetFilters, child: const Text('Reset')),
                ]),
                AnimatedCrossFade(
                  firstChild: const SizedBox.shrink(),
                  secondChild: _buildFilters(isWide),
                  crossFadeState: _filtersOpen ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 250),
                ),
                const SizedBox(height: 16),
                _buildSummarySection(isWide),
                const SizedBox(height: 16),
              ]),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _buildTablePanel(pad, tableHeight),
            ),
            if (_totalPages > 1) _buildPagination(pad),
          ]),
        ),
      );
    });
  }

  double _resolveTableHeight(double viewportHeight, bool isWide) {
    final minHeight = isWide ? 420.0 : 320.0;
    final maxHeight = isWide ? 620.0 : 460.0;
    final ratioHeight = viewportHeight * (isWide ? 0.42 : 0.34);
    return ratioHeight.clamp(minHeight, maxHeight);
  }

  Widget _buildHeaderText(bool isWide) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Data Program Studi',
          style: GoogleFonts.inter(fontSize: isWide ? 28 : 22, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
      const SizedBox(height: 4),
      Text('$_total data prodi tersimpan dari hasil scraping',
          style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary)),
    ]);
  }

  Widget _buildHeaderActions(bool isWide) {
    return Wrap(spacing: 10, runSpacing: 10, children: [
      OutlinedButton.icon(
        onPressed: _export,
        icon: const Icon(Icons.download_rounded, size: 18),
        label: Text(isWide ? 'Export Excel' : 'Export'),
      ),
    ]);
  }

  Widget _buildSummarySection(bool isWide) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: _loadingStats
          ? const Center(child: Padding(padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2)))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.analytics_rounded, color: AppTheme.primary, size: 22),
                const SizedBox(width: 10),
                Text('Ringkasan Data Prodi',
                    style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.refresh_rounded, size: 18, color: AppTheme.textSecondary), onPressed: _loadSummary),
              ]),
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 12, children: [
                _summaryTile('Total Prodi', '${_stats?['total_prodi'] ?? 0}', Icons.school_rounded, AppTheme.primary),
                _summaryTile('Perguruan Tinggi', '${_stats?['total_pt'] ?? 0}', Icons.account_balance_rounded, AppTheme.info),
                _summaryTile('Program Studi', '${_stats?['total_rumpun'] ?? 0}', Icons.category_rounded, AppTheme.accent),
              ]),
            ]),
    );
  }

  Widget _summaryTile(String label, String value, IconData icon, Color color) {
    return Container(
      width: 190,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted)),
          const SizedBox(height: 3),
          Text(value, style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              overflow: TextOverflow.ellipsis),
        ])),
      ]),
    );
  }

  Widget _buildTablePanel(double pad, double tableHeight) {
    final visibleRows = _visibleProdi;
    return Container(
      height: tableHeight,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : _error != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, style: GoogleFonts.inter(color: AppTheme.error)),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _reloadAll, child: const Text('Coba Lagi')),
                ]))
              : _prodi.isEmpty
                  ? Center(child: Text('Tidak ada data prodi', style: GoogleFonts.inter(color: AppTheme.textMuted)))
                  : Column(children: [
                      Expanded(
                        child: visibleRows.isEmpty
                            ? Center(child: Text('Tidak ada data sesuai filter kolom', style: GoogleFonts.inter(color: AppTheme.textMuted)))
                            : _buildTable(pad, visibleRows),
                      ),
                    ]),
    );
  }

  Widget _buildTable(double pad, List<dynamic> tableRows) {
    return Scrollbar(
      controller: _tableVerticalCtl,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _tableVerticalCtl,
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 8),
        child: Scrollbar(
          controller: _tableHorizontalCtl,
          thumbVisibility: true,
          notificationPredicate: (notification) => notification.depth == 1,
          child: SingleChildScrollView(
            controller: _tableHorizontalCtl,
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(AppTheme.surfaceLight.withValues(alpha: 0.3)),
              dataRowColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.hovered)) return AppTheme.surfaceLight.withValues(alpha: 0.15);
                return null;
              }),
              columnSpacing: 20,
              columns: [
                const DataColumn(label: Text('No')),
                DataColumn(label: _columnHeader('Nama Prodi', 'nama_prodi')),
                DataColumn(label: _columnHeader('Jenjang', 'jenjang')),
                DataColumn(label: _columnHeader('Perguruan Tinggi', 'perguruan_tinggi')),
                DataColumn(label: _columnHeader('Jml Dosen', 'jumlah_dosen'), numeric: true),
                DataColumn(label: _columnHeader('Keterangan', 'keterangan')),
                DataColumn(label: _columnHeader('Akreditasi', 'akreditasi')),
                DataColumn(label: _columnHeader('PTN/PTS', 'ptn_pts')),
                DataColumn(label: _columnHeader('PTKIN/NON', 'ptkin_non_ptkin')),
                DataColumn(label: _columnHeader('DIKTI/DIKTIS', 'dikti_diktis')),
                DataColumn(label: _columnHeader('Provinsi', 'provinsi')),
                DataColumn(label: _columnHeader('Semester Terakhir', 'semester_terakhir')),
              ],
              rows: tableRows.asMap().entries.map((e) {
                final i = e.key;
                final d = e.value;
                final no = (_page - 1) * 50 + i + 1;
                return DataRow(cells: [
                  DataCell(Text('$no')),
                  DataCell(SizedBox(width: 200, child: Text(d['nama_prodi'] ?? '', overflow: TextOverflow.ellipsis))),
                  DataCell(Text(d['jenjang'] ?? '-')),
                  DataCell(SizedBox(width: 200, child: Text(d['perguruan_tinggi'] ?? '', overflow: TextOverflow.ellipsis))),
                  DataCell(Text('${d['jumlah_dosen'] ?? 0}')),
                  DataCell(_keteranganBadge(d['keterangan'] ?? '')),
                  DataCell(_akreditasiBadge(d['akreditasi'] ?? '')),
                  DataCell(Text(d['ptn_pts'] ?? '-')),
                  DataCell(Text(d['ptkin_non_ptkin'] ?? '-')),
                  DataCell(Text(d['dikti_diktis'] ?? '-')),
                  DataCell(SizedBox(width: 140, child: Text(d['provinsi'] ?? '-', overflow: TextOverflow.ellipsis))),
                  DataCell(Text(d['semester_terakhir'] ?? '-')),
                ]);
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _keteranganBadge(String value) {
    final isAktif = value.toLowerCase() == 'aktif';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (isAktif ? AppTheme.success : AppTheme.warning).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(value.isEmpty ? '-' : value,
          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500,
              color: isAktif ? AppTheme.success : AppTheme.warning)),
    );
  }

  Widget _akreditasiBadge(String value) {
    Color color;
    switch (value.toUpperCase()) {
      case 'A': case 'UNGGUL': color = AppTheme.success; break;
      case 'B': case 'BAIK SEKALI': color = AppTheme.info; break;
      case 'C': case 'BAIK': color = AppTheme.warning; break;
      default: color = AppTheme.textMuted;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(value.isEmpty ? '-' : value,
          style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w500, color: color)),
    );
  }

  Widget _buildFilters(bool isWide) {
    if (_filterOpts == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(spacing: 10, runSpacing: 10, children: [
        _filterDropdown('Program Studi', _selRumpun, _getOpts('rumpun'), (v) { setState(() => _selRumpun = v); _search(); }),
        _filterDropdown('Jenjang', _selJenjang, _getOpts('jenjang'), (v) { setState(() => _selJenjang = v); _search(); }),
        _filterDropdown('Akreditasi', _selAkreditasi, _getOpts('akreditasi'), (v) { setState(() => _selAkreditasi = v); _search(); }),
        _filterDropdown('PTN/PTS', _selPtnPts, _getOpts('ptn_pts'), (v) { setState(() => _selPtnPts = v); _search(); }),
        _filterDropdown('PTKIN/NON', _selPtkin, _getOpts('ptkin_non_ptkin'), (v) { setState(() => _selPtkin = v); _search(); }),
        _filterDropdown('DIKTI/DIKTIS', _selDikti, _getOpts('dikti_diktis'), (v) { setState(() => _selDikti = v); _search(); }),
        _filterDropdown('Provinsi', _selProvinsi, _getOpts('provinsi'), (v) { setState(() => _selProvinsi = v); _search(); }),
        _filterDropdown('Keterangan', _selKeterangan, _getOpts('keterangan'), (v) { setState(() => _selKeterangan = v); _search(); }),
      ]),
    );
  }

  List<Map<String, dynamic>> _getOpts(String key) => List<Map<String, dynamic>>.from(_filterOpts?[key] ?? []);

  Widget _filterDropdown(String label, String? value, List<Map<String, dynamic>> options, Function(String?) onChanged) {
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<String>(
        value: value,
        decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
        isExpanded: true,
        items: [
          DropdownMenuItem<String>(value: null, child: Text('Semua', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMuted))),
          ...options.map((o) => DropdownMenuItem(
            value: o['value'] as String,
            child: Text(o['value'] as String, style: GoogleFonts.inter(fontSize: 12), overflow: TextOverflow.ellipsis),
          )),
        ],
        onChanged: onChanged,
        style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textPrimary),
        dropdownColor: AppTheme.surface,
      ),
    );
  }

  Widget _buildPagination(double pad) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.surfaceLight.withValues(alpha: 0.3))),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: _page > 1 ? () { _page--; _loadData(); } : null),
        const SizedBox(width: 8),
        Text('Halaman $_page dari $_totalPages', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textSecondary)),
        const SizedBox(width: 8),
        IconButton(icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: _page < _totalPages ? () { _page++; _loadData(); } : null),
      ]),
    );
  }
}
