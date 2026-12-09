import 'dart:math';

class FakeSubmission {
  final String authorId;
  final String authorName;
  final String text;
  final bool isFallback;

  FakeSubmission({
    required this.authorId,
    required this.authorName,
    required this.text,
    this.isFallback = false,
  });
}

class VotingOption {
  final String id;
  final String text;
  final bool isCorrect;
  final List<String> authorIds;
  final List<String> authorNames;
  final bool isFallback;

  VotingOption({
    required this.id,
    required this.text,
    required this.isCorrect,
    this.authorIds = const [],
    this.authorNames = const [],
    this.isFallback = false,
  });
}

class FoolEvent {
  final String fooledPlayerId;
  final String fooledPlayerName;
  final String tricksterId;
  final String tricksterName;
  final String fakeText;
  final int pointsAwarded;

  FoolEvent({
    required this.fooledPlayerId,
    required this.fooledPlayerName,
    required this.tricksterId,
    required this.tricksterName,
    required this.fakeText,
    this.pointsAwarded = 1,
  });
}

class RoundEvaluationResult {
  final List<VotingOption> options;
  final Map<String, int> pointsDeltaByPlayer;
  final List<FoolEvent> foolEvents;

  RoundEvaluationResult({
    required this.options,
    required this.pointsDeltaByPlayer,
    required this.foolEvents,
  });
}

class GameRoundLogic {
  static const String correctAnswerWarning =
      'مبروك لقد عثرت على الإجابة الصحيحة، والآن اكتب إجابة خاطئة كي تخدع أصدقاءك';

