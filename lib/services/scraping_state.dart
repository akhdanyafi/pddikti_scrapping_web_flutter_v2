/// Global scraping state — persists across page navigation
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'api_service.dart';

class LogEntry {
  final String level, message;
  final DateTime time;
  LogEntry(this.level, this.message, this.time);
}

class ScrapingState extends ChangeNotifier {
  ScrapingState._();
  static final ScrapingState instance = ScrapingState._();

  bool isScraping = false;
  int? activeJobId;
  final List<LogEntry> logs = [];
  double progress = 0;
  String progressLabel = '';

  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  Timer? _pingTimer;

  VoidCallback? onJobFinished;
  Timer? _pollTimer;

  void connectWs(int jobId) {
    _wsSub?.cancel();
    _ws?.sink.close();
    _pingTimer?.cancel();
    _pollTimer?.cancel();

    final url = ApiService.getWebSocketUrl(jobId);
    _ws = WebSocketChannel.connect(Uri.parse(url));
    
    bool wsConnected = false;
    
    _wsSub = _ws!.stream.listen((data) {
      wsConnected = true;
      try {
        final msg = jsonDecode(data) as Map<String, dynamic>;
        _handleWsMessage(msg);
      } catch (_) {}
    }, onDone: () {
      if (isScraping) {
        Future.delayed(const Duration(seconds: 2), () {
          if (isScraping) connectWs(jobId);
        });
      }
    }, onError: (_) {
      // WebSocket failed, polling will handle it
    });

    _pingTimer = Timer.periodic(const Duration(seconds: 30), (t) {
      if (!isScraping) { t.cancel(); return; }
      try { _ws?.sink.add('ping'); } catch (_) {}
    });

    // Fallback polling: fetch logs from REST API periodically
    // This handles cases where WebSocket connection fails or messages are missed
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (t) async {
      if (!isScraping) { t.cancel(); return; }
      try {
        final r = await ApiService.getScrapeJob(jobId);
        final jobLogs = r['logs'] as List<dynamic>? ?? [];
        
        // If we have more logs from REST than currently displayed (minus the initial client-side log)
        if (jobLogs.length > logs.length - 1 && !wsConnected) {
          logs.clear();
          logs.add(LogEntry('info', '🚀 Scraping dimulai...', DateTime.now()));
          for (final l in jobLogs) {
            logs.add(LogEntry(
              l['level'] ?? 'info',
              l['message'] ?? '',
              DateTime.tryParse(l['created_at'] ?? '') ?? DateTime.now(),
            ));
          }
          if (logs.length > 500) logs.removeRange(0, logs.length - 500);
          notifyListeners();
        }
        
        // Check if job finished (in case WS missed the done/error message)
        final status = r['status'] ?? '';
        if (status == 'completed' || status == 'failed' || status == 'cancelled') {
          isScraping = false;
          if (status == 'completed') {
            progress = 1;
            progressLabel = 'Selesai! ${r['total_dosen'] ?? 0} dosen tersimpan';
          }
          notifyListeners();
          onJobFinished?.call();
          t.cancel();
        }
      } catch (_) {}
    });
  }

  void _handleWsMessage(Map<String, dynamic> msg) {
    final type = msg['type'] ?? '';
    if (type == 'log') {
      logs.add(LogEntry(msg['level'] ?? 'info', msg['message'] ?? '', DateTime.now()));
      if (logs.length > 500) logs.removeRange(0, logs.length - 500);
      notifyListeners();
    } else if (type == 'progress') {
      final current = (msg['current'] ?? 0) as int;
      final total = (msg['total'] ?? 1) as int;
      final phase = msg['phase'] ?? '';
      progress = total > 0 ? current / total : 0;
      if (phase == 'resolve') {
        progressLabel = 'Resolve prodi: $current/$total';
      } else if (phase == 'fetch') {
        progressLabel = 'Fetch dosen: $current/$total — ${msg['total_dosen'] ?? 0} ditemukan';
      } else if (phase == 'save') {
        progressLabel = 'Simpan: ${msg['saved'] ?? current}/$total ke DB';
      }
      notifyListeners();
    } else if (type == 'done') {
      isScraping = false;
      progress = 1;
      progressLabel = 'Selesai! ${msg['total_dosen'] ?? 0} dosen tersimpan';
      logs.add(LogEntry('success', '🎉 Selesai — ${msg['total_dosen']} dosen, elapsed: ${msg['elapsed']}', DateTime.now()));
      notifyListeners();
      onJobFinished?.call();
    } else if (type == 'error' || type == 'cancelled') {
      isScraping = false;
      logs.add(LogEntry('error', '❌ ${msg['message'] ?? 'Error'}', DateTime.now()));
      notifyListeners();
      onJobFinished?.call();
    }
  }

  void startJob(int jobId) {
    isScraping = true;
    activeJobId = jobId;
    logs.clear();
    progress = 0;
    progressLabel = '';
    logs.add(LogEntry('info', '🚀 Scraping dimulai...', DateTime.now()));
    notifyListeners();
    connectWs(jobId);
  }

  Future<void> cancelJob() async {
    if (activeJobId == null) return;
    try {
      await ApiService.cancelScrapeJob(activeJobId!);
      isScraping = false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> checkActiveJob() async {
    try {
      final r = await ApiService.getActiveJob();
      if (r['has_active'] == true) {
        isScraping = true;
        activeJobId = r['job_id'];
        notifyListeners();
        connectWs(r['job_id']);
      }
    } catch (_) {}
  }

  void reset() {
    _wsSub?.cancel();
    _ws?.sink.close();
    _pingTimer?.cancel();
    _pollTimer?.cancel();
    isScraping = false;
    activeJobId = null;
    logs.clear();
    progress = 0;
    progressLabel = '';
    notifyListeners();
  }
}
