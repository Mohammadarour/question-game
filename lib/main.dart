import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'screens/game_round_screen.dart';
import 'screens/lobby_screen.dart';
import 'services/firebase_room_service.dart';
import 'services/question_loader_service.dart';

const String kQuestionsAssetPath = 'assets/questions/questions.json';
bool kFirebaseInitialized = false;
String? kFirebaseInitializationError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyBzXpxaqThgI-aoBP5AWCK1hfpPrJ-iPKo',
        appId: '1:73554855981:android:62051942474c611ad790a4',
        messagingSenderId: '73554855981',
        projectId: 'question-game-333ea',
        databaseURL:
            'https://question-game-333ea-default-rtdb.firebaseio.com',
        storageBucket: 'question-game-333ea.firebasestorage.app',
      ),
    );
    await FirebaseAuth.instance.signInAnonymously();
    kFirebaseInitialized = true;
  } catch (error) {
    kFirebaseInitialized = false;
    kFirebaseInitializationError = error.toString();
  }
  runApp(const KallikTriviaApp());
}

class KallikTriviaApp extends StatelessWidget {
  const KallikTriviaApp({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kFirebaseInitialized) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          useMaterial3: true,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_off, size: 56),
                    SizedBox(height: 16),
                    Text(
                      'Firebase غير جاهز',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'تعذر تهيئة Firebase:\n$kFirebaseInitializationError',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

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
  final String _currentUserId = FirebaseAuth.instance.currentUser!.uid;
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
