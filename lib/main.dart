import 'package:flutter/material.dart';
import 'screens/game_round_screen.dart';
import 'screens/lobby_screen.dart';
import 'services/firebase_room_service.dart';
import 'services/question_loader_service.dart';

const String kQuestionsAssetPath = 'assets/questions/questions.json';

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
  final String _currentUserId = 'user_${DateTime.now().millisecondsSinceEpoch}';
  final FirebaseRoomService _roomService = FirebaseRoomService();
  final QuestionLoaderService _questionLoader = QuestionLoaderService();

  List<QuestionItem> _questionsPool = const [];
  bool _isLoadingQuestions = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadInitialQuestions();
  }

  Future<void> _loadInitialQuestions() async {
    setState(() {
      _isLoadingQuestions = true;
      _loadError = null;
    });

    try {
      final loaded =
          await _questionLoader.loadQuestionsFromAsset(kQuestionsAssetPath);
      if (!mounted) return;
      setState(() {
        _questionsPool = loaded;
        _isLoadingQuestions = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _questionsPool = const [];
        _loadError = e.toString();
        _isLoadingQuestions = false;
      });
    }
  }

  void _handleEnterGameRoom(BuildContext context, String roomCode) {
    final selectedQuestions = _questionLoader.selectBalancedQuestions(
      pool: _questionsPool,
      count: 10,
      playerId: _currentUserId,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameRoundScreen(
          roomCode: roomCode,
          currentUserId: _currentUserId,
          roundQuestions: selectedQuestions,
          roomService: _roomService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingQuestions) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'تعذر تحميل ملف الأسئلة:\n$_loadError',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _loadInitialQuestions,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LobbyScreen(
      currentUserId: _currentUserId,
      roomService: _roomService,
      onEnterGameRoom: (String roomCode) =>
          _handleEnterGameRoom(context, roomCode),
    );
  }
}
