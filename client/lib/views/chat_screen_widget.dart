import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../models/message_model.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/chat_viewmodel.dart';
import '../viewmodels/room_viewmodel.dart';
import 'login_screen.dart';

// ─────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────

String _formatTimestamp(DateTime dt) {
  final now = DateTime.now();
  final local = dt.toLocal();
  final isToday =
      now.year == local.year &&
      now.month == local.month &&
      now.day == local.day;

  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour >= 12 ? 'PM' : 'AM';
  final time = '$hour:$minute $period';

  if (isToday) return time;

  final yesterday = now.subtract(const Duration(days: 1));
  final isYesterday =
      yesterday.year == local.year &&
      yesterday.month == local.month &&
      yesterday.day == local.day;

  if (isYesterday) return 'Yesterday $time';
  return '${local.day}/${local.month} $time';
}

String _getMimeType(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  const map = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'txt': 'text/plain',
    'csv': 'text/csv',
    'zip': 'application/zip',
  };
  return map[ext] ?? 'application/octet-stream';
}

String _formatFileSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '${bytes}B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
}

IconData _getFileIcon(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  switch (ext) {
    case 'pdf':
      return Icons.picture_as_pdf;
    case 'doc':
    case 'docx':
      return Icons.description;
    case 'xls':
    case 'xlsx':
      return Icons.table_chart;
    case 'ppt':
    case 'pptx':
      return Icons.slideshow;
    case 'txt':
      return Icons.text_snippet;
    case 'zip':
    case 'rar':
      return Icons.folder_zip;
    case 'mp4':
    case 'mov':
      return Icons.video_file;
    case 'mp3':
    case 'wav':
      return Icons.audio_file;
    default:
      return Icons.insert_drive_file;
  }
}

// ─────────────────────────────────────────────────────────────
// Chat Screen
// ─────────────────────────────────────────────────────────────

class ChatScreen extends ConsumerStatefulWidget {
  final String roomId;
  final String roomName;

  const ChatScreen({super.key, required this.roomId, required this.roomName});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  ChatViewModel? _chatViewModel;
  String? _currentUserId;
  String? _token;
  bool _isInitializing = true;
  Timer? _stopTypingDebounce;

