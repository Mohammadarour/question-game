import 'dart:math';

enum PlayerPresenceState {
  active,
  background,
  inactive,
  splitScreen,
  disconnected,
}

class PlayerMonitorState {
  final String playerId;
  final String nickname;
  final PlayerPresenceState presenceState;
  final int missedRoundsCount;
  final bool isBotControlled;

  const PlayerMonitorState({
    required this.playerId,
    required this.nickname,
    this.presenceState = PlayerPresenceState.active,
    this.missedRoundsCount = 0,
    this.isBotControlled = false,
  });

  // Avatar light stays on only when the player is actively on screen
  bool get isAvatarLit => presenceState == PlayerPresenceState.active;

  PlayerMonitorState copyWith({
    String? playerId,
    String? nickname,
    PlayerPresenceState? presenceState,
    int? missedRoundsCount,
    bool? isBotControlled,
  }) {
    return PlayerMonitorState(
      playerId: playerId ?? this.playerId,
      nickname: nickname ?? this.nickname,
      presenceState: presenceState ?? this.presenceState,
      missedRoundsCount: missedRoundsCount ?? this.missedRoundsCount,
      isBotControlled: isBotControlled ?? this.isBotControlled,
    );
  }
}

class AntiCheatBotLogic {
  static const int maxMissedRoundsBeforeBot = 2;

  // Update presence state and avatar glow when app or split-screen state changes
  static PlayerMonitorState updatePresence({
    required PlayerMonitorState current,
    required PlayerPresenceState newState,
  }) {
    final bool returningActive = newState == PlayerPresenceState.active;

    return current.copyWith(
      presenceState: newState,
      isBotControlled: returningActive ? false : current.isBotControlled,
      missedRoundsCount: returningActive ? 0 : current.missedRoundsCount,
    );
  }

  // Track round participation and hand over seat to bot after 2 missed rounds
  static PlayerMonitorState recordRoundParticipation({
    required PlayerMonitorState current,
    required bool participatedInRound,
  }) {
    if (participatedInRound) {
      return current.copyWith(
        missedRoundsCount: 0,
        isBotControlled: false,
        presenceState: PlayerPresenceState.active,
      );
    }

    final int updatedMissed = current.missedRoundsCount + 1;
    final bool shouldHandOverToBot =
        updatedMissed >= maxMissedRoundsBeforeBot || current.isBotControlled;

    return current.copyWith(
      missedRoundsCount: updatedMissed,
      isBotControlled: shouldHandOverToBot,
    );
  }

  // Generate a fallback fake answer when a bot controls the seat
  static String generateBotFakeAnswer({
    required List<String> fallbackFakes,
    required String correctAnswer,
    Set<String>? alreadyUsedAnswers,
    Random? random,
  }) {
    final rng = random ?? Random();
    final used = <String>{
      correctAnswer.trim().toLowerCase(),
      ...?alreadyUsedAnswers?.map((e) => e.trim().toLowerCase()),
    };

    final candidates = fallbackFakes
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !used.contains(e.toLowerCase()))
        .toList();

    if (candidates.isNotEmpty) {
      return candidates[rng.nextInt(candidates.length)];
    }

    return 'خيار بديل';
  }

  // Pick a vote option for the bot without voting for its own fake if avoidable
  static String? chooseBotVoteOptionId({
    required List<String> availableOptionIds,
    String? ownFakeOptionId,
    Random? random,
  }) {
    final rng = random ?? Random();
    final filtered = availableOptionIds
        .where((id) => id != ownFakeOptionId)
        .toList();

    if (filtered.isNotEmpty) {
      return filtered[rng.nextInt(filtered.length)];
    }

    if (availableOptionIds.isNotEmpty) {
      return availableOptionIds[rng.nextInt(availableOptionIds.length)];
    }

    return null;
  }
}
 
