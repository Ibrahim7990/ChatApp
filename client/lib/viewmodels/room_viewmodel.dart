import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../repositories/room_repository.dart';
import '../models/room_model.dart';
import '../core/constraints.dart';

class RoomState {
  final List<RoomModel> rooms;
  final List<RoomModel> discoverRooms;
  final bool isLoading;
  final bool isDiscoverLoading;
  final String? error;
  final RoomModel? selectedRoom;

  const RoomState({
    this.rooms = const [],
    this.discoverRooms = const [],
    this.isLoading = false,
    this.isDiscoverLoading = false,
    this.error,
    this.selectedRoom,
  });

  RoomState copyWith({
    List<RoomModel>? rooms,
    List<RoomModel>? discoverRooms,
    bool? isLoading,
    bool? isDiscoverLoading,
    String? error,
    bool clearError = false,
    RoomModel? selectedRoom,
  }) {
    return RoomState(
      rooms: rooms ?? this.rooms,
      discoverRooms: discoverRooms ?? this.discoverRooms,
      isLoading: isLoading ?? this.isLoading,
      isDiscoverLoading: isDiscoverLoading ?? this.isDiscoverLoading,
      error: clearError ? null : (error ?? this.error),
      selectedRoom: selectedRoom ?? this.selectedRoom,
    );
  }
}

class RoomViewModel extends StateNotifier<RoomState> {
  final RoomRepository roomRepository;

  RoomViewModel({required this.roomRepository}) : super(const RoomState());

  Future<void> loadRooms(String token) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final rooms = await roomRepository.fetchRooms(token);
      state = state.copyWith(rooms: rooms, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> createRoom({
    required String token,
    required String name,
    String description = '',
    bool isPrivate = false,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final newRoom = await roomRepository.createRoom(
        token: token,
        name: name,
        description: description,
        isPrivate: isPrivate,
      );
      state = state.copyWith(
        rooms: [...state.rooms, newRoom],
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> joinRoom({required String token, required String roomId}) async {
    try {
      state = state.copyWith(isLoading: true, clearError: true);
      await roomRepository.joinRoom(token: token, roomId: roomId);

      final joined = state.discoverRooms.firstWhere((r) => r.id == roomId);
      state = state.copyWith(
        rooms: [...state.rooms, joined],
        discoverRooms: state.discoverRooms
            .where((r) => r.id != roomId)
            .toList(),
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<void> discoverRooms(String token) async {
    state = state.copyWith(isDiscoverLoading: true, clearError: true);
    try {
      final rooms = await roomRepository.fetchDiscoverRooms(token);
      state = state.copyWith(
        discoverRooms: rooms,
        isDiscoverLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isDiscoverLoading: false, error: e.toString());
    }
  }

  void selectRoom(RoomModel room) {
    state = state.copyWith(selectedRoom: room);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

final roomRepositoryProvider = Provider<RoomRepository>((ref) {
  return RoomRepository(baseUrl: baseUrl);
});

final roomViewModelProvider =
    StateNotifierProvider<RoomViewModel, RoomState>((ref) {
  return RoomViewModel(roomRepository: ref.read(roomRepositoryProvider));
});