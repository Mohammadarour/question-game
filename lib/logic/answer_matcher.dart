class AnswerMatcher {
  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  static const _persianDigits = '۰۱۲۳۴۵۶۷۸۹';

  static const Map<String, String> _numberWords = {
    'الاول': '1', 'اول': '1', 'واحد': '1', 'الواحدة': '1', 'واحدة': '1', 'واحده': '1', 'واحدة': '1',
    'الثاني': '2', 'ثاني': '2', 'اثنان': '2', 'اثنين': '2', 'الثانية': '2', 'الثانيه': '2', 'اثنتين': '2',
    'الثالث': '3', 'ثالث': '3', 'ثلاثة': '3', 'ثلاثه': '3', 'ثلاث': '3', 'الثالثة': '3', 'الثالثه': '3',
    'الرابع': '4', 'رابع': '4', 'اربعة': '4', 'اربعه': '4', 'اربع': '4', 'الرابعة': '4', 'الرابعه': '4',
    'الخامس': '5', 'خامس': '5', 'خمسة': '5', 'خمسه': '5', 'خمس': '5', 'الخامسة': '5', 'الخامسه': '5',
    'السادس': '6', 'سادس': '6', 'ستة': '6', 'سته': '6', 'ست': '6', 'السادسة': '6', 'السادسه': '6',
    'السابع': '7', 'سابع': '7', 'سبعة': '7', 'سبعه': '7', 'سبع': '7', 'السابعة': '7', 'السابعه': '7',
    'الثامن': '8', 'ثامن': '8', 'ثمانية': '8', 'ثمانيه': '8', 'ثماني': '8', 'ثمان': '8', 'الثامنة': '8', 'الثامنه': '8',
    'التاسع': '9', 'تاسع': '9', 'تسعة': '9', 'تسعه': '9', 'تسع': '9', 'التاسعة': '9', 'التاسعه': '9',
    'العاشر': '10', 'عاشر': '10', 'عشرة': '10', 'عشره': '10', 'عشر': '10', 'العاشرة': '10', 'العاشره': '10',
  };

  static const Set<String> _fillerWords = {
    'عام', 'سنه', 'السنه', 'في', 'يوم', 'شهر', 'بن', 'ابن', 'ابو', 'أبو'
  };

  static String _stripAl(String token) {
    if (token.startsWith('ال') && token.length > 2) {
      return token.substring(2);
    }
    return token;
  }

  static String normalize(String input) {
    var s = input.trim().toLowerCase();

    // 1) الأرقام العربية والفارسية إلى لاتينية
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(_arabicDigits[i], '$i');
      s = s.replaceAll(_persianDigits[i], '$i');
    }

    // 2) إزالة التشكيل والتطويل والمحارف الخفية
    s = s.replaceAll(
      RegExp(r'[\u064B-\u065F\u0670\u0640\u200e\u200f\u202a-\u202e\u2066-\u2069]'),
      '',
    );

    // 3) توحيد الحروف
    s = s.replaceAll(RegExp(r'[أإآٱ]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll('ى', 'ي');
    s = s.replaceAll('ؤ', 'و');
    s = s.replaceAll('ئ', 'ي');

    // 4) إزالة الترقيم
    s = s.replaceAll(RegExp(r'[؟?!.,،:;()\[\]{}"\'\-_/\\]'), ' ');

    // 5) معالجة اختصارات هجري/ميلادي
    s = s.replaceAll('هجريه', 'هجري');
    s = s.replaceAll('ميلاديه', 'ميلادي');

    // 6) تقسيم وتنظيف الكلمات
    final rawTokens = s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final cleaned = <String>[];

    for (var t in rawTokens) {
      if (_fillerWords.contains(t)) continue;
      t = _stripAl(t);
      t = _numberWords[t] ?? t;
      if (t.isNotEmpty) cleaned.add(t);
    }

    return cleaned.join(' ').trim();
  }

  static String _compact(String s) => s.replaceAll(' ', '');

  static bool isCorrect(String input, List<String> acceptedAnswers) {
    final normInput = normalize(input);
    if (normInput.isEmpty) return false;

    final compactInput = _compact(normInput);
    if (compactInput.isEmpty) return false;

    final inputTokens = normInput.split(' ').where((e) => e.isNotEmpty).toSet();

    for (final ans in acceptedAnswers) {
      final normAns = normalize(ans);
      if (normAns.isEmpty) continue;

      final compactAns = _compact(normAns);
      if (compactAns.isEmpty) continue;

      // تطابق مباشر أو بدون مسافات (عبدالرحمن = عبد الرحمن)
      if (normInput == normAns || compactInput == compactAns) return true;

      // تطابق جزئي ذكي (مثلاً "عبد الرحمن" مع "عبد الرحمن الداخل")
      final ansTokens = normAns.split(' ').where((e) => e.isNotEmpty).toSet();
      if (ansTokens.isEmpty) continue;

      // إذا كل كلمات الإجابة المقبولة موجودة في جواب اللاعب أو العكس
      // بشرط ألا يكون جواب اللاعب كلمة واحدة قصيرة جداً (لتفادي التخمين)
      if (inputTokens.length >= 2 && inputTokens.containsAll(ansTokens)) return true;
      if (ansTokens.length >= 2 && ansTokens.containsAll(inputTokens)) return true;
    }

    return false;
  }
}
