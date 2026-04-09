/// WebSocket Service — live scraping log stream
import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'api_service.dart';

class WebSocketService {
  WebSocketChannel? _channel;
  StreamController<Map<String, dynamic>>? _controller;
  Timer? _pingTimer;
  bool _isConnected = false;

  Stream<Map<String, dynamic>>? get stream => _controller?.stream;
  bool get isConnected => _isConnected;

  void connect(int jobId) {
    disconnect();

    _controller = StreamController<Map<String, dynamic>>.broadcast();
    final url = ApiService.getWebSocketUrl(jobId);

    try {
      _channel = WebSocketChannel.connect(Uri.parse(url));
      _isConnected = true;

      _channel!.stream.listen(
        (data) {
          try {
            final Map<String, dynamic> msg = jsonDecode(data);
            _controller?.add(msg);
          } catch (_) {}
        },
        onDone: () {
          _isConnected = false;
          _controller?.close();
        },
        onError: (err) {
          _isConnected = false;
          _controller?.addError(err);
        },
      );

      // Ping to keep alive
      _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (_isConnected) {
          try {
            _channel?.sink.add('ping');
          } catch (_) {}
        }
      });
    } catch (e) {
      _isConnected = false;
      _controller?.addError(e);
    }
  }

  void disconnect() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _isConnected = false;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _controller?.close();
    _controller = null;
  }
}
