import 'package:flutter/material.dart';
import 'screens/game_round_screen.dart';
import 'screens/lobby_screen.dart';
import 'services/firebase_room_service.dart';
import 'services/question_loader_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KallikTriviaApp());
}

class KallikTriviaApp extends StatelessWidget {
  const KallikTriviaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kallik Trivia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const RootFlowScreen(),
    );
  }
}

class RootFlowScreen extends StatefulWidget {
  const RootFlowScreen({super.key});

  @override
  State<RootFlowScreen> createState() => _RootFlowScreenState();
}

class _RootFlowScreenState extends State<RootFlowScreen> {
  final String _currentUserId =
      'user_${DateTime.now().millisecondsSinceEpoch}';
  final FirebaseRoomService _roomService = FirebaseRoomService();
  final QuestionLoaderService _questionLoader = QuestionLoaderService();

  String? _activeRoomCode;
  List<QuestionItem> _loadedQuestions = const [];
  bool _isLoadingQuestions = false;

  Future<void> _openGameRoom(String roomCode) async {
    setState(() => _isLoadingQuestions = true);
    try {
      // Load default questions if available, or keep empty list until JSONs are added
      final questions = await _questionLoader.loadQuestionsFromAsset(
        'assets/questions/general_knowledge.json',
      );
      if (!mounted) return;
      setState(() {
        _loadedQuestions = questions;
        _activeRoomCode = roomCode;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadedQuestions = const [];
        _activeRoomCode = roomCode;
      });
    } finally {
      if (mounted) setState(() => _isLoadingQuestions = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingQuestions) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_activeRoomCode != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            setState(() => _activeRoomCode = null);
          }
        },
        child: GameRoundScreen(
          roomCode: _activeRoomCode!,
          currentUserId: _currentUserId,
          roundQuestions: _loadedQuestions,
          roomService: _roomService,
        ),
      );
    }

    return LobbyScreen(
      currentUserId: _currentUserId,
      roomService: _roomService,
      onEnterGameRoom: _openGameRoom,
    );
  }
}
