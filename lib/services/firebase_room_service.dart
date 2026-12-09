import 'dart:math';
import 'package:firebase_database/firebase_database.dart';
import '../logic/anti_cheat_bot_logic.dart';
import '../logic/game_round_logic.dart';
import '../models/player_model.dart';
import '../models/room_model.dart';

class FirebaseRoomService {
  final FirebaseDatabase _database;
  static const int maxActivePlayers = 10;

  FirebaseRoomService({FirebaseDatabase? database})
      : _database = database ?? FirebaseDatabase.instance;

  DatabaseReference _roomRef(String roomCode) =>
      _database.ref('rooms/${roomCode.trim().toUpperCase()}');

  // Generate a 6-character room code
  String generateRoomCode({Random? random}) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = random ?? Random();
    return List.generate(6, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  // Create a new room and set the creator as host and first player
  Future<RoomModel> createRoom({
    required String hostId,
    required String hostNickname,
    int totalRounds = 10,
    String activeCategory = 'general_knowledge',
    String? activeSubCategory,
    List<String> favoriteCategories = const [],
  }) async {
    final code = generateRoomCode();
    final hostPlayer = PlayerModel(
      id: hostId,
      nickname: hostNickname,
      role: ParticipantRole.player,
      score: 0,
      isHost: true,
      isBot: false,
      isAvatarLit: true,
      favoriteCategories: favoriteCategories,
    );

    final room = RoomModel(
      roomCode: code,
      hostId: hostId,
      phase: GamePhase.lobby,
      currentRoundIndex: 0,
      totalRounds: totalRounds,
      activeCategory: activeCategory,
      activeSubCategory: activeSubCategory,
      participants: {hostId: hostPlayer},
    );

    await _roomRef(code).set(room.toMap());
    return room;
  }

  // Join an existing room as a player (up to 10) or as a spectator
  Future<PlayerModel> joinRoom({
    required String roomCode,
    required String userId,
    required String nickname,
    bool preferSpectator = false,
    List<String> favoriteCategories = const [],
  }) async {
    final ref = _roomRef(roomCode);
    final snapshot = await ref.get();

    if (!snapshot.exists || snapshot.value is! Map) {
      throw StateError('Room not found: $roomCode');
    }

    final currentRoom = RoomModel.fromMap(
      roomCode.trim().toUpperCase(),
      snapshot.value as Map<dynamic, dynamic>,
    );

    final currentActiveCount = currentRoom.activePlayers
        .where((p) => p.id != userId)
        .length;

    final assignedRole = (!preferSpectator && currentActiveCount < maxActivePlayers)
        ? ParticipantRole.player
        : ParticipantRole.spectator;

    final existing = currentRoom.participants[userId];
    final participant = (existing ??
            PlayerModel(
              id: userId,
              nickname: nickname,
              favoriteCategories: favoriteCategories,
            ))
        .copyWith(
      nickname: nickname,
      role: assignedRole,
      isAvatarLit: true,
      isBot: false,
      missedRoundsCount: 0,
      favoriteCategories: favoriteCategories.isNotEmpty
          ? favoriteCategories
          : existing?.favoriteCategories,
    );

    await ref.child('participants/$userId').set(participant.toMap());
    return participant;
  }

  // Stream real-time room updates
  Stream<RoomModel?> watchRoom(String roomCode) {
    return _roomRef(roomCode).onValue.map((event) {
      final raw = event.snapshot.value;
      if (!event.snapshot.exists || raw is! Map) {
        return null;
      }
      return RoomModel.fromMap(roomCode.trim().toUpperCase(), raw);
    });
  }

  // Update player presence state, avatar light, and bot handover state
  Future<void> updatePlayerPresence({
    required String roomCode,
    required PlayerModel currentPlayer,
    required PlayerPresenceState newPresence,
  }) async {
    final monitorState = PlayerMonitorState(
      playerId: currentPlayer.id,
      nickname: currentPlayer.nickname,
      presenceState: currentPlayer.isAvatarLit
          ? PlayerPresenceState.active
          : PlayerPresenceState.background,
      missedRoundsCount: currentPlayer.missedRoundsCount,
      isBotControlled: currentPlayer.isBot,
    );

    final updatedMonitor = AntiCheatBotLogic.updatePresence(
      current: monitorState,
      newState: newPresence,
    );

    await _roomRef(roomCode).child('participants/${currentPlayer.id}').update({
      'is_avatar_lit': updatedMonitor.isAvatarLit,
      'is_bot': updatedMonitor.isBotControlled,
      'missed_rounds_count': updatedMonitor.missedRoundsCount,
    });
  }

  // Update game phase, active question, and round timer end timestamp
  Future<void> updateRoundPhase({
    required String roomCode,
    required GamePhase phase,
    int? currentRoundIndex,
    String? currentQuestionId,
    String? activeCategory,
    String? activeSubCategory,
    int? phaseEndTimestamp,
  }) async {
    final updates = <String, dynamic>{
      'phase': phase.name,
      if (currentRoundIndex != null) 'current_round_index': currentRoundIndex,
      if (currentQuestionId != null) 'current_question_id': currentQuestionId,
      if (activeCategory != null) 'active_category': activeCategory,
      if (activeSubCategory != null) 'active_sub_category': activeSubCategory,
      if (phaseEndTimestamp != null) 'phase_end_timestamp': phaseEndTimestamp,
    };

    await _roomRef(roomCode).update(updates);
  }

  // Submit a fake answer during the writing phase
  Future<void> submitFakeAnswer({
    required String roomCode,
    required String playerId,
    required String fakeAnswer,
  }) async {
    await _roomRef(roomCode).child('participants/$playerId').update({
      'current_fake_answer': fakeAnswer.trim(),
    });
  }

  // Submit a vote option id during the voting phase
  Future<void> submitVote({
    required String roomCode,
    required String playerId,
    required String optionId,
  }) async {
    await _roomRef(roomCode).child('participants/$playerId').update({
      'current_vote_option_id': optionId,
    });
  }

  // Apply calculated round points and reset temporary round fields
  Future<void> applyRoundResults({
    required String roomCode,
    required RoomModel currentRoom,
    required RoundEvaluationResult evaluation,
    required bool isFinalRound,
  }) async {
    final updates = <String, dynamic>{
      'phase': isFinalRound ? GamePhase.finished.name : GamePhase.results.name,
    };

    for (final entry in currentRoom.participants.entries) {
      final playerId = entry.key;
      final player = entry.value;
      final delta = evaluation.pointsDeltaByPlayer[playerId] ?? 0;
      final participated =
          (player.currentFakeAnswer != null && player.currentFakeAnswer!.trim().isNotEmpty) ||
              (player.currentVoteOptionId != null && player.currentVoteOptionId!.trim().isNotEmpty);

      final updatedMonitor = AntiCheatBotLogic.recordRoundParticipation(
        current: PlayerMonitorState(
          playerId: player.id,
          nickname: player.nickname,
          presenceState: player.isAvatarLit
              ? PlayerPresenceState.active
              : PlayerPresenceState.background,
          missedRoundsCount: player.missedRoundsCount,
          isBotControlled: player.isBot,
        ),
        participatedInRound: player.isSpectator ? true : participated,
      );

      updates['participants/$playerId/score'] = player.score + delta;
      updates['participants/$playerId/is_bot'] = updatedMonitor.isBotControlled;
      updates['participants/$playerId/missed_rounds_count'] =
          updatedMonitor.missedRoundsCount;
      updates['participants/$playerId/current_fake_answer'] = null;
      updates['participants/$playerId/current_vote_option_id'] = null;
    }

    await _roomRef(roomCode).update(updates);
  }
}
