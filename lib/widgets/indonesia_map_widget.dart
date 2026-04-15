/// Interactive Indonesia Province Map — renders GeoJSON choropleth
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

class IndonesiaMapWidget extends StatefulWidget {
  final Map<String, int> provinceData; // e.g. {"Prov. Jawa Timur": 45, ...}
  const IndonesiaMapWidget({super.key, required this.provinceData});

  @override
  State<IndonesiaMapWidget> createState() => _IndonesiaMapWidgetState();
}

class _IndonesiaMapWidgetState extends State<IndonesiaMapWidget> {
  List<_ProvinceShape>? _provinces;
  String? _hoveredProvince;
  int? _hoveredValue;
  Offset? _hoverPos;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadGeoJson();
  }

  Future<void> _loadGeoJson() async {
    final raw = await rootBundle.loadString('assets/maps/indonesia-prov.geojson');
    final geo = jsonDecode(raw) as Map<String, dynamic>;
    final features = geo['features'] as List;

    final provinces = <_ProvinceShape>[];
    for (final f in features) {
      final props = f['properties'] as Map<String, dynamic>;
      final name = props['Propinsi'] as String;
      final geom = f['geometry'] as Map<String, dynamic>;
      final type = geom['type'] as String;
      final coords = geom['coordinates'];

      final polygons = <List<List<double>>>[];
      if (type == 'Polygon') {
        for (final ring in coords) {
          polygons.add((ring as List).map((p) => [
            (p[0] as num).toDouble(),
            (p[1] as num).toDouble(),
          ]).toList());
        }
      } else if (type == 'MultiPolygon') {
        for (final poly in coords) {
          for (final ring in poly) {
            polygons.add((ring as List).map((p) => [
              (p[0] as num).toDouble(),
              (p[1] as num).toDouble(),
            ]).toList());
          }
        }
      }

      final value = _matchProvinceValue(name, widget.provinceData);
      provinces.add(_ProvinceShape(
        name: name,
        rings: polygons,
        value: value,
      ));
    }

    if (mounted) setState(() { _provinces = provinces; _loading = false; });
  }

  int _matchProvinceValue(String geoName, Map<String, int> data) {
    // GeoJSON: "JAWA TIMUR", API: "Prov. Jawa Timur"
    final geoUpper = geoName.toUpperCase().trim();
    for (final entry in data.entries) {
      final apiNorm = entry.key
          .replaceFirst(RegExp(r'^Prov\.\s*'), '')
          .toUpperCase()
          .trim();
      if (_normProv(apiNorm) == _normProv(geoUpper)) return entry.value;
    }
    return 0;
  }

  String _normProv(String s) {
    return s
        .replaceAll('D.I. ', 'DAERAH ISTIMEWA ')
        .replaceAll('DI. ', '')
        .replaceAll('D.K.I. ', 'DKI ')
        .replaceAll('NUSATENGGARA', 'NUSA TENGGARA')
        .replaceAll('YOGYAKARTA', 'YOGYAKARTA')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _provinces == null) {
      return Container(
        height: 350,
        decoration: BoxDecoration(
          color: AppTheme.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
        ),
        child: const Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

    final maxVal = widget.provinceData.values.fold<int>(0, (a, b) => math.max(a, b));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.surfaceLight.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.map_rounded, color: AppTheme.primary, size: 20),
          const SizedBox(width: 8),
          Text('Persebaran Prodi Per Provinsi',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
        ]),
        const SizedBox(height: 16),
        // Map
        LayoutBuilder(builder: (ctx, box) {
          final mapW = box.maxWidth;
          final mapH = mapW * 0.45; // Aspect ratio Indonesia ~2.2:1
          return MouseRegion(
            onExit: (_) => setState(() { _hoveredProvince = null; _hoveredValue = null; _hoverPos = null; }),
            child: Stack(children: [
              GestureDetector(
                onTapDown: (details) => _handleHit(details.localPosition, mapW, mapH),
                child: MouseRegion(
                  onHover: (event) => _handleHit(event.localPosition, mapW, mapH),
                  child: CustomPaint(
                    size: Size(mapW, mapH),
                    painter: _IndonesiaMapPainter(
                      provinces: _provinces!,
                      maxValue: maxVal,
                      hoveredProvince: _hoveredProvince,
                    ),
                  ),
                ),
              ),
              // Tooltip
              if (_hoveredProvince != null && _hoverPos != null)
                Positioned(
                  left: (_hoverPos!.dx + 120 > mapW) ? _hoverPos!.dx - 120 : _hoverPos!.dx + 12,
                  top: (_hoverPos!.dy - 50).clamp(0, mapH - 50),
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xEE1E1E2E),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 8)],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_formatProvName(_hoveredProvince!),
                              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                          Text('${_hoveredValue ?? 0} prodi',
                              style: GoogleFonts.inter(fontSize: 11, color: AppTheme.primary)),
                        ],
                      ),
                    ),
                  ),
                ),
            ]),
          );
        }),
        const SizedBox(height: 16),
        // Legend
        _buildLegend(maxVal),
      ]),
    );
  }

  void _handleHit(Offset pos, double mapW, double mapH) {
    if (_provinces == null) return;
    const minLon = 95.0, maxLon = 141.2, minLat = -11.0, maxLat = 6.0;
    final lonRange = maxLon - minLon;
    final latRange = maxLat - minLat;

    // Reverse project: screen → lon/lat
    final lon = minLon + (pos.dx / mapW) * lonRange;
    final lat = maxLat - (pos.dy / mapH) * latRange;

    String? hit;
    int? hitVal;
    for (final prov in _provinces!) {
      for (final ring in prov.rings) {
        if (_pointInPolygon(lon, lat, ring)) {
          hit = prov.name;
          hitVal = prov.value;
          break;
        }
      }
      if (hit != null) break;
    }

    if (hit != _hoveredProvince) {
      setState(() {
        _hoveredProvince = hit;
        _hoveredValue = hitVal;
        _hoverPos = pos;
      });
    } else if (hit != null) {
      _hoverPos = pos;
    }
  }

  bool _pointInPolygon(double x, double y, List<List<double>> polygon) {
    var inside = false;
    var j = polygon.length - 1;
    for (var i = 0; i < polygon.length; i++) {
      final xi = polygon[i][0], yi = polygon[i][1];
      final xj = polygon[j][0], yj = polygon[j][1];
      if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  String _formatProvName(String name) {
    // "JAWA TIMUR" → "Jawa Timur"
    return name.split(' ').map((w) {
      if (w.isEmpty) return w;
      if (w == 'DKI' || w == 'DI.' || w == 'D.I.') return w;
      return w[0] + w.substring(1).toLowerCase();
    }).join(' ');
  }

  Widget _buildLegend(int maxVal) {
    const steps = 5;
    final stepVal = maxVal > 0 ? (maxVal / steps).ceil() : 1;
    return Row(children: [
      Text('0', style: GoogleFonts.inter(fontSize: 10, color: AppTheme.textMuted)),
      const SizedBox(width: 4),
      Expanded(
        child: Container(
          height: 12,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: const LinearGradient(colors: [
              Color(0xFF1A2332), // 0 = dark/empty
              Color(0xFF0D3B3B),
              Color(0xFF00796B),
              Color(0xFF00BFA6),
              Color(0xFF69F0AE),
            ]),
          ),
        ),
      ),
      const SizedBox(width: 4),
      Text('${stepVal * steps}', style: GoogleFonts.inter(fontSize: 10, color: AppTheme.textMuted)),
      const SizedBox(width: 8),
      Text('prodi', style: GoogleFonts.inter(fontSize: 10, color: AppTheme.textMuted)),
    ]);
  }
}

