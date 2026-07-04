import "package:http/http.dart" as http;
import "dart:convert";
import "../models/room_model.dart";
import "../models/message_model.dart";

class RoomRepository {
  final String baseUrl;

  RoomRepository({required this.baseUrl});
  Map<String, String> getHeaders(String token) {
    return {'Content-Type': 'application/json', 'x-auth-token': token};
  }

  Future<List<RoomModel>> fetchRooms(String token) async {
    final response = await http.get(
      Uri.parse('$baseUrl/rooms'),
      headers: getHeaders(token),
    );
    if (response.statusCode == 200) {
      List<dynamic> data = json.decode(response.body);
      return data.map((room) => RoomModel.fromJson(room)).toList();
    } else {
      throw Exception('Failed to load rooms');
    }
  }

  Future<RoomModel> createRoom({
    required String token,
    required String name,
    String description = '',
    bool isPrivate = false,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/rooms'),
      headers: getHeaders(token),
      body: json.encode({
        'name': name,
        'description': description,
        'isPrivate': isPrivate,
      }),
    );
    if (response.statusCode == 201) {
      return RoomModel.fromJson(json.decode(response.body));
    } else {
      throw Exception('Failed to create room');
    }
  }

  Future<void> joinRoom({required String token, required String roomId}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/rooms/$roomId/join'),
      headers: getHeaders(token),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to join room');
    }
  }

  Future<List<MessageModel>> fetchMessages({
    required String token,
    required String roomId,
  }) async {
    final response = await http.get(
      Uri.parse('$baseUrl/rooms/$roomId/messages'),
      headers: getHeaders(token),
    );
    if (response.statusCode == 200) {
      List<dynamic> data = json.decode(response.body);
      return data.map((message) => MessageModel.fromJson(message)).toList();
    } else {
      throw Exception('Failed to load messages');
    }
  }

  Future<List<RoomModel>> fetchDiscoverRooms(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/rooms/discover'),
        headers: getHeaders(token),
      );

      if (response.statusCode == 200) {
        List<dynamic> data = json.decode(response.body);
        final rooms = data.map((room) => RoomModel.fromJson(room)).toList();
        return rooms;
      } else {
        throw Exception('Failed to load rooms');
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteMessageForMe({
    required String token,
    required String messageId,
  }) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/messages/$messageId'),
      headers: getHeaders(token),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to delete message');
    }
  }

  Future<void> deleteMessageForEveryone({
    required String token,
    required String messageId,
  }) async {
    final response = await http.delete(
      Uri.parse('$baseUrl/messages/$messageId/everyone'),
      headers: getHeaders(token),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to delete message for everyone');
    }
  }

  Future<void> editMessage({
    required String token,
    required String messageId,
    required String content,
  }) async {
    final response = await http.patch(
      Uri.parse('$baseUrl/messages/$messageId'),
      headers: getHeaders(token),
      body: json.encode({'content': content}),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to edit message');
    }
  }
}
