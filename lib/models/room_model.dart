import 'player_model.dart';

enum GamePhase {
  lobby,
  writing,
  voting,
  results,
  finished,
}

class RoomModel {
  final String roomCode;
  final String hostId;
  final GamePhase phase;
  final int currentRoundIndex;
  final int totalRounds;
  final String activeCategory;
  final String? activeSubCategory;
  final String? currentQuestionId;
  final int phaseEndTimestamp;
  final Map<String, PlayerModel> participants;

  const RoomModel({
    required this.roomCode,
    required this.hostId,
    this.phase = GamePhase.lobby,
    this.currentRoundIndex = 0,
    this.totalRounds = 10,
    this.activeCategory = 'general_knowledge',
    this.activeSubCategory,
    this.currentQuestionId,
    this.phaseEndTimestamp = 0,
    this.participants = const {},
  });

  List<PlayerModel> get activePlayers =>
      participants.values.where((p) => !p.isSpectator).toList();

  List<PlayerModel> get spectators =>
      participants.values.where((p) => p.isSpectator).toList();

  Map<String, dynamic> toMap() {
    return {
      'room_code': roomCode,
      'host_id': hostId,
      'phase': phase.name,
      'current_round_index': currentRoundIndex,
      'total_rounds': totalRounds,
      'active_category': activeCategory,
      'active_sub_category': activeSubCategory,
      'current_question_id': currentQuestionId,
      'phase_end_timestamp': phaseEndTimestamp,
      'participants': {
        for (final entry in participants.entries) entry.key: entry.value.toMap(),
      },
    };
  }

  factory RoomModel.fromMap(String roomCode, Map<dynamic, dynamic> map) {
    final phaseStr = (map['phase'] ?? 'lobby').toString();
    final parsedPhase = GamePhase.values.firstWhere(
      (e) => e.name == phaseStr,
      orElse: () => GamePhase.lobby,
    );

    final rawParticipants = map['participants'];
    final parsedParticipants = <String, PlayerModel>{};
    if (rawParticipants is Map) {
      rawParticipants.forEach((key, value) {
        if (value is Map) {
          final id = key.toString();
          parsedParticipants[id] = PlayerModel.fromMap(id, value);
        }
      });
    }

    return RoomModel(
      roomCode: roomCode,
      hostId: (map['host_id'] ?? '').toString(),
      phase: parsedPhase,
      currentRoundIndex: (map['current_round_index'] as num?)?.toInt() ?? 0,
      totalRounds: (map['total_rounds'] as num?)?.toInt() ?? 10,
      activeCategory: (map['active_category'] ?? 'general_knowledge').toString(),
      activeSubCategory: map['active_sub_category']?.toString(),
      currentQuestionId: map['current_question_id']?.toString(),
      phaseEndTimestamp: (map['phase_end_timestamp'] as num?)?.toInt() ?? 0,
      participants: parsedParticipants,
    );
  }
}
