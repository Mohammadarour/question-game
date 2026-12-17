import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../logic/anti_cheat_bot_logic.dart';
import '../logic/game_round_logic.dart';
import '../models/player_model.dart';
import '../models/room_model.dart';
import '../services/firebase_room_service.dart';
import '../services/question_loader_service.dart';

class GameRoundScreen extends StatefulWidget {
  final String roomCode;
  final String currentUserId;
  final List<QuestionItem> roundQuestions;
  final FirebaseRoomService roomService;

  GameRoundScreen({
    super.key,
    required this.roomCode,
    required this.currentUserId,
    required this.roundQuestions,
    FirebaseRoomService? roomService,
  }) : roomService = roomService ?? FirebaseRoomService();

  @override
  State<GameRoundScreen> createState() => _GameRoundScreenState();
}

class _GameRoundScreenState extends State<GameRoundScreen>
    with WidgetsBindingObserver {
  Timer? _countdownTimer;
  final TextEditingController _fakeAnswerController = TextEditingController();
  String? _selectedOptionId;
  int? _lastSyncedRoundIndex;
  GamePhase? _lastSyncedPhase;
  bool _isSubmitting = false;
  int _expiryHandledTimestamp = 0;
  int _expiryInProgressTimestamp = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _fakeAnswerController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final presence = switch (state) {
      AppLifecycleState.resumed => PlayerPresenceState.active,
      AppLifecycleState.inactive => PlayerPresenceState.inactive,
      AppLifecycleState.paused => PlayerPresenceState.background,
      AppLifecycleState.hidden => PlayerPresenceState.background,
      AppLifecycleState.detached => PlayerPresenceState.disconnected,
    };

    _syncPresence(presence);
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final logicalSize = view.physicalSize / view.devicePixelRatio;
    final isNarrowSplit = logicalSize.width < 520 && logicalSize.height > logicalSize.width;
    if (isNarrowSplit) {
      _syncPresence(PlayerPresenceState.splitScreen);
    }
  }

  Future<void> _syncPresence(PlayerPresenceState newState) async {
    try {
      await widget.roomService.updatePlayerPresence(
        roomCode: widget.roomCode,
        currentPlayer: PlayerModel(
          id: widget.currentUserId,
          nickname: '',
          isAvatarLit: newState == PlayerPresenceState.active,
        ),
        newPresence: newState,
      );
    } catch (_) {
      // Ignore transient presence errors during lifecycle transitions
    }
  }

  QuestionItem? _currentQuestion(RoomModel room) {
    if (widget.roundQuestions.isEmpty) return null;
    final safeIndex =
        room.currentRoundIndex.clamp(0, widget.roundQuestions.length - 1).toInt();
    return widget.roundQuestions[safeIndex];
  }

  void _resetLocalInputsIfNeeded(RoomModel room) {
    if (_lastSyncedRoundIndex != room.currentRoundIndex ||
        _lastSyncedPhase != room.phase) {
      _lastSyncedRoundIndex = room.currentRoundIndex;
      _lastSyncedPhase = room.phase;
      if (room.phase == GamePhase.writing) {
        _fakeAnswerController.clear();
      }
      if (room.phase == GamePhase.voting) {
        _selectedOptionId = null;
      }
    }
  }

  Future<void> _handleSendFakeAnswer() async {
    final text = _fakeAnswerController.text.trim();
    if (text.isEmpty || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.roomService.submitFakeAnswer(
        roomCode: widget.roomCode,
        playerId: widget.currentUserId,
        fakeAnswer: text,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleMoveToVoting(RoomModel room, QuestionItem question) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      // Ensure any player who missed writing gets a bot fallback fake answer
      for (final player in room.activePlayers) {
        final existingFake = player.currentFakeAnswer?.trim() ?? '';
        if (existingFake.isEmpty) {
          final botFake = AntiCheatBotLogic.generateBotFakeAnswer(
            fallbackFakes: question.fallbackFakes,
            correctAnswer: question.correctAnswer,
          );
          await widget.roomService.submitFakeAnswer(
            roomCode: widget.roomCode,
            playerId: player.id,
            fakeAnswer: botFake,
          );
        }
      }

      await widget.roomService.updateRoundPhase(
        roomCode: widget.roomCode,
        phase: GamePhase.voting,
        currentQuestionId: question.id,
        phaseEndTimestamp:
            DateTime.now().millisecondsSinceEpoch + 30 * 1000,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleSendVote(String optionId) async {
    if (_isSubmitting) return;
    setState(() {
      _selectedOptionId = optionId;
      _isSubmitting = true;
    });
    try {
      await widget.roomService.submitVote(
        roomCode: widget.roomCode,
        playerId: widget.currentUserId,
        optionId: optionId,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleEvaluateRound(RoomModel room, QuestionItem question) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final submissions = <FakeSubmission>[];
      for (final player in room.activePlayers) {
        final fakeText = (player.currentFakeAnswer?.trim().isNotEmpty == true)
            ? player.currentFakeAnswer!.trim()
            : AntiCheatBotLogic.generateBotFakeAnswer(
                fallbackFakes: question.fallbackFakes,
                correctAnswer: question.correctAnswer,
              );
        submissions.add(
          FakeSubmission(
            authorId: player.id,
            authorName: player.nickname,
            text: fakeText,
          ),
        );
      }

      final votes = <String, String>{};
      for (final player in room.activePlayers) {
        final voteId = player.currentVoteOptionId;
        if (voteId != null && voteId.isNotEmpty) {
          votes[player.id] = voteId;
        }
      }

      final options = GameRoundLogic.buildVotingOptions(
        correctAnswer: question.correctAnswer,
        playerSubmissions: submissions,
        fallbackFakes: question.fallbackFakes,
        random: Random(_stableHash('${room.roomCode}:${question.id}')),
      );
      final evaluation = GameRoundLogic.evaluateVotes(
        options: options,
        votesByPlayerId: votes,
        playerNamesById: {
          for (final player in room.activePlayers)
            player.id: player.nickname,
        },
      );

      final isFinalRound = (room.currentRoundIndex + 1) >= room.totalRounds;
      await widget.roomService.applyRoundResults(
        roomCode: widget.roomCode,
        currentRoom: room,
        evaluation: evaluation,
        isFinalRound: isFinalRound,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleNextRound(RoomModel room) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final nextIndex = room.currentRoundIndex + 1;
      final nextQuestion = widget.roundQuestions.isNotEmpty
          ? widget.roundQuestions[
              nextIndex.clamp(0, widget.roundQuestions.length - 1).toInt()]
          : null;

      await widget.roomService.updateRoundPhase(
        roomCode: widget.roomCode,
        phase: GamePhase.writing,
        currentRoundIndex: nextIndex,
        currentQuestionId: nextQuestion?.id,
        phaseEndTimestamp:
            DateTime.now().millisecondsSinceEpoch + 30 * 1000,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  int _stableHash(String value) {
    var hash = 0;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash << 5) - hash + codeUnit) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  Future<void> _handleExpiredPhase(
    RoomModel room,
    QuestionItem question,
  ) async {
    try {
      if (room.phase == GamePhase.writing) {
        await _handleMoveToVoting(room, question);
      } else if (room.phase == GamePhase.voting) {
        await _handleEvaluateRound(room, question);
      }
      if (mounted) {
        _expiryHandledTimestamp = room.phaseEndTimestamp;
      }
    } catch (_) {
      if (mounted) {
        _expiryInProgressTimestamp = 0;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('غرفة ${widget.roomCode}'),
          centerTitle: true,
        ),
        body: StreamBuilder<RoomModel?>(
          stream: widget.roomService.watchRoom(widget.roomCode),
          builder: (context, snapshot) {
            final room = snapshot.data;
            if (room == null) {
              return const Center(child: CircularProgressIndicator());
            }

            _resetLocalInputsIfNeeded(room);
            final question = _currentQuestion(room);
            final me = room.participants[widget.currentUserId];
            final isHost = room.hostId == widget.currentUserId;
            final isSpectator = me?.isSpectator ?? true;

            if (question == null) {
              return const Center(
                child: Text('لا توجد أسئلة محمّلة لهذه الجولة حالياً.'),
              );
            }

            if (isHost &&
                room.phaseEndTimestamp > 0 &&
                DateTime.now().millisecondsSinceEpoch >=
                    room.phaseEndTimestamp &&
                _expiryHandledTimestamp != room.phaseEndTimestamp &&
                _expiryInProgressTimestamp != room.phaseEndTimestamp &&
                (room.phase == GamePhase.writing ||
                    room.phase == GamePhase.voting)) {
              _expiryInProgressTimestamp = room.phaseEndTimestamp;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _handleExpiredPhase(room, question);
              });
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTopBar(room, question, isSpectator),
                  const SizedBox(height: 16),
                  _buildQuestionCard(question),
                  const SizedBox(height: 16),
                  if (room.phase == GamePhase.lobby)
                    _buildLobbyWaitingCard(room, question, isHost),
                  if (room.phase == GamePhase.writing)
                    _buildWritingCard(room, question, isHost, isSpectator),
                  if (room.phase == GamePhase.voting)
                    _buildVotingCard(room, question, isHost, isSpectator),
                  if (room.phase == GamePhase.results || room.phase == GamePhase.finished)
                    _buildResultsCard(room, question, isHost),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(RoomModel room, QuestionItem question, bool isSpectator) {
    final remainingSeconds = room.phaseEndTimestamp == 0
        ? 0
        : ((room.phaseEndTimestamp -
                    DateTime.now().millisecondsSinceEpoch) /
                1000)
            .ceil()
            .clamp(0, 99);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('الجولة ${room.currentRoundIndex + 1} / ${room.totalRounds}'),
            Text('المرحلة: ${room.phase.name}'),
            if (room.phase == GamePhase.writing ||
                room.phase == GamePhase.voting)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: remainingSeconds <= 10
                      ? Colors.red.shade50
                      : Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'الوقت: $remainingSeconds ث',
                  style: TextStyle(
                    color: remainingSeconds <= 10
                        ? Colors.red
                        : Colors.indigo,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            Text(isSpectator ? 'مشاهد' : 'لاعب'),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionCard(QuestionItem question) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'المستوى: ${question.difficulty}  |  ${question.category}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Text(
              question.question,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLobbyWaitingCard(RoomModel room, QuestionItem question, bool isHost) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text('بانتظار بدء الجولة الأولى...'),
            const SizedBox(height: 12),
            if (isHost)
              FilledButton(
                onPressed: _isSubmitting
                    ? null
                    : () => widget.roomService.updateRoundPhase(
                          roomCode: widget.roomCode,
                          phase: GamePhase.writing,
                          currentRoundIndex: 0,
                          currentQuestionId: question.id,
                          phaseEndTimestamp:
                              DateTime.now().millisecondsSinceEpoch + 30 * 1000,
                        ),
                child: const Text('بدء الجولة الأولى (كتابة الإجابات الوهمية)'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWritingCard(
    RoomModel room,
    QuestionItem question,
    bool isHost,
    bool isSpectator,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اكتب إجابة وهمية مقنعة لخداع بقية اللاعبين:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (!isSpectator) ...[
              TextField(
                controller: _fakeAnswerController,
                decoration: const InputDecoration(
                  hintText: 'اكتب كذبتك هنا...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _handleSendFakeAnswer,
                child: const Text('إرسال الإجابة الوهمية'),
              ),
            ] else
              const Text('أنت في مقعد المشاهدة؛ يمكنك متابعة مجريات الجولة.'),
            const SizedBox(height: 12),
            if (isHost)
              FilledButton(
                onPressed: _isSubmitting
                    ? null
                    : () => _handleMoveToVoting(room, question),
                child: const Text('الانتقال إلى مرحلة التصويت'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVotingCard(
    RoomModel room,
    QuestionItem question,
    bool isHost,
    bool isSpectator,
  ) {
    final submissions = room.activePlayers
        .map(
          (p) => FakeSubmission(
            authorId: p.id,
            authorName: p.nickname,
            text: (p.currentFakeAnswer?.trim().isNotEmpty == true)
                ? p.currentFakeAnswer!.trim()
                : AntiCheatBotLogic.generateBotFakeAnswer(
                    fallbackFakes: question.fallbackFakes,
                    correctAnswer: question.correctAnswer,
                  ),
          ),
        )
        .toList();

    final options = GameRoundLogic.buildVotingOptions(
      correctAnswer: question.correctAnswer,
      playerSubmissions: submissions,
      fallbackFakes: question.fallbackFakes,
      random: Random(_stableHash('${room.roomCode}:${question.id}')),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اختر الإجابة الصحيحة من بين الخيارات:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...options.map(
              (opt) => RadioListTile<String>(
                value: opt.id,
                groupValue: _selectedOptionId,
                onChanged: isSpectator || _isSubmitting
                    ? null
                    : (val) {
                        if (val != null) _handleSendVote(val);
                      },
                title: Text(opt.text),
              ),
            ),
            const SizedBox(height: 12),
            if (isHost)
              FilledButton(
                onPressed: _isSubmitting
                    ? null
                    : () => _handleEvaluateRound(room, question),
                child: const Text('إنهاء التصويت وحساب النتائج'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsCard(RoomModel room, QuestionItem question, bool isHost) {
    final sortedPlayers = List<PlayerModel>.from(room.activePlayers)
      ..sort((a, b) => b.score.compareTo(a.score));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الإجابة الصحيحة: ${question.correctAnswer}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'ترتيب النقاط:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            ...sortedPlayers.map(
              (p) => ListTile(
                dense: true,
                leading: Icon(
                  p.isAvatarLit ? Icons.circle : Icons.circle_outlined,
                  size: 14,
                  color: p.isAvatarLit ? Colors.green : Colors.grey,
                ),
                title: Text('${p.nickname}${p.isBot ? ' [بوت]' : ''}'),
                trailing: Text(
                  '${p.score} نقطة',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (isHost && room.phase == GamePhase.results)
              FilledButton(
                onPressed: _isSubmitting ? null : () => _handleNextRound(room),
                child: const Text('الجولة التالية'),
              ),
            if (room.phase == GamePhase.finished)
              const Center(
                child: Text(
                  'انتهت جميع الجولات! مبروك للفائز.',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