  /// تطبيع النصوص للمقارنة ومنع تكرار الكذبات المتشابهة
  static String normalizeText(String input) {
    var text = input.trim().toLowerCase();
    // إزالة التشكيل العربي
    text = text.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    // توحيد الألف والهمزات والتاء المربوطة والألف المقصورة
    text = text
        .replaceAll(RegExp(r'[إأآا]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');
    // إزالة المسافات الزائدة وعلامات الترقيم البسيطة
    text = text.replaceAll(RegExp(r'[^\w\s\u0600-\u06FF]'), '');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }

  /// التحقق مما إذا كانت الإجابة المدخلة تطابق الإجابة الصحيحة
  static bool isSameAsCorrectAnswer(String candidate, String correctAnswer) {
    final normCandidate = normalizeText(candidate);
    final normCorrect = normalizeText(correctAnswer);
    if (normCandidate.isEmpty) return false;
    return normCandidate == normCorrect;
  }

  /// بناء قائمة خيارات التصويت (من 4 إلى 6 خيارات: 1 صحيح + 3 إلى 5 خاطئة)
  static List<VotingOption> buildVotingOptions({
    required String correctAnswer,
    required List<FakeSubmission> playerSubmissions,
    required List<String> fallbackFakes,
    Random? random,
  }) {
    final rng = random ?? Random();
    final normCorrect = normalizeText(correctAnswer);

    // 1. دمج الكذبات المتشابهة مع استبعاد أي كذبة تطابق الإجابة الصحيحة
    final Map<String, List<FakeSubmission>> groupedFakes = {};
    for (final sub in playerSubmissions) {
      final cleanText = sub.text.trim();
      final normKey = normalizeText(cleanText);
      if (cleanText.isEmpty || normKey.isEmpty || normKey == normCorrect) {
        continue;
      }
      groupedFakes.putIfAbsent(normKey, () => []).add(sub);
    }

    final List<VotingOption> fakeOptions = [];
    for (final entry in groupedFakes.entries) {
      final subs = entry.value;
      final firstText = subs.first.text.trim();
      fakeOptions.add(
        VotingOption(
          id: 'fake_${fakeOptions.length + 1}',
          text: firstText,
          isCorrect: false,
          authorIds: subs.map((e) => e.authorId).toList(),
          authorNames: subs.map((e) => e.authorName).toList(),
          isFallback: false,
        ),
      );
    }

    // خلط الكذبات ثم الإبقاء على 5 كحد أقصى قبل إضافة الإجابة الصحيحة (ليصبح المجموع 6)
    fakeOptions.shuffle(rng);
    if (fakeOptions.length > 5) {
      fakeOptions.removeRange(5, fakeOptions.length);
    }

    // 2. إكمال الخيارات الخاطئة من fallbackFakes إذا كان العدد أقل من 3
    final usedNorms = <String>{
      normCorrect,
      ...fakeOptions.map((o) => normalizeText(o.text)),
    };

    final shuffledFallbacks = List<String>.from(fallbackFakes)..shuffle(rng);
    for (final fb in shuffledFallbacks) {
      if (fakeOptions.length >= 3) break;
      final cleanFb = fb.trim();
      final normFb = normalizeText(cleanFb);
      if (cleanFb.isEmpty || normFb.isEmpty || usedNorms.contains(normFb)) {
        continue;
      }
      usedNorms.add(normFb);
      fakeOptions.add(
        VotingOption(
          id: 'fallback_${fakeOptions.length + 1}',
          text: cleanFb,
          isCorrect: false,
          authorIds: const [],
          authorNames: const ['النظام'],
          isFallback: true,
        ),
      );
    }

    // 3. إضافة الإجابة الصحيحة وخلط كل الخيارات (الناتج دائماً بين 4 و 6 خيارات)
    final allOptions = <VotingOption>[
      VotingOption(
        id: 'correct_answer',
        text: correctAnswer.trim(),
        isCorrect: true,
      ),
      ...fakeOptions,
    ];

    allOptions.shuffle(rng);
    return allOptions;
  }

  /// حساب النقاط وتفاصيل الخداع بعد انتهاء التصويت
  /// votesByPlayerId: خريطة تربط معرّف اللاعب بمعرّف الخيار الذي صوّت له
  /// playerNamesById: خريطة تربط معرّف اللاعب باسمه المستعار الحالي
  static RoundEvaluationResult evaluateVotes({
    required List<VotingOption> options,
    required Map<String, String> votesByPlayerId,
    required Map<String, String> playerNamesById,
  }) {
    final Map<String, int> pointsDelta = {
      for (final playerId in playerNamesById.keys) playerId: 0,
    };
    final List<FoolEvent> foolEvents = [];

    final Map<String, VotingOption> optionById = {
      for (final opt in options) opt.id: opt,
    };

    votesByPlayerId.forEach((voterId, chosenOptionId) {
      final chosenOption = optionById[chosenOptionId];
      if (chosenOption == null) return;

      final voterName = playerNamesById[voterId] ?? 'لاعب';

      if (chosenOption.isCorrect) {
        pointsDelta[voterId] = (pointsDelta[voterId] ?? 0) + 5;
      } else if (!chosenOption.isFallback && chosenOption.authorIds.isNotEmpty) {
        for (var i = 0; i < chosenOption.authorIds.length; i++) {
          final authorId = chosenOption.authorIds[i];
          // منع احتساب نقطة خداع لنفس الكاتب إذا صوّت لكذبته
          if (authorId == voterId) continue;

          final authorName = i < chosenOption.authorNames.length
              ? chosenOption.authorNames[i]
              : (playerNamesById[authorId] ?? 'لاعب');

          pointsDelta[authorId] = (pointsDelta[authorId] ?? 0) + 1;
          foolEvents.add(
            FoolEvent(
              fooledPlayerId: voterId,
              fooledPlayerName: voterName,
              tricksterId: authorId,
              tricksterName: authorName,
              fakeText: chosenOption.text,
              pointsAwarded: 1,
            ),
          );
        }
      }
    });

    return RoundEvaluationResult(
      options: options,
      pointsDeltaByPlayer: pointsDelta,
      foolEvents: foolEvents,
    );
  }
}
