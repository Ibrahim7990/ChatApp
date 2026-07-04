import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

class ChatSocketService {
  final String socketUrl;
  WebSocketChannel? _channel;
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();
  bool _isConnected = false;

  ChatSocketService({required this.socketUrl});

  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;

  bool get isConnected => _isConnected;

  void connect(String token) {
    if (_channel != null) return;
    try {
      _channel = WebSocketChannel.connect(Uri.parse('$socketUrl?token=$token'));
      _isConnected = true;

      _channel!.stream.listen(
        (message) {
          try {
            final data = jsonDecode(message);
            if (data is Map<String, dynamic>) {
              _messageController.add(data);
            }
          } catch (e) {
            throw Exception('Failed to parse websocket message: $e');
          }
        },
        onError: (error) {
          // 👈 right here — same .listen() call, just another named param
          _isConnected = false;
          _channel = null;
          _messageController.add({'type': 'socket_error'});
        },
        onDone: () {
          // 👈 and right after onError
          _isConnected = false;
          _channel = null;
          _messageController.add({'type': 'socket_disconnected'});
        },
      );
    } catch (e) {
      _isConnected = false;
      _channel = null;
    }
  }

  void send(Map<String, dynamic> data) {
    if (!_isConnected || _channel == null) return;
    _channel!.sink.add(jsonEncode(data));
  }
void sendMessage(String roomId, String content, {String? replyToId}) {
  send({
    'type': 'send_message',
    'roomId': roomId,
    'content': content,
    if (replyToId != null) 'replyToId': replyToId,
  });
}

  void sendTyping(String roomId) {
    send({'type': 'typing', 'roomId': roomId});
  }

  void stopTyping(String roomId) {
    send({'type': 'stop_typing', 'roomId': roomId});
  }

  void disconnect() {
    _channel?.sink.close();
    _channel = null;
    _isConnected = false;
  }

  void dispose() {
    disconnect();
    _messageController.close();
  }

 void sendFileMessage({
  required String roomId,
  required String fileUrl,
  required String fileName,
  required int fileSize,
  required String messageType,
  String? replyToId, 
}) {
  send({
    'type': 'send_file',
    'roomId': roomId,
    'fileUrl': fileUrl,
    'fileName': fileName,
    'fileSize': fileSize,
    'messageType': messageType,
    if (replyToId != null) 'replyToId': replyToId,
  });
}
}