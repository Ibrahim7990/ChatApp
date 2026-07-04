import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../core/constraints.dart';
import '../models/message_model.dart';
import '../repositories/chat_socket_service.dart';
import '../repositories/room_repository.dart';
import '../repositories/upload_repository.dart';
import 'room_viewmodel.dart';

class ChatState {
  final List<MessageModel> messages;
  final bool isLoading;
  final bool isConnected;
  final String? error;
  final bool isUploading;
  final double uploadProgress;
  final bool isOtherUserTyping;
  final Set<String> onlineUsers;
  final Map<String, DateTime> lastSeenMap;
  final MessageModel? replyingTo;
  final MessageModel? editingMessage;

  const ChatState({
    this.messages = const [],
    this.isLoading = false,
    this.isConnected = false,
    this.error,
    this.isUploading = false,
    this.uploadProgress = 0.0,
    this.isOtherUserTyping = false,
    this.onlineUsers = const {},
    this.lastSeenMap = const {},
    this.replyingTo,
    this.editingMessage,
  });

  ChatState copyWith({
    List<MessageModel>? messages,
    bool? isLoading,
    bool? isConnected,
    String? error,
    bool clearError = false,
    bool? isUploading,
    double? uploadProgress,
    bool? isOtherUserTyping,
    Set<String>? onlineUsers,
    Map<String, DateTime>? lastSeenMap,
    MessageModel? replyingTo,
    bool clearReply = false,
    MessageModel? editingMessage,
    bool clearEditing = false,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isConnected: isConnected ?? this.isConnected,
      error: clearError ? null : (error ?? this.error),
      isUploading: isUploading ?? this.isUploading,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      isOtherUserTyping: isOtherUserTyping ?? this.isOtherUserTyping,
      onlineUsers: onlineUsers ?? this.onlineUsers,
      lastSeenMap: lastSeenMap ?? this.lastSeenMap,
      replyingTo: clearReply ? null : (replyingTo ?? this.replyingTo),
      editingMessage: clearEditing
          ? null
          : (editingMessage ?? this.editingMessage),
    );
  }
}

class ChatViewModel extends StateNotifier<ChatState> {
  final RoomRepository _roomRepository;
  final ChatSocketService _socketService;
  final UploadRepository _uploadRepository = UploadRepository();

  StreamSubscription? _socketSubscription;
  Timer? _typingTimer;

  ChatViewModel(this._roomRepository, this._socketService)
    : super(const ChatState());

  Future<void> initialize({
    required String token,
    required String roomId,
  }) async {
    state = const ChatState();
    await loadMessages(token: token, roomId: roomId);
    _connectSocket(token);
  }

  Future<void> loadMessages({
    required String token,
    required String roomId,
  }) async {
    try {
      state = state.copyWith(isLoading: true, clearError: true);
      final messages = await _roomRepository.fetchMessages(
        token: token,
        roomId: roomId,
      );
      state = state.copyWith(messages: messages, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void _connectSocket(String token) {
    _socketSubscription?.cancel();
    _socketSubscription = _socketService.messageStream.listen((data) {
      switch (data['type']) {
        case 'new_message':
          final message = MessageModel.fromJson(data['message']);
          state = state.copyWith(
            messages: [...state.messages, message],
            isOtherUserTyping: false,
          );
          break;

        case 'connected':
          state = state.copyWith(isConnected: true);
          break;

        case 'socket_disconnected':
        case 'socket_error':
          state = state.copyWith(isConnected: false);
          break;

        case 'user_typing':
          _typingTimer?.cancel();
          state = state.copyWith(isOtherUserTyping: true);
          _typingTimer = Timer(const Duration(seconds: 4), () {
            state = state.copyWith(isOtherUserTyping: false);
          });
          break;

        case 'user_stop_typing':
          _typingTimer?.cancel();
          state = state.copyWith(isOtherUserTyping: false);
          break;

        case 'user_online':
          final userId = data['userId'] as String;
          debugPrint('[ONLINE] user_online received: $userId');
          debugPrint('[ONLINE] onlineUsers before: ${state.onlineUsers}');
          final newOnline = Set<String>.from(state.onlineUsers)..add(userId);
          state = state.copyWith(onlineUsers: newOnline);
          debugPrint('[ONLINE] onlineUsers after: ${state.onlineUsers}');
          break;

        case 'online_roster':
          final userIds = (data['userIds'] as List)
              .map((id) => id.toString())
              .toSet();
          debugPrint('[ONLINE] online_roster received: $userIds');
          state = state.copyWith(onlineUsers: userIds);
          debugPrint('[ONLINE] onlineUsers after roster: ${state.onlineUsers}');
          break;

        case 'user_offline':
          final userId = data['userId'] as String;
          debugPrint('[ONLINE] user_offline received: $userId');
          final newOnline = Set<String>.from(state.onlineUsers)..remove(userId);
          final newLastSeen = Map<String, DateTime>.from(state.lastSeenMap);
          if (data['lastSeen'] != null) {
            newLastSeen[userId] = DateTime.parse(data['lastSeen']);
          }
          state = state.copyWith(
            onlineUsers: newOnline,
            lastSeenMap: newLastSeen,
          );
          debugPrint(
            '[ONLINE] onlineUsers after offline: ${state.onlineUsers}',
          );
          break;
        case 'message_deleted':
          final messageId = data['messageId'] as String;
          state = state.copyWith(
            messages: state.messages.where((m) => m.id != messageId).toList(),
          );
          break;

        case 'message_edited':
          final messageId = data['messageId'] as String;
          final newContent = data['content'] as String;
          state = state.copyWith(
            messages: state.messages.map((m) {
              if (m.id == messageId) {
                return m.copyWith(content: newContent, isEdited: true);
              }
              return m;
            }).toList(),
          );
          break;
      }
    });
    _socketService.connect(token);
    state = state.copyWith(isConnected: true);
  }

  void sendMessage({required String roomId, required String content}) {
    _socketService.sendMessage(
      roomId,
      content,
      replyToId: state.replyingTo?.id,
    );
    state = state.copyWith(clearReply: true);
  }

  void notifyTyping(String roomId) {
    _socketService.sendTyping(roomId);
  }

  void notifyStopTyping(String roomId) {
    _socketService.stopTyping(roomId);
  }

  void setReplyTo(MessageModel message) {
    state = state.copyWith(replyingTo: message);
  }

  void clearReply() {
    state = state.copyWith(clearReply: true);
  }

  Future<void> deleteForMe({
    required String token,
    required String messageId,
  }) async {
    try {
      await _roomRepository.deleteMessageForMe(
        token: token,
        messageId: messageId,
      );
      // remove from local state immediately
      state = state.copyWith(
        messages: state.messages.where((m) => m.id != messageId).toList(),
      );
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> deleteForEveryone({
    required String token,
    required String messageId,
    required String roomId,
  }) async {
    try {
      await _roomRepository.deleteMessageForEveryone(
        token: token,
        messageId: messageId,
      );
      // broadcast via socket so all members remove it
      _socketService.send({
        'type': 'delete_message_everyone',
        'messageId': messageId,
        'roomId': roomId,
      });
      // remove from own state immediately
      state = state.copyWith(
        messages: state.messages.where((m) => m.id != messageId).toList(),
      );
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> editMessage({
    required String token,
    required String messageId,
    required String roomId,
    required String content,
  }) async {
    try {
      await _roomRepository.editMessage(
        token: token,
        messageId: messageId,
        content: content,
      );
      // broadcast via socket
      _socketService.send({
        'type': 'edit_message',
        'messageId': messageId,
        'roomId': roomId,
        'content': content,
      });
      // update local state immediately
      state = state.copyWith(
        messages: state.messages.map((m) {
          if (m.id == messageId) {
            return m.copyWith(content: content, isEdited: true);
          }
          return m;
        }).toList(),
        clearEditing: true,
      );
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void forwardMessage({required String roomId, required MessageModel message}) {
    if (message.messageType == 'text') {
      _socketService.sendMessage(roomId, message.content);
    } else {
      _socketService.sendFileMessage(
        roomId: roomId,
        fileUrl: message.fileUrl!,
        fileName: message.fileName!,
        fileSize: message.fileSize!,
        messageType: message.messageType,
      );
    }
  }

  void setEditing(MessageModel message) {
    state = state.copyWith(editingMessage: message);
  }

  void clearEditing() {
    state = state.copyWith(clearEditing: true);
  }

  Future<void> sendFileMessage({
    required String token,
    required String roomId,
    required String filePath,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      state = state.copyWith(
        isUploading: true,
        uploadProgress: 0.0,
        clearError: true,
      );

      final result = await _uploadRepository.uploadFile(
        token: token,
        filePath: filePath,
        fileName: fileName,
        mimeType: mimeType,
        onProgress: (sent, total) {
          if (total > 0) {
            state = state.copyWith(uploadProgress: sent / total);
          }
        },
      );

      _socketService.sendFileMessage(
        roomId: roomId,
        fileUrl: result['url'],
        fileName: result['originalName'],
        fileSize: result['size'],
        messageType: result['resourceType'],
        replyToId: state.replyingTo?.id,
      );

      state = state.copyWith(
        isUploading: false,
        uploadProgress: 0.0,
        clearReply: true,
      );
    } catch (e) {
      state = state.copyWith(
        isUploading: false,
        uploadProgress: 0.0,
        error: 'Upload failed: ${e.toString()}',
      );
    }
  }

  String formatLastSeen(String userId) {
    if (state.onlineUsers.contains(userId)) return 'Online';

    final lastSeen = state.lastSeenMap[userId];
    if (lastSeen == null) return 'Last seen: unknown';

    final diff = DateTime.now().difference(lastSeen);
    if (diff.inMinutes < 1) return 'Last seen: just now';
    if (diff.inMinutes < 60) return 'Last seen: ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Last seen: ${diff.inHours}h ago';
    return 'Last seen: ${diff.inDays}d ago';
  }

  void disconnect() {
    _typingTimer?.cancel();
    _socketSubscription?.cancel();
    _socketService.disconnect();
    state = state.copyWith(isConnected: false);
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _socketSubscription?.cancel();
    _socketService.dispose();
    super.dispose();
  }
}

final chatSocketServiceProvider = Provider<ChatSocketService>((ref) {
  return ChatSocketService(socketUrl: wsUrl);
});

final chatViewModelProvider = StateNotifierProvider<ChatViewModel, ChatState>((
  ref,
) {
  return ChatViewModel(
    ref.read(roomRepositoryProvider),
    ref.read(chatSocketServiceProvider),
  );
});
