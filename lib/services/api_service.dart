/// API Service — HTTP client for FastAPI backend
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String baseUrl = 'https://api-pddiktiv2-scrapping.widiyanto.web.id';

  static String? _token;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
  }

  static String? get token => _token;
  static bool get isLoggedIn => _token != null;

  static Future<void> setToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
  }

  static Future<void> clearToken() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('user_data');
  }

  static Future<void> saveUserData(Map<String, dynamic> userData) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_data', jsonEncode(userData));
  }

  static Future<Map<String, dynamic>?> getUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString('user_data');
    if (data != null) return jsonDecode(data);
    return null;
  }

  static Map<String, String> get _headers {
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_token != null) headers['Authorization'] = 'Bearer $_token';
    return headers;
  }

  // ── Auth ──
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );
    return _handleResponse(response);
  }

  static Future<void> logout() async {
    try {
      await http.post(Uri.parse('$baseUrl/api/auth/logout'), headers: _headers);
    } catch (_) {}
    await clearToken();
  }

  static Future<Map<String, dynamic>> getMe() async {
    final response = await http.get(Uri.parse('$baseUrl/api/auth/me'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<void> heartbeat() async {
    try {
      await http.post(Uri.parse('$baseUrl/api/auth/heartbeat'), headers: _headers);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> checkLock() async {
    final response = await http.get(Uri.parse('$baseUrl/api/auth/check-lock'));
    return _handleResponse(response);
  }

  // ── Stats ──
  static Future<Map<String, dynamic>> getStats() async {
    final response = await http.get(Uri.parse('$baseUrl/api/stats'), headers: _headers);
    return _handleResponse(response);
  }

  // ── Prodi / Rumpun ──
  static Future<Map<String, dynamic>> getRumpunOptions() async {
    final response = await http.get(Uri.parse('$baseUrl/api/prodi/rumpun'));
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getProdiTargets({String? query}) async {
    var url = '$baseUrl/api/prodi/targets';
    if (query != null && query.isNotEmpty) url += '?q=$query';
    final response = await http.get(Uri.parse(url));
    return _handleResponse(response);
  }

  // ── Dosen ──
  static Future<Map<String, dynamic>> getDosen({
    int page = 1,
    int perPage = 50,
    String? search,
    List<String>? rumpun,
    String? jabatan,
    String? jenisKelamin,
    String? pendidikan,
    String? status,
    String? pt,
    String sortBy = 'nama',
    String sortOrder = 'asc',
  }) async {
    final params = <String, dynamic>{
      'page': page.toString(),
      'per_page': perPage.toString(),
      'sort_by': sortBy,
      'sort_order': sortOrder,
    };
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (jabatan != null) params['jabatan'] = jabatan;
    if (jenisKelamin != null) params['jenis_kelamin'] = jenisKelamin;
    if (pendidikan != null) params['pendidikan'] = pendidikan;
    if (status != null) params['status'] = status;
    if (pt != null) params['pt'] = pt;

    var uri = Uri.parse('$baseUrl/api/dosen').replace(queryParameters: params);
    if (rumpun != null && rumpun.isNotEmpty) {
      final rumpunParams = rumpun.map((r) => 'rumpun=$r').join('&');
      uri = Uri.parse('${uri.toString()}&$rumpunParams');
    }
    final response = await http.get(uri, headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getFilterOptions() async {
    final response = await http.get(Uri.parse('$baseUrl/api/dosen/filters'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> purgeScrapedData() async {
    final response = await http.delete(Uri.parse('$baseUrl/api/dosen/purge'), headers: _headers);
    return _handleResponse(response);
  }

  static String getExportUrl({
    String? search,
    List<String>? rumpun,
    String? jabatan,
    String? jenisKelamin,
    String? pendidikan,
    String? status,
    String? pt,
  }) {
    final params = <String, String>{};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (jabatan != null) params['jabatan'] = jabatan;
    if (jenisKelamin != null) params['jenis_kelamin'] = jenisKelamin;
    if (pendidikan != null) params['pendidikan'] = pendidikan;
    if (status != null) params['status'] = status;
    if (pt != null) params['pt'] = pt;

    var url = '$baseUrl/api/dosen/export';
    if (params.isNotEmpty) {
      url += '?${params.entries.map((e) => '${e.key}=${e.value}').join('&')}';
    }
    if (rumpun != null && rumpun.isNotEmpty) {
      final sep = params.isEmpty ? '?' : '&';
      url += '$sep${rumpun.map((r) => 'rumpun=$r').join('&')}';
    }
    return url;
  }

  // ── Prodi Detail ──
  static Future<Map<String, dynamic>> getProdiDetail({
    int page = 1,
    int perPage = 50,
    String? search,
    List<String>? rumpun,
    String? jenjang,
    String? akreditasi,
    String? ptnPts,
    String? ptkin,
    String? dikti,
    String? provinsi,
    String? keterangan,
    String? pt,
    String sortBy = 'nama_prodi',
    String sortOrder = 'asc',
  }) async {
    final params = <String, dynamic>{
      'page': page.toString(),
      'per_page': perPage.toString(),
      'sort_by': sortBy,
      'sort_order': sortOrder,
    };
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (jenjang != null) params['jenjang'] = jenjang;
    if (akreditasi != null) params['akreditasi'] = akreditasi;
    if (ptnPts != null) params['ptn_pts'] = ptnPts;
    if (ptkin != null) params['ptkin_non_ptkin'] = ptkin;
    if (dikti != null) params['dikti_diktis'] = dikti;
    if (provinsi != null) params['provinsi'] = provinsi;
    if (keterangan != null) params['keterangan'] = keterangan;
    if (pt != null) params['pt'] = pt;

    var uri = Uri.parse('$baseUrl/api/prodi-detail').replace(queryParameters: params);
    if (rumpun != null && rumpun.isNotEmpty) {
      final rumpunParams = rumpun.map((r) => 'rumpun=$r').join('&');
      uri = Uri.parse('${uri.toString()}&$rumpunParams');
    }
    final response = await http.get(uri, headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getProdiDetailFilters() async {
    final response = await http.get(Uri.parse('$baseUrl/api/prodi-detail/filters'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getProdiDetailStats() async {
    final response = await http.get(Uri.parse('$baseUrl/api/prodi-detail/stats'), headers: _headers);
    return _handleResponse(response);
  }

  static String getProdiDetailExportUrl({
    String? search,
    List<String>? rumpun,
    String? jenjang,
    String? akreditasi,
    String? ptnPts,
    String? ptkin,
    String? dikti,
    String? provinsi,
    String? pt,
  }) {
    final params = <String, String>{};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (jenjang != null) params['jenjang'] = jenjang;
    if (akreditasi != null) params['akreditasi'] = akreditasi;
    if (ptnPts != null) params['ptn_pts'] = ptnPts;
    if (ptkin != null) params['ptkin_non_ptkin'] = ptkin;
    if (dikti != null) params['dikti_diktis'] = dikti;
    if (provinsi != null) params['provinsi'] = provinsi;
    if (pt != null) params['pt'] = pt;

    var url = '$baseUrl/api/prodi-detail/export';
    if (params.isNotEmpty) {
      url += '?${params.entries.map((e) => '${e.key}=${e.value}').join('&')}';
    }
    if (rumpun != null && rumpun.isNotEmpty) {
      final sep = params.isEmpty ? '?' : '&';
      url += '$sep${rumpun.map((r) => 'rumpun=$r').join('&')}';
    }
    return url;
  }

  static Future<Map<String, dynamic>> purgeProdiDetail() async {
    final response = await http.delete(Uri.parse('$baseUrl/api/prodi-detail/purge'), headers: _headers);
    return _handleResponse(response);
  }

  // ── Scraping ──
  static Future<Map<String, dynamic>> startScraping(
    List<String> prodiFilter, {
    List<String>? semesters,
    String? ptFilter,
  }) async {
    final body = <String, dynamic>{'prodi_filter': prodiFilter};
    if (semesters != null) body['semesters'] = semesters;
    if (ptFilter != null && ptFilter.trim().isNotEmpty) {
      body['pt_filter'] = ptFilter.trim();
    }
    final response = await http.post(
      Uri.parse('$baseUrl/api/scrape/start'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getScrapeJobs({int page = 1}) async {
    final response = await http.get(Uri.parse('$baseUrl/api/scrape/jobs?page=$page'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getScrapeJob(int jobId) async {
    final response = await http.get(Uri.parse('$baseUrl/api/scrape/jobs/$jobId'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> cancelScrapeJob(int jobId) async {
    final response = await http.delete(Uri.parse('$baseUrl/api/scrape/jobs/$jobId'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getActiveJob() async {
    final response = await http.get(Uri.parse('$baseUrl/api/scrape/active'), headers: _headers);
    return _handleResponse(response);
  }

  static String getWebSocketUrl(int jobId) {
    final wsBase = baseUrl.replaceFirst('http', 'ws');
    return '$wsBase/api/scrape/ws/$jobId';
  }

  // ── Admin ──
  static Future<Map<String, dynamic>> getUsers() async {
    final response = await http.get(Uri.parse('$baseUrl/api/admin/users'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> createUser(Map<String, dynamic> data) async {
    final response = await http.post(Uri.parse('$baseUrl/api/admin/users'), headers: _headers, body: jsonEncode(data));
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> updateUser(int userId, Map<String, dynamic> data) async {
    final response = await http.put(Uri.parse('$baseUrl/api/admin/users/$userId'), headers: _headers, body: jsonEncode(data));
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> deleteUser(int userId) async {
    final response = await http.delete(Uri.parse('$baseUrl/api/admin/users/$userId'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> forceLogout(int userId) async {
    final response = await http.post(Uri.parse('$baseUrl/api/admin/users/$userId/force-logout'), headers: _headers);
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getActivities({int? userId, String? action, int page = 1}) async {
    final params = <String, String>{'page': page.toString()};
    if (userId != null) params['user_id'] = userId.toString();
    if (action != null) params['action'] = action;
    final response = await http.get(
      Uri.parse('$baseUrl/api/admin/activities').replace(queryParameters: params),
      headers: _headers,
    );
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> getAdminDashboard() async {
    final response = await http.get(Uri.parse('$baseUrl/api/admin/dashboard'), headers: _headers);
    return _handleResponse(response);
  }

  // ── Helpers ──
  static Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body);
    } catch (_) {
      // Server returned non-JSON (e.g. plain "Internal Server Error")
      throw ApiException(
        statusCode: response.statusCode,
        message: response.body.isNotEmpty ? response.body : 'Server error ${response.statusCode}',
      );
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    throw ApiException(
      statusCode: response.statusCode,
      message: body['detail'] ?? 'Terjadi kesalahan',
    );
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException({required this.statusCode, required this.message});
  @override
  String toString() => message;
  bool get isUnauthorized => statusCode == 401;
  bool get isLocked => statusCode == 423;
  bool get isForbidden => statusCode == 403;
}
