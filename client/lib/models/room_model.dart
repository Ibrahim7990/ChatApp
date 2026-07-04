class RoomModel {
  final String id;
  final String name;
  final String description;
  final String creator; // always the ID
  final String? creatorUsername; // only populated from /discover
  final List<String> members;
  final bool isPrivate;
  final DateTime lastActivity;
  final DateTime createdAt;
  final DateTime updatedAt;

  RoomModel({
    required this.id,
    required this.name,
    required this.description,
    required this.creator,
    this.creatorUsername,
    required this.members,
    required this.isPrivate,
    required this.lastActivity,
    required this.createdAt,
    required this.updatedAt,
  });

  factory RoomModel.fromJson(Map<String, dynamic> json) {
    // creator is either a plain string ID or a populated object
    final creatorRaw = json['creator'];
    final String creatorId;
    final String? creatorUsername;

    if (creatorRaw is Map) {
      creatorId = creatorRaw['_id'] ?? '';
      creatorUsername = creatorRaw['username'];
    } else {
      creatorId = creatorRaw ?? '';
      creatorUsername = null;
    }

    return RoomModel(
      id: json['_id'],
      name: json['name'] ?? '',
      description: json['description'] ?? '',
      creator: creatorId,
      creatorUsername: creatorUsername,
      members: List<String>.from(json['members'] ?? []),
      isPrivate: json['isPrivate'] ?? false,
      lastActivity: DateTime.parse(json['lastActivity']),
      createdAt: DateTime.parse(json['createdAt']),
      updatedAt: DateTime.parse(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'name': name,
      'description': description,
      'creator': creator,
      'members': members,
      'isPrivate': isPrivate,
      'lastActivity': lastActivity.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}
