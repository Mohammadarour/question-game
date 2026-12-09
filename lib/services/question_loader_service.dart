import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';

class QuestionItem {
  final String id;
  final String category;
  final String subCategory;
  final String difficulty; // easy, medium, hard
  final String question;
  final String correctAnswer;
  final List<String> fallbackFakes;
  final String? imageUrl;

  const QuestionItem({
    required this.id,
    required this.category,
    required this.subCategory,
    required this.difficulty,
    required this.question,
    required this.correctAnswer,
    this.fallbackFakes = const [],
    this.imageUrl,
  });

  factory QuestionItem.fromJson(Map<String, dynamic> json) {
    final rawFallbacks = json['fallback_fakes'];
    final fallbacks = rawFallbacks is List
        ? rawFallbacks.map((e) => e.toString()).toList()
        : <String>[];

    return QuestionItem(
      id: (json['id'] ?? '').toString(),
      category: (json['category'] ?? 'general_knowledge').toString(),
      subCategory: (json['sub_category'] ?? 'general').toString(),
      difficulty: (json['difficulty'] ?? 'medium').toString().toLowerCase(),
      question: (json['question'] ?? '').toString(),
      correctAnswer: (json['correct_answer'] ?? '').toString(),
      fallbackFakes: fallbacks,
      imageUrl: json['image_url']?.toString(),
    );
  }
}

// Tracks per-player seen question IDs with a sliding window to prevent repeats
class PlayerQuestionHistory {
  final String playerId;
  final int maxWindowSize;
  final List<String> _recentIds;

  PlayerQuestionHistory({
    required this.playerId,
    this.maxWindowSize = 250,
    List<String>? initialIds,
  }) : _recentIds = initialIds != null ? List<String>.from(initialIds) : <String>[];

  Set<String> get recentIdsSet => _recentIds.toSet();
  List<String> get recentIdsList => List<String>.unmodifiable(_recentIds);

  void recordPlayedQuestions(Iterable<String> questionIds) {
    for (final id in questionIds) {
      final cleanId = id.trim();
      if (cleanId.isEmpty) continue;
      _recentIds.remove(cleanId);
      _recentIds.add(cleanId);
    }
    while (_recentIds.length > maxWindowSize) {
      _recentIds.removeAt(0);
    }
  }

  Map<String, dynamic> toJson() => {
        'player_id': playerId,
        'max_window_size': maxWindowSize,
        'recent_question_ids': _recentIds,
      };

  factory PlayerQuestionHistory.fromJson(Map<String, dynamic> json) {
    final raw = json['recent_question_ids'];
    final ids = raw is List ? raw.map((e) => e.toString()).toList() : <String>[];
    return PlayerQuestionHistory(
      playerId: (json['player_id'] ?? '').toString(),
      maxWindowSize: (json['max_window_size'] as int?) ?? 250,
      initialIds: ids,
    );
  }
}

class QuestionLoaderService {
  final Map<String, List<QuestionItem>> _assetCache = {};

  String resolveAssetPath({
    required String category,
    String? subCategory,
  }) {
    final cleanCategory = category.trim().toLowerCase();
    final cleanSub = (subCategory ?? '').trim().toLowerCase();

    if (cleanCategory == 'general_knowledge' || cleanCategory == 'general') {
      return 'assets/questions/general_knowledge.json';
    }

    if (cleanSub.isNotEmpty && cleanSub != 'general') {
      return 'assets/questions/$cleanCategory/$cleanSub.json';
    }

    return 'assets/questions/$cleanCategory.json';
  }

  Future<List<QuestionItem>> loadQuestionsFromAsset(String assetPath) async {
    if (_assetCache.containsKey(assetPath)) {
      return _assetCache[assetPath]!;
    }

    final rawString = await rootBundle.loadString(assetPath);
    final decoded = jsonDecode(rawString);

    final List<dynamic> listData;
    if (decoded is List) {
      listData = decoded;
    } else if (decoded is Map<String, dynamic> && decoded['questions'] is List) {
      listData = decoded['questions'] as List<dynamic>;
    } else {
      throw FormatException('Unsupported JSON structure in $assetPath');
    }

    final items = listData
        .whereType>()
        .map(QuestionItem.fromJson)
        .where((q) => q.id.isNotEmpty && q.question.isNotEmpty && q.correctAnswer.isNotEmpty)
        .toList();

    _assetCache[assetPath] = items;
    return items;
  }

  // Selects balanced questions (~30% easy, ~30% medium, ~30% hard)
  // prioritizing questions not recently seen by the player(s)
  List<QuestionItem> selectBalancedQuestions({
    required List<QuestionItem> pool,
    required int count,
    Set<String> excludedQuestionIds = const {},
    Random? random,
  }) {
    if (count <= 0 || pool.isEmpty) return const [];

    final rng = random ?? Random();

    final unseenPool = pool
        .where((q) => !excludedQuestionIds.contains(q.id))
        .toList();
    final seenPool = pool
        .where((q) => excludedQuestionIds.contains(q.id))
        .toList()
      ..shuffle(rng);

    final selected = <QuestionItem>[];
    final selectedIds = <String>{};

    final targetEasy = (count * 0.3).round();
    final targetMedium = (count * 0.3).round();
    final targetHard = max(0, count - targetEasy - targetMedium);

    void takeBalancedFrom(List<QuestionItem> source) {
      final easy = source.where((q) => q.difficulty == 'easy').toList()..shuffle(rng);
      final medium = source.where((q) => q.difficulty == 'medium').toList()..shuffle(rng);
      final hard = source.where((q) => q.difficulty == 'hard').toList()..shuffle(rng);

      int neededEasy = targetEasy;
      int neededMedium = targetMedium;
      int neededHard = targetHard;

      void pickFromBucket(List<QuestionItem> bucket, int Function() getNeed, void Function(int) setNeed) {
        for (final item in bucket) {
          if (selected.length >= count || getNeed() <= 0) break;
          if (selectedIds.add(item.id)) {
            selected.add(item);
            setNeed(getNeed() - 1);
          }
        }
      }

      pickFromBucket(easy, () => neededEasy, (v) => neededEasy = v);
      pickFromBucket(medium, () => neededMedium, (v) => neededMedium = v);
      pickFromBucket(hard, () => neededHard, (v) => neededHard = v);

      // Fill remaining slots from the same pool if one difficulty bucket ran short
      final fallbackList = <QuestionItem>[...easy, ...medium, ...hard]..shuffle(rng);
      for (final item in fallbackList) {
        if (selected.length >= count) break;
        if (selectedIds.add(item.id)) {
          selected.add(item);
        }
      }
    }

    // 1. Prefer fresh (unseen) questions first while keeping the 30/30/30 balance
    takeBalancedFrom(unseenPool);

    // 2. Only if unseen questions are not enough, recycle previously seen ones
    if (selected.length < count) {
      final remainingSeen = seenPool.where((q) => !selectedIds.contains(q.id)).toList();
      takeBalancedFrom(remainingSeen);
    }

    selected.shuffle(rng);
    return selected.take(count).toList();
  }

  void clearCache() {
    _assetCache.clear();
  }
}