  // ── Lifecycle ──────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _chatViewModel = ref.read(chatViewModelProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    _stopTypingDebounce?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    _chatViewModel?.disconnect();
    super.dispose();
  }

  // ── Init ───────────────────────────────────────────────────

  Future<void> _init() async {
    final authRepo = ref.read(authRepositoryProvider);

    final expired = await authRepo.isTokenExpired();
    if (expired) {
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
      return;
    }

    final token = await authRepo.getToken();
    final userId = await authRepo.getUserId();

    if (token == null) {
      if (mounted) Navigator.pop(context);
      return;
    }

    if (!mounted) return;

    setState(() {
      _token = token;
      _currentUserId = userId;
      _isInitializing = false;
    });

    await ref
        .read(chatViewModelProvider.notifier)
        .initialize(token: token, roomId: widget.roomId);
  }

  // ── Scroll ─────────────────────────────────────────────────

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  // ── Typing ─────────────────────────────────────────────────

  void _onTextChanged(String text) {
    _chatViewModel?.notifyTyping(widget.roomId);
    _stopTypingDebounce?.cancel();
    _stopTypingDebounce = Timer(const Duration(seconds: 2), () {
      _chatViewModel?.notifyStopTyping(widget.roomId);
    });
  }

  // ── File Picker ────────────────────────────────────────────

  Future<void> _pickAndSendFile() async {
    if (_token == null) return;

    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: false,
      withReadStream: false,
    );

    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.path == null) return;

    await ref
        .read(chatViewModelProvider.notifier)
        .sendFileMessage(
          token: _token!,
          roomId: widget.roomId,
          filePath: file.path!,
          fileName: file.name,
          mimeType: _getMimeType(file.name),
        );
  }

  // ── File Open ──────────────────────────────────────────────

  Future<void> _openFile(String url, String fileName) async {
    try {
      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/$fileName';
      final file = File(filePath);

      if (!await file.exists()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('Downloading $fileName...'),
                ],
              ),
              duration: const Duration(seconds: 30),
            ),
          );
        }
        await Dio().download(url, filePath);
        if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
      }

      await OpenFilex.open(filePath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to open file: $e')));
      }
    }
  }

  // ── Message Actions Bottom Sheet ───────────────────────────

  void _showMessageActions(MessageModel message, bool isMe) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1F2937),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // drag handle
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Reply
            _ActionTile(
              icon: Icons.reply_outlined,
              label: 'Reply',
              onTap: () {
                Navigator.pop(context);
                ref.read(chatViewModelProvider.notifier).setReplyTo(message);
              },
            ),

            // Edit — own text messages only
            if (isMe && message.messageType == 'text')
              _ActionTile(
                icon: Icons.edit_outlined,
                label: 'Edit',
                onTap: () {
                  Navigator.pop(context);
                  ref.read(chatViewModelProvider.notifier).setEditing(message);
                  _messageController.text = message.content;
                  _messageController.selection = TextSelection.fromPosition(
                    TextPosition(offset: message.content.length),
                  );
                },
              ),

            // Forward
            _ActionTile(
              icon: Icons.forward_outlined,
              label: 'Forward',
              onTap: () {
                Navigator.pop(context);
                _showForwardSheet(message);
              },
            ),

            const Divider(color: Colors.white12, height: 1),

            // Delete for me
            _ActionTile(
              icon: Icons.delete_outline,
              label: 'Delete for me',
              color: Colors.redAccent,
              onTap: () async {
                Navigator.pop(context);
                if (_token == null) return;
                await ref
                    .read(chatViewModelProvider.notifier)
                    .deleteForMe(token: _token!, messageId: message.id);
              },
            ),

            // Delete for everyone — own messages only
            if (isMe)
              _ActionTile(
                icon: Icons.delete_forever_outlined,
                label: 'Delete for everyone',
                color: Colors.redAccent,
                onTap: () async {
                  Navigator.pop(context);
                  if (_token == null) return;
                  await ref
                      .read(chatViewModelProvider.notifier)
                      .deleteForEveryone(
                        token: _token!,
                        messageId: message.id,
                        roomId: widget.roomId,
                      );
                },
              ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ── Forward Sheet ──────────────────────────────────────────

  void _showForwardSheet(MessageModel message) {
    final rooms = ref.read(roomViewModelProvider).rooms;
    final otherRooms = rooms.where((r) => r.id != widget.roomId).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xff1F2937),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Forward to...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (otherRooms.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No other rooms to forward to',
                  style: TextStyle(color: Colors.white54),
                ),
              )
            else
              ...otherRooms.map(
                (room) => ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xff7C3AED),
                    child: Text(
                      room.name.isNotEmpty ? room.name[0].toUpperCase() : '?',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  title: Text(
                    room.name,
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: room.description.isNotEmpty
                      ? Text(
                          room.description,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    ref
                        .read(chatViewModelProvider.notifier)
                        .forwardMessage(roomId: room.id, message: message);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Forwarded to ${room.name}'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ── Send / Edit ────────────────────────────────────────────

  void _handleSend() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final editingMessage = ref.read(chatViewModelProvider).editingMessage;

    if (editingMessage != null) {
      if (_token != null) {
        ref
            .read(chatViewModelProvider.notifier)
            .editMessage(
              token: _token!,
              messageId: editingMessage.id,
              roomId: widget.roomId,
              content: text,
            );
      }
    } else {
      ref
          .read(chatViewModelProvider.notifier)
          .sendMessage(roomId: widget.roomId, content: text);
      _chatViewModel?.notifyStopTyping(widget.roomId);
    }

    _messageController.clear();
  }

  // ── Build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatViewModelProvider);

    ref.listen(chatViewModelProvider, (previous, next) {
      if (previous != null && next.messages.length > previous.messages.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    });

    if (_isInitializing) {
      return const Scaffold(
        backgroundColor: Color(0xff0F172A),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xff0F172A),
      appBar: _buildAppBar(chatState),
      body: Column(
        children: [
          // error banner
          if (chatState.error != null) _buildErrorBanner(chatState.error!),

          // upload progress
          if (chatState.isUploading) _buildUploadProgress(chatState),

          // messages
          Expanded(child: _buildMessageList(chatState)),

          // typing indicator
          if (chatState.isOtherUserTyping) _buildTypingIndicator(),

          // editing bar
          if (chatState.editingMessage != null)
            _buildEditingBar(chatState.editingMessage!),

          // reply bar
          if (chatState.replyingTo != null)
            _buildReplyBar(chatState.replyingTo!),

          // input
          _buildInputBar(chatState),
        ],
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────

  AppBar _buildAppBar(ChatState chatState) {
    return AppBar(
      elevation: 0,
      backgroundColor: const Color(0xff111827),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.roomName,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Builder(
            builder: (_) {
              final s = ref.watch(chatViewModelProvider);
              if (!s.isConnected) {
                return const Text(
                  'Connecting...',
                  style: TextStyle(fontSize: 12, color: Colors.orange),
                );
              }
              if (s.isOtherUserTyping) {
                return const Text(
                  'typing...',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.green,
                    fontStyle: FontStyle.italic,
                  ),
                );
              }
              final count = s.onlineUsers.length;
              return Text(
                count > 0 ? '$count online' : 'No one else online',
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              );
            },
          ),
        ],
      ),
      actions: [
        IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert)),
      ],
    );
  }

  // ── Error Banner ───────────────────────────────────────────

  Widget _buildErrorBanner(String error) {
    return Container(
      width: double.infinity,
      color: Colors.red.withValues(alpha: 0.15),
      padding: const EdgeInsets.all(8),
      child: Text(
        error,
        style: const TextStyle(color: Colors.redAccent),
        textAlign: TextAlign.center,
      ),
    );
  }

  // ── Upload Progress ────────────────────────────────────────

  Widget _buildUploadProgress(ChatState chatState) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xff111827),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.upload, color: Colors.white54, size: 16),
              const SizedBox(width: 8),
              Text(
                'Uploading... ${(chatState.uploadProgress * 100).toStringAsFixed(0)}%',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: chatState.uploadProgress,
            backgroundColor: Colors.white12,
            valueColor: const AlwaysStoppedAnimation(Color(0xff7C3AED)),
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }

  // ── Message List ───────────────────────────────────────────

  Widget _buildMessageList(ChatState chatState) {
    if (chatState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (chatState.messages.isEmpty) {
      return const Center(
        child: Text(
          'No messages yet.\nSay hello! 👋',
          style: TextStyle(color: Colors.white38),
          textAlign: TextAlign.center,
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
      itemCount: chatState.messages.length,
      itemBuilder: (context, index) {
        final message = chatState.messages[index];
        final isMe = message.sender.id == _currentUserId;

        return _SwipeToReply(
          isMe: isMe,
          onReply: () =>
              ref.read(chatViewModelProvider.notifier).setReplyTo(message),
          child: GestureDetector(
            onLongPress: () => _showMessageActions(message, isMe),
            child: _MessageBubble(
              message: message,
              isMe: isMe,
              onOpenFile: _openFile,
              onMoreTap: () => _showMessageActions(message, isMe),
            ),
          ),
        );
      },
    );
  }

  // ── Typing Indicator ───────────────────────────────────────

  Widget _buildTypingIndicator() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: const Color(0xff111827),
      child: const Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white54,
            ),
          ),
          SizedBox(width: 8),
          Text(
            'Someone is typing...',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  // ── Editing Bar ────────────────────────────────────────────

  Widget _buildEditingBar(MessageModel editing) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xff1F2937),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.amber,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          const Icon(Icons.edit, color: Colors.amber, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Editing message',
                  style: TextStyle(
                    color: Colors.amber,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  editing.content,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white54, size: 18),
            onPressed: () {
              ref.read(chatViewModelProvider.notifier).clearEditing();
              _messageController.clear();
            },
          ),
        ],
      ),
    );
  }

  // ── Reply Bar ──────────────────────────────────────────────

  Widget _buildReplyBar(MessageModel replyingTo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xff1F2937),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xff7C3AED),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          const Icon(Icons.reply, color: Color(0xff7C3AED), size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  replyingTo.sender.username,
                  style: const TextStyle(
                    color: Color(0xff7C3AED),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  replyingTo.messageType == 'image'
                      ? '📷 Photo'
                      : replyingTo.messageType == 'file'
                      ? '📎 ${replyingTo.fileName ?? 'File'}'
                      : replyingTo.content,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white54, size: 18),
            onPressed: () =>
                ref.read(chatViewModelProvider.notifier).clearReply(),
          ),
        ],
      ),
    );
  }

  // ── Input Bar ──────────────────────────────────────────────

  Widget _buildInputBar(ChatState chatState) {
    final isEditing = chatState.editingMessage != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(color: Color(0xff111827)),
      child: Row(
        children: [
          // attach button — hidden while editing
          if (!isEditing)
            Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xff1F2937),
              ),
              child: IconButton(
                onPressed: chatState.isUploading ? null : _pickAndSendFile,
                icon: Icon(
                  Icons.attach_file,
                  color: chatState.isUploading
                      ? Colors.white24
                      : Colors.white54,
                ),
              ),
            ),

          if (!isEditing) const SizedBox(width: 8),

          // text field
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xff1F2937),
                borderRadius: BorderRadius.circular(30),
              ),
              child: TextField(
                controller: _messageController,
                onChanged: _onTextChanged,
                style: const TextStyle(color: Colors.white),
                maxLines: null,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: isEditing ? 'Edit message...' : 'Type a message...',
                  hintStyle: const TextStyle(color: Colors.white54),
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // send / save button
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isEditing
                  ? const LinearGradient(colors: [Colors.amber, Colors.orange])
                  : const LinearGradient(
                      colors: [Color(0xff2563EB), Color(0xff7C3AED)],
                    ),
            ),
            child: IconButton(
              onPressed: _handleSend,
              icon: Icon(
                isEditing ? Icons.check : Icons.send,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Swipe To Reply
// ─────────────────────────────────────────────────────────────

class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final bool isMe;
  final VoidCallback onReply;

  const _SwipeToReply({
    required this.child,
    required this.isMe,
    required this.onReply,
  });

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  double _dragOffset = 0;
  bool _replyTriggered = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        if (details.delta.dx > 0) {
          setState(() {
            _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, 80.0);
            if (_dragOffset >= 60 && !_replyTriggered) {
              _replyTriggered = true;
              widget.onReply();
            }
          });
        } else {
          setState(() {
            _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, 80.0);
          });
        }
      },
      onHorizontalDragEnd: (_) {
        setState(() {
          _dragOffset = 0;
          _replyTriggered = false;
        });
      },
      child: Stack(
        children: [
          if (_dragOffset > 10)
            Positioned(
              left: widget.isMe ? null : 4,
              right: widget.isMe ? 4 : null,
              top: 0,
              bottom: 0,
              child: Opacity(
                opacity: (_dragOffset / 60).clamp(0.0, 1.0),
                child: const Center(
                  child: Icon(Icons.reply, color: Colors.white54, size: 20),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Message Bubble
// ─────────────────────────────────────────────────────────────

class _MessageBubble extends StatelessWidget {
  final MessageModel message;
  final bool isMe;
  final Future<void> Function(String url, String fileName) onOpenFile;
  final VoidCallback onMoreTap;

  const _MessageBubble({
    required this.message,
    required this.isMe,
    required this.onOpenFile,
    required this.onMoreTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 3-dot on the left for others' messages
          if (!isMe) _MoreButton(onTap: onMoreTap),

          Flexible(
            child: Column(
              crossAxisAlignment: isMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                // reply preview (quoted message)
                if (message.replyTo != null) _buildReplyQuote(context),

                // main bubble
                Container(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.70,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(isMe ? 20 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 20),
                    ),
                    gradient: isMe
                        ? const LinearGradient(
                            colors: [Color(0xff2563EB), Color(0xff7C3AED)],
                          )
                        : null,
                    color: isMe ? null : const Color(0xff1F2937),
                  ),
                  child: _buildContent(context),
                ),

                // edited label
                if (message.isEdited)
                  Padding(
                    padding: EdgeInsets.only(
                      left: isMe ? 0 : 4,
                      right: isMe ? 4 : 0,
                      top: 2,
                    ),
                    child: const Text(
                      'edited',
                      style: TextStyle(color: Colors.white24, fontSize: 10),
                    ),
                  ),
              ],
            ),
          ),

          // 3-dot on the right for own messages
          if (isMe) _MoreButton(onTap: onMoreTap),
        ],
      ),
    );
  }

  // ── Reply Quote ────────────────────────────────────────────

  Widget _buildReplyQuote(BuildContext context) {
    final reply = message.replyTo!;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.70,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: Color(0xff7C3AED), width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            reply.sender.username,
            style: const TextStyle(
              color: Color(0xff7C3AED),
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            reply.messageType == 'image'
                ? '📷 Photo'
                : reply.messageType == 'file'
                ? '📎 ${reply.fileName ?? 'File'}'
                : reply.content,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ── Content Router ─────────────────────────────────────────

  Widget _buildContent(BuildContext context) {
    switch (message.messageType) {
      case 'image':
        return _buildImageBubble(context);
      case 'file':
        return _buildFileBubble(context);
      default:
        return _buildTextBubble();
    }
  }

  // ── Text Bubble ────────────────────────────────────────────

  Widget _buildTextBubble() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                message.sender.username,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          Text(
            message.content,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.bottomRight,
            child: Text(
              _formatTimestamp(message.createdAt),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Image Bubble ───────────────────────────────────────────

  Widget _buildImageBubble(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(20),
        topRight: const Radius.circular(20),
        bottomLeft: Radius.circular(isMe ? 20 : 4),
        bottomRight: Radius.circular(isMe ? 4 : 20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Text(
                message.sender.username,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          GestureDetector(
            onTap: () => _showFullImage(context, message.fileUrl!),
            child: CachedNetworkImage(
              imageUrl: message.fileUrl!,
              fit: BoxFit.cover,
              width: double.infinity,
              placeholder: (_, __) => Container(
                height: 200,
                color: Colors.white12,
                child: const Center(
                  child: CircularProgressIndicator(color: Colors.white54),
                ),
              ),
              errorWidget: (_, __, ___) => Container(
                height: 100,
                color: Colors.white12,
                child: const Center(
                  child: Icon(Icons.broken_image, color: Colors.white54),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
            child: Align(
              alignment: Alignment.bottomRight,
              child: Text(
                _formatTimestamp(message.createdAt),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 10,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── File Bubble ────────────────────────────────────────────

  Widget _buildFileBubble(BuildContext context) {
    return InkWell(
      onTap: () {
        if (message.fileUrl != null && message.fileName != null) {
          onOpenFile(message.fileUrl!, message.fileName!);
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMe)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  message.sender.username,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _getFileIcon(message.fileName ?? ''),
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.fileName ?? 'File',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatFileSize(message.fileSize),
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.download_outlined,
                  color: Colors.white54,
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                _formatTimestamp(message.createdAt),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Full Image ─────────────────────────────────────────────

  void _showFullImage(BuildContext context, String imageUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _FullImageScreen(imageUrl: imageUrl)),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// More Button
// ─────────────────────────────────────────────────────────────

class _MoreButton extends StatelessWidget {
  final VoidCallback onTap;

  const _MoreButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: const Icon(Icons.more_vert, color: Colors.white24, size: 16),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Action Tile (Bottom Sheet Row)
// ─────────────────────────────────────────────────────────────

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: color, size: 22),
      title: Text(label, style: TextStyle(color: color, fontSize: 15)),
      onTap: onTap,
      dense: true,
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Full Image Screen
// ─────────────────────────────────────────────────────────────

class _FullImageScreen extends StatelessWidget {
  final String imageUrl;

  const _FullImageScreen({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.download, color: Colors.white),
            onPressed: () async {
              try {
                final dir = await getTemporaryDirectory();
                final fileName =
                    'image_${DateTime.now().millisecondsSinceEpoch}.jpg';
                await Dio().download(imageUrl, '${dir.path}/$fileName');
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Image saved!')));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Download failed: $e')),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            placeholder: (_, __) =>
                const CircularProgressIndicator(color: Colors.white),
            errorWidget: (_, __, ___) =>
                const Icon(Icons.broken_image, color: Colors.white, size: 64),
          ),
        ),
      ),
    );
  }
}