// ── Data model ──
class _ProvinceShape {
  final String name;
  final List<List<List<double>>> rings; // list of polygon rings
  final int value;
  const _ProvinceShape({required this.name, required this.rings, required this.value});
}

// ── Map Painter ──
class _IndonesiaMapPainter extends CustomPainter {
  final List<_ProvinceShape> provinces;
  final int maxValue;
  final String? hoveredProvince;

  _IndonesiaMapPainter({
    required this.provinces,
    required this.maxValue,
    this.hoveredProvince,
  });

  // Indonesia bounding box
  static const _minLon = 95.0;
  static const _maxLon = 141.2;
  static const _minLat = -11.0;
  static const _maxLat = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final lonRange = _maxLon - _minLon;
    final latRange = _maxLat - _minLat;

    Offset project(double lon, double lat) {
      final x = (lon - _minLon) / lonRange * size.width;
      final y = (_maxLat - lat) / latRange * size.height;
      return Offset(x, y);
    }

    // Draw ocean background
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width, size.height), const Radius.circular(8)),
      Paint()..color = const Color(0xFF0D1520),
    );

    for (final prov in provinces) {
      final isHovered = prov.name == hoveredProvince;
      final color = _getColor(prov.value, maxValue, isHovered);
      final borderColor = isHovered
          ? Colors.white
          : const Color(0xFF2A3A4A);

      final fillPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      final strokePaint = Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHovered ? 1.8 : 0.5;

      for (final ring in prov.rings) {
        if (ring.length < 3) continue;
        final path = Path();
        final first = project(ring[0][0], ring[0][1]);
        path.moveTo(first.dx, first.dy);
        for (var i = 1; i < ring.length; i++) {
          final pt = project(ring[i][0], ring[i][1]);
          path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        canvas.drawPath(path, fillPaint);
        canvas.drawPath(path, strokePaint);
      }
    }
  }

  Color _getColor(int value, int maxVal, bool hovered) {
    if (value == 0) {
      return hovered ? const Color(0xFF2A3A4A) : const Color(0xFF1A2332);
    }
    final t = maxVal > 0 ? (value / maxVal).clamp(0.0, 1.0) : 0.0;
    // Gradient: dark teal → bright green
    final color = Color.lerp(
      const Color(0xFF0D3B3B),
      const Color(0xFF69F0AE),
      t,
    )!;
    return hovered ? Color.lerp(color, Colors.white, 0.2)! : color;
  }

  @override
  bool shouldRepaint(covariant _IndonesiaMapPainter old) =>
      old.hoveredProvince != hoveredProvince || old.maxValue != maxValue;
}
