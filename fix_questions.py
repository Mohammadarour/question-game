import json
import re
from pathlib import Path

PATH = Path("assets/questions/questions.json")

DIGIT_TRANS = str.maketrans(
    "٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹",
    "01234567890123456789",
)

BIDI_CHARS = dict.fromkeys(
    map(ord, "\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069"),
    None,
)

LEAD_PUNCT_LATIN_RE = re.compile(
    r"^([؟?!:.,،]+)\s*([A-Za-z0-9()\-\s/+]+?)\s*([\u0600-\u06FF].*)$"
)


def fix_text(s: str) -> str:
    if not isinstance(s, str):
        return s
    s = s.translate(BIDI_CHARS)
    s = s.translate(DIGIT_TRANS)
    s = re.sub(r"[ \t]+", " ", s).strip()

    m = LEAD_PUNCT_LATIN_RE.match(s)
    if m:
        punct, latin, rest = m.groups()
        latin = latin.strip()
        if re.search(r"[A-Za-z]", latin):
            rest_clean = rest.rstrip(" ؟?!:.,،")
            end_punct = "؟" if ("؟" in punct or "?" in punct) else punct[-1]
            other_punct = "".join(ch for ch in punct if ch not in "؟?")
            s = f"{other_punct}{rest_clean} {latin}{end_punct}".strip()
    elif s.startswith(("؟", "?")):
        rest = s[1:].strip()
        if rest and not rest.endswith(("؟", "?")):
            s = f"{rest}؟"

    s = re.sub(r"\s+([؟?!:.,،])", r"\1", s)
    s = re.sub(r"([A-Za-z0-9])([\u0600-\u06FF])", r"\1 \2", s)
    s = re.sub(r"([\u0600-\u06FF])([A-Za-z0-9])", r"\1 \2", s)
    return s


def fix_obj(obj):
    if isinstance(obj, str):
        return fix_text(obj)
    if isinstance(obj, list):
        return [fix_obj(x) for x in obj]
    if isinstance(obj, dict):
        return {k: fix_obj(v) for k, v in obj.items()}
    return obj


def main():
    print("Reading:", PATH)
    if not PATH.exists():
        print("ERROR: questions.json not found!")
        raise SystemExit(1)

    raw = PATH.read_text(encoding="utf-8").lstrip("\ufeff")
    # تنظيف الفواصل الزائدة قبل القوس الأخير
    cleaned = re.sub(r",(\s*[}\]])", r"\1", raw)

    try:
        data = json.loads(cleaned)
    except Exception as e:
        print("JSON parse error:", e)
        raise

    fixed = fix_obj(data)
    out = json.dumps(fixed, ensure_ascii=False, indent=2) + "\n"
    json.loads(out)

    if out != raw:
        PATH.write_text(out, encoding="utf-8")
        print("تم تحديث ملف الأسئلة بنجاح.")
    else:
        print("لا توجد تعديلات مطلوبة.")


if __name__ == "__main__":
    main()
