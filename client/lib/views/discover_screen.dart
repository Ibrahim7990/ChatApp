import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../viewmodels/room_viewmodel.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../models/room_model.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  String? _token;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final token = await ref.read(authRepositoryProvider).getToken();
    if (!mounted) return;
    setState(() => _token = token);
    if (token != null) {
      await ref.read(roomViewModelProvider.notifier).discoverRooms(token);
    }
  }

  Future<void> _join(String roomId) async {
    if (_token == null) return;

    final success = await ref
        .read(roomViewModelProvider.notifier)
        .joinRoom(token: _token!, roomId: roomId);

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Joined room! Find it in My Rooms.')),
      );
    } else {
      final error = ref.read(roomViewModelProvider).error ?? 'Failed to join';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final roomState = ref.watch(roomViewModelProvider);
    final rooms = roomState.discoverRooms;

    return Scaffold(
      backgroundColor: const Color(0xff0F172A),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xff111827),
        title: const Text('Discover Rooms'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => _load(),
        child: _buildBody(roomState, rooms),
      ),
    );
  }

  Widget _buildBody(RoomState roomState, List<RoomModel> rooms) {
    if (roomState.isDiscoverLoading && rooms.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (rooms.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off, color: Colors.white24, size: 56),
                    SizedBox(height: 12),
                    Text(
                      'No rooms to discover',
                      style: TextStyle(color: Colors.white54, fontSize: 16),
                    ),
                    SizedBox(height: 4),
                    Text(
                      "You're already in all public rooms!",
                      style: TextStyle(color: Colors.white24, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: rooms.length,
      itemBuilder: (context, index) {
        final room = rooms[index];
        return _DiscoverTile(
          room: room,
          isLoading: roomState.isDiscoverLoading,
          onJoin: () => _join(room.id),
        );
      },
    );
  }
}

class _DiscoverTile extends StatelessWidget {
  final RoomModel room;
  final bool isLoading;
  final VoidCallback onJoin;

  const _DiscoverTile({
    required this.room,
    required this.isLoading,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xff1F2937),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xff2563EB), Color(0xff7C3AED)],
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              room.name.isNotEmpty ? room.name[0].toUpperCase() : '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  room.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (room.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    room.description,
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.people_outline,
                      size: 13,
                      color: Colors.white38,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${room.members.length} members',
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'by ${room.creatorUsername ?? 'unknown'}',
                      style: const TextStyle(
                        color: Colors.white24,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: isLoading ? null : onJoin,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xff7C3AED),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: const Text(
              'Join',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
