import 'package:flutter/material.dart';
import '../models/player_model.dart';
import '../models/room_model.dart';
import '../services/firebase_room_service.dart';

class LobbyScreen extends StatefulWidget {
  final String currentUserId;
  final FirebaseRoomService roomService;
  final void Function(String roomCode)? onEnterGameRoom;

  LobbyScreen({
    super.key,
    required this.currentUserId,
    FirebaseRoomService? roomService,
    this.onEnterGameRoom,
  }) : roomService = roomService ?? FirebaseRoomService();

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  final _nicknameController = TextEditingController(text: 'أبو إبراهيم');
  final _roomCodeController = TextEditingController();

  String _selectedCategory = 'general_knowledge';
  int _selectedRounds = 10;
  bool _joinAsSpectator = false;
  bool _isLoading = false;
  String? _activeRoomCode;
  String? _errorMessage;

  final Map<String, String> _categories = const {
    'general_knowledge': 'معلومات عامة',
    'sports': 'رياضة',
    'history': 'تاريخ',
    'science': 'علوم',
    'arts_literature': 'أدب وفنون',
  };

  @override
  void dispose() {
    _nicknameController.dispose();
    _roomCodeController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateRoom() async {
    final nickname = _nicknameController.text.trim();
    if (nickname.isEmpty) {
      setState(() => _errorMessage = 'الرجاء إدخال اسم مستعار أولاً.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final room = await widget.roomService.createRoom(
        hostId: widget.currentUserId,
        hostNickname: nickname,
        totalRounds: _selectedRounds,
        activeCategory: _selectedCategory,
      );
      setState(() {
        _activeRoomCode = room.roomCode;
        _roomCodeController.text = room.roomCode;
      });
    } catch (e) {
      setState(() => _errorMessage = 'تعذر إنشاء الغرفة: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleJoinRoom() async {
    final nickname = _nicknameController.text.trim();
    final code = _roomCodeController.text.trim().toUpperCase();

    if (nickname.isEmpty) {
      setState(() => _errorMessage = 'الرجاء إدخال اسم مستعار أولاً.');
      return;
    }
    if (code.isEmpty) {
      setState(() => _errorMessage = 'الرجاء إدخال رمز الغرفة.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.roomService.joinRoom(
        roomCode: code,
        userId: widget.currentUserId,
        nickname: nickname,
        preferSpectator: _joinAsSpectator,
      );
      setState(() => _activeRoomCode = code);
    } catch (e) {
      setState(() => _errorMessage = 'تعذر الانضمام للغرفة: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('غرفة التحدي والأسئلة'),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nicknameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم المستعار',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: const InputDecoration(
                  labelText: 'التخصص الأساسي',
                  border: OutlineInputBorder(),
                ),
                items: _categories.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedCategory = val);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('عدد الجولات: '),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('7'),
                    selected: _selectedRounds == 7,
                    onSelected: (_) => setState(() => _selectedRounds = 7),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('10'),
                    selected: _selectedRounds == 10,
                    onSelected: (_) => setState(() => _selectedRounds = 10),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('15'),
                    selected: _selectedRounds == 15,
                    onSelected: (_) => setState(() => _selectedRounds = 15),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _isLoading ? null : _handleCreateRoom,
                child: _isLoading
                    ? const CircularProgressIndicator()
                    : const Text('إنشاء غرفة جديدة'),
              ),
              const Divider(height: 28),
              TextField(
                controller: _roomCodeController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'رمز الغرفة للانضمام',
                  border: OutlineInputBorder(),
                ),
              ),
              CheckboxListTile(
                value: _joinAsSpectator,
                onChanged: (v) => setState(() => _joinAsSpectator = v ?? false),
                title: const Text('الدخول كمشاهد (مقاعد مفتوحة)'),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              ElevatedButton(
                onPressed: _isLoading ? null : _handleJoinRoom,
                child: const Text('انضمام إلى الغرفة'),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
              if (_activeRoomCode != null) ...[
                const SizedBox(height: 20),
                _buildLiveRoomCard(_activeRoomCode!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveRoomCard(String roomCode) {
    return StreamBuilder<RoomModel?>(
      stream: widget.roomService.watchRoom(roomCode),
      builder: (context, snapshot) {
        final room = snapshot.data;
        if (room == null) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('جاري الاتصال بالغرفة...'),
            ),
          );
        }

        final players = room.activePlayers;
        final spectators = room.spectators;

        return Card(
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'رمز الغرفة: ${room.roomCode}  |  المرحلة: ${room.phase.name}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text('اللاعبون (${players.length}/10):'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: players.map((p) => _buildParticipantChip(p)).toList(),
                ),
                if (spectators.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('المشاهدون (${spectators.length}):'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: spectators
                        .map((s) => _buildParticipantChip(s))
                        .toList(),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: widget.onEnterGameRoom == null
                        ? null
                        : () => widget.onEnterGameRoom!(room.roomCode),
                    child: const Text('بدء / دخول شاشة الجولة'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildParticipantChip(PlayerModel p) {
    final statusLabel = p.isBot
        ? ' [بوت]'
        : (!p.isAvatarLit ? ' [خارج الشاشة]' : '');

    return Chip(
      avatar: Icon(
        p.isAvatarLit ? Icons.circle : Icons.circle_outlined,
        size: 14,
        color: p.isAvatarLit ? Colors.green : Colors.grey,
      ),
      label: Text('${p.nickname}$statusLabel (${p.score})'),
    );
  }
}
