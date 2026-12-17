import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';

class QuestionItem {
  final String id;
  final String category;
  final String? subCategory;
  final String difficulty;
  final String question;
  final String correctAnswer;
  final List<String> fallbackFakes;

  const QuestionItem({
    required this.id,
    required this.category,
    this.subCategory,
    required this.difficulty,
    required this.question,
    required this.correctAnswer,
    this.fallbackFakes = const [],
  });

  static String _cleanText(dynamic value) {
    final raw = (value ?? '').toString().trim();
    return raw.replaceFirst(RegExp(r'^[,،]\s*'), '').replaceFirst(RegExp(r'\s*[,،]$'), '').trim();
  }

  factory QuestionItem.fromJson(Map<String, dynamic> json) {
    final cleanQuestion = _cleanText(json['question']);
    final difficulty = (json['difficulty'] ?? 'medium').toString().trim().toLowerCase();
    final category = (json['category'] ?? 'general_knowledge').toString().trim();

    if (json['options'] is List) {
      final rawOptions = (json['options'] as List)
          .map(_cleanText)
          .where((item) => item.isNotEmpty)
          .toList();

      final rawIndex = json['correctIndex'];
      final parsedIndex = rawIndex is int
          ? rawIndex
          : int.tryParse(rawIndex?.toString() ?? '') ?? 0;

      final safeIndex = rawOptions.isEmpty
          ? 0
          : parsedIndex.clamp(0, rawOptions.length - 1).toInt();

      final correct = rawOptions.isNotEmpty
          ? rawOptions[safeIndex]
          : _cleanText(json['correct_answer']);

      final fakes = <String>[];
      for (var i = 0; i < rawOptions.length; i++) {
        if (i != safeIndex) {
          fakes.add(rawOptions[i]);
        }
      }

      if (fakes.isEmpty && json['fallback_fakes'] is List) {
        fakes.addAll(
          (json['fallback_fakes'] as List)
              .map(_cleanText)
              .where((item) => item.isNotEmpty && item != correct),
        );
      }

      return QuestionItem(
        id: (json['id'] ?? '').toString().trim(),
        category: category,
        subCategory: json['sub_category']?.toString(),
        difficulty: difficulty,
        question: cleanQuestion,
        correctAnswer: correct,
        fallbackFakes: fakes,
      );
    }

    final correct = _cleanText(json['correct_answer']);
    final fakes = (json['fallback_fakes'] as List?)
            ?.map(_cleanText)
            .where((item) => item.isNotEmpty && item != correct)
            .toList() ??
        const [];

    return QuestionItem(
      id: (json['id'] ?? '').toString().trim(),
      category: category,
      subCategory: json['sub_category']?.toString(),
      difficulty: difficulty,
      question: cleanQuestion,
      correctAnswer: correct,
      fallbackFakes: fakes,
    );
  }
}

class QuestionLoaderService {
  static const int historyWindowSize = 250;

  final Map<String, List<QuestionItem>> _cacheByKey = {};
  final Map<String, List<String>> _historyByPlayer = {};

  Future<List<QuestionItem>> loadQuestionsFromAsset(String assetPath) async {
    if (_cacheByKey.containsKey(assetPath)) {
      return _cacheByKey[assetPath]!;
    }

    final rawString = await rootBundle.loadString(assetPath);
    final decoded = jsonDecode(rawString);

    final List<dynamic> list = decoded is List
        ? decoded
        : (decoded is Map && decoded['questions'] is List
            ? decoded['questions'] as List
            : const []);

    final items = list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .map(QuestionItem.fromJson)
        .where((q) => q.id.isNotEmpty && q.question.isNotEmpty && q.correctAnswer.isNotEmpty)
        .toList();

    _cacheByKey[assetPath] = items;
    return items;
  }

  void recordShownQuestions({
    required String playerId,
    required Iterable<String> questionIds,
  }) {
    final history = _historyByPlayer.putIfAbsent(playerId, () => <String>[]);
    for (final id in questionIds) {
      history.remove(id);
      history.add(id);
      while (history.length > historyWindowSize) {
        history.removeAt(0);
      }
    }
  }

  List<QuestionItem> selectBalancedQuestions({
    required List<QuestionItem> pool,
    required int count,
    String? playerId,
    Random? random,
  }) {
    if (pool.isEmpty || count <= 0) return const [];

    final rng = random ?? Random();
    final blockedIds = playerId != null
        ? (_historyByPlayer[playerId] ?? const <String>[]).toSet()
        : const <String>{};

    final freshPool = pool.where((q) => !blockedIds.contains(q.id)).toList();
    final effectivePool = freshPool.length >= count ? freshPool : List<QuestionItem>.from(pool);

    final easy = effectivePool.where((q) => q.difficulty == 'easy').toList()..shuffle(rng);
    final medium = effectivePool.where((q) => q.difficulty == 'medium').toList()..shuffle(rng);
    final hard = effectivePool.where((q) => q.difficulty == 'hard').toList()..shuffle(rng);

    final targetPerTier = (count / 3).floor();
    final selected = <QuestionItem>[];

    void takeFrom(List<QuestionItem> source, int n) {
      for (var i = 0; i < n && source.isNotEmpty && selected.length < count; i++) {
        selected.add(source.removeAt(0));
      }
    }

    takeFrom(easy, targetPerTier);
    takeFrom(medium, targetPerTier);
    takeFrom(hard, targetPerTier);

    final remaining = [...easy, ...medium, ...hard]..shuffle(rng);
    while (selected.length < count && remaining.isNotEmpty) {
      selected.add(remaining.removeAt(0));
    }

    selected.shuffle(rng);
    if (playerId != null) {
      recordShownQuestions(
        playerId: playerId,
        questionIds: selected.map((q) => q.id),
      );
    }

    return selected;
  }
}
