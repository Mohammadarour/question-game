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
      'مبروك إجابتك صحيحة، أكتب إجابة أخرى للخداع';

  static const String _arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  static const String _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

  static const Map<String, String> _numberWords = {
    'الاول': '1',
    'اول': '1',
    'واحد': '1',
    'الواحدة': '1',
    'واحدة': '1',
    'واحده': '1',
    'الثاني': '2',
    'ثاني': '2',
    'اثنان': '2',
    'اثنين': '2',
    'الثانية': '2',
    'الثانيه': '2',
    'اثنتين': '2',
    'الثالث': '3',
    'ثالث': '3',
    'ثلاثة': '3',
    'ثلاثه': '3',
    'ثلاث': '3',
    'الثالثة': '3',
    'الثالثه': '3',
    'الرابع': '4',
    'رابع': '4',
    'اربعة': '4',
    'اربعه': '4',
    'اربع': '4',
    'الرابعة': '4',
    'الرابعه': '4',
    'الخامس': '5',
    'خامس': '5',
    'خمسة': '5',
    'خمسه': '5',
    'خمس': '5',
    'الخامسة': '5',
    'الخامسه': '5',
    'السادس': '6',
    'سادس': '6',
    'ستة': '6',
    'سته': '6',
    'ست': '6',
    'السادسة': '6',
    'السادسه': '6',
    'السابع': '7',
    'سابع': '7',
    'سبعة': '7',
    'سبعه': '7',
    'سبع': '7',
    'السابعة': '7',
    'السابعه': '7',
    'الثامن': '8',
    'ثامن': '8',
    'ثمانية': '8',
    'ثمانيه': '8',
    'ثماني': '8',
    'ثمان': '8',
    'الثامنة': '8',
    'الثامنه': '8',
    'ثامنة': '8',
    'ثامنه': '8',
    'التاسع': '9',
    'تاسع': '9',
    'تسعة': '9',
    'تسعه': '9',
    'تسع': '9',
    'التاسعة': '9',
    'التاسعه': '9',
    'العاشر': '10',
    'عاشر': '10',
    'عشرة': '10',
    'عشره': '10',
    'عشر': '10',
    'العاشرة': '10',
    'العاشره': '10',
  };

  static const Set<String> _fillerWords = {
    'عام',
    'سنه',
    'السنه',
    'في',
    'يوم',
    'شهر',
    'بن',
    'ابن',
    'ابو',
    'أبو',
  };

  /// تطبيع النصوص للمقارنة ومنع تكرار الكذبات المتشابهة
  static String normalizeText(String input) {
    var text = input.trim().toLowerCase();

    // 1) تحويل الأرقام العربية والفارسية إلى لاتينية
    for (var i = 0; i < 10; i++) {
      text = text.replaceAll(_arabicDigits[i], '$i');
      text = text.replaceAll(_persianDigits[i], '$i');
    }

    // 2) إزالة التشكيل العربي والتطويل والمحارف الخفية
    text = text.replaceAll(
      RegExp(r'[\u064B-\u065F\u0670\u0640\u200e\u200f\u202a-\u202e\u2066-\u2069]'),
      '',
    );

    // 3) توحيد الألف والهمزات والتاء المربوطة والألف المقصورة
    text = text
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');

    // 4) إزالة علامات الترقيم والرموز
    text = text.replaceAll(RegExp(r'''[؟?!.,،:;()\[\]{}"'\-_/\\]'''), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();

    // 5) معالجة الاختصارات
    text = text.replaceAll('هجريه', 'هجري');
    text = text.replaceAll('ميلاديه', 'ميلادي');

    // 6) تقسيم وتنظيف الكلمات
    final rawTokens = text
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final cleaned = <String>[];

    for (var token in rawTokens) {
      if (_fillerWords.contains(token)) continue;

      String mapped;
      if (_numberWords.containsKey(token)) {
        mapped = _numberWords[token]!;
      } else if (token.startsWith('ال') && token.length > 2) {
        final stripped = token.substring(2);
        if (_fillerWords.contains(stripped)) continue;
        mapped = _numberWords[stripped] ?? stripped;
      } else {
        mapped = token;
      }

      if (mapped.isNotEmpty) {
        if (cleaned.isNotEmpty && cleaned.last == mapped) continue;
        cleaned.add(mapped);
      }
    }

    return cleaned.join(' ').trim();
  }

  static String _compact(String s) => s.replaceAll(' ', '');

  static List<String> _toAcceptedList(Object correctOrList) {
    if (correctOrList is List) {
      return correctOrList
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final single = correctOrList.toString().trim();
    return single.isEmpty ? const [] : [single];
  }

  /// التحقق مما إذا كانت الإجابة المدخلة تطابق أي إجابة صحيحة مقبولة
  static bool isSameAsCorrectAnswer(String candidate, Object correctAnswer) {
    final acceptedList = _toAcceptedList(correctAnswer);
    if (acceptedList.isEmpty) return false;

    final normCandidate = normalizeText(candidate);
    if (normCandidate.isEmpty) return false;

    final compactCandidate = _compact(normCandidate);
    if (compactCandidate.isEmpty) return false;

    final candidateTokens = normCandidate
        .split(' ')
        .where((e) => e.isNotEmpty)
        .toSet();

    for (final accepted in acceptedList) {
      final normAccepted = normalizeText(accepted);
      if (normAccepted.isEmpty) continue;

      final compactAccepted = _compact(normAccepted);
      if (compactAccepted.isEmpty) continue;

      // 1) تطابق كامل أو بدون مسافات (عبدالرحمن = عبد الرحمن)
      if (normCandidate == normAccepted || compactCandidate == compactAccepted) {
        return true;
      }

      final acceptedTokens = normAccepted
          .split(' ')
          .where((e) => e.isNotEmpty)
          .toSet();
      if (acceptedTokens.isEmpty) continue;

      // 2) تطابق جزئي ذكي
      // شرط: اللاعب لازم يكتب كلمتين فأكثر لاعتبار التطابق الجزئي مقبولاً
      // (يمنع قبول كلمة وحيدة مثل "العربية" أو "متحدة" أو "الداخل" كإجابة صحيحة)
      if (candidateTokens.length >= 2) {
        // (أ) اللاعب كتب كل كلمات الإجابة المقبولة وأضاف عليها:
        //     نسمح فقط إذا الإجابة المقبولة نفسها كلمتين فأكثر
        if (acceptedTokens.length >= 2 &&
            candidateTokens.containsAll(acceptedTokens)) {
          return true;
        }

        // (ب) اللاعب كتب جزءاً من الإجابة المقبولة (كلمتين فأكثر)
        if (acceptedTokens.containsAll(candidateTokens)) {
          return true;
        }
      }
    }

    return false;
  }

  /// بناء قائمة خيارات التصويت (من 4 إلى 6 خيارات: 1 صحيح + 3 إلى 5 خاطئة)
  static List<VotingOption> buildVotingOptions({
    required Object correctAnswer,
    List<String> acceptedAnswers = const [],
    required List<FakeSubmission> playerSubmissions,
    required List<String> fallbackFakes,
    Random? random,
  }) {
    final rng = random ?? Random();

    final acceptedList = <String>[
      ..._toAcceptedList(correctAnswer),
      ...acceptedAnswers.map((e) => e.trim()).where((e) => e.isNotEmpty),
    ];

    // إزالة التكرار في قائمة الإجابات المقبولة (حسب التطبيع)
    final uniqueAccepted = <String>[];
    final seenAcceptedNorm = <String>{};
    for (final ans in acceptedList) {
      final norm = normalizeText(ans);
      if (norm.isEmpty || seenAcceptedNorm.contains(norm)) continue;
      seenAcceptedNorm.add(norm);
      uniqueAccepted.add(ans);
    }

    final displayCorrect = uniqueAccepted.isNotEmpty
        ? uniqueAccepted.first
        : correctAnswer.toString().trim();

    // 1. دمج الكذبات المتشابهة مع استبعاد أي كذبة تطابق أي إجابة صحيحة مقبولة
    final Map<String, List<FakeSubmission>> groupedFakes = {};
    for (final sub in playerSubmissions) {
      final cleanText = sub.text.trim();
      final normKey = normalizeText(cleanText);
      if (cleanText.isEmpty || normKey.isEmpty) continue;
      if (isSameAsCorrectAnswer(cleanText, uniqueAccepted)) continue;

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
      ...uniqueAccepted.map(normalizeText),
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
      if (isSameAsCorrectAnswer(cleanFb, uniqueAccepted)) continue;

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

    // 3. إضافة الإجابة الصحيحة وخلط كل الخيارات
    final allOptions = <VotingOption>[
      VotingOption(
        id: 'correct_answer',
        text: displayCorrect,
        isCorrect: true,
      ),
      ...fakeOptions,
    ];

    allOptions.shuffle(rng);
    return allOptions;
  }

  /// حساب النقاط وتفاصيل الخداع بعد انتهاء التصويت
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
