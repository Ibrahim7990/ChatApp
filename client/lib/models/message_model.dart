class ReplyTo {
  final String id;
  final String content;
  final String messageType;
  final String? fileName;
  final Sender sender;

  ReplyTo({
    required this.id,
    required this.content,
    required this.messageType,
    this.fileName,
    required this.sender,
  });

  factory ReplyTo.fromJson(Map<String, dynamic> json) {
    return ReplyTo(
      id: json['_id'] ?? '',
      content: json['content'] ?? '',
      messageType: json['messageType'] ?? 'text',
      fileName: json['fileName'],
      sender: Sender.fromJson(json['sender']),
    );
  }
}

class Sender {
  final String id;
  final String username;

  Sender({required this.id, required this.username});

  factory Sender.fromJson(Map<String, dynamic> json) {
    return Sender(id: json['_id'] ?? '', username: json['username'] ?? '');
  }
}

class MessageModel {
  final String id;
  final Sender sender;
  final String roomId;
  final String content;
  final String messageType;
  final String? fileUrl;
  final String? fileName;
  final int? fileSize;
  final ReplyTo? replyTo;
  final bool isDeleted;
  final bool isEdited;
  final DateTime createdAt;
  final DateTime updatedAt;

  MessageModel({
    required this.id,
    required this.sender,
    required this.roomId,
    required this.content,
    required this.messageType,
    this.fileUrl,
    this.fileName,
    this.fileSize,
    this.replyTo,
    this.isDeleted = false,
    this.isEdited = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['_id'] ?? '',
      sender: Sender.fromJson(json['sender']),
      roomId: json['room'] ?? '',
      content: json['content'] ?? '',
      messageType: json['messageType'] ?? 'text',
      fileUrl: json['fileUrl'],
      fileName: json['fileName'],
      fileSize: json['fileSize'],
      replyTo: json['replyTo'] != null && json['replyTo'] is Map
          ? ReplyTo.fromJson(json['replyTo'])
          : null,
      isDeleted: json['isDeleted'] ?? false,
      isEdited: json['isEdited'] ?? false,
      createdAt: DateTime.parse(json['createdAt']),
      updatedAt: DateTime.parse(json['updatedAt']),
    );
  }
  MessageModel copyWith({String? content, bool? isEdited, bool? isDeleted}) {
    return MessageModel(
      id: id,
      sender: sender,
      roomId: roomId,
      content: content ?? this.content,
      messageType: messageType,
      fileUrl: fileUrl,
      fileName: fileName,
      fileSize: fileSize,
      replyTo: replyTo,
      isDeleted: isDeleted ?? this.isDeleted,
      isEdited: isEdited ?? this.isEdited,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
