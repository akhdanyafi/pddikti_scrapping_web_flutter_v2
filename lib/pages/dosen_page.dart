// Dosen Page — Data table with search, filters, pagination, export, and summary
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class DosenPage extends StatefulWidget {
  const DosenPage({super.key});
  @override
  State<DosenPage> createState() => _DosenPageState();
}

class _DosenPageState extends State<DosenPage> with AutomaticKeepAliveClientMixin {
  List<dynamic> _dosen = [];
  int _page = 1;
  int _totalPages = 0;
  int _total = 0;
  bool _loading = true;
  bool _loadingStats = true;
  bool _purging = false;
  String? _error;
  final Map<String, Set<String>> _columnFilters = {};

  final _searchCtl = TextEditingController();
  final _tableVerticalCtl = ScrollController();
  final _tableHorizontalCtl = ScrollController();
  String? _selRumpun;
  String? _selJabatan;
  String? _selGender;
  String? _selPendidikan;
  String? _selStatus;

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
      final r = await ApiService.getFilterOptions();
      if (mounted) setState(() => _filterOpts = r);
    } catch (_) {}
  }

  Future<void> _loadSummary() async {
    if (mounted) setState(() => _loadingStats = true);
    try {
      final stats = await ApiService.getStats();
      if (mounted) {
        setState(() {
          _stats = stats;
          _loadingStats = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final r = await ApiService.getDosen(
        page: _page,
        search: _searchCtl.text.isNotEmpty ? _searchCtl.text : null,
        rumpun: _selRumpun != null ? [_selRumpun!] : null,
        jabatan: _selJabatan,
        jenisKelamin: _selGender,
        pendidikan: _selPendidikan,
        status: _selStatus,
      );
      if (mounted) {
        setState(() {
          _dosen = r['data'] ?? [];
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
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Gagal memuat data: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _reloadAll() async {
    await _loadData();
    await _loadFilters();
    await _loadSummary();
  }

  void _search() {
    _page = 1;
    _loadData();
  }

  void _resetFilters() {
    setState(() {
      _selRumpun = null;
      _selJabatan = null;
      _selGender = null;
      _selPendidikan = null;
      _selStatus = null;
      _columnFilters.clear();
      _searchCtl.clear();
    });
    _search();
  }

  bool get _hasColumnFilters => _columnFilters.isNotEmpty;

  List<dynamic> get _visibleDosen {
    if (!_hasColumnFilters) return _dosen;
    return _dosen.where((row) {
      for (final entry in _columnFilters.entries) {
        final value = (row[entry.key] ?? '').toString();
        if (!entry.value.contains(value)) return false;
      }
      return true;
    }).toList();
  }

  Widget _columnHeader(String label, String field) {
    final active = _columnFilters[field]?.isNotEmpty ?? false;
    return InkWell(
      onTap: () => _showColumnFilter(field, label),
      borderRadius: BorderRadius.circular(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 4),
          Icon(
            active ? Icons.filter_alt_rounded : Icons.filter_alt_outlined,
            size: 14,
            color: active ? AppTheme.primary : AppTheme.textMuted,
          ),
        ],
      ),
    );
  }

  void _showColumnFilter(String field, String label) {
    final uniqueValues = _dosen
        .map((d) => (d[field] ?? '').toString())
        .toSet()
        .toList()
      ..sort();

    if (uniqueValues.isEmpty) return;

    Set<String> selected = Set<String>.from(_columnFilters[field] ?? {});

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('Filter: $label'),
        content: StatefulBuilder(
          builder: (ctx2, setLocal) {
            return SizedBox(
              width: 320,
              height: 380,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setLocal(() => selected = Set<String>.from(uniqueValues)),
                          child: const Text('Pilih Semua'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setLocal(() => selected = <String>{}),
                          child: const Text('Kosongkan'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: uniqueValues.length,
                      itemBuilder: (_, i) {
                        final val = uniqueValues[i];
                        return CheckboxListTile(
                          dense: true,
                          value: selected.contains(val),
                          onChanged: (checked) {
                            setLocal(() {
                              if (checked == true) {
                                selected.add(val);
                              } else {
                                selected.remove(val);
                              }
                            });
                          },
                          title: Text(
                            val.isEmpty ? '(kosong)' : val,
                            style: GoogleFonts.inter(fontSize: 13),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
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
    final url = ApiService.getExportUrl(
      search: _searchCtl.text.isNotEmpty ? _searchCtl.text : null,
      rumpun: _selRumpun != null ? [_selRumpun!] : null,
      jabatan: _selJabatan,
      jenisKelamin: _selGender,
      pendidikan: _selPendidikan,
      status: _selStatus,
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

  Future<void> _purgeScrapedData() async {
    Navigator.of(context).pop();
    setState(() => _purging = true);

    try {
      final result = await ApiService.purgeScrapedData();
      if (!mounted) return;

      setState(() {
        _page = 1;
        _selRumpun = null;
        _selJabatan = null;
        _selGender = null;
        _selPendidikan = null;
        _selStatus = null;
        _searchCtl.clear();
      });

      await _reloadAll();

      final deleted = result['deleted'] as Map<String, dynamic>? ?? {};
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Hasil scraping dihapus: ${deleted['dosen'] ?? 0} dosen, ${deleted['program_studi'] ?? 0} prodi, ${deleted['perguruan_tinggi'] ?? 0} PT.',
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: AppTheme.error),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal menghapus hasil scraping'),
          backgroundColor: AppTheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _purging = false);
    }
  }

  void _confirmPurge() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Hasil Scraping'),
        content: const Text(
          'Semua data dosen, program studi, dan perguruan tinggi hasil scraping akan dihapus dari database. Riwayat job scraping tetap disimpan. Lanjutkan?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton.icon(
            onPressed: _purging ? null : _purgeScrapedData,
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            icon: _purging
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.delete_sweep_rounded, size: 18),
            label: const Text('Hapus'),
          ),
        ],
      ),
    );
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
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildHeaderText(isWide)),
                      const SizedBox(width: 16),
                      _buildHeaderActions(isWide),
                    ],
                  )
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
                        hintText: 'Cari nama atau NIDN...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchCtl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _searchCtl.clear();
                                  _search();
                                },
                              )
                            : null,
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    icon: Icon(
                      _filtersOpen ? Icons.filter_list_off : Icons.filter_list_rounded,
                      color: _hasFilters ? AppTheme.primary : AppTheme.textSecondary,
                    ),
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

  Widget _buildTablePanel(double pad, double tableHeight) {
    final visibleRows = _visibleDosen;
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
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: GoogleFonts.inter(color: AppTheme.error)),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _reloadAll, child: const Text('Coba Lagi')),
                  ]),
                )
              : _dosen.isEmpty
                  ? Center(
                      child: Text(
                        'Tidak ada data dosen',
                        style: GoogleFonts.inter(color: AppTheme.textMuted),
                      ),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: visibleRows.isEmpty
                              ? Center(
                                  child: Text(
                                    'Tidak ada data sesuai filter kolom',
                                    style: GoogleFonts.inter(color: AppTheme.textMuted),
                                  ),
                                )
                              : _buildTable(0, visibleRows),
                        ),
                      ],
                    ),
    );
  }

  bool get _hasFilters {
    return _selRumpun != null ||
        _selJabatan != null ||
        _selGender != null ||
        _selPendidikan != null ||
        _selStatus != null ||
        _hasColumnFilters;
  }

  Widget _buildHeaderText(bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Data Dosen',
          style: GoogleFonts.inter(
            fontSize: isWide ? 28 : 22,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$_total data dosen tersimpan dari hasil scraping',
          style: GoogleFonts.inter(fontSize: 14, color: AppTheme.textSecondary),
        ),
      ],
    );
  }

  Widget _buildHeaderActions(bool isWide) {
    final hasStoredData = (_stats?['total_dosen'] ?? 0) > 0;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        OutlinedButton.icon(
          onPressed: _export,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(isWide ? 'Export Excel' : 'Export'),
        ),
        OutlinedButton.icon(
          onPressed: _purging || _loadingStats || !hasStoredData ? null : _confirmPurge,
          icon: _purging
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.delete_sweep_rounded, size: 18),
          label: Text(isWide ? 'Hapus Hasil Scraping' : 'Hapus Hasil'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.error,
            side: BorderSide(color: AppTheme.error.withValues(alpha: 0.8)),
          ),
        ),
      ],
    );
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
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.analytics_rounded, color: AppTheme.primary, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    'Ringkasan Hasil Scraping',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 18, color: AppTheme.textSecondary),
                    onPressed: _loadSummary,
                  ),
                ]),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _summaryStatTile('Total Dosen', '${_stats?['total_dosen'] ?? 0}', Icons.people_rounded, AppTheme.primary),
                    _summaryStatTile('Program Studi', '${_stats?['total_rumpun'] ?? 0}', Icons.school_rounded, AppTheme.info),
                    _summaryStatTile('Perguruan Tinggi', '${_stats?['total_pt'] ?? 0}', Icons.account_balance_rounded, AppTheme.warning),
                    _summaryStatTile('Scrape Terakhir', _formatLastScrape(_stats?['last_scrape']), Icons.schedule_rounded, AppTheme.accent),
                  ],
                ),
                const SizedBox(height: 18),
                if ((_stats?['total_dosen'] ?? 0) == 0)
                  Text(
                    'Belum ada data hasil scraping yang tersimpan di database.',
                    style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMuted),
                  )
                else if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _distributionCard(
                          'Program Studi Terbanyak',
                          _topEntries(_stats?['by_rumpun']),
                          AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _distributionCard(
                          'Status Aktivitas',
                          _topEntries(_stats?['by_status']),
                          AppTheme.info,
                        ),
                      ),
                    ],
                  )
                else ...[
                  _distributionCard('Program Studi Terbanyak', _topEntries(_stats?['by_rumpun']), AppTheme.primary),
                  const SizedBox(height: 16),
                  _distributionCard('Status Aktivitas', _topEntries(_stats?['by_status']), AppTheme.info),
                ],
              ],
            ),
    );
  }

  Widget _summaryStatTile(String label, String value, IconData icon, Color color) {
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
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: GoogleFonts.inter(fontSize: 11, color: AppTheme.textMuted)),
              const SizedBox(height: 3),
              Text(
                value,
                style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _distributionCard(String title, List<MapEntry<String, int>> entries, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Text('Belum ada data.', style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textMuted))
          else
            ...entries.map((entry) => _distributionRow(entry.key, entry.value, entries.first.value, color)),
        ],
      ),
    );
  }

  Widget _distributionRow(String label, int value, int max, Color color) {
    final ratio = max > 0 ? value / max : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        SizedBox(
          width: 150,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(fontSize: 12, color: AppTheme.textSecondary),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(children: [
              Container(height: 12, color: AppTheme.surfaceLighter.withValues(alpha: 0.55)),
              FractionallySizedBox(
                widthFactor: ratio.clamp(0.0, 1.0),
                child: Container(
                  height: 12,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [color.withValues(alpha: 0.55), color]),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$value',
          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
        ),
      ]),
    );
  }

  List<MapEntry<String, int>> _topEntries(dynamic source, {int take = 5}) {
    final map = Map<String, dynamic>.from(source ?? {});
    final entries = map.entries
        .map((entry) => MapEntry(entry.key, (entry.value as num).toInt()))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(take).toList();
  }

  String _formatLastScrape(dynamic iso) {
    if (iso == null || iso.toString().isEmpty) return 'Belum ada';
    try {
      final date = DateTime.parse(iso.toString()).toLocal();
      final h = date.hour.toString().padLeft(2, '0');
      final m = date.minute.toString().padLeft(2, '0');
      return '${date.day}/${date.month}/${date.year} $h:$m';
    } catch (_) {
      return iso.toString();
    }
  }

  Widget _buildFilters(bool isWide) {
    if (_filterOpts == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(spacing: 10, runSpacing: 10, children: [
        _filterDropdown('Program Studi', _selRumpun, _getOpts('rumpun'), (v) {
          setState(() => _selRumpun = v);
          _search();
        }),
        _filterDropdown('Jabatan', _selJabatan, _getOpts('jabatan'), (v) {
          setState(() => _selJabatan = v);
          _search();
        }),
        _filterDropdown('Gender', _selGender, _getOpts('jenis_kelamin'), (v) {
          setState(() => _selGender = v);
          _search();
        }),
        _filterDropdown('Pendidikan', _selPendidikan, _getOpts('pendidikan'), (v) {
          setState(() => _selPendidikan = v);
          _search();
        }),
        _filterDropdown('Status', _selStatus, const [
          {'value': 'Aktif'},
          {'value': 'Non-Aktif'},
        ], (v) {
          setState(() => _selStatus = v);
          _search();
        }),
      ]),
    );
  }

  List<Map<String, dynamic>> _getOpts(String key) {
    return List<Map<String, dynamic>>.from(_filterOpts?[key] ?? []);
  }

  Widget _filterDropdown(String label, String? value, List<Map<String, dynamic>> options, Function(String?) onChanged) {
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<String>(
        value: value,
        decoration: InputDecoration(
          labelText: label,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        isExpanded: true,
        items: [
          DropdownMenuItem<String>(
            value: null,
            child: Text('Semua', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textMuted)),
          ),
          ...options.map((o) => DropdownMenuItem(
                value: o['value'] as String,
                child: Text(
                  o['value'] as String,
                  style: GoogleFonts.inter(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              )),
        ],
        onChanged: onChanged,
        style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textPrimary),
        dropdownColor: AppTheme.surface,
      ),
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
                DataColumn(label: Text('No')),
                DataColumn(label: _columnHeader('Nama', 'nama')),
                DataColumn(label: _columnHeader('NIDN', 'nidn')),
                DataColumn(label: _columnHeader('Perguruan Tinggi', 'perguruan_tinggi')),
                DataColumn(label: _columnHeader('Program Studi', 'program_studi')),
                DataColumn(label: _columnHeader('Program Studi', 'rumpun_prodi')),
                DataColumn(label: _columnHeader('Jabatan', 'jabatan_fungsional')),
                DataColumn(label: _columnHeader('Pendidikan', 'pendidikan_terakhir')),
                DataColumn(label: _columnHeader('Gender', 'jenis_kelamin')),
                DataColumn(label: _columnHeader('Status', 'status_aktivitas')),
              ],
              rows: tableRows.asMap().entries.map((e) {
                final i = e.key;
                final d = e.value;
                final no = (_page - 1) * 50 + i + 1;
                return DataRow(cells: [
                  DataCell(Text('$no')),
                  DataCell(SizedBox(width: 200, child: Text(d['nama'] ?? '', overflow: TextOverflow.ellipsis))),
                  DataCell(Text(d['nidn'] ?? '-')),
                  DataCell(SizedBox(width: 200, child: Text(d['perguruan_tinggi'] ?? '', overflow: TextOverflow.ellipsis))),
                  DataCell(SizedBox(width: 190, child: Text(d['program_studi'] ?? '', overflow: TextOverflow.ellipsis))),
                  DataCell(SizedBox(width: 160, child: Text(d['rumpun_prodi'] ?? '', overflow: TextOverflow.ellipsis))),
                  DataCell(Text(d['jabatan_fungsional'] ?? '-')),
                  DataCell(Text(d['pendidikan_terakhir'] ?? '-')),
                  DataCell(Text(d['jenis_kelamin'] ?? '-')),
                  DataCell(_statusBadge(d['status_aktivitas'] ?? '')),
                ]);
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(String status) {
    final isActive = status.toLowerCase().contains('aktif') && !status.toLowerCase().contains('non');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (isActive ? AppTheme.success : AppTheme.error).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status.isEmpty ? '-' : status,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: isActive ? AppTheme.success : AppTheme.error,
        ),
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
        IconButton(
          icon: const Icon(Icons.chevron_left, size: 20),
          onPressed: _page > 1 ? () { _page--; _loadData(); } : null,
        ),
        const SizedBox(width: 8),
        Text('Halaman $_page dari $_totalPages', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.textSecondary)),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.chevron_right, size: 20),
          onPressed: _page < _totalPages ? () { _page++; _loadData(); } : null,
        ),
      ]),
    );
  }
}
