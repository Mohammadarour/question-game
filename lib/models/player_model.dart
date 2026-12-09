enum ParticipantRole {
  player,
  spectator,
}

class PlayerModel {
  final String id;
  final String nickname;
  final ParticipantRole role;
  final int score;
  final bool isHost;
  final bool isBot;
  final bool isAvatarLit;
  final int missedRoundsCount;
  final List<String> favoriteCategories;
  final String? currentFakeAnswer;
  final String? currentVoteOptionId;

  const PlayerModel({
    required this.id,
    required this.nickname,
    this.role = ParticipantRole.player,
    this.score = 0,
    this.isHost = false,
    this.isBot = false,
    this.isAvatarLit = true,
    this.missedRoundsCount = 0,
    this.favoriteCategories = const [],
    this.currentFakeAnswer,
    this.currentVoteOptionId,
  });

  bool get isSpectator => role == ParticipantRole.spectator;

  PlayerModel copyWith({
    String? id,
    String? nickname,
    ParticipantRole? role,
    int? score,
    bool? isHost,
    bool? isBot,
    bool? isAvatarLit,
    int? missedRoundsCount,
    List<String>? favoriteCategories,
    String? currentFakeAnswer,
    String? currentVoteOptionId,
  }) {
    return PlayerModel(
      id: id ?? this.id,
      nickname: nickname ?? this.nickname,
      role: role ?? this.role,
      score: score ?? this.score,
      isHost: isHost ?? this.isHost,
      isBot: isBot ?? this.isBot,
      isAvatarLit: isAvatarLit ?? this.isAvatarLit,
      missedRoundsCount: missedRoundsCount ?? this.missedRoundsCount,
      favoriteCategories: favoriteCategories ?? this.favoriteCategories,
      currentFakeAnswer: currentFakeAnswer ?? this.currentFakeAnswer,
      currentVoteOptionId: currentVoteOptionId ?? this.currentVoteOptionId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nickname': nickname,
      'role': role.name,
      'score': score,
      'is_host': isHost,
      'is_bot': isBot,
      'is_avatar_lit': isAvatarLit,
      'missed_rounds_count': missedRoundsCount,
      'favorite_categories': favoriteCategories,
      'current_fake_answer': currentFakeAnswer,
      'current_vote_option_id': currentVoteOptionId,
    };
  }

  factory PlayerModel.fromMap(String id, Map<dynamic, dynamic> map) {
    final roleStr = (map['role'] ?? 'player').toString();
    final parsedRole = roleStr == 'spectator'
        ? ParticipantRole.spectator
        : ParticipantRole.player;

    final rawFavs = map['favorite_categories'];
    final favList = rawFavs is List
        ? rawFavs.map((e) => e.toString()).toList()
        : <String>[];

    return PlayerModel(
      id: id,
      nickname: (map['nickname'] ?? 'لاعب').toString(),
      role: parsedRole,
      score: (map['score'] as num?)?.toInt() ?? 0,
      isHost: map['is_host'] == true,
      isBot: map['is_bot'] == true,
      isAvatarLit: map['is_avatar_lit'] != false,
      missedRoundsCount: (map['missed_rounds_count'] as num?)?.toInt() ?? 0,
      favoriteCategories: favList,
      currentFakeAnswer: map['current_fake_answer']?.toString(),
      currentVoteOptionId: map['current_vote_option_id']?.toString(),
    );
  }
}
