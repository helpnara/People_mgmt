#!/usr/bin/env python3
"""Core 의 기댓값을 파이썬으로 **독립 계산**해 JSON 으로 적는다.

왜 있나
-------
원격 세션(리눅스)에는 Swift 툴체인이 없다. 컴파일 못 하는 환경에서 테스트 기댓값을
손으로 적으면 **테스트가 버그를 승인한다**. 그래서 태그 정리 · 표시명 · 정렬 · 검색 ·
검증 · 날짜 정규화를 설계서(docs/requirements-v0.5.md 5.3 · 6.2 · 6.7 · 7.2 · 7.3)만 보고
파이썬으로 다시 구현해 그 결과를 적는다. Swift 테스트(`GoldenTests.swift`)가 이 파일을 읽는다.

  python3 Tools/golden/generate.py          # 기댓값을 다시 만든다
  python3 Tools/golden/generate.py --check  # 커밋된 것과 다르면 실패한다 (CI)

의존성 없음 — 표준 라이브러리만.
"""

from __future__ import annotations

import json
import pathlib
import re
import sys
import unicodedata
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

ROOT = pathlib.Path(__file__).resolve().parents[2]
CASES = ROOT / "Tools" / "golden" / "cases.json"
OUT = ROOT / "Packages" / "Core" / "Tests" / "CoreTests" / "Golden" / "expected.json"

TAG_MAX_LENGTH = 30
TAG_MAX_COUNT = 20
TITLE_MAX_LENGTH = 40
TITLE_FALLBACK = "(내용 없음)"
NAME_MAX = 100


# ── 글자 정리 (TextNormalization) ────────────────────────────────────────────

def normalized(text: str) -> str:
    return unicodedata.normalize("NFC", text).strip()


def folded(text: str) -> str:
    # 발음 구별 기호(Mn)를 빼고 다시 합친 뒤 소문자 — Swift `TextNormalization.folded` 와 같은 차례.
    decomposed = unicodedata.normalize("NFD", normalized(text))
    stripped = "".join(c for c in decomposed if unicodedata.category(c) != "Mn")
    return unicodedata.normalize("NFC", stripped).lower()


def collapsed_spaces(text: str) -> str:
    return " ".join(text.split())


def nil_if_empty(text):
    if text is None:
        return None
    cleaned = normalized(text)
    return cleaned or None


# ── 태그 (TagNormalizer) ───────────────────────────────────────────────────────

def normalize_tag(raw: str):
    text = normalized(raw)
    while text.startswith("#"):
        text = text[1:]
    text = collapsed_spaces(text).strip()
    if not text or len(text) > TAG_MAX_LENGTH:
        return None
    return text


def normalize_tags(raws: list[str]) -> list[str]:
    seen: set[str] = set()
    result: list[str] = []
    for raw in raws:
        tag = normalize_tag(raw)
        if tag is None:
            continue
        key = tag.lower()
        if key in seen:
            continue
        seen.add(key)
        result.append(tag)
        if len(result) >= TAG_MAX_COUNT:
            break
    return result


def split_tags(text: str) -> list[str]:
    return re.split(r"[,;\n]", text)


def tag_key(raw: str):
    tag = normalize_tag(raw)
    return None if tag is None else tag.lower()


# ── 표시명 (DisplayTitle) ─────────────────────────────────────────────────────

def display_title(title, note) -> str:
    if title is not None:
        cleaned = normalized(title)
        if cleaned:
            return cleaned
    if note is not None:
        for raw_line in unicodedata.normalize("NFC", note).split("\n"):
            line = raw_line.strip()
            if not line:
                continue
            if len(line) > TITLE_MAX_LENGTH:
                return line[:TITLE_MAX_LENGTH] + "…"
            return line
    return TITLE_FALLBACK


# ── 정렬 (NameSort) ───────────────────────────────────────────────────────────

def sort_people(people: list[dict]) -> list[str]:
    ordered = sorted(people, key=lambda p: (folded(p["name"]), p["createdAt"]))
    return [p["name"] for p in ordered]


def sort_recency(people: list[dict]) -> list[str]:
    def key(p):
        last = p.get("lastRecordAt")
        return (0, -last, folded(p["name"]), p["createdAt"]) if last is not None else (1, 0, folded(p["name"]), p["createdAt"])
    return [p["name"] for p in sorted(people, key=key)]


NO_TIME = 24 * 60  # 시각 없는 기록은 그날의 끝 (8판 · D-63)


def time_key(minute):
    return NO_TIME if minute is None else min(max(minute, 0), NO_TIME - 1)


def time_text(minute: int) -> str:
    m = min(max(minute, 0), NO_TIME - 1)
    hour = m // 60
    half = "오전" if hour < 12 else "오후"
    shown = 12 if hour % 12 == 0 else hour % 12
    return f"{half} {shown}:{m % 60:02d}"


def sort_timeline(records: list[dict]) -> list[str]:
    # 최신 날짜 먼저 · 같은 날은 늦은 시각 먼저(시각 없음 = 그날의 끝 → 맨 위) · 그다음 나중에 만든 것 먼저.
    ordered = sorted(records, key=lambda r: (-r["occurredAt"], -time_key(r.get("minute")), -r["createdAt"]))
    return [r["id"] for r in ordered]


# ── 최근 함께한 사람 (RecentCompanions · 빌드 16 · 조사 보고서 지금 7) ─────────────────────
# 최근 기록부터(타임라인 차례) 처음 보이는 사람을 모은다. 한 기록 안에서는 이름 순. 뺄 사람 · 개수 한도.

def recent_companions(records, excluding, limit=8):
    ordered = sorted(records, key=lambda r: (-r["occurredAt"], -r["createdAt"]))
    seen = {x.upper() for x in excluding}
    out = []
    for r in ordered:
        people = sorted(r["participants"], key=lambda p: (folded(p["name"]), p["id"].upper()))
        for p in people:
            pid = p["id"].upper()
            if pid in seen:
                continue
            seen.add(pid)
            out.append(pid)
            if len(out) >= limit:
                return out
    return out


# ── 예정된 만남 (PlannedMeetings · 빌드 38 · 1.1 · D-62) ──────────────────────────────
# 날 번호만 센다. 다가오는 만남 = 오늘보다 뒤(가까운 날 → 만든 날 → id). 결과를 적을 만남 = 날짜까지 정한 기록이
# 그날보다 앞서 만들어졌고 그날 이후 고친 적이 없고, 오늘 이전 window 일 안(그날 포함 · 오늘 포함). 최근 날 → id.

PLANNED_WINDOW = 60


def planned_before(day, minute, at_day, at_minute):
    """약속보다 앞선 때인가 (이슈 109) — 앞선 날이면 앞. 같은 날이면 약속 시각 · 그 때의 시각이 둘 다 있고 더 이를 때만(같은 분은 뒤)."""
    if at_day != day:
        return at_day < day
    if minute is None or at_minute is None:
        return False
    return at_minute < minute


def planned_ahead(r):
    """미리 적은 예정 — 약속(시각을 넣었으면 그 시각)보다 앞서 만들었고 그 뒤로 고치지 않았다 (이슈 109 · 1.1.10)."""
    minute = r.get("minute") if r["dayPrecise"] else None
    return (planned_before(r["day"], minute, r["createdDay"], r.get("createdMinute"))
            and planned_before(r["day"], minute, r["updatedDay"], r.get("updatedMinute")))


def planned_later_today(r, today, now_minute):
    """오늘이지만 넣은 시각이 아직 오지 않은 예정 (이슈 108 · 1.1.10) — 같은 분이면 이미 온 것."""
    return (r["dayPrecise"] and r["day"] == today and now_minute is not None
            and r.get("minute") is not None and r["minute"] > now_minute)


def planned_meetings(records, today, window=PLANNED_WINDOW, now_minute=None):
    upcoming = sorted((r for r in records if r["day"] > today or planned_later_today(r, today, now_minute)),
                      key=lambda r: (r["day"], time_key(r.get("minute")), r["createdDay"], r["id"].upper()))
    awaiting = [r for r in records
                if r["dayPrecise"] and today - window <= r["day"] <= today
                and planned_ahead(r)
                and not planned_later_today(r, today, now_minute)]
    awaiting.sort(key=lambda r: (-r["day"], -time_key(r.get("minute")), r["id"].upper()))
    return {"upcoming": [r["id"].upper() for r in upcoming], "awaiting": [r["id"].upper() for r in awaiting]}


FOLLOW_UP_LIMIT = 4


def planned_follow_ups(records, today, limit=FOLLOW_UP_LIMIT):
    """결과 적기 알림 — 그날 다음 날에 울릴 예정. 날짜까지 · 미리 만듦 · 그날 이후 안 고침 · 그날이 어제 이후. 가까운 날 → id."""
    picked = [r for r in records if r["dayPrecise"] and r["day"] >= today - 1
              and planned_ahead(r)]
    picked.sort(key=lambda r: (r["day"], time_key(r.get("minute")), r["id"].upper()))
    return [r["id"].upper() for r in picked[:limit]]


DAY_REMINDER_LIMIT = 4
DAY_REMINDER_LEAD = 60


def planned_day_reminders(records, today, limit=DAY_REMINDER_LIMIT):
    """약속 당일 알림 (1.1.8 · FR-064) — 날짜까지 · 그날보다 미리 만듦 · 그날 이후 안 고침 · 그날이 오늘 이후. 가까운 날 → 시각 → id."""
    picked = [r for r in records if r["dayPrecise"] and r["day"] >= today
              and planned_ahead(r)]
    picked.sort(key=lambda r: (r["day"], time_key(r.get("minute")), r["id"].upper()))
    return [r["id"].upper() for r in picked[:limit]]


def day_reminder_minute(meeting, preferred, lead=DAY_REMINDER_LEAD):
    """약속 당일 알림의 시각(자정부터 분) — 고른 알림 시각. 약속 시각이 있고 그보다 lead 분 앞이 알림 시각보다 이르면 그때(0 아래면 0)."""
    if meeting is not None and meeting - lead < preferred:
        return max(0, meeting - lead)
    return preferred


# ── 생일 · 알림 계획 (BirthdayRule · ReminderPlanner · 빌드 18 · D-40) ───────────────────────
# 달력의 날만 센다(시간대 없음). 생일 당일 · 알게 된 지 n주년 · 연락 주기(고른 사람만, 지났으면 오늘로 한 번).
# 오늘부터 366일 안, 날짜 → 종류(생일 · n주년 · 연락 주기) → 이름 순, 한도까지.

import calendar as _calendar
import datetime as _dt


# ── 반복 약속 · 기간 · 장소로 찾기 · 자주 쓴 장소 · 고쳐 둔 모임 이름 (1.1.9 · D-79) ──────────────────────

REPEAT_WEEKDAYS = ["일", "월", "화", "수", "목", "금", "토"]
REPEAT_ORDINALS = ["첫째", "둘째", "셋째", "넷째"]
_EPOCH = None


def _day_number(d):
    return (d - _dt.date(1970, 1, 1)).days


def _weekday(d):
    return (d.weekday() + 1) % 7   # 0 일요일


def _next_month(d):
    idx = d.year * 12 + (d.month - 1) + 1
    return idx // 12, idx % 12 + 1


def repeat_next(rule, date_str, anchor=None):
    d = _dt.date.fromisoformat(date_str)
    if rule == 0:
        return None
    if rule == 1:
        return (d + _dt.timedelta(days=7)).isoformat()
    if rule == 2:
        return (d + _dt.timedelta(days=14)).isoformat()
    y, m = _next_month(d)
    if rule == 3:
        return _dt.date(y, m, min(anchor or d.day, _days_in(m, y))).isoformat()
    wd = _weekday(d)
    first = _dt.date(y, m, 1)
    first_match = 1 + (wd - _weekday(first) + 7) % 7
    n = (d.day - 1) // 7 + 1
    if n >= 5:
        day = first_match
        while day + 7 <= _days_in(m, y):
            day += 7
        return _dt.date(y, m, day).isoformat()
    return _dt.date(y, m, first_match + (n - 1) * 7).isoformat()


def repeat_is_due(day, updated_day, today):
    return day < today or (day <= today and updated_day >= day)


def footnote_split(text):
    """긴 설명의 첫 문장 · 나머지 (이슈 111) — 마침표 다음에 빈칸 · 줄바꿈이 오면 문장 끝. 숫자 바로 뒤 마침표는 아니다."""
    i = 1
    while i < len(text) - 1:
        if text[i] == "." and text[i + 1].isspace() and not ("0" <= text[i - 1] <= "9"):
            return {"head": text[:i + 1].strip(), "rest": text[i + 1:].strip()}
        i += 1
    return {"head": text.strip(), "rest": ""}


def widget_dday(day, today):
    """위젯의 큰 글씨 (1.1.9 · FR-075) — D-DAY · D-n · 지난 날은 D+n."""
    left = day - today
    if left == 0:
        return "D-DAY"
    return "D-%d" % left if left > 0 else "D+%d" % (-left)


def app_link_parse(url):
    """위젯 → 앱 URL (FR-075) — slowconnection://person/<uuid> · slowconnection://record/<uuid>?person=<uuid>."""
    import urllib.parse as _u
    import uuid as _uuid
    try:
        parts = _u.urlsplit(url)
    except ValueError:
        return None
    if parts.scheme != "slowconnection":
        return None
    path = [p for p in parts.path.split("/") if p]
    def _uuid_of(text):
        try:
            return str(_uuid.UUID(text)).upper() if text else None
        except (ValueError, AttributeError):
            return None
    ident = _uuid_of(path[0]) if path else None
    if parts.netloc == "person":
        return {"kind": "person", "id": ident} if ident else None
    if parts.netloc == "record":
        person = _uuid_of(dict(_u.parse_qsl(parts.query)).get("person"))
        return {"kind": "record", "id": ident, "person": person} if ident and person else None
    return None


def repeat_next_upcoming(rule, date_str, today_str, anchor=None):
    nxt = repeat_next(rule, date_str, anchor)
    if nxt is None:
        return None
    today = _dt.date.fromisoformat(today_str)
    count = 0
    while _dt.date.fromisoformat(nxt) <= today and count < 2000:
        nxt = repeat_next(rule, nxt, anchor)
        count += 1
    return nxt


def repeat_describe(rule, date_str, anchor=None):
    d = _dt.date.fromisoformat(date_str)
    weekday = REPEAT_WEEKDAYS[_weekday(d)] + "요일"
    if rule == 0:
        return "반복 안 함"
    if rule == 1:
        return "매주 " + weekday
    if rule == 2:
        return "2주마다 " + weekday
    if rule == 3:
        return f"매달 {anchor or d.day}일"
    n = (d.day - 1) // 7 + 1
    return "매달 " + ("마지막" if n >= 5 else REPEAT_ORDINALS[n - 1]) + " " + weekday


def record_range(period, today_str):
    t = _dt.date.fromisoformat(today_str)
    n = _day_number(t)
    if period == "week":
        return n - 6, n
    if period == "month":
        return n - 29, n
    if period == "thisYear":
        return _day_number(_dt.date(t.year, 1, 1)), _day_number(_dt.date(t.year, 12, 31))
    return _day_number(_dt.date(t.year - 1, 1, 1)), _day_number(_dt.date(t.year - 1, 12, 31))


def record_matches(item, rng, place, query):
    day = _day_number(_dt.date.fromisoformat(item["date"]))
    if rng is not None and not (rng[0] <= day <= rng[1]):
        return False
    wanted = folded(collapsed_spaces(normalized(place or "")))
    if wanted:
        loc = item.get("location")
        if loc is None or wanted not in folded(collapsed_spaces(loc)):
            return False
    words = [folded(w) for w in collapsed_spaces(normalized(query)).split()]
    if not words:
        return True
    hay = folded("\n".join([v for v in (item.get("title"), item.get("note"), item.get("location")) if v is not None] + item.get("tags", [])))
    return all(w in hay for w in words)


def record_snippet(item, query):
    """찾은 기록의 걸린 곳 한 줄 (이슈 158) — Swift `RecordFinder.snippet` 과 같다."""
    words = [folded(w) for w in collapsed_spaces(normalized(query)).split()]
    if not words or not words[0]:
        return None
    word = words[0]

    def has(value):
        return value is not None and word in folded(value)

    if has(item.get("note")):
        return "메모 · " + search_snippet(item["note"], word)
    for tag in item.get("tags", []):
        if has(tag):
            return "태그 #" + tag
    if has(item.get("title")):
        return "제목 · " + search_snippet(item["title"], word)
    if has(item.get("location")):
        return "장소 · " + search_snippet(item["location"], word)
    return None


def place_catalog(locations, limit=6):
    order, counts, shown = [], {}, {}
    for raw in locations:
        clean = collapsed_spaces(normalized(raw or ""))
        if not clean:
            continue
        key = folded(clean)
        if key not in counts:
            order.append(key)
            shown[key] = clean
            counts[key] = 0
        counts[key] += 1
    first = {k: i for i, k in enumerate(order)}
    ranked = sorted(order, key=lambda k: (-counts[k], first[k]))
    return [shown[k] for k in ranked[:limit]]


def place_recent(locations, current=None, limit=5):
    """함께 갔던 장소 (이슈 177) — Swift `PlaceCatalog.recent` 와 같은 셈."""
    skip = folded(collapsed_spaces(normalized(current or "")))
    seen, result = set(), []
    for raw in locations:
        clean = collapsed_spaces(normalized(raw or ""))
        if not clean:
            continue
        key = folded(clean)
        if key == skip or key in seen:
            continue
        seen.add(key)
        result.append(clean)
        if len(result) == limit:
            break
    return result


def saved_community_name(members, labels):
    mine = set(members)
    if not mine:
        return None
    best = None
    for label in labels:
        name = collapsed_spaces(normalized(label["name"]))
        if not name:
            continue
        theirs = set(label["members"])
        union = len(mine | theirs)
        if union == 0:
            continue
        score = len(mine & theirs) / union
        if score <= 0.5:
            continue
        if best is None or score > best[1]:
            best = (name, score)
    return best[0] if best else None


REMINDER_LIMIT = 60
REMINDER_HORIZON = 366
REMINDER_ORDER = {"birthday": 0, "specialDay": 1, "anniversary": 2, "cadence": 3}


def _days_in(month, year):
    return _calendar.monthrange(year, month)[1]


def _clamped(year, month, day):
    return _dt.date(year, month, min(day, _days_in(month, year)))


ON_THIS_DAY_WINDOW = 3
ON_THIS_DAY_LIMIT = 3


# ── 같은 사람 후보 (DuplicateFinder · 이슈 166 · D-92) ─────────────────────────

DUP_INITIALS = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
DUP_MEDIALS = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
DUP_FINALS = ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]
DUP_INITIAL_ALT = {"g": ["k"], "d": ["t"], "b": ["p"], "r": ["l"]}
DUP_MEDIAL_ALT = {"eo": ["u", "o"], "yeo": ["yu", "yo", "you"], "u": ["oo"], "yu": ["yoo"], "eu": ["u"], "ui": ["ee", "i"], "i": ["ee"], "oe": ["oi"]}
DUP_SURNAMES = {
    "김": ["kim", "gim"], "이": ["lee", "yi", "rhee", "i", "rhie"], "박": ["park", "pak", "bak"],
    "최": ["choi", "choe"], "정": ["jung", "jeong", "chung", "joung"], "강": ["kang", "gang"],
    "조": ["cho", "jo", "joe"], "윤": ["yoon", "yun"], "장": ["jang", "chang"], "임": ["lim", "im", "yim"],
    "한": ["han"], "오": ["oh", "o"], "서": ["seo", "suh", "so"], "신": ["shin", "sin"], "권": ["kwon", "gwon"],
    "황": ["hwang"], "안": ["ahn", "an"], "송": ["song"], "류": ["ryu", "yoo", "yu", "ryoo"], "유": ["yoo", "yu"],
    "전": ["jeon", "jun", "chun", "chon"], "홍": ["hong"], "고": ["ko", "go", "koh"], "문": ["moon", "mun"],
    "양": ["yang"], "손": ["son", "sohn"], "배": ["bae", "pae"], "백": ["baek", "paik", "baik"],
    "허": ["heo", "hur", "huh"], "남": ["nam"], "심": ["shim", "sim"], "노": ["noh", "no", "roh"], "하": ["ha"],
    "곽": ["kwak", "gwak"], "성": ["sung", "seong"], "차": ["cha"], "주": ["joo", "ju", "chu"], "우": ["woo", "u"],
    "구": ["koo", "ku", "gu"], "나": ["na", "ra"], "민": ["min"], "진": ["jin", "chin"], "지": ["ji", "chi"],
    "엄": ["eom", "um", "uhm"], "채": ["chae"], "원": ["won"], "천": ["cheon", "chun"], "방": ["bang"],
    "공": ["kong", "gong"], "현": ["hyun", "hyeon"], "함": ["ham"], "변": ["byun", "byeon"], "염": ["yeom", "yum"],
    "여": ["yeo", "yu", "yoh"], "추": ["choo", "chu"], "도": ["do", "doh"], "소": ["so"], "석": ["seok", "suk"],
    "선": ["sun", "seon"], "설": ["seol", "sul"], "마": ["ma"], "길": ["gil", "kil"], "연": ["yeon", "yun"],
    "위": ["wi", "wee"], "표": ["pyo"], "명": ["myung", "myeong"], "기": ["ki", "gi"], "반": ["ban", "pan"],
    "라": ["ra", "la"], "왕": ["wang"], "금": ["keum", "geum", "kum"], "옥": ["ok"], "육": ["yuk", "yook"],
    "인": ["in"], "맹": ["maeng"], "제": ["je", "jae"], "모": ["mo"], "탁": ["tak"], "국": ["kook", "guk"],
    "남궁": ["namgung", "namkoong"], "제갈": ["jegal"], "선우": ["sunwoo", "seonwoo"], "황보": ["hwangbo"],
    "독고": ["dokgo"], "사공": ["sagong"],
}
DUP_REASONS = ["같은 이름", "한글 · 영문 이름", "같은 번호", "같은 메일", "성 빠진 이름 · 같은 소속"]


def dup_is_hangul(c):
    return "가" <= c <= "힣"


def dup_syllable_variants(ch):
    if len(ch) != 1 or not dup_is_hangul(ch):
        return [ch.lower()]
    code = ord(ch) - 0xAC00
    initial, medial, final = DUP_INITIALS[code // 588], DUP_MEDIALS[(code % 588) // 28], DUP_FINALS[code % 28]
    heads = [initial] + DUP_INITIAL_ALT.get(initial, [])
    if initial == "s" and medial == "i":
        heads.append("sh")
    vowels = [medial] + DUP_MEDIAL_ALT.get(medial, [])
    if initial == "" and medial == "u":
        vowels += ["woo", "wu"]
    out = []
    for h in heads:
        for v in vowels:
            t = h + v + final
            if t not in out:
                out.append(t)
    return out


def dup_romanizations(hangul):
    sy = list(hangul)
    if len(sy) < 2:
        return set()
    splits = []
    if len(sy) >= 3 and "".join(sy[:2]) in DUP_SURNAMES:
        splits.append((DUP_SURNAMES["".join(sy[:2])], sy[2:]))
    splits.append((DUP_SURNAMES.get(sy[0]) or dup_syllable_variants(sy[0]), sy[1:]))
    result = set()
    for surnames, given in splits:
        givens = [""]
        for syl in given:
            vs = dup_syllable_variants(syl)
            givens = [g + v for g in givens for v in vs]
        for sn in surnames:
            for g in givens:
                result.add(sn + g)
                result.add(g + sn)
    return result


def dup_hangul_name(name):
    compact = "".join(c for c in normalized(name) if not c.isspace())
    if 2 <= len(compact) <= 5 and all(dup_is_hangul(c) for c in compact):
        return compact
    return None


def dup_latin_name(name):
    letters = ""
    for c in normalized(name):
        if c in " -.',":
            continue
        if "a" <= c <= "z":
            letters += c
        elif "A" <= c <= "Z":
            letters += c.lower()
        else:
            return None
    return letters if len(letters) >= 3 else None


def dup_is_latin_token(token):
    letters = 0
    for c in token:
        if "a" <= c <= "z" or "A" <= c <= "Z":
            letters += 1
        elif c in "-.',":
            continue
        else:
            return False
    return letters > 0


def card_english_name(lines, name):
    """명함 줄에서 한글 이름의 영문 표기 (이슈 167 · D-93) — Swift `DuplicateFinder.englishName(in:for:)` 와 같은 셈."""
    hangul = dup_hangul_name(name)
    if not hangul:
        return None
    spellings = dup_romanizations(hangul)
    if not spellings:
        return None
    for line in lines:
        tokens = normalized(line).split()
        for start in range(len(tokens)):
            run = []
            for token in tokens[start:start + 3]:
                if not dup_is_latin_token(token):
                    break
                run.append(token)
                joined = " ".join(run)
                latin = dup_latin_name(joined)
                if latin and latin in spellings:
                    return joined.strip(",.")
    return None


def dup_keys(p):
    compact = "".join(c for c in p["name"] if not c.isspace())
    hangul = dup_hangul_name(p["name"])
    org = folded("".join(c for c in (p.get("organization") or "") if not c.isspace()))
    return {
        "nameKey": folded(compact),
        "hangul": hangul,
        "latin": dup_latin_name(p["name"]) or (dup_latin_name(p["englishName"]) if p.get("englishName") else None),
        "phones": {d for d in ("".join(c for c in x if c in "0123456789") for x in p.get("phones", [])) if len(d) >= 8},
        "emails": {e for e in (x.strip().lower() for x in p.get("emails", [])) if "@" in e},
        "org": org or None,
        "romanized": dup_romanizations(hangul) if hangul else set(),
    }


def dup_given_only(short, full):
    if not 2 <= len(short) <= 3:
        return False
    for n in (1, 2):
        if len(full) == len(short) + n and full[-len(short):] == short and full[:n] in DUP_SURNAMES:
            return True
    return False


def dup_reasons(a, b):
    r = []
    if a["nameKey"] and a["nameKey"] == b["nameKey"]:
        r.append(0)
    if (b["latin"] and b["latin"] in a["romanized"]) or (a["latin"] and a["latin"] in b["romanized"]):
        r.append(1)
    if a["phones"] & b["phones"]:
        r.append(2)
    if a["emails"] & b["emails"]:
        r.append(3)
    if a["org"] and a["org"] == b["org"] and a["hangul"] and b["hangul"] and \
            (dup_given_only(a["hangul"], b["hangul"]) or dup_given_only(b["hangul"], a["hangul"])):
        r.append(4)
    return r


def dup_pair_key(x, y):
    return f"{x}|{y}" if x < y else f"{y}|{x}"


def duplicate_groups(people, distinct):
    """모든 쌍을 견준다 — Swift 는 열쇠 묶음으로 후보만 견주지만 답은 같아야 한다."""
    keys = [dup_keys(p) for p in people]
    parent = list(range(len(people)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    links = []
    ds = set(distinct)
    for i in range(len(people)):
        for j in range(i + 1, len(people)):
            if people[i]["id"] == people[j]["id"] or dup_pair_key(people[i]["id"], people[j]["id"]) in ds:
                continue
            r = dup_reasons(keys[i], keys[j])
            if not r:
                continue
            links.append((i, j, r))
            a, b = root(i), root(j)
            if a != b:
                parent[max(a, b)] = min(a, b)
    members = {}
    for i in range(len(people)):
        members.setdefault(root(i), []).append(i)
    reasons = {}
    for i, j, r in links:
        reasons.setdefault(root(i), set()).update(r)
    out = []
    for key in sorted(members):
        if len(members[key]) > 1:
            out.append({"ids": [people[i]["id"] for i in members[key]],
                        "reasons": [DUP_REASONS[x] for x in sorted(reasons.get(key, set()))]})
    return out


def on_this_day(items, today_str, limit=ON_THIS_DAY_LIMIT):
    """이날의 추억 (이슈 159) — Swift `OnThisDay.pick` 과 같다."""
    today = _dt.date.fromisoformat(today_str)
    scored = []
    for it in items:
        d = _dt.date.fromisoformat(it["date"])
        best = None
        for year in (d.year + 1, d.year, d.year - 1):
            if year >= today.year:
                continue
            anchor = _clamped(year, today.month, today.day)
            gap = (d - anchor).days
            if abs(gap) > ON_THIS_DAY_WINDOW:
                continue
            if best is None or abs(gap) < abs(best[2]):
                best = (it["id"], d, gap, today.year - year)
        if best is not None:
            scored.append(best)
    same = [x for x in scored if x[2] == 0]
    chosen = same if same else scored
    chosen.sort(key=lambda x: (x[3], abs(x[2]), -_day_number(x[1]), x[0]))
    out = []
    for i, d, gap, years in chosen[:limit]:
        out.append({"id": i, "yearsAgo": years, "sameDay": gap == 0,
                    "phrase": f"{years}년 전 " + ("오늘" if gap == 0 else "이번 주")})
    return out


def short_names(names):
    """좁은 칸의 함께할 사람 (이슈 183) — Swift `ShortNames.phrase` 와 같다."""
    if not names:
        return None
    return names[0] if len(names) == 1 else f"{names[0]} 외 {len(names) - 1}명"


LTNS_MIN_MEETINGS, LTNS_MIN_GAP, LTNS_MAX_GAP, LTNS_LIMIT = 3, 60, 730, 4


def long_time_no_see(people, today, limit=LTNS_LIMIT):
    """오랜만인 사람 (이슈 183) — Swift `LongTimeNoSee.pick` 과 같다. 점수 없이 식별자 차례를 오늘만큼 돌린다."""
    eligible = sorted(p["id"] for p in people
                      if p["meetings"] >= LTNS_MIN_MEETINGS and LTNS_MIN_GAP <= today - p["lastDay"] <= LTNS_MAX_GAP)
    if not eligible:
        return []
    start = today % len(eligible)
    return (eligible[start:] + eligible[:start])[:limit]


def _add_months(d, months):
    index = d.year * 12 + (d.month - 1) + months
    y, m = divmod(index, 12)
    return _clamped(y, m + 1, d.day)


def _next_occurrence(today, month, day):
    this_year = _clamped(today.year, month, day)
    return _clamped(today.year + 1, month, day) if this_year < today else this_year


def birthday_valid(month, day, year):
    if not (1 <= month <= 12) or day < 1:
        return False
    limit = _days_in(month, year) if year is not None else (29 if month == 2 else _days_in(month, 2001))
    return day <= limit


def birthday_text(month, day, year):
    md = f"{month}월 {day}일"
    return f"{year}년 {md}" if year is not None else md


def _civil(d):
    return None if d is None else _dt.date(d[0], d[1], d[2])


def reminder_plan(people, today, options, limit=REMINDER_LIMIT):
    if not any(options.values()):
        return []
    today = _civil(today)
    horizon = today + _dt.timedelta(days=REMINDER_HORIZON)
    out = []

    def add(kind, p, date, title, body, named=None, tag=""):
        if date > horizon:
            return
        named = named or date   # 연락 주기는 기한 날로 이름을 붙인다 — 오늘로 당겨 와도 같은 이름
        out.append({"id": f"{kind}|{p['id'].upper()}|{tag}{named.isoformat()}", "kind": kind, "personID": p["id"].upper(),
                    "date": [date.year, date.month, date.day], "title": title, "body": body,
                    "_key": (date, REMINDER_ORDER[kind], folded(p["name"]), p["id"].upper(),
                             f"{kind}|{p['id'].upper()}|{tag}{named.isoformat()}")})

    for p in people:
        bm, bd = p.get("birthMonth"), p.get("birthDay")
        if options["birthdays"] and not p.get("muteBirthday", False) and bm is not None and bd is not None and birthday_valid(bm, bd, None):
            add("birthday", p, _next_occurrence(today, bm, bd), f"오늘은 {p['name']} 님 생일입니다", "축하 인사를 전해 보세요.")
        # 기념일 (10판 · 이슈 84 · D-77) — 줄마다 알림을 켜고 끈다. 해를 적었으면 n주년(1주년부터).
        if options.get("specialDays", False):
            for sd in p.get("specialDays", []):
                if not sd.get("remind", True) or not birthday_valid(sd["month"], sd["day"], None):
                    continue
                nxt = _next_occurrence(today, sd["month"], sd["day"])
                label = sd.get("label") or "기념일"
                body = birthday_text(sd["month"], sd["day"], sd.get("year"))
                if sd.get("year") is not None and nxt.year - sd["year"] >= 1:
                    body = f"{nxt.year - sd['year']}주년 · " + body
                add("specialDay", p, nxt, f"오늘은 {p['name']} 님의 {label}입니다", body, tag=sd["id"].upper() + "|")
        met = _civil(p.get("firstMet"))
        if options["anniversaries"] and met is not None:
            nxt = _next_occurrence(today, met.month, met.day)
            if nxt.year - met.year < 1:
                nxt = _clamped(met.year + 1, met.month, met.day)
            years = nxt.year - met.year
            add("anniversary", p, nxt, f"{p['name']} 님과 알게 된 지 {years}년이 되었습니다",
                "처음 만난 날 " + birthday_text(met.month, met.day, met.year))
        months = p.get("cadenceMonths")
        if options["cadence"] and months:
            base = _civil(p.get("lastRecord")) or _civil(p["registered"])
            due = _add_months(base, months)
            add("cadence", p, max(due, today), f"{p['name']} 님과 {months}개월 동안 기록이 없습니다", "안부를 전하고 함께한 일을 남겨 보세요.", due)
    out.sort(key=lambda r: r["_key"])
    for r in out:
        del r["_key"]
    return out[:limit]


# ── vCard 만들기 · 읽기 · 같은 사람 판정 (VCard · ImportMatcher · 빌드 18 · D-41) ───────────────
# 만들기는 3.0, 읽기는 2.1 · 3.0 · 4.0 을 너그럽게. 전화 종류는 연락처 가져오기 규칙(contact_from_contact)으로.

def vcard_escape(text):
    out = []
    for ch in text:
        out.append({"\\": "\\\\", "\n": "\\n", ",": "\\,", ";": "\\;"}.get(ch, ch))
    return "".join(out)


def vcard_encode(people):
    out = ""
    for p in people:
        lines = ["BEGIN:VCARD", "VERSION:3.0", f"N:;{vcard_escape(p['name'])};;;", f"FN:{vcard_escape(p['name'])}"]
        if p.get("nickname"):
            lines.append(f"NICKNAME:{vcard_escape(p['nickname'])}")
        if p.get("organization"):
            lines.append(f"ORG:{vcard_escape(p['organization'])}")
        if p.get("role"):
            lines.append(f"TITLE:{vcard_escape(p['role'])}")
        f = p["fields"]
        if f["mobile"]:
            lines.append(f"TEL;TYPE=CELL:{vcard_escape(f['mobile'])}")
        if f["office"]:
            lines.append(f"TEL;TYPE=WORK,VOICE:{vcard_escape(f['office'])}")
        if f["fax"]:
            lines.append(f"TEL;TYPE=WORK,FAX:{vcard_escape(f['fax'])}")
        if f["email"]:
            lines.append(f"EMAIL;TYPE=INTERNET:{vcard_escape(f['email'])}")
        if p.get("birthMonth") is not None and p.get("birthDay") is not None:
            if p.get("birthYear") is not None:
                lines.append(f"BDAY:{p['birthYear']:04d}-{p['birthMonth']:02d}-{p['birthDay']:02d}")
            else:
                lines.append(f"BDAY:--{p['birthMonth']:02d}{p['birthDay']:02d}")
        # 기념일 (1.1.8 · FR-068) — 기기 연락처와 같은 묶음 꼴: itemN.X-ABDATE + itemN.X-ABLabel. 해를 모르면 1604 + 빼는 해 표시.
        for i, a in enumerate(p.get("anniversaries", []), start=1):
            if a.get("year") is not None:
                lines.append(f"item{i}.X-ABDATE:{a['year']:04d}-{a['month']:02d}-{a['day']:02d}")
            else:
                lines.append(f"item{i}.X-ABDATE;X-APPLE-OMIT-YEAR=1604:1604-{a['month']:02d}-{a['day']:02d}")
            lines.append(f"item{i}.X-ABLabel:{vcard_escape(a['label'] or '기념일')}")
        if f["other"]:
            lines.append(f"NOTE:{vcard_escape(f['other'])}")
        lines.append("END:VCARD")
        out += "\r\n".join(lines) + "\r\n"
    return out


def _vcard_unescape(text):
    out, escaped = [], False
    for ch in text:
        if escaped:
            out.append("\n" if ch in "nN" else ch)
            escaped = False
        elif ch == "\\":
            escaped = True
        else:
            out.append(ch)
    if escaped:
        out.append("\\")
    return "".join(out)


def _vcard_split(text):
    parts, cur, escaped = [], [], False
    for ch in text:
        if escaped:
            cur.append("\\" + ch)
            escaped = False
        elif ch == "\\":
            escaped = True
        elif ch == ";":
            parts.append(_vcard_unescape("".join(cur)))
            cur = []
        else:
            cur.append(ch)
    if escaped:
        cur.append("\\")
    parts.append(_vcard_unescape("".join(cur)))
    return parts


def _vcard_is_qp(line):
    if ":" not in line:
        return False
    return "QUOTED-PRINTABLE" in line.split(":", 1)[0].upper()


def _vcard_qp(text):
    data = text.encode("utf-8")
    out, i = bytearray(), 0
    hexd = "0123456789abcdefABCDEF"
    while i < len(data):
        if data[i] == 61 and i + 2 < len(data) and chr(data[i + 1]) in hexd and chr(data[i + 2]) in hexd:
            out.append(int(chr(data[i + 1]) + chr(data[i + 2]), 16))
            i += 3
        else:
            out.append(data[i])
            i += 1
    return out.decode("utf-8", errors="replace")


def _ascii_digits(s):
    return all("0" <= c <= "9" for c in s)


def _vcard_birthday(raw, omit):
    text = raw.strip(" ")
    if "T" in text:
        text = text[:text.index("T")]
    year = None
    if text.startswith("--"):
        rest = text[2:]
    else:
        digits = text.replace("-", "")
        if len(digits) != 8 or not _ascii_digits(digits):
            return None
        year = int(digits[:4])
        rest = digits[4:]
    rest = rest.replace("-", "")
    if len(rest) != 4 or not _ascii_digits(rest):
        return None
    month, day = int(rest[:2]), int(rest[2:])
    if year is not None and omit is not None and _ascii_digits(omit) and omit and int(omit) == year:
        year = None
    return (month, day, year) if birthday_valid(month, day, year) else None


def vcard_parse(text):
    raw = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    lines = []
    for line in raw:
        if lines:
            if line.startswith(" ") or line.startswith("\t"):
                lines[-1] += line[1:]
                continue
            if _vcard_is_qp(lines[-1]) and lines[-1].endswith("="):
                lines[-1] = lines[-1][:-1] + line
                continue
        lines.append(line)
    people, card = [], None
    clean = lambda t: collapsed_spaces(normalized(t))
    for line in lines:
        if ":" not in line:
            continue
        head, value = line.split(":", 1)
        head_parts = head.split(";")
        name = head_parts.pop(0).upper()
        group = ""
        if "." in name:
            group = name[:name.rindex(".")]
            name = name[name.rindex(".") + 1:]
        if name == "BEGIN" and value.upper() == "VCARD":
            card = {"fn": "", "family": "", "given": "", "nickname": "", "org": "", "role": "", "phones": [], "emails": [], "note": "", "bday": None,
                    "dates": [], "labels": {}}
            continue
        if name == "END" and value.upper() == "VCARD":
            if card is not None:
                nm = clean(card["fn"]) or contact_name(card["given"], card["family"])
                if nm:
                    f = contact_from_contact(card["phones"], card["emails"])
                    if card["note"]:
                        contact_place(f, card["note"], "other")
                    b = card["bday"]
                    anniversaries = []
                    for grp, d in card["dates"]:
                        label = _vcard_date_label(card["labels"].get(grp, "") if grp else "")
                        anniversaries.append({"label": label, "month": d[0], "day": d[1], "year": d[2]})
                    people.append({"name": nm, "nickname": clean(card["nickname"]), "organization": clean(card["org"]),
                                   "role": clean(card["role"]), "fields": f,
                                   "birthMonth": b[0] if b else None, "birthDay": b[1] if b else None, "birthYear": b[2] if b else None,
                                   "anniversaries": anniversaries})
            card = None
            continue
        if card is None:
            continue
        types, params = [], {}
        for part in head_parts:
            if "=" in part:
                key, val = part.split("=", 1)
                key = key.upper()
                val = val.replace('"', "")   # 4.0 은 TYPE="work,voice" 처럼 따옴표를 친다
                params[key] = val
                if key == "TYPE":
                    types += [t.upper() for t in val.split(",") if t]
            else:
                types.append(part.upper())
        if params.get("ENCODING", "").upper() == "QUOTED-PRINTABLE" or "QUOTED-PRINTABLE" in types:
            value = _vcard_qp(value)
        if name == "FN":
            card["fn"] = _vcard_unescape(value)
        elif name == "N":
            parts = _vcard_split(value)
            card["family"] = parts[0] if parts else ""
            card["given"] = parts[1] if len(parts) > 1 else ""
        elif name == "NICKNAME":
            card["nickname"] = _vcard_unescape(value)
        elif name == "ORG":
            card["org"] = _vcard_split(value)[0]
        elif name == "TITLE":
            card["role"] = _vcard_unescape(value)
        elif name == "TEL":
            label = ",".join(t for t in types if t not in ("VOICE", "PREF", "INTERNET", "QUOTED-PRINTABLE") and not t.startswith("CHARSET"))
            number = _vcard_unescape(value)
            if number.lower().startswith("tel:"):   # 4.0 의 VALUE=uri
                number = number[4:]
            card["phones"].append({"label": label, "value": number})
        elif name == "EMAIL":
            card["emails"].append(_vcard_unescape(value))
        elif name == "NOTE":
            card["note"] = _vcard_unescape(value)
        elif name == "BDAY":
            card["bday"] = _vcard_birthday(value, params.get("X-APPLE-OMIT-YEAR"))
        elif name in ("X-ABDATE", "ANNIVERSARY"):
            d = _vcard_birthday(value, params.get("X-APPLE-OMIT-YEAR"))
            if d is not None:
                card["dates"].append((group, d))
        elif name == "X-ABLABEL" and group:
            card["labels"][group] = _vcard_unescape(value)
    return people


def _vcard_date_label(raw):
    """기기 연락처의 이름표 — `_$!<Anniversary>!$_` 같은 기본 이름은 `기념일`, 빈 것도 `기념일`."""
    text = collapsed_spaces(normalized(raw))
    if text.startswith("_$!<") and text.endswith(">!$_"):
        return "기념일"
    return text or "기념일"


def import_name_key(name):
    return folded("".join(ch for ch in name if not ch.isspace()))


def _phone_key(number):
    digits = "".join(c for c in number if "0" <= c <= "9")
    if "+" in number and digits.startswith("82"):
        digits = "0" + digits[2:]
    return digits if len(digits) >= 7 else None


def _contact_keys(f):
    out = {"t:" + k for k in (_phone_key(f["mobile"]), _phone_key(f["office"]), _phone_key(f["fax"])) if k}
    email = f["email"].strip(" ").lower()
    if email:
        out.add("e:" + email)
    return out


def import_match(incoming, existing):
    prepared = [(e, import_name_key(e["name"]), _contact_keys(e["fields"])) for e in existing]
    out = []
    for p in incoming:
        name, wanted = import_name_key(p["name"]), _contact_keys(p["fields"])
        same = [x for x in prepared if x[1] == name]
        hit = next((x for x in same if wanted <= x[2]), None)
        if hit:
            out.append({"verdict": "duplicate", "existingID": hit[0]["id"].upper()})
        elif same:
            out.append({"verdict": "possibleSame", "existingID": same[0][0]["id"].upper()})
        else:
            hit = next((x for x in prepared if wanted and x[2] & wanted), None)
            out.append({"verdict": "possibleSame", "existingID": hit[0]["id"].upper()} if hit else {"verdict": "new", "existingID": None})
    return out


# ── 날 수 (RelativeDay) ──────────────────────────────────────────────────────

def relative_day(days: int) -> str:
    if days == 0:
        return "오늘"
    if days == 1:
        return "어제"
    if days == -1:
        return "내일"
    n = abs(days)
    suffix = "전" if days > 0 else "후"
    if n < 7:
        return f"{n}일 {suffix}"
    if n < 30:
        return f"{n // 7}주 {suffix}"
    if n < 365:
        return f"{n // 30}개월 {suffix}"
    return f"{n // 365}년 {suffix}"


# ── 연락처 (ContactName · ContactNote) ───────────────────────────────────────

def east_asian(text: str) -> bool:
    chars = [ch for ch in text if not ch.isspace()]
    return bool(chars) and all(0xAC00 <= ord(ch) <= 0xD7A3 or 0x4E00 <= ord(ch) <= 0x9FFF for ch in chars)


def contact_name(given: str, family: str) -> str:
    g = collapsed_spaces(normalized(given))
    f = collapsed_spaces(normalized(family))
    if not g:
        return f
    if not f:
        return g
    if east_asian(f) and east_asian(g):
        return f + g
    return g + " " + f


def contact_note(phones: list[str], emails: list[str]) -> str:
    seen, parts = set(), []
    for raw in phones + emails:
        item = collapsed_spaces(normalized(raw))
        if not item or item in seen:
            continue
        seen.add(item)
        parts.append(item)
    return " · ".join(parts)[:500]


# ── 관계 지표 (DyadMetrics · NetworkOverview · TraitDistribution · RelationGraph) ─

import math

DAYS_PER_MONTH = 30.4375


def dyad_metrics(records: list[dict], first_met, today: int, type_count: int = 9) -> dict:
    past = sorted([r for r in records if r["day"] <= today], key=lambda r: (-r["day"], r["id"].upper()))
    last_year = [r for r in past if today - r["day"] <= 364]
    recent = [r for r in past if today - r["day"] <= 181]
    previous = [r for r in past if 182 <= today - r["day"] <= 364]
    out = {
        "total": len(past), "lastYear": len(last_year), "daysSinceLast": None, "spanDays": None,
        "spanFromFirstMeeting": first_met is not None, "perMonthTenths": None, "frequencyText": None,
        "trend": None, "recentHalf": len(recent), "previousHalf": len(previous),
        "diversityClass": None, "typeCounts": [],
        "pastIDs": [r["id"] for r in past], "lastYearIDs": [r["id"] for r in last_year],
        "recentHalfIDs": [r["id"] for r in recent], "previousHalfIDs": [r["id"] for r in previous],
        "firstID": past[-1]["id"] if past else None, "lastID": past[0]["id"] if past else None,
        "spanText": None,
    }
    if not past:
        return out
    last, first = past[0], past[-1]
    out["daysSinceLast"] = today - last["day"]
    out["spanDays"] = max(0, last["day"] - (first_met if first_met is not None else first["day"]))
    out["spanText"] = span_text(out["spanDays"])
    if len(past) >= 3:
        days = max(float(today - first["day"]), DAYS_PER_MONTH)
        per_month = float(len(past)) * DAYS_PER_MONTH / days
        out["perMonthTenths"] = math.floor(per_month * 10 + 0.5)
        out["frequencyText"] = frequency_text(per_month)
    if len(past) >= 4:
        diff = len(recent) - len(previous)
        out["trend"] = "rising" if diff >= 2 else ("falling" if diff <= -2 else "steady")
    counts: dict = {}
    for r in past:
        counts[r["type"]] = counts.get(r["type"], 0) + 1
    out["typeCounts"] = [{"type": t, "count": c} for t, c in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))]
    if len(past) >= 3 and type_count > 1:
        n = float(len(past))
        entropy = 0.0
        for item in out["typeCounts"]:
            p_ = item["count"] / n
            entropy -= p_ * math.log(p_)
        normalized_ = entropy / math.log(float(type_count))
        out["diversityClass"] = "mostlyOne" if normalized_ < 0.25 else ("several" if normalized_ < 0.6 else "even")
    return out


def span_text(days: int) -> str:
    days = max(0, days)
    if days < 30:
        return f"{days}일"
    years = days // 365
    months = min((days % 365) // 30, 11)
    if years > 0 and months > 0:
        return f"{years}년 {months}개월"
    if years > 0:
        return f"{years}년"
    return f"{months}개월"


# ── 인연 연표 (RelationshipMilestones · 빌드 41 · 1.1 · FR-056) ─────────────────────────
# 처음 만남 · 첫 기록(처음 만난 날과 같은 날이면 뺌) · 10/50/100/200/500/1000번째 기록 · 가장 많이 만난 해(3건 이상 · 두 해 이상 ·
# 같으면 늦은 해 · 그해 마지막 기록 날) · 마지막 기록(2건 이상) · 다가오는 만남. 차례는 날 → 종류 → 만든 순서.

MILESTONE_THRESHOLDS = [10, 50, 100, 200, 500, 1000]
MILESTONE_KINDS = ["firstMet", "firstRecord", "countReached", "busiestYear", "lastRecord", "upcoming"]
MILESTONE_TITLES = {"firstMet": "처음 만남", "firstRecord": "첫 기록", "busiestYear": "가장 많이 만난 해",
                    "lastRecord": "마지막 기록", "upcoming": "다가오는 만남"}


def milestones(records, first_met_day, first_met_year, today):
    key = lambda r: (r["day"], r["id"].upper())
    past = sorted((r for r in records if r["day"] <= today), key=key)
    future = sorted((r for r in records if r["day"] > today), key=key)
    out = []
    def add(kind, day, year, count=None, rid=None):
        title = f"{count}번째 기록" if kind == "countReached" else MILESTONE_TITLES[kind]
        out.append({"kind": kind, "day": day, "year": year, "count": count,
                    "recordID": rid.upper() if rid else None, "title": title})
    if first_met_day is not None:
        add("firstMet", first_met_day, first_met_year if first_met_year is not None else 0)
    if past and past[0]["day"] != first_met_day:
        add("firstRecord", past[0]["day"], past[0]["year"], rid=past[0]["id"])
    for t in MILESTONE_THRESHOLDS:
        if len(past) >= t:
            r = past[t - 1]
            add("countReached", r["day"], r["year"], count=t, rid=r["id"])
    years = {}
    for r in past:
        years.setdefault(r["year"], []).append(r)
    if len(past) >= 3 and len(years) >= 2:
        best_year = max(years, key=lambda y: (len(years[y]), y))
        add("busiestYear", max(r["day"] for r in years[best_year]), best_year, count=len(years[best_year]))
    if len(past) >= 2:
        add("lastRecord", past[-1]["day"], past[-1]["year"], rid=past[-1]["id"])
    if future:
        add("upcoming", future[0]["day"], future[0]["year"], rid=future[0]["id"])
    order = {k: i for i, k in enumerate(MILESTONE_KINDS)}
    ranked = sorted(enumerate(out), key=lambda e: (e[1]["day"], order[e[1]["kind"]], e[0]))
    return [m for _, m in ranked]


def milestone_summary(records, first_met_day, first_met_year, today):
    past = [r for r in records if r["day"] <= today]
    if first_met_day is not None and first_met_year is not None:
        start_day, start_year = first_met_day, first_met_year
    elif past:
        first = min(past, key=lambda r: (r["day"], r["id"].upper()))
        start_day, start_year = first["day"], first["year"]
    else:
        return None
    return f"{start_year}년부터 · 인연 {span_text(today - start_day)} · 기록 {len(past)}건"


def frequency_text(per_month: float) -> str:
    tenths = math.floor(per_month * 10 + 0.5)
    if tenths >= 10:
        if tenths % 10 == 0:
            return f"한 달에 약 {tenths // 10}번"
        return f"한 달에 약 {tenths // 10}.{tenths % 10}번"
    per_year = math.floor(per_month * 12 + 0.5)
    if per_year >= 1:
        return f"1년에 약 {per_year}번"
    return "1년에 1번 미만"


def network_overview(people: list[dict], today: int, year_start: int, year_end: int, neglect_days: int) -> dict:
    def by_name(p):
        return (folded(p["name"]), p["id"].upper())
    active = [p for p in people if p["lastDay"] is not None and today - p["lastDay"] <= 364]
    new = sorted([p for p in people if p["firstMetDay"] is not None and year_start <= p["firstMetDay"] <= year_end],
                 key=lambda p: (-p["firstMetDay"],) + by_name(p))
    quiet = sorted([p for p in people if p["lastDay"] is not None and today - p["lastDay"] >= neglect_days],
                   key=lambda p: (p["lastDay"],) + by_name(p))
    none = sorted([p for p in people if p["lastDay"] is None], key=by_name)
    return {"total": len(people), "activeCount": len(active), "newThisYearIDs": [p["id"] for p in new],
            "quietIDs": [p["id"] for p in quiet], "noRecordIDs": [p["id"] for p in none]}


def trait_buckets(items: list[dict], limit: int = 8) -> list[dict]:
    labels, members, order, unspecified = {}, {}, [], []
    for item in items:
        seen = set()
        for raw in item["values"]:
            value = normalized(raw)
            if not value:
                continue
            key = folded(value)
            if key in seen:
                continue
            seen.add(key)
            if key not in labels:
                labels[key] = value
                order.append(key)
            members.setdefault(key, []).append(item["id"])
        if not seen:
            unspecified.append(item["id"])
    ordered = sorted(order, key=lambda k: (-len(members[k]), k))
    keep = max(limit - 1, 0) if len(ordered) > limit else len(ordered)
    out = [{"label": labels[k], "count": len(members[k]), "ids": members[k], "isUnspecified": False, "isRest": False}
           for k in ordered[:keep]]
    if len(ordered) > keep:
        rest = set(ordered[keep:])
        ids, seen_ids = [], set()
        for item in items:
            keys = [folded(normalized(v)) for v in item["values"]]
            if any(k in rest for k in keys) and item["id"] not in seen_ids:
                seen_ids.add(item["id"])
                ids.append(item["id"])
        out.append({"label": f"그 밖에 {len(rest)}가지", "count": len(ids), "ids": ids, "isUnspecified": False, "isRest": True})
    if unspecified:
        out.append({"label": "미지정", "count": len(unspecified), "ids": unspecified, "isUnspecified": True, "isRest": False})
    return out


def graph_edges(people: list[dict], records: list[list[str]], clique_limit: int = 12, ties=None) -> list[dict]:
    known = {p["id"].upper() for p in people}
    edges: dict = {}

    def touch(x, y, field, share=0.0):
        x, y = x.upper(), y.upper()
        if x == y or x not in known or y not in known:
            return
        a, b = (x, y) if x < y else (y, x)
        e = edges.setdefault((a, b), {"a": a, "b": b, "together": 0, "togetherWeight": 0.0, "introduced": False,
                                      "sameOrganization": False, "acquainted": False})
        if field == "together":
            e["together"] += 1
            e["togetherWeight"] += share
        else:
            e[field] = True

    for participants in records:
        seen, unique = set(), []
        for pid in participants:
            u = pid.upper()
            if u in known and u not in seen:
                seen.add(u)
                unique.append(u)
        # 큰 기록의 무게 낮추기 (빌드 16 · 조사 보고서 지금 4) — n명 기록의 각 쌍에 1/(n−1).
        share = 1.0 / (len(unique) - 1) if len(unique) > 1 else 0.0
        for i in range(len(unique)):
            for j in range(i + 1, len(unique)):
                touch(unique[i], unique[j], "together", share)
    for p in people:
        if p.get("introducedBy"):
            touch(p["id"], p["introducedBy"], "introduced")
    for x, y in (ties or []):
        touch(x, y, "acquainted")
    groups: dict = {}
    for p in people:
        key = folded(p.get("organization") or "")
        if key:
            groups.setdefault(key, []).append(p)
    for key in sorted(groups):
        members = sorted(groups[key], key=lambda p: (folded(p["name"]), p["id"].upper()))
        if len(members) < 2:
            continue
        if len(members) <= clique_limit:
            for i in range(len(members)):
                for j in range(i + 1, len(members)):
                    touch(members[i]["id"], members[j]["id"], "sameOrganization")
        else:
            for i in range(len(members)):
                touch(members[i]["id"], members[(i + 1) % len(members)]["id"], "sameOrganization")
    return [edges[k] for k in sorted(edges)]


# ── 아는 사이 후보 (AcquaintanceSuggestions · 빌드 16 · 조사 보고서 지금 5) ───────────────────
# 사실만 근거로 — 같은 기록에 함께 나온 횟수, 같은 사람이 둘 다 소개함. 점수 · 퍼센트는 없다.
# 이미 아는 사이 · 한쪽이 다른 쪽을 소개 · "아니요" 한 쌍은 빼고, 함께한 기록 수 → 같은 소개자 → 이름 순.

SUGGESTION_LIMIT = 30
SUGGESTION_INTRODUCER_GROUP = 12


def pair_key(x, y):
    x, y = x.upper(), y.upper()
    return f"{x}|{y}" if x < y else f"{y}|{x}"


def acquaintance_suggestions(people, records, ties, declined, limit=SUGGESTION_LIMIT):
    by_id = {p["id"].upper(): p for p in people}
    edges = {(e["a"], e["b"]): e for e in graph_edges(people, records, 12, ties)}
    declined = {pair_key(*d.split("|")) for d in declined if d.count("|") == 1}   # 차례 · 대소문자와 상관없이
    found = {}
    for (a, b), e in edges.items():
        if e["together"] > 0 and not e["acquainted"] and not e["introduced"]:
            found[(a, b)] = {"together": e["together"], "introducer": None}
    groups = {}
    for p in people:
        x = (p.get("introducedBy") or "").upper()
        if x and x in by_id and x != p["id"].upper():
            groups.setdefault(x, []).append(p["id"].upper())
    for x in sorted(groups):
        members = sorted(groups[x])
        if len(members) < 2 or len(members) > SUGGESTION_INTRODUCER_GROUP:
            continue
        for i in range(len(members)):
            for j in range(i + 1, len(members)):
                key = (members[i], members[j])
                e = edges.get(key)
                if e and (e["acquainted"] or e["introduced"]):
                    continue
                item = found.setdefault(key, {"together": e["together"] if e else 0, "introducer": None})
                item["introducer"] = x

    def name_key(i):
        return (folded(by_id[i]["name"]), i)

    out = []
    for (a, b), item in found.items():
        if pair_key(a, b) in declined:
            continue
        first, second = sorted((a, b), key=name_key)
        out.append({"a": first, "b": second, "together": item["together"], "introducer": item["introducer"]})
    out.sort(key=lambda s: (-s["together"], 0 if s["introducer"] else 1, name_key(s["a"]), name_key(s["b"])))
    return out[:limit]


# ── 모임 찾기 (CommunityDetection · CommunityNaming) ─────────────────────────
# Swift 와 덧셈 차례까지 같게 쓴다 — 이웃은 번호 순, 무게는 들어온 차례로 더한다.

def _graph_from_links(n, links):
    merged = [dict() for _ in range(n)]
    loops = [0.0] * n
    for l in links:
        i, j, w = l["i"], l["j"], l["weight"]
        if not (w > 0 and i < n and j < n):
            continue
        if i == j:
            loops[i] += w
        else:
            merged[i][j] = merged[i].get(j, 0.0) + w
            merged[j][i] = merged[j].get(i, 0.0) + w
    return _graph(_sorted_neighbors(merged), loops)


def _sorted_neighbors(merged):
    return [[(k, d[k]) for k in sorted(d)] for d in merged]


def _graph(neighbors, loops):
    degree, total = [], 0.0
    for i in range(len(loops)):
        k = 2 * loops[i]
        for _, w in neighbors[i]:
            k += w
        degree.append(k)
        total += loops[i]
        for node, w in neighbors[i]:
            if node > i:
                total += w
    return {"neighbors": neighbors, "loops": loops, "degree": degree, "total": total}


def _local_moving(g, resolution, epsilon, max_passes):
    n = len(g["loops"])
    two_m = 2 * g["total"]
    community = list(range(n))
    total = list(g["degree"])
    moved_any = False
    for _ in range(max_passes):
        moved = False
        for i in range(n):
            k = g["degree"][i]
            current = community[i]
            order, weight_to = [], {}
            for node, w in g["neighbors"][i]:
                c = community[node]
                if c not in weight_to:
                    order.append(c)
                    weight_to[c] = 0.0
                weight_to[c] += w
            total[current] -= k
            best = current
            best_gain = weight_to.get(current, 0.0) - resolution * total[current] * k / two_m
            for c in order:
                if c == current:
                    continue
                gain = weight_to.get(c, 0.0) - resolution * total[c] * k / two_m
                if gain > best_gain + epsilon:
                    best, best_gain = c, gain
            total[best] += k
            if best != current:
                community[i] = best
                moved = moved_any = True
        if not moved:
            break
    return community, moved_any


def _renumber(community):
    mapping, out = {}, []
    for c in community:
        if c not in mapping:
            mapping[c] = len(mapping)
        out.append(mapping[c])
    return out, len(mapping)


def _aggregate(g, community, count):
    loops = [0.0] * count
    merged = [dict() for _ in range(count)]
    for i in range(len(g["loops"])):
        loops[community[i]] += g["loops"][i]
        for node, w in g["neighbors"][i]:
            if node <= i:
                continue
            a, b = community[i], community[node]
            if a == b:
                loops[a] += w
            else:
                merged[a][b] = merged[a].get(b, 0.0) + w
                merged[b][a] = merged[b].get(a, 0.0) + w
    return _graph(_sorted_neighbors(merged), loops)


def split_connected(communities, n, links):
    neighbors = [[] for _ in range(n)]
    for l in links:
        if l["weight"] > 0 and l["i"] != l["j"] and l["i"] < n and l["j"] < n:
            neighbors[l["i"]].append(l["j"])
            neighbors[l["j"]].append(l["i"])
    out = []
    for community in communities:
        members, seen = set(community), set()
        for start in sorted(community):
            if start in seen:
                continue
            component, queue, head = [], [start], 0
            seen.add(start)
            while head < len(queue):
                node = queue[head]
                head += 1
                component.append(node)
                for nxt in sorted(neighbors[node]):
                    if nxt in members and nxt not in seen:
                        seen.add(nxt)
                        queue.append(nxt)
            out.append(sorted(component))
    return sorted(out, key=lambda c: (-len(c), c[0] if c else 0))


def modularity(communities, n, links, resolution=1.0):
    group = [-1] * n
    for idx, c in enumerate(communities):
        for node in c:
            if node < n:
                group[node] = idx
    m = 0.0
    inside = [0.0] * len(communities)
    degree = [0.0] * len(communities)
    for l in links:
        if not (l["i"] < n and l["j"] < n and l["weight"] > 0):
            continue
        m += l["weight"]
        gi, gj = group[l["i"]], group[l["j"]]
        if gi >= 0:
            degree[gi] += l["weight"]
        if gj >= 0:
            degree[gj] += l["weight"]
        if gi == gj and gi >= 0:
            inside[gi] += l["weight"]
    if m <= 0:
        return 0.0
    q = 0.0
    for c in range(len(communities)):
        share = degree[c] / (2 * m)
        q += inside[c] / m - resolution * share * share
    return q


def louvain(n, links, resolution=1.0, epsilon=1e-7, max_levels=10, max_passes=50):
    if n <= 0:
        return {"communities": [], "modularity": 0.0}
    base = _graph_from_links(n, links)
    if not base["total"] > 0:
        return {"communities": [[i] for i in range(n)], "modularity": 0.0}
    membership = list(range(n))
    g = base
    for _ in range(max_levels):
        community, moved = _local_moving(g, resolution, epsilon, max_passes)
        if not moved:
            break
        renumbered, count = _renumber(community)
        membership = [renumbered[x] for x in membership]
        g = _aggregate(g, renumbered, count)
    groups = [[] for _ in range((max(membership) if membership else -1) + 1)]
    for person, grp in enumerate(membership):
        groups[grp].append(person)
    split = split_connected([c for c in groups if c], n, links)
    return {"communities": split, "modularity": modularity(split, n, links, resolution)}


def community_name(members):
    def top(values):
        counts, labels = {}, {}
        for person_values in values:
            seen = set()
            for raw in person_values:
                v = normalized(raw or "")
                if not v:
                    continue
                key = folded(v)
                if key in seen:
                    continue
                seen.add(key)
                counts[key] = counts.get(key, 0) + 1
                labels.setdefault(key, v)
        best = sorted([(k, c) for k, c in counts.items() if c >= 2], key=lambda kc: (-kc[1], kc[0]))
        return (labels[best[0][0]], best[0][1]) if best else None
    # 이슈 81 · D-74: 갈래(소속 · 태그 · 경로)를 함께 견줘 가장 많은 사람이 같은 값. 수가 같으면 갈래 차례.
    org = top([[m.get("organization") or ""] for m in members])
    tag = top([m.get("tags", []) for m in members])
    met = top([[m.get("metThrough") or ""] for m in members])
    found = [(c[1], -order, c[0]) for order, c in enumerate([org, ("#" + tag[0], tag[1]) if tag else None, met]) if c]
    return max(found)[2] if found else None


# ── 시점에 따른 관계 변화 (TemporalNetwork · D-32) ───────────────────────────
# 사람 · 기록 · 아는 사이는 번호로 받는다 (번호 차례 = 이름 순). 시점마다 창(365일) 안의 함께한 기록을
# 반감기 182.625일로 줄여 더하고, 소개 · 아는 사이는 두 사람이 그 시점에 있으면 1 을 더한다.

TEMPORAL_WINDOW = 365
TEMPORAL_HALF_LIFE = 182.625
TEMPORAL_MIN_EDGES = 10
TEMPORAL_MIN_MODULARITY = 0.3
TEMPORAL_MIN_GROUP = 3
TEMPORAL_MATCH = 0.3
TEMPORAL_SIZE_CHANGE = 0.3
TEMPORAL_INCLUSION = 0.5


def temporal_slices(people, records, ties, slice_days):
    n = len(people)
    first_record = [None] * n
    for r in records:
        for x in set(r["participants"]):
            if 0 <= x < n and (first_record[x] is None or r["day"] < first_record[x]):
                first_record[x] = r["day"]
    known = []
    for i, p in enumerate(people):
        days = [d for d in (p.get("firstMetDay"), first_record[i]) if d is not None]
        known.append(min(days) if days else None)
    pair_sets = []
    intro = set()
    for i, p in enumerate(people):
        j = p.get("introducedBy")
        if j is not None and 0 <= j < n and j != i:
            intro.add((min(i, j), max(i, j)))
    tie = set()
    for a, b in ties:
        if a != b and 0 <= a < n and 0 <= b < n:
            tie.add((min(a, b), max(a, b)))
    out = []
    for t in slice_days:
        present = [i for i in range(n) if known[i] is not None and known[i] <= t]
        pres = set(present)
        weight = {}
        for r in records:
            d = r["day"]
            if d > t or d <= t - TEMPORAL_WINDOW:
                continue
            ps = sorted(set(x for x in r["participants"] if x in pres))
            if len(ps) < 2:
                continue
            w = 0.5 ** ((t - d) / TEMPORAL_HALF_LIFE) / (len(ps) - 1)
            for a in range(len(ps)):
                for b in range(a + 1, len(ps)):
                    key = (ps[a], ps[b])
                    weight[key] = weight.get(key, 0.0) + w
        for key in sorted(intro | tie):
            if key[0] in pres and key[1] in pres:
                add = (1.0 if key in intro else 0.0) + (1.0 if key in tie else 0.0)
                weight[key] = weight.get(key, 0.0) + add
        edges = sorted(weight.items())
        linked = sorted(set(i for (a, b), _ in edges for i in (a, b)))
        status, communities = "sparse", []
        if len(edges) >= TEMPORAL_MIN_EDGES:
            node = {p: k for k, p in enumerate(present)}
            links = [{"i": node[a], "j": node[b], "weight": w} for (a, b), w in edges]
            found = louvain(len(present), links)
            groups = [[present[k] for k in c] for c in found["communities"] if len(c) >= TEMPORAL_MIN_GROUP]
            if found["modularity"] >= TEMPORAL_MIN_MODULARITY and groups:
                status, communities = "shown", groups
            else:
                status = "unclear"
        out.append({"day": t, "present": present, "linked": linked, "status": status,
                    "edges": [[a, b, w] for (a, b), w in edges], "communities": communities})
    return out


def temporal_match(x, y, threshold=TEMPORAL_MATCH):
    """두 모임을 같은 모임의 앞뒤로 볼까 — Jaccard 가 문턱 이상이거나, 작은 쪽의 절반 이상이 큰 쪽에 들어 있다 (GED 포함도)."""
    a, b = set(x), set(y)
    if not a or not b:
        return False
    both = len(a & b)
    return both / len(a | b) >= threshold or both / min(len(a), len(b)) >= TEMPORAL_INCLUSION


def temporal_changes(slices, threshold=TEMPORAL_MATCH):
    events = []
    dormant = []   # 앞에서 최근 기록 없음이 된 모임 — 다시 보이면 다시 모임 (빌드 16 · 조사 보고서 지금 2)
    for s in range(1, len(slices)):
        prev, cur = slices[s - 1]["communities"], slices[s]["communities"]
        succ = [[c for c in range(len(cur)) if temporal_match(prev[p], cur[c], threshold)] for p in range(len(prev))]
        pred = [[p for p in range(len(prev)) if temporal_match(prev[p], cur[c], threshold)] for c in range(len(cur))]
        woke = []
        for c, group in enumerate(cur):
            if not pred[c]:
                back = next((k for k in range(len(dormant) - 1, -1, -1) if temporal_match(dormant[k], group, threshold)), None)
                if back is None:
                    events.append({"slice": s, "kind": "new", "members": group})
                else:
                    woke.append(back)
                    events.append({"slice": s, "kind": "returned", "members": group})
            elif len(pred[c]) >= 2:
                events.append({"slice": s, "kind": "merged", "members": group})
            else:
                p = pred[c][0]
                if len(succ[p]) >= 2:
                    continue
                ratio = (len(group) - len(prev[p])) / len(prev[p])
                if ratio > TEMPORAL_SIZE_CHANGE:
                    events.append({"slice": s, "kind": "grew", "members": group})
                elif ratio < -TEMPORAL_SIZE_CHANGE:
                    events.append({"slice": s, "kind": "shrank", "members": group})
                else:
                    events.append({"slice": s, "kind": "steady", "members": group})
        dormant = [d for k, d in enumerate(dormant) if k not in woke]
        for p, group in enumerate(prev):
            if not succ[p]:
                events.append({"slice": s, "kind": "faded", "members": group})
                dormant.append(group)
            elif len(succ[p]) >= 2:
                events.append({"slice": s, "kind": "split", "members": group})
    return events


# ── 입력 상태 (InputReadiness) ───────────────────────────────────────────────

READINESS_TITLES = {"traits": "특성 분포", "firstMet": "올해 처음 만남", "review": "돌아보기", "graph": "관계도", "groups": "모임 찾기"}


def input_readiness(i: dict) -> list[dict]:
    n = i["people"]
    def toward(count, pct):
        return min(float(count * 100) / float(n * pct), 1.0) if n > 0 else 0.0
    def percent(count):
        return (count * 200 + n) // (2 * n) if n > 0 else 0
    def need(count, pct):
        return max((n * pct + 99) // 100 - count, 0)
    def level(p):
        return "ready" if p >= 1 else ("almost" if p >= 0.6 else "notYet")
    items = []
    empty = "사람을 적으면 시작합니다."
    typed = min(i["withRelationshipType"], i["withMetThrough"])
    tp = min(min(float(n) / 20.0, toward(typed, 80)), 1.0)
    if n < 20:
        th = f"사람을 {20 - n}명 더 적으면 분포가 뜻을 갖습니다."
    elif need(typed, 80) > 0:
        th = f"관계 유형 · 알게 된 경로를 {need(typed, 80)}명 더 채우면 분포가 정확해집니다."
    else:
        th = "내 인연의 구성이 믿을 만하게 보입니다."
    items.append({"feature": "traits", "level": level(tp), "progress": tp,
                  "current": f"사람 {n}명 · 관계 유형과 경로를 적은 사람 {percent(typed)}%", "hint": th})
    fp = toward(i["withFirstMet"], 50); fn = need(i["withFirstMet"], 50)
    items.append({"feature": "firstMet", "level": level(fp), "progress": fp,
                  "current": f"처음 만난 날을 적은 사람 {i['withFirstMet']}명 / {n}명",
                  "hint": empty if n == 0 else f"처음 만난 날을 {fn}명 더 적으면 올해 처음 만남과 인연 기간이 정확해집니다." if fn > 0
                          else "올해 처음 만난 사람과 인연 기간이 정확하게 보입니다."})
    rp = toward(i["withRecords"], 50); rn = need(i["withRecords"], 50)
    items.append({"feature": "review", "level": level(rp), "progress": rp,
                  "current": f"기록이 있는 사람 {i['withRecords']}명 / {n}명",
                  "hint": empty if n == 0 else f"{rn}명과의 기록을 더 남기면 최근 기록 없음 · 관계 돌아보기가 뜻을 갖습니다." if rn > 0
                          else "오래 기록이 없는 인연과 사람마다의 흐름이 보입니다."})
    gp = toward(i["linkedPeople"], 30); gn = need(i["linkedPeople"], 30)
    items.append({"feature": "graph", "level": level(gp), "progress": gp,
                  "current": f"서로 이어진 사람 {i['linkedPeople']}명 / {n}명 ({percent(i['linkedPeople'])}%)",
                  "hint": empty if n == 0 else f"{gn}명을 더 이으면 관계도에 모양이 드러납니다 — 아는 사이를 고르거나, 기록에 함께한 사람을 두 명 이상 넣으세요." if gn > 0
                          else "사람들 사이의 연결이 관계도에 드러납니다."})
    op = min(min(float(i["strongEdges"]) / 20.0, float(i["linkedPeople"]) / 10.0), 1.0)
    es, ls = max(20 - i["strongEdges"], 0), max(10 - i["linkedPeople"], 0)
    if es > 0 or ls > 0:
        parts = []
        if es > 0:
            parts.append(f"진한 선 {es}개")
        if ls > 0:
            parts.append(f"이어진 사람 {ls}명")
        oh = " · ".join(parts) + " 더 있으면 모임(그룹)을 찾아 관계도에 묶어 보여 줍니다."
    else:
        oh = "모임(그룹)을 찾을 만큼 연결이 쌓였습니다."
    items.append({"feature": "groups", "level": level(op), "progress": op,
                  "current": f"진한 선 {i['strongEdges']}개 · 이어진 사람 {i['linkedPeople']}명", "hint": oh})
    return items


def readiness_summary(items):
    ready = sum(1 for x in items if x["level"] == "ready")
    head = f"{len(items)}가지 중 {ready}가지 준비됨"
    nxt = next((x for x in items if x["level"] != "ready"), None)
    return head + " · 모두 준비됨" if nxt is None else head + " · 다음: " + READINESS_TITLES[nxt["feature"]]


# ── 관계 유형 · 알게 된 경로 선택지 (RelationshipPresets.choices) ───────────

def preset_choices(presets: list[str], used: list[str]) -> list[str]:
    counts: dict = {}
    for raw in used:
        v = normalized(raw)
        if not v or v in presets:
            continue
        counts[v] = counts.get(v, 0) + 1
    extras = sorted(counts, key=lambda v: (-counts[v], folded(v), v))
    return presets + extras


# ── 선택지 내 맘대로 (ChoiceEditing · FR-035 · 9판) ──────────────────────────
# 숨긴 것을 먼저 모으고, 보일 후보를 차례대로 한 줄에 세운 뒤 숨긴 것 · 겹침을 걸러 낸다(Swift 는 하나씩 붙이며 거른다).

def choice_hidden(fixed, setting):
    if setting is None:
        return []
    seen = []
    for v in (normalized(x) for x in setting["hidden"]):
        if v and v not in fixed and v not in seen:
            seen.append(v)
    return seen


def choice_visible(presets, fixed, setting):
    # 숨길 수 없는 것(소개)이 늘 맨 앞 (이슈 123).
    if setting is None:
        return fixed + [p for p in presets if p not in fixed]
    hidden = set(choice_hidden(fixed, setting))
    line = fixed + [normalized(x) for x in setting["items"]] + presets
    out = []
    for v in line:
        if v and v not in hidden and v not in out:
            out.append(v)
    return out


def choice_list(presets, fixed, setting, used):
    shown = choice_visible(presets, fixed, setting)
    hidden = set(choice_hidden(fixed, setting))
    counts: dict = {}
    for v in (normalized(x) for x in used):
        if v and v not in shown and v not in hidden:
            counts[v] = counts.get(v, 0) + 1
    return shown + sorted(counts, key=lambda v: (-counts[v], folded(v), v))


def choice_op(case):
    items, hidden, value = list(case["items"]), list(case["hidden"]), case["value"]
    if case["op"] == "add":
        v = normalized(value)
        if v and v not in items:
            items.append(v)
            hidden = [h for h in hidden if h != v]
    elif case["op"] == "hide":
        if value not in case["fixed"] and value in items:
            items = [i for i in items if i != value]
            if value not in hidden:
                hidden.append(value)
    elif case["op"] == "remove":
        # 숨긴 것만, 기본 선택지가 아닌 것만 지운다 (이슈 121). 사람에게 적힌 말은 화면이 먼저 막는다.
        if value in hidden and value not in case.get("presets", []):
            hidden = [h for h in hidden if h != value]
    elif case["op"] == "show":
        if value in hidden:
            hidden = [h for h in hidden if h != value]
            if value not in items:
                items.append(value)
    return {"items": items, "hidden": hidden}


# ── 한 해 돌아보기 (YearInReview · FR-059) ───────────────────────────────────
# 사람마다 기록한 해의 집합을 먼저 만들고 거기서 새로 · 다시를 가른다(Swift 는 처음 해 하나만 기억한다).

def year_review_years(records, people, today, current_year):
    years = {current_year}
    years |= {r["year"] for r in records if r["day"] <= today and r["year"] <= current_year}
    years |= {p["firstMetYear"] for p in people
              if p["firstMetYear"] is not None and p["firstMetDay"] is not None
              and p["firstMetDay"] <= today and p["firstMetYear"] <= current_year}
    return sorted(years)


def year_review(year, records, people, today):
    past = [r for r in records if r["day"] <= today]
    in_year = [r for r in past if r["year"] == year]
    prev = [r for r in past if r["year"] == year - 1]
    years_of: dict = {}
    for r in past:
        for pid in r["participants"]:
            years_of.setdefault(pid, set()).add(r["year"])
    met = {pid for r in in_year for pid in r["participants"]}
    met_before = {pid for r in prev for pid in r["participants"]}
    returning = sum(1 for pid in met if any(y < year for y in years_of[pid]))
    big = 1 << 62
    newly = [p for p in people if p["firstMetYear"] == year
             and (p["firstMetDay"] if p["firstMetDay"] is not None else -big) <= today]
    newly.sort(key=lambda p: (p["firstMetDay"] if p["firstMetDay"] is not None else big, p["sortKey"], p["id"].upper()))
    monthly = [sum(1 for r in in_year if r["month"] == m) for m in range(1, 13)]
    unknown = sum(1 for r in in_year if r["month"] is None or not 1 <= r["month"] <= 12)
    top = max(monthly)
    busiest = monthly.index(top) + 1 if top > 0 else None
    counts: dict = {}
    for r in in_year:
        counts[r["type"]] = counts.get(r["type"], 0) + 1
    types = [{"type": t, "count": c} for t, c in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))]

    # 명단 (이슈 78 · D-72) — 사람마다 처음 · 마지막 기록. 같은 날이면 기록 id(대문자)가 작은 것.
    def earliest(rs):
        out = {}
        for r in rs:
            for pid in r["participants"]:
                cand = (r["day"], r["id"].upper())
                if pid not in out or cand < out[pid]:
                    out[pid] = cand
        return out

    def latest(rs):
        out = {}
        for r in rs:
            for pid in r["participants"]:
                cand = (r["day"], r["id"].upper())
                if pid not in out or cand[0] > out[pid][0] or (cand[0] == out[pid][0] and cand[1] < out[pid][1]):
                    out[pid] = cand
        return out

    keys = {}
    for p in people:
        keys.setdefault(p["id"], p["sortKey"])
    first_year = {pid: min(ys) for pid, ys in years_of.items()}
    first_in, last_in, last_before = earliest(in_year), latest(in_year), latest(prev)
    ids_by_upper = {}
    for r in records:
        ids_by_upper[r["id"].upper()] = r["id"]

    def entry(pid, held):
        return {"id": pid, "record": ids_by_upper[held[1]], "day": held[0]}

    k = lambda pid: keys.get(pid, "")
    together = [entry(pid, last_in[pid]) for pid in sorted(met, key=lambda q: (k(q), q.upper()))]
    fresh_ids = sorted((q for q in met if first_year[q] == year), key=lambda q: (first_in[q][0], k(q), q.upper()))
    back_ids = sorted((q for q in met if first_year[q] != year), key=lambda q: (-last_in[q][0], k(q), q.upper()))
    rest_ids = sorted(met_before - met, key=lambda q: (last_before[q][0], k(q), q.upper()))
    month_records = [[r["id"] for r in sorted((r for r in in_year if r["month"] == m), key=lambda r: (r["day"], r["id"].upper()))]
                     for m in range(1, 13)]
    return {"year": year, "recordCount": len(in_year), "previousRecordCount": len(prev), "peopleCount": len(met),
            "newlyMet": [p["id"] for p in newly], "fresh": len(met) - returning, "returning": returning,
            "resting": len(met_before - met), "monthly": monthly, "unknownMonth": unknown,
            "busiestMonth": busiest, "types": types,
            "monthRecords": month_records,
            "together": together,
            "freshPeople": [entry(q, first_in[q]) for q in fresh_ids],
            "returningPeople": [entry(q, last_in[q]) for q in back_ids],
            "restingPeople": [entry(q, last_before[q]) for q in rest_ids]}


# ── 관계도 이름표 차례 (LabelPriority · 이슈 73) ───────────────────────────────
# 모임마다 줄을 세우고 한 바퀴씩 돌며 하나씩 뽑는다(Swift 는 돌림 번호로 짚는다).

def label_priority(items, first):
    key = lambda it: (-it["records"], it["nameKey"], it["index"])
    rest = [it for it in items if it["index"] != first]
    groups = {}
    for it in rest:
        if it["community"] is not None:
            groups.setdefault(it["community"], []).append(it)
    queues = [sorted(m, key=key) for _, m in sorted(groups.items(), key=lambda kv: (-max(x["records"] for x in kv[1]), kv[0]))]
    loners = sorted([it for it in rest if it["community"] is None], key=key)
    if loners:
        queues.append(loners)
    out = [first] if any(it["index"] == first for it in items) else []
    queues = [list(q) for q in queues]
    while any(queues):
        for q in queues:
            if q:
                out.append(q.pop(0)["index"])
    return out


# ── 관계도 모임 색 (CommunityColor · 이슈 75) ───────────────────────────────
# FNV-1a 32비트를 정수 곱셈 뒤 32비트로 잘라 센다(Swift 는 넘침 곱셈 &*).

def community_color(name, count=8):
    h = 0x811C9DC5
    for b in unicodedata.normalize("NFC", name).encode("utf-8"):
        h ^= b
        h = (h * 0x01000193) % (1 << 32)
    return h % count


def community_color_assign(groups, count=8):
    """이름 색이 기본 · 겹치면 빈 색 · 다 차면 가장 먼 같은 색 (이슈 76). 큰 모임 → 이름 → 차례로 정한다."""
    order = sorted(range(len(groups)), key=lambda i: (-groups[i]["size"], groups[i]["name"], i))
    users = {c: [] for c in range(count)}
    out = [0] * len(groups)
    for g in order:
        pref = community_color(groups[g]["name"], count)
        free = [(pref + s) % count for s in range(count) if not users[(pref + s) % count]]
        if free:
            color = free[0]
        else:
            def nearest(c):
                return min(math.dist((groups[g]["x"], groups[g]["y"]), (groups[o]["x"], groups[o]["y"])) for o in users[c])
            cands = [(pref + s) % count for s in range(count)]
            color = max(cands, key=lambda c: (nearest(c), -cands.index(c)))
        out[g] = color
        users[color].append(g)
    return out


# ── 연락 수단 다섯 칸 (ContactFields · ContactSorter) ─────────────────────────

CONTACT_KINDS = ("mobile", "office", "fax", "email")


def contact_fields() -> dict:
    return {"mobile": "", "office": "", "fax": "", "email": "", "other": ""}


def contact_contains(f: dict, v: str) -> bool:
    return v in (f["mobile"], f["office"], f["fax"], f["email"]) or v in f["other"].split(" · ")


def contact_place(f: dict, raw: str, kind: str) -> None:
    value = collapsed_spaces(normalized(raw))
    if not value or contact_contains(f, value):
        return
    if kind in CONTACT_KINDS and not f[kind]:
        f[kind] = value
    else:
        f["other"] = value if not f["other"] else f["other"] + " · " + value


def label_key(label: str) -> str:
    return "".join(ch for ch in label.lower() if ch.isalpha())


def label_kind(key: str):
    if not key:
        return ("none",)
    has = lambda parts: any(p in key for p in parts)
    if key == "f" or has(["fax", "팩스"]):
        return ("kind", "fax")
    if key in ("e", "email", "mail") or has(["메일"]):
        return ("kind", "email")
    if key in ("m", "c", "hp", "mp", "handphone") or has(["mobile", "iphone", "cell", "휴대", "핸드폰", "모바일"]):
        return ("kind", "mobile")
    if key in ("o", "main", "dir") or has(["office", "work", "company", "direct", "회사", "사무실", "직장", "대표", "직통"]):
        return ("kind", "office")
    if key in ("t", "tel", "phone", "telephone", "전화", "전화번호", "연락처"):
        return ("phone",)
    if has(["home", "other", "pager", "school", "집", "자택", "기타"]):
        return ("kind", "other")
    return ("unknown",)


def is_mobile(number: str) -> bool:
    digits = "".join(ch for ch in number if ch.isascii() and ch.isdigit())
    if "+" in number and digits.startswith("82"):
        digits = "0" + digits[2:]
    return 10 <= len(digits) <= 11 and digits.startswith("01") and digits[2] in "016789"


def contact_from_contact(phones: list[dict], emails: list[str]) -> dict:
    f = contact_fields()
    for p in phones:
        k = label_kind(label_key(p["label"]))
        if k[0] in ("none", "phone"):
            kind = "mobile" if is_mobile(p["value"]) else "office"
        elif k == ("kind", "email") or k[0] == "unknown":
            kind = "other"
        else:
            kind = k[1]
        contact_place(f, p["value"], kind)
    for e in emails:
        contact_place(f, e, "email")
    return f


# Swift 의 Character.isNewline 과 같은 줄바꿈들. `\r\n` 은 둘로 갈라지고 빈 조각은 버려진다.
CONTACT_SPLIT_RE = re.compile("[·,;|\n\r\x0b\x0c\x85\u2028\u2029]")


def contact_tokens(text: str) -> list[str]:
    parts = CONTACT_SPLIT_RE.split(normalized(text))
    return [p for p in (collapsed_spaces(x) for x in parts) if p]


def contact_resolve(label: str, value: str, is_email: bool):
    k = label_kind(label)
    if is_email:
        return "email" if k in (("none",), ("kind", "email")) else None
    if k[0] in ("none", "phone"):
        return "mobile" if is_mobile(value) else "office"
    # 한 글자짜리 모르는 이름표는 인식이 `T` · `M` 을 잘못 읽은 것으로 본다(`[r]` · 이슈 142) — 번호 모양으로 가른다
    if k[0] == "unknown" and len(label) == 1:
        return "mobile" if is_mobile(value) else "office"
    if k == ("kind", "email") or k[0] == "unknown":
        return None
    return k[1]


# 누리집 주소 — 한 조각에 번호와 함께 있으면 먼저 떼어 기타로 (이슈 130 ⓕ · 명함 2).
URL_RE = re.compile(r"(?:https?://|www\.)[^ ]+")
URL_LABELS = {"url", "web", "website", "homepage", "w", "홈페이지", "누리집"}


def contact_sort(token: str, f: dict) -> None:
    urls = [m.group(0) for m in URL_RE.finditer(token)]
    if urls:
        rest = collapsed_spaces(URL_RE.sub(" ", token))
        # 남은 것이 누리집 이름표뿐이면(`URL :` · `Web`) 버린다 (이슈 144)
        if label_key(rest) in URL_LABELS and not any("0" <= ch <= "9" for ch in rest):
            for url in urls:
                contact_place(f, url, "other")
            return
        if rest:
            for url in urls:
                contact_place(f, url, "other")
            token = rest
    emails = [m.span() for m in EMAIL_RE.finditer(token)]
    phones = [m.span() for m in PHONE_RE.finditer(token)
              if not any(s < m.end() and m.start() < e for s, e in emails)]
    found = sorted([(s, e, True) for s, e in emails] + [(s, e, False) for s, e in phones])
    if not found:
        contact_place(f, token, "other")
        return
    placements, cursor = [], 0
    for s, e, is_email in found:
        kind = contact_resolve(label_key(token[cursor:s]), token[s:e], is_email)
        if kind is None:
            contact_place(f, token, "other")
            return
        placements.append((token[s:e], kind))
        cursor = e
    if label_key(token[cursor:]):
        contact_place(f, token, "other")
        return
    for value, kind in placements:
        contact_place(f, value, kind)


def contact_split(text: str) -> dict:
    f = contact_fields()
    for token in contact_tokens(text):
        contact_sort(token, f)
    return f


# ── 명함 (BusinessCardParser) ────────────────────────────────────────────────

ROLE_KEYWORDS = ["대표이사", "대표", "회장", "사장", "부사장", "전무", "상무", "이사", "본부장", "실장", "센터장",
                 "부장", "차장", "과장", "팀장", "대리", "주임", "사원", "책임", "선임", "수석", "연구원", "교수",
                 "원장", "매니저", "디자이너", "개발자", "엔지니어", "컨설턴트",
                 # 이슈 130 (명함 13장 · 2026-11-26): 단장 · 소장 · 국장 · 처장 · 학위 · 영문 직함 · 흔한 오독 `팀당`
                 "단장", "소장", "국장", "처장", "박사", "팀당",
                 "편집장", "점장", "공장장", "위원장", "의장", "관장", "학장", "총장",
                 # 이슈 133 — 공무원 직급
                 # 이슈 141 — 강사 · 의료 · 전문직
                 "강사", "전임의", "전공의", "간호사", "약사", "의사", "변호사", "변리사", "회계사", "세무사", "노무사",
                 # 이슈 142 — 외래어 직함
                 "어드바이저", "코디네이터", "스페셜리스트", "디렉터", "애널리스트", "큐레이터", "트레이너", "에디터",
                 "사무관", "서기관", "주무관", "이사관", "행정관", "연구관", "연구사", "지도관", "지도사", "심사관", "조사관", "감독관",
                 "ceo", "cto", "cfo", "coo", "director", "manager", "engineer", "designer", "developer",
                 "consultant", "president", "founder", "professor", "lead",
                 "executive", "officer", "head", "vp", "architect", "specialist", "phd",
                 "advisor", "adviser", "coordinator", "analyst", "bd",
                 "researcher", "scientist"]
KOREAN_ORG = ["주식회사", "(주)", "㈜", "유한회사", "재단", "협회", "대학교", "병원", "연구소", "은행", "그룹"]
LATIN_ORG = {"inc", "corp", "co", "ltd", "llc", "company", "university", "labs", "lab", "limited", "pte"}
DEPARTMENT_SUFFIXES = ["팀", "부", "실", "과", "처", "국", "센터", "본부", "그룹"]
# 이슈 130 — 둘째 순위 기관 낱말(낱말 끝) · 지역 이름 · 부서 끝 · 주소 낱말 끝
ORG2_SUFFIXES = ["대학원", "대학", "진흥원", "기술원", "조합", "공단"]
REGION_SUFFIXES = ["특별자치도", "특별시", "광역시", "남도", "북도", "도청", "시청", "구청", "군청"]
DEPT_SUFFIXES = ["팀", "부", "실", "과", "국", "센터", "본부", "단", "처"]
ADDRESS_SUFFIXES = ["특별자치도", "특별시", "광역시", "도", "시", "군", "구", "읍", "면", "동", "로", "길"]
# 흔한 성 (두 글자 성 먼저) — 글자만 큰 표어(`품격있는`)보다 성으로 시작하는 이름을 먼저 (이슈 130 ⓧ).
SURNAMES2 = ["남궁", "황보", "제갈", "선우", "독고", "사공", "서문"]
SURNAMES = set("김이박최정강조윤장임한오서신권황안송전홍유고문양손배백허남심노하곽성차주우구민류나진지엄채원천방공현함변염여추도소석선설마길연위표명기반라왕금옥육인맹제모탁국어은편용예경봉사부가복태목형피두감")
# 이슈 133 — 영문 이름 후보에서 뺄 기관 낱말 · 영문 부서 끝 · 이름 앞 칭호
LATIN_ORG_WORDS = {"centre", "center", "institute", "technology", "technologies", "university", "college", "school",
                   "division", "department", "agency", "foundation", "association", "laboratory", "corporation"}
LATIN_DEPT_WORDS = {"division", "department"}
HONORIFIC_RE = re.compile(r"^(?:[Dd][Rr]|[Pp][Rr][Oo][Ff]|[Mm][Rr][Ss]?|[Mm][Ss])\.?$")
LATIN_WORD_RE = re.compile(r"^[A-Za-z][A-Za-z'-]*$")
KNOWN_MAIL_DOMAINS = ["gmail.com", "naver.com", "daum.net", "hanmail.net", "kakao.com", "nate.com",
                      "hotmail.com", "outlook.com", "icloud.com"]
EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
# 이슈 133 — `+국가번호` 꼴 · 앞뒤에 숫자 · 붙임표가 이어지는 긴 숫자열(계좌번호)의 가운데는 번호로 보지 않는다.
PHONE_RE = re.compile(r"(?<![\d-])(?:\+\d{1,3}[\s.-]?)?\(?(?:0\d{1,3}|\d{1,2})\)?[\s.-]?\d{3,4}[\s.-]?\d{4}(?!\d)")
HANGUL_PAREN_LATIN_RE = re.compile(r"^([가-힣]+(?: [가-힣]+)?) \(([A-Za-z][A-Za-z .&-]*)\)$")
SEP_TOKENS = {"|", "/", "·", ",", "-", "•"}
CAP_WORD_RE = re.compile(r"^[A-Z][a-z][A-Za-z'-]*$")
LATIN_TEAM_WORDS = {"team", "division", "department", "dept", "office", "group", "lab", "center", "centre"}
LATIN_ORG2_WORDS = {"group", "institute"}
LATIN_NAME_TOKEN_RE = re.compile(r"^[A-Za-z][A-Za-z.'-]*$")
MISREAD_LOGO_RE = re.compile(r"^[A-Z50]{2,8}$")
LOGO_WORD_RE = re.compile(r"^[A-Za-z]{2,8}$")
LATIN_NAME_RE = re.compile(r"^[A-Z][A-Za-z'-]+(?: [A-Z][A-Za-z'-]+){1,2}$")
# 메일 앞에 붙은 이름표 — `E.haneul@…` (이슈 118 · iOS 27 글자 인식이 `E. ` 의 빈칸을 먹었다).
# 대문자 E 하나 · Email · E-mail · Mail 만 이름표로 본다 — 소문자 `e.kim@…` 은 메일 주소 그대로 둔다.
EMAIL_LABEL_RE = re.compile(r"(?<![A-Za-z0-9._%+-])(E|EMAIL|Email|E-mail|E-Mail|MAIL|Mail)([.:])(?=[A-Za-z0-9._%+-]+@)")
# 이슈 130 ⓚ — 인식이 `@` 앞뒤에 끼운 `(` · `)` · 빈칸. ⓡ — `(+82 10)` · `+82 (0)41` 꼴 번호.
AT_NOISE_RE = re.compile(r"(?<=[A-Za-z0-9._%+-])[ (]{1,2}@[ )]{0,2}(?=[A-Za-z0-9])|(?<=[A-Za-z0-9._%+-])@[ )]{1,2}(?=[A-Za-z0-9])")
PAREN_ZERO_RE = re.compile(r"\(\+82[ .-]*0\)[ .-]*")
PAREN_COUNTRY_RE = re.compile(r"\(\+82[ .-]*0?(\d{1,2})\)")
ZERO_COUNTRY_RE = re.compile(r"\+82[ .-]*\(0\)[ .-]*")
EMAIL_COLON_RE = re.compile(r"(@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*):(?=[A-Za-z]{2,})")
DOT_GAP_RE = re.compile(r"(?<=\d)[.,] (?=\d)")
ROLE_SPLIT_RE = re.compile(r"[ /|,·]+")
ZIP_RE = re.compile(r"^\(?\d{5}\)?$")


def separating_email_label(text: str) -> str:
    return EMAIL_LABEL_RE.sub(r"\1\2 ", text)


PHONE_ALLOWED = set("0123456789+ -.()")
PHONE_SEP_RE = re.compile(r"[\s.()-]+")


def domestic_phone(d: str):
    """국내 번호 숫자 → 붙임표 모양. 모르는 길이면 None."""
    n = len(d)
    if d.startswith("02"):
        return {9: (2, 3, 4), 10: (2, 4, 4)}.get(n)
    if d.startswith("050"):
        return {11: (4, 3, 4), 12: (4, 4, 4)}.get(n)
    if d.startswith("0"):
        return {10: (3, 3, 4), 11: (3, 4, 4)}.get(n)
    if d[:2] in ("15", "16", "18"):
        return {8: (4, 4)}.get(n)
    return None


def phone_format(text: str) -> str:
    """전화번호 한 모양으로 (이슈 139 · 2026-11-27 사용자 — 보여 주기 + 새로 저장 · +82 는 국내 모양).
    국내: `010-5555-0101` · `02-555-0100` · `031-555-0100` · `1588-0000`. `+82` 는 국내 모양으로(`(0)` 도).
    다른 나라: `+65 9555 0101` 처럼 국가번호 + 빈칸. 숫자 · `+` · 빈칸 · `-` · `.` · 괄호 말고 다른 글자가 있거나
    (내선 · `~3` · 글) 길이를 모르면 손대지 않는다(앞뒤 빈칸만 뗌)."""
    trimmed = text.strip(" ")
    if not trimmed or any(ch not in PHONE_ALLOWED for ch in trimmed):
        return trimmed
    digits = "".join(ch for ch in trimmed if "0" <= ch <= "9")
    head = trimmed.lstrip("(")
    if head.startswith("+"):
        if digits.startswith("82"):
            rest = digits[2:]
            if not rest.startswith("0"):
                rest = "0" + rest
            shape = domestic_phone(rest)
            if shape is None:
                return trimmed
            digits = rest
        else:
            if "+" in head[1:]:
                return trimmed
            return "+" + PHONE_SEP_RE.sub(" ", head[1:]).strip(" ")
    else:
        if "+" in trimmed:
            return trimmed
        shape = domestic_phone(digits)
        if shape is None:
            return trimmed
    parts = []
    at = 0
    for size in shape:
        parts.append(digits[at:at + size])
        at += size
    return "-".join(parts)


def tidy_contact(text: str) -> str:
    """연락 줄 손질 — 메일 이름표 떼기 · `@` 둘레 잡음 · 국가번호 꼴 (이슈 118 · 130)."""
    text = separating_email_label(text)
    text = AT_NOISE_RE.sub("@", text)
    # `(+82 0) 10-…` — 괄호 안이 국가번호와 앞자리 0 뿐 (이슈 143)
    text = PAREN_ZERO_RE.sub("0", text)
    text = PAREN_COUNTRY_RE.sub(r"0\1", text)
    text = ZERO_COUNTRY_RE.sub("0", text)
    # 점 + 빈칸으로 끊은 번호(`+82. 2. 555. 0100`) — 빈칸 하나로 (이슈 138)
    text = DOT_GAP_RE.sub(" ", text)
    # 메일 도메인의 점을 쌍점으로 읽은 것(`…@shop.hanbit:com`) — 점으로 (이슈 142)
    return EMAIL_COLON_RE.sub(r"\1.", text)


def latin_letters(token: str) -> str:
    return "".join(ch for ch in token if ch.isascii() and ch.isalpha()).lower()


def is_syllables(text: str) -> bool:
    return bool(text) and all(0xAC00 <= ord(ch) <= 0xD7A3 for ch in text)


def is_org(text: str) -> bool:
    if any(k in text for k in KOREAN_ORG):
        return True
    return any(latin_letters(t) in LATIN_ORG for t in text.split(" "))


def is_region(token: str) -> bool:
    return len(token) >= 3 and is_syllables(token) and any(token.endswith(s) for s in REGION_SUFFIXES)


def is_org2(text: str) -> bool:
    """둘째 순위 기관 — `…대학원` · `…연구조합` · 긴 `…연구원` · 지역 이름 하나 (이슈 130 ⓒ ⓗ ⓣ)."""
    tokens = text.split(" ")
    for t in tokens:
        if len(t) > 2 and any(t.endswith(sfx) for sfx in ORG2_SUFFIXES):
            return True
        if t.endswith("연구원") and len(t) > 5:
            return True
    if len(tokens) == 1:
        t = tokens[0]
        # 정부 부처 끝 — `…청`(3자 이상) · `…처`(5자 이상) · `…위원회` (이슈 133 ⓒⓒ)
        if is_syllables(t) and (len(t) >= 3 and t.endswith("청") or len(t) >= 5 and t.endswith("처") or t.endswith("위원회")):
            return True
    return len(tokens) == 1 and is_region(tokens[0])


def is_role_token(token: str) -> bool:
    latin = latin_letters(token)
    for k in ROLE_KEYWORDS:
        if k[0].isascii():
            if latin == k:
                return True
            # 인식이 한 글자 틀리거나 빠뜨린 긴 영문 직무 낱말(`Presiden`) — 일곱 자 넘는 낱말만 (이슈 140)
            if len(k) >= 7 and len(latin) >= 6 and levenshtein(latin, k) <= 1:
                return True
        elif token.endswith(k):
            # `…연구원` 은 그 낱말 하나이거나 `수석` · `책임` 따위 두 글자 뒤일 때만 직무 — 더 길면 기관 (ⓗ)
            if k == "연구원" and len(token) > 5:
                continue
            return True
    return False


def fixed_role(text: str) -> str:
    """직무 줄 다듬기 — 맨 앞 `|` 조각이 영문 이름 모양이면 뗀다(`Seoyun Han | CEO | Ph.D.` → `CEO | Ph.D.` · 이슈 136),
    흔한 오독 `팀당` → `팀장`(ⓜ)."""
    head, bar, rest = text.partition("|")
    head = head.strip(" ")
    if bar and rest.strip(" ") and LATIN_NAME_RE.search(head) and not any(is_role_token(p) for p in role_pieces(head)):
        text = rest.strip(" ")
    return text.replace("팀당", "팀장")


def role_pieces(text: str) -> list[str]:
    return [p for p in ROLE_SPLIT_RE.split(text) if p]


def has_role(token: str) -> bool:
    return any(is_role_token(p) for p in role_pieces(token))


def is_degree(piece: str) -> bool:
    return piece.endswith("박사") or latin_letters(piece) == "phd"


def is_dept_token(token: str) -> bool:
    return len(token) >= 3 and not is_role_token(token) and any(token.endswith(s) for s in DEPT_SUFFIXES)


def is_address_token(token: str) -> bool:
    return len(token) >= 2 and is_syllables(token) and any(token.endswith(s) for s in ADDRESS_SUFFIXES)


def is_address_line(text: str) -> bool:
    tokens = text.split(" ")
    if ZIP_RE.match(tokens[0]):
        return True
    return sum(1 for t in tokens if is_address_token(t)) >= 2


def is_hangul_name(text: str) -> bool:
    tokens = text.split(" ")
    if not (len(tokens) == 1 or all(len(t) == 1 for t in tokens)):
        return False
    joined = "".join(tokens)
    if not 2 <= len(joined) <= 4:
        return False
    if not is_syllables(joined):
        return False
    return not any(joined.endswith(s) for s in DEPARTMENT_SUFFIXES)


def is_name_word(joined: str) -> bool:
    """이름으로 볼 수 있는 한글 낱말 — 직무 · 지역 · `…대학` 은 아니다 (ⓘ ⓒ ⓧ)."""
    return (is_hangul_name(joined) and not is_role_token(joined) and not is_region(joined)
            and not any(joined.endswith(sfx) for sfx in ORG2_SUFFIXES))


def has_surname(name: str) -> bool:
    return name[:2] in SURNAMES2 or name[:1] in SURNAMES


def honorific_name(text: str):
    """`Dr lee Minjun` → `Lee Minjun` — 칭호 뒤 영문 낱말 1~3 개 (인식이 소문자로 읽어도). 아니면 None (이슈 133 ⓨ)."""
    tokens = text.split(" ")
    if len(tokens) < 2 or not HONORIFIC_RE.match(tokens[0]):
        return None
    rest = tokens[1:]
    if len(rest) > 3 or not all(LATIN_WORD_RE.match(t) for t in rest):
        return None
    return " ".join(t[:1].upper() + t[1:] for t in rest)


def has_latin_org_word(text: str) -> bool:
    return any(latin_letters(t) in LATIN_ORG_WORDS for t in text.split(" "))


def is_all_caps(text: str) -> bool:
    letters = [ch for ch in text if ch.isascii() and ch.isalpha()]
    return len(letters) >= 2 and all("A" <= ch <= "Z" for ch in letters)


def is_fax(lower: str) -> bool:
    return lower.startswith(("fax", "팩스", "f.", "f "))


def levenshtein(a: str, b: str) -> int:
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def site_domain(url: str) -> str:
    d = re.sub(r"^(?:https?://)?(?:www\.)?", "", url.lower())
    return d.split("/")[0].rstrip(".")


def corrected_email(email: str, sites: list[str]) -> str:
    """메일 도메인 오독 바로잡기 (ⓤ) — 같은 명함 누리집과 두 글자 안, 흔한 메일과 한 글자 안."""
    local, _, domain = email.rpartition("@")
    lower = domain.lower()
    if lower in sites or lower in KNOWN_MAIL_DOMAINS:
        return email
    best = None
    for limit, pool in ((2, sites), (1, KNOWN_MAIL_DOMAINS)):
        for cand in pool:
            d = levenshtein(lower, cand)
            if 0 < d <= limit and (best is None or d < best[0]):
                best = (d, cand)
    return f"{local}@{best[1]}" if best else email


def role_rank(role_text: str) -> int:
    """직무 줄의 순위 — 부서가 있는 줄 0 · 직무 낱말 줄 1 · 학위만 있는 줄 2 (ⓥ · 사용자: 직책 줄 먼저)."""
    rest = role_pieces(role_text)
    if any(is_dept_token(p) for p in rest):
        return 0
    if all(is_degree(p) for p in rest if is_role_token(p)):
        return 2
    return 1


def names_from(order: int, names: list) -> bool:
    return any(n[2] == order for n in names)


def is_lone_phone_label(text: str) -> bool:
    """번호 없이 이름표만 있는 줄(`FAX` · `팩스` · `Mobile`) — 이슈 141."""
    if " " in text or len(text) > 12 or any("0" <= ch <= "9" for ch in text) or "@" in text:
        return False
    kind = label_kind(label_key(text))
    return kind in (("kind", "fax"), ("kind", "mobile"), ("kind", "office"), ("phone",))


def is_bare_phone(text: str) -> bool:
    found = PHONE_RE.findall(text)
    return len(found) == 1 and found[0] == text


def merged_lone_labels(texts: list) -> list:
    """인식이 이름표와 번호를 다른 줄로 떼어 읽은 것(`02-555-0199` / `FAX`)을 한 줄로 — 이름표 줄 바로 앞이 이름표 없는
    번호 줄이면 그 줄에, 아니면 바로 뒤의 번호 줄에 붙인다 (이슈 141)."""
    out = list(texts)
    i = 0
    while i < len(out):
        text = out[i][0]
        if is_lone_phone_label(text):
            if i > 0 and is_bare_phone(out[i - 1][0]):
                out[i - 1] = (f"{text} {out[i - 1][0]}", out[i - 1][1])
                del out[i]
                continue
            if i + 1 < len(out) and is_bare_phone(out[i + 1][0]):
                out[i + 1] = (f"{text} {out[i + 1][0]}", out[i + 1][1])
                del out[i]
                continue
        i += 1
    return out


AT_NOISES = ["(a)", "a)", "(a", "@)", "a"]
EMAIL_LOCAL_RE = re.compile(r"^[A-Za-z0-9._-]+$")


def recovered_at(text: str, sites: list[str]) -> str:
    """메일 이름표 줄에 `@` 가 없고 끝이 같은 명함 누리집 도메인이면, 그 앞의 `a` · `a)` · `(a)` 를 `@` 로
    (`E-mail. seoyunasbworld.com` 꼴 — 인식이 `@` 를 `a` 로 읽음 · 이슈 145)."""
    if "@" in text:
        return text
    head, _, token = text.rpartition(" ")
    if not head or label_kind(label_key(head)) != ("kind", "email"):
        return text
    lower = token.lower()
    for site in sites:
        if not site or not lower.endswith(site) or len(lower) == len(site):
            continue
        before = token[:len(token) - len(site)]
        for noise in AT_NOISES:
            if before.endswith(noise) and len(before) > len(noise):
                local = before[:len(before) - len(noise)]
                if EMAIL_LOCAL_RE.search(local):
                    return f"{head} {local}@{token[len(token) - len(site):]}"
    return text


def local_hit(token: str, locals_: list, domains_: list) -> bool:
    """영문 낱말(3자 이상)이 같은 명함 메일 아이디 안에 있고 메일 도메인에는 없다 (이슈 146 · 149)."""
    word = latin_letters(token)
    return len(word) >= 3 and any(word in local for local in locals_) and not any(word in d for d in domains_)


def parse_card(lines: list[list]) -> dict:
    """명함 줄 → 칸. 이슈 130 (2026-11-26 · 실제 명함 13장) 에서 다시 짰다 — Swift `BusinessCardParser` 와 같은 규칙.

    줄마다: ① 연락 줄 ② 직무가 있는 줄(앞의 한글 조각은 이름 · 줄 끝이 직무면 기관 낱말이 있어도 직무)
    ③ 기관 낱말 줄(첫째 순위 · 주소가 붙으면 앞에서 자름) ④ 둘째 순위 기관(대학원 · 조합 · 긴 연구원 · 지역 이름)
    ⑤ 한글 이름 + 영문 이름 ⑥ 한글 이름 ⑦ 부서만 있는 줄 ⑧ 영문 이름(모두 대문자는 아님 — 그건 기관 후보).
    그 뒤: 이름은 (직무 · 영문과 같은 줄 > 한글 > 영문) 순위 → 글자 크기 → 먼저 나온 줄.
    직무는 (부서가 있는 줄 > 직무 낱말 줄 > 학위만 있는 줄) → 먼저. 소속은 (첫째 > 둘째 > 주소 바로 위 한글 낱말 > 대문자 영문)
    → 먼저, 그리고 부서만 있는 첫 줄의 마지막 부서를 붙인다."""
    out = {"name": None, "organization": None, "role": None, "phones": [], "emails": [], "lines": []}
    texts = []
    for raw, height in lines:
        text = collapsed_spaces(normalized(raw))
        if text:
            texts.append((text, height))
    texts = merged_lone_labels(texts)
    sites = [site_domain(m.group(0)) for t, _ in texts for m in URL_RE.finditer(t)]
    of_depts = {}  # 차례 → `Head of … Team` 의 팀 (그 줄이 직무로 뽑힐 때만 소속에 붙인다)
    domains_ = [e.split("@")[-1].lower() for t, _ in texts for e in EMAIL_RE.findall(tidy_contact(t))]
    locals_ = [e.split("@")[0].lower() for t, _ in texts for e in EMAIL_RE.findall(tidy_contact(t))]
    contact_lines = []
    names = []   # (순위, -높이, 차례, 이름)
    roles = []   # (순위, 차례, 글)
    orgs = []    # (순위, 차례, 글)
    depts = []
    kinds = []
    for order, (text, height) in enumerate(texts):
        out["lines"].append(text)
        lower = text.lower()
        kind = "other"
        # ① 연락 줄
        contact_text = recovered_at(tidy_contact(text), sites)
        for e in EMAIL_RE.findall(contact_text):
            contact_text = contact_text.replace(e, corrected_email(e, sites))
        emails = EMAIL_RE.findall(contact_text)
        phones = PHONE_RE.findall(contact_text)
        if emails or phones or "www." in lower or "http" in lower:
            contact_lines.append(contact_text)
            for e in (x.lower() for x in emails):
                if e not in out["emails"]:
                    out["emails"].append(e)
            if not is_fax(lower):
                for ph in (x.strip(" ") for x in phones):
                    if ph not in out["phones"]:
                        out["phones"].append(ph)
            kinds.append("contact")
            continue
        tokens = text.split(" ")
        pieces = role_pieces(text)
        # ② 직무가 있는 줄
        if any(is_role_token(p) for p in pieces):
            role_text = text
            first = next(i for i, t in enumerate(tokens) if has_role(t))
            lead = []
            for t in tokens[:first]:
                if not is_syllables(t):
                    break
                lead.append(t)
            # 영문 이름 + 직무 한 줄(`Seoyun Han Vice President`) — 맨 앞 두 낱말이 이름 모양이면 이름 후보(영문 순위)로,
            # 나머지는 직무로 (이슈 140)
            if not lead and first >= 2 and CAP_WORD_RE.search(tokens[0]) and CAP_WORD_RE.search(tokens[1]) \
                    and not is_role_token(tokens[0]) and not is_role_token(tokens[1]) \
                    and not has_latin_org_word(f"{tokens[0]} {tokens[1]}"):
                names.append((3, -height, order, f"{tokens[0]} {tokens[1]}"))
                role_text = " ".join(tokens[2:]).lstrip("|/,· ")
            after = tokens[len(lead)]
            # 이름과 직무 사이에 구분 기호 낱말만 있으면(`한서윤 | 대표`) 바로 붙은 것과 같다 (이슈 152)
            reach = len(lead) == first or bool(lead) and all(t in SEP_TOKENS for t in tokens[len(lead):first])
            if lead and (reach or after[:1].isascii() and after[:1].isalpha()) \
                    and is_name_word("".join(lead)):
                names.append((0, -height, order, "".join(lead)))
                if reach:
                    role_text = " ".join(tokens[first:])
            # 기관 낱말이 모든 직무 낱말보다 앞이면 그 줄을 나눈다 — `한빛대학교 연구원` → 소속 · 직무
            org_at = next((i for i, t in enumerate(tokens) if is_org(t)), None)
            if org_at is not None and org_at < first and not names_from(order, names):
                orgs.append((0, order, " ".join(tokens[:org_at + 1])))
                role_text = " ".join(tokens[org_at + 1:])
                roles.append((role_rank(role_text), order, fixed_role(role_text)))
                kinds.append("role")
                continue
            if is_role_token(pieces[-1]) or not (is_org(text) or is_org2(text)):
                # `Head of Partner Relations Team` — `of` 오른쪽이 팀 · 부서면 왼쪽은 직무, 오른쪽은 부서 (이슈 146 · 사용자)
                left, of, right = role_text.partition(" of ")
                if of and left and right and latin_letters(right.split(" ")[-1]) in LATIN_TEAM_WORDS \
                        and any(is_role_token(p) for p in role_pieces(left)):
                    role_text = left
                    of_depts[order] = right
                roles.append((role_rank(role_text), order, fixed_role(role_text)))
                kinds.append("role")
                continue
        # ③ 첫째 순위 기관 — 같은 줄에 주소가 이어지면 앞에서 자른다 (ⓛ). 기관 낱말이 주소 낱말 안에만 있으면
        # (`…연구소로 150` 같은 도로 이름) 기관이 아니다 (이슈 147)
        if is_org(" ".join(t for t in tokens if not is_address_token(t))):
            cut = next((i for i, t in enumerate(tokens) if i > 0 and is_address_token(t)), None)
            org = text
            if cut is not None and is_org(" ".join(tokens[:cut])):
                org = " ".join(tokens[:cut])
            orgs.append((0, order, org))
            kinds.append("org")
            continue
        # ④ 둘째 순위 기관
        if is_org2(text):
            orgs.append((1, order, text))
            kinds.append("org")
            continue
        # ⑤ 칭호로 시작하는 영문 이름 (ⓨ)
        honored = honorific_name(text)
        if honored:
            names.append((0, -height, order, honored))
            kinds.append("name")
            continue
        # ⑤ 한글 이름 + 영문 이름 (ⓞ)
        lead = []
        for t in tokens:
            if not is_syllables(t):
                break
            lead.append(t)
        rest = tokens[len(lead):]
        if lead and rest and rest[0][:1].isascii() and rest[0][:1].isalpha() and is_name_word("".join(lead)):
            names.append((0, -height, order, "".join(lead)))
            kinds.append("name")
            continue
        # ④ 한글 회사 이름 + 괄호 속 영문 이름에 기관 낱말(`한빛심테크놀로지 (HanbitSim Technology)`) — 둘째 순위 기관 (이슈 152)
        m = HANGUL_PAREN_LATIN_RE.search(text)
        if m and has_latin_org_word(m.group(2)):
            orgs.append((1, order, text))
            kinds.append("org")
            continue
        # ⑥ `|` 로 나뉜 줄의 한 조각이 성으로 시작하는 한글 이름(`… | 한서 윤`) — 인식이 직책 글과 이름을 한 줄로 (이슈 151)
        if " | " in text:
            found = None
            for piece in text.split(" | "):
                joined = piece.replace(" ", "")
                if is_syllables(joined) and has_surname(joined) and is_name_word(joined) \
                        and (2 <= len(joined) <= 3 or len(joined) == 4 and joined[:2] in SURNAMES2):
                    found = joined
            if found:
                names.append((1, -height, order, found))
                kinds.append("name")
                continue
        # ⑥ 한글 이름
        if is_hangul_name(text) and is_name_word(text.replace(" ", "")):
            joined = text.replace(" ", "")
            names.append((1 if has_surname(joined) else 2, -height, order, joined))
            kinds.append("name")
            continue
        # ⑦ 영문 부서 — `Division` · `Department` 한 낱말 줄은 윗줄에 잇고, 그 낱말로 끝나는 줄은 그대로 (ⓩ)
        if latin_letters(tokens[-1]) in LATIN_DEPT_WORDS:
            # `직무 / 부서` 한 줄 — 왼쪽은 직무, 오른쪽만 부서 (이슈 138)
            left, bar, right = text.partition("/")
            left, right = left.strip(" "), right.strip(" ")
            if bar and left and right and not any(latin_letters(t) in LATIN_DEPT_WORDS for t in left.split(" ")):
                roles.append((1, order, fixed_role(left)))
                depts.append(right)
                kinds.append("role")
                continue
            if len(tokens) == 1 and order > 0 and kinds[order - 1] == "other":
                depts.append(f"{texts[order - 1][0]} {text}")
            else:
                depts.append(text)
            kinds.append("dept")
            continue
        # ⑦ 부서만 있는 줄
        if pieces and all(is_dept_token(p) for p in pieces):
            depts.append(pieces[-1])
            kinds.append("dept")
            continue
        # ⑧ 메일 아이디에 성이 든 영문 이름(`S.YUN HAN` ↔ `syhan@…`) — 모두 대문자여도 이름 (이슈 146)
        # 두세 낱말이면 마지막 낱말, 네 낱말까지는 어느 낱말이든(`Seoyun Han Min Ji` 꼴 · 이슈 149) — 메일 도메인에 든 낱말은 빼고
        if 2 <= len(tokens) <= 4 and all(LATIN_NAME_TOKEN_RE.search(t) for t in tokens) \
                and any(local_hit(t, locals_, domains_) for t in (tokens if len(tokens) == 4 else tokens[-1:])) \
                and not has_latin_org_word(text):
            names.append((1, -height, order, text))
            kinds.append("name")
            continue
        # ⑧ 영문 기관 이름 — 낱말마다 대문자로 시작하는 세 낱말 넘는 줄에 `Group` · `Center` · `Institute` (이슈 146)
        if len(tokens) >= 3 and all(t[:1].isascii() and t[:1].isupper() for t in tokens) \
                and not any("0" <= c <= "9" for c in text) and any(latin_letters(t) in LATIN_ORG2_WORDS for t in tokens):
            orgs.append((1, order, text))
            kinds.append("org")
            continue
        # ⑧ 로고 약칭의 `S` · `O` 를 숫자로 읽은 것(`5L`) — 대문자와 `5` · `0` 만인 한 낱말은 글자로 바꿔 기관 후보 (이슈 145)
        if MISREAD_LOGO_RE.search(text) and any("A" <= c <= "Z" for c in text) and any(c in "50" for c in text):
            orgs.append((3, order, text.replace("5", "S").replace("0", "O")))
            kinds.append("other")
            continue
        # ⑧ 영문 — 모두 대문자면 기관 후보, 아니면 영문 이름 후보 (ⓝ)
        if is_all_caps(text):
            # 한글 이름 바로 다음의 대문자 영문 줄은 그 이름의 로마자 — 기관 후보가 아니다 (ⓔⓔ)
            after_name = order > 0 and kinds[order - 1] == "name" and is_syllables(texts[order - 1][0].replace(" ", ""))
            if not after_name and len(tokens) <= 3 and not any("0" <= ch <= "9" for ch in text):
                orgs.append((3, order, text))
            kinds.append("other")
            continue
        if LATIN_NAME_RE.search(text) and not has_latin_org_word(text):
            names.append((3, -height, order, text))
            kinds.append("name")
            continue
        kinds.append(kind)
    # 영문 회사 줄(`… Private Limited`) 두 줄 안 위의 영문 이름 모양 줄(`Hanbit Manufacturing`)은 회사 이름의 앞부분 —
    # 더 나은 이름 후보가 따로 있을 때만 (이슈 149)
    for k, (rank, o_order, o_text) in enumerate(orgs):
        prev = sorted((n for n in names if n[0] == 3 and o_order - 2 <= n[2] < o_order), key=lambda n: -n[2])
        if rank == 0 and prev and all(ch.isascii() for ch in o_text) and any(n[0] < 3 for n in names):
            orgs[k] = (rank, prev[0][2], f"{prev[0][3]} {o_text}")
            names = [n for n in names if n is not prev[0]]
    # 직무 줄 바로 위의 영문 두세 낱말(모두 대문자여도) — 이름. 손글씨 메모를 인식이 한글로 읽은 것보다 먼저 (이슈 148)
    for i in range(len(texts) - 1):
        line = texts[i][0]
        toks = line.split(" ")
        if kinds[i] == "other" and kinds[i + 1] == "role" and 2 <= len(toks) <= 3 \
                and all(LATIN_NAME_TOKEN_RE.search(t) and "A" <= t[0] <= "Z" for t in toks) and not has_latin_org_word(line):
            names.append((1, -texts[i][1], i, line))
            orgs = [o for o in orgs if o[1] != i]
            kinds[i] = "name"
    # 주소 줄 바로 위의 한글 낱말 하나 — `주식회사` 없는 회사 이름 (ⓔ)
    def company_like(i: int) -> bool:
        """한글로만 된 한두 낱말(3~12자) · 이름 모양(성으로 시작하는 2~3자 · 두 글자 성 4자)이 아님."""
        text = texts[i][0]
        joined = text.replace(" ", "")
        looks_name = has_surname(joined) and (len(joined) <= 3 or joined[:2] in SURNAMES2)
        return (kinds[i] == "other" or kinds[i] == "name" and not looks_name) and len(text.split(" ")) <= 2 \
            and is_syllables(joined) and 3 <= len(joined) <= 12
    for i, (text, _) in enumerate(texts[:-1]):
        # 이름 모양이면 회사로 넘기지 않는다 — 이름이 주소 바로 위에 있는 명함이 흔하다 (ⓔ · 이슈 133 두 낱말)
        if company_like(i) and is_address_line(texts[i + 1][0]):
            orgs.append((2, i, text))
            names = [n for n in names if n[2] != i]
    # 고른 이름 바로 위의 한글 낱말 — `청년농부` · `한빛엔지니어링` 꼴 (이슈 133 ⓑⓑ · 사용자: 소속)
    if names:
        above = min(names)[2] - 1
        # 부서 모양(`…부`)이어도 기관 후보가 하나도 없으면 소속으로 — `청년농부` 가 `영업부` 처럼 잡혔다
        dept_above = kinds[above] == "dept" and not orgs and " " not in texts[above][0] and is_syllables(texts[above][0])
        if above >= 0 and (company_like(above) or dept_above) and not any(o[1] == above for o in orgs):
            orgs.append((2, above, texts[above][0]))
            names = [n for n in names if n[2] != above]
    # 로고 한 낱말 — 기관 후보가 하나도 없고 명함에서 가장 큰 줄이 영문 한 낱말(2~8자)이면 소속으로.
    # 인식이 대소문자를 섞어 읽으면(`aWS` 꼴) 대문자로 (이슈 137 · ⓠ · 2026-11-26 사용자)
    if not orgs and texts:
        top = 0
        for i, (_, h) in enumerate(texts):
            if h > texts[top][1]:
                top = i
        word = texts[top][0]
        if kinds[top] == "other" and LOGO_WORD_RE.search(word):
            orgs.append((3, top, word.upper() if any("A" <= c <= "Z" for c in word) else word))
    if names:
        out["name"] = min(names)[3]
    if roles:
        out["role"] = min(roles)[2]
        if not depts and min(roles)[1] in of_depts:
            depts.append(of_depts[min(roles)[1]])
    if orgs:
        org = min(orgs)[2]
        if depts and depts[0] not in org:
            org = f"{org} {depts[0]}"
        out["organization"] = org
    out["contact"] = contact_split("\n".join(contact_lines))
    return out


# ── 명함 읽기 시험의 가린 복사 (CardMasking · 이슈 127) ────────────────────────
# 숫자 → # · 영문 → x/X · 한글 → ○ · 한자 · 가나 → ◇. 읽기 규칙이 보는 낱말(직무 · 회사 · 연락 이름표 · 부서 끝)과
# 번호 앞자리(0 으로 시작하는 세 자리 이하 · +82)는 남긴다.

CARD_MASK_HANGUL_KEEP = [
    "대표이사", "주식회사", "유한회사", "휴대전화", "엔지니어", "컨설턴트", "디자이너", "홈페이지",
    "부사장", "본부장", "센터장", "연구원", "매니저", "개발자", "대학교", "연구소", "휴대폰", "핸드폰", "모바일", "이메일", "사무실",
    "대표", "회장", "사장", "전무", "상무", "이사", "실장", "부장", "차장", "과장", "팀장", "대리", "주임", "사원", "책임", "선임",
    "수석", "교수", "원장", "재단", "협회", "병원", "은행", "그룹", "휴대", "전화", "팩스", "메일", "직통", "직장", "회사", "주소",
]
CARD_MASK_LATIN_KEEP = {
    "ceo", "cto", "cfo", "coo", "director", "manager", "engineer", "designer", "developer", "consultant", "president",
    "founder", "professor", "lead",
    "inc", "corp", "co", "ltd", "llc", "company", "university", "labs", "lab",
    "m", "t", "f", "e", "o", "p", "h", "hp", "tel", "phone", "mobile", "cell", "fax", "email", "mail", "office", "direct",
    "main", "dir", "www", "http", "https",
    "com", "net", "org", "kr", "io", "gmail", "naver", "daum", "hanmail", "kakao", "nate",
}


def _is_syllable(o):
    return 0xAC00 <= o <= 0xD7A3


def _is_latin(o):
    return 0x41 <= o <= 0x5A or 0x61 <= o <= 0x7A


def _mask_hangul(run: str) -> str:
    keep = [False] * len(run)
    for kw in CARD_MASK_HANGUL_KEEP:
        start = 0
        while start + len(kw) <= len(run):
            found = run.find(kw, start)
            if found < 0:
                break
            if any(keep[found:found + len(kw)]):
                start = found + 1
            else:
                for i in range(found, found + len(kw)):
                    keep[i] = True
                start = found + len(kw)
    for suffix in DEPARTMENT_SUFFIXES:
        if len(run) > len(suffix) and run.endswith(suffix):
            for i in range(len(run) - len(suffix), len(run)):
                keep[i] = True
    return "".join(ch if keep[i] else "○" for i, ch in enumerate(run))


def card_mask(text: str) -> str:
    out = []
    i = 0
    n = len(text)
    while i < n:
        o = ord(text[i])
        if _is_syllable(o):
            j = i
            while j < n and _is_syllable(ord(text[j])):
                j += 1
            out.append(_mask_hangul(text[i:j]))
            i = j
        elif _is_latin(o):
            j = i
            while j < n and _is_latin(ord(text[j])):
                j += 1
            run = text[i:j]
            out.append(run if run.lower() in CARD_MASK_LATIN_KEEP else "".join("X" if "A" <= c <= "Z" else "x" for c in run))
            i = j
        elif 0x30 <= o <= 0x39:
            j = i
            while j < n and 0x30 <= ord(text[j]) <= 0x39:
                j += 1
            run = text[i:j]
            # 번호의 앞자리(010 · 02 · 031 · +82)는 남긴다 — 휴대전화 · 사무실을 가르는 모양.
            keep = (run[0] == "0" and len(run) <= 3) or (run == "82" and i > 0 and text[i - 1] == "+")
            out.append(run if keep else "#" * len(run))
            i = j
        elif 0x3131 <= o <= 0x318E or 0x1100 <= o <= 0x11FF:
            out.append("○")
            i += 1
        elif 0x4E00 <= o <= 0x9FFF or 0x3400 <= o <= 0x4DBF or 0x3040 <= o <= 0x30FF:
            out.append("◇")
            i += 1
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


# ── 검증 (Validation) ────────────────────────────────────────────────────────

def name_problem(name: str):
    cleaned = normalized(name)
    if not cleaned:
        return "이름을 입력하세요"
    if len(cleaned) > NAME_MAX:
        return f"이름은 {NAME_MAX}자까지 쓸 수 있습니다"
    return None


def can_save_record(title, note) -> bool:
    return nil_if_empty(title) is not None or nil_if_empty(note) is not None


# ── 날짜 (DayNormalizer) ─────────────────────────────────────────────────────

def noon_epoch(iso: str, zone: str) -> float:
    # 연 · 월 · 일은 그 시간대에서 읽고, 그 날의 12:00 UTC (이슈 20).
    instant = datetime.fromisoformat(iso)
    local = instant.astimezone(ZoneInfo(zone))
    return datetime(local.year, local.month, local.day, 12, tzinfo=timezone.utc).timestamp()


def approx_noon(iso: str, zone: str, precision: int):
    """(정오 epoch, 보이는 글) — 날짜까지는 그날, 월까지는 그달 1일, 연도만은 1월 1일의 12:00 UTC (Swift `ApproximateDate`)."""
    day = datetime.fromtimestamp(noon_epoch(iso, zone), tz=timezone.utc)
    if precision not in (1, 2):  # 모르는 값은 날짜까지 (`DatePrecision.of`)
        return day.timestamp(), None
    month = 1 if precision == 2 else day.month
    folded_day = datetime(day.year, month, 1, 12, tzinfo=timezone.utc)
    label = f"{day.year}년" if precision == 2 else f"{day.year}년 {day.month}월"
    return folded_day.timestamp(), label


# ── 조사 (Josa) ──────────────────────────────────────────────────────────────

def final_consonant(text: str):
    stripped = text.rstrip()
    if not stripped:
        return None
    code = ord(stripped[-1])
    if not 0xAC00 <= code <= 0xD7A3:
        return None
    return (code - 0xAC00) % 28 != 0


def josa(text: str) -> dict:
    has = final_consonant(text)
    pick = lambda yes, no, both: both if has is None else (yes if has else no)  # noqa: E731
    return {"eulReul": pick("을", "를", "을(를)"), "gwaWa": pick("과", "와", "과(와)"),
            "iGa": pick("이", "가", "이(가)")}


# ── 초성 (Chosung · FoldedText) ───────────────────────────────────────────────

CHOSUNG = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"


def chosung_initials(text: str) -> str:
    """한글 음절은 첫소리 자음으로, 나머지는 그대로 — Swift `Chosung.initials`."""
    return "".join(CHOSUNG[(ord(c) - 0xAC00) // 588] if 0xAC00 <= ord(c) <= 0xD7A3 else c for c in text)


def is_consonant(c: str) -> bool:
    return 0x3131 <= ord(c) <= 0x314E


def chosung_contains(text: str, term: str) -> bool:
    """접은 글 `text` 에 접은 검색어 `term` 이 있는가. 검색어의 자음은 그 자리 음절의 첫소리와 견준다 —
    Swift `FoldedText.contains` 와 같은 규칙을 다른 길(자리마다 훑기)로 센다."""
    if not any(is_consonant(c) for c in term):
        return term in text
    firsts = chosung_initials(text)
    n = len(term)
    for start in range(len(text) - n + 1):
        if all((firsts[start + k] == c) if is_consonant(c) else (text[start + k] == c) for k, c in enumerate(term)):
            return True
    return False


# ── 태그 모음 · 거르기 (TagCatalog · ListFilter) ──────────────────────────────

def tag_catalog(person_tags, record_tags) -> list[dict]:
    """같은 열쇠는 하나로, 표기는 문자열 차례로 앞서는 것, 한 목록 안의 겹침은 한 번 — Swift `TagCatalog`."""
    shown, counts = {}, {"people": {}, "records": {}}
    for field, lists in (("people", person_tags), ("records", record_tags)):
        for tags in lists:
            seen = set()
            for raw in tags:
                tag = normalize_tag(raw)
                if tag is None:
                    continue
                key = tag.lower()
                if key not in shown or tag < shown[key]:
                    shown[key] = tag
                if key not in seen:
                    seen.add(key)
                    counts[field][key] = counts[field].get(key, 0) + 1
    entries = [{"tag": tag, "people": counts["people"].get(key, 0), "records": counts["records"].get(key, 0)}
               for key, tag in shown.items()]
    entries.sort(key=lambda e: (-(e["people"] + e["records"]), folded(e["tag"]), e["tag"]))
    return entries


def tag_suggestions(entries, text, chosen, limit=8) -> list[str]:
    term = folded(normalize_tag(text) or "")
    if not term:
        return []
    taken = {tag_key(c) for c in chosen} - {None}
    starts, inside = [], []
    for entry in entries:
        if tag_key(entry["tag"]) in taken:
            continue
        f = folded(entry["tag"])
        if not chosung_contains(f, term):
            continue
        (starts if f.startswith(term) else inside).append(entry["tag"])
    return (starts + inside)[:limit]


def tag_renamed(tags, frm, to) -> list[str]:
    target, key = normalize_tag(to), tag_key(frm)
    if target is None or key is None:
        return tags
    return normalize_tags([target if tag_key(t) == key else t for t in tags])


def list_filter_matches(kind, tags, wanted_kind, wanted_tag) -> bool:
    if wanted_kind is not None:
        if kind is None or folded(kind) != folded(wanted_kind):
            return False
    if wanted_tag is not None:
        key = tag_key(wanted_tag)
        if key is None or not any(tag_key(t) == key for t in tags):
            return False
    return True


def type_choices(types) -> list[str]:
    shown, counts, order = {}, {}, []
    for kind in types:
        if kind is None:
            continue
        cleaned = normalized(kind)
        key = folded(cleaned)
        if not key:
            continue
        if key not in shown:
            shown[key] = cleaned
            order.append(key)
        counts[key] = counts.get(key, 0) + 1
    order.sort(key=lambda k: (-counts[k], k))
    return [shown[k] for k in order]


# ── 사람 상세의 칸 차례 (DetailLayout · D-56) ─────────────────────────────────

DETAIL_SECTIONS = ["milestones", "card", "firstEncounter", "review", "introduced", "acquaintances", "timeline"]
DETAIL_LABELS = {"milestones": "인연 연표", "card": "명함", "firstEncounter": "첫 인연", "review": "관계 돌아보기",
                 "introduced": "소개한 인연", "acquaintances": "아는 사이", "timeline": "타임라인"}


def detail_parse(stored):
    """Swift `DetailLayout(stored:)` — 모르는 · 겹친 이름은 버리고, 빠진 칸은 보이게 처음 차례대로 끝에.
    단 인연 연표(빌드 41)는 빠져 있으면 맨 앞."""
    order, hidden = [], set()
    for raw in (stored or "").split(","):
        token = raw.strip(" ")
        if not token:
            continue
        hide = token.startswith("-")
        if hide:
            token = token[1:].strip(" ")
        if token in DETAIL_SECTIONS and token not in order:
            order.append(token)
            if hide:
                hidden.add(token)
    missing = [k for k in DETAIL_SECTIONS if k not in order]
    order = [k for k in missing if k == "milestones"] + order + [k for k in missing if k != "milestones"]
    return order, hidden


def detail_layout(stored) -> dict:
    order, hidden = detail_parse(stored)
    return {"order": order,
            "hidden": [k for k in order if k in hidden],
            "visible": [k for k in order if k not in hidden],
            "stored": ",".join(("-" + k) if k in hidden else k for k in order)}


def detail_move(stored, source, destination) -> list[str]:
    order, _ = detail_parse(stored)
    moving = [order[i] for i in sorted(source) if 0 <= i < len(order)]
    remaining = [k for i, k in enumerate(order) if i not in source]
    at = destination - len([i for i in source if i < destination])
    at = max(0, min(at, len(remaining)))
    return remaining[:at] + moving + remaining[at:]


# ── 한 사람 내보내기 (PersonExport) ───────────────────────────────────────────

def person_export(p: dict) -> str:
    """Swift `PersonExport.markdown` 과 같은 줄 차례 — 빈 칸은 줄을 쓰지 않는다."""
    def filled(text):
        if text is None:
            return None
        cleaned = normalized(text)
        return cleaned or None

    def hash_tags(tags):
        return " ".join("#" + t for t in tags) if tags else None

    lines = [f"# {normalized(p['name'])}", ""]
    facts = []
    if filled(p.get("nickname")):
        facts.append(f"- 별명: {filled(p['nickname'])}")
    work = [w for w in (filled(p.get("organization")), filled(p.get("role"))) if w]
    if work:
        facts.append(f"- 소속: {' · '.join(work)}")
    if filled(p.get("relationshipType")):
        facts.append(f"- 관계 유형: {filled(p['relationshipType'])}")
    if filled(p.get("metThrough")):
        path = filled(p["metThrough"])
        intro = filled(p.get("introducer"))
        facts.append(f"- 알게 된 경로: {path} ({intro}의 소개)" if intro else f"- 알게 된 경로: {path}")
    if filled(p.get("birthday")):
        facts.append(f"- 생일: {filled(p['birthday'])}")
    for s in p.get("specialDays", []):
        if filled(s["value"]):
            facts.append(f"- {filled(s['label']) or '기념일'}: {filled(s['value'])}")
    if hash_tags(p.get("tags", [])):
        facts.append(f"- 태그: {hash_tags(p['tags'])}")
    if facts:
        lines += facts + [""]
    contacts = [f"- {c['label']}: {filled(c['value'])}" for c in p.get("contacts", []) if filled(c["value"])]
    if contacts:
        lines += ["## 연락 수단", ""] + contacts + [""]
    if filled(p.get("keyNote")):
        lines += ["## 기억할 것", "", filled(p["keyNote"]), ""]
    talks = [f"- {filled(t)}" for t in p.get("talkItems", []) if filled(t)]
    if talks:
        lines += ["## 다음에 이야기할 것", ""] + talks + [""]
    first_met, first_note = filled(p.get("firstMet")), filled(p.get("firstNote"))
    if first_met or first_note:
        lines += ["## 첫 인연", "", first_met or "날짜 미상", ""]
        if first_note:
            lines += [first_note, ""]
    records = p.get("records", [])
    lines += [f"## 기록 {len(records)}건", ""]
    if not records:
        lines += ["아직 기록이 없습니다.", ""]
    for r in records:
        lines += [f"### {r['date']} · {r['type']} · {normalized(r['title'])}", ""]
        details = []
        if r.get("companions"):
            details.append(f"- 함께한 사람: {', '.join(r['companions'])}")
        if filled(r.get("location")):
            details.append(f"- 장소: {filled(r['location'])}")
        if hash_tags(r.get("tags", [])):
            details.append(f"- 태그: {hash_tags(r['tags'])}")
        if details:
            lines += details + [""]
        if filled(r.get("note")):
            lines += [filled(r["note"]), ""]
    lines += ["---", "", f"느린 인연에서 {p['exportedOn']}에 내보냄"]
    return "\n".join(lines) + "\n"


# ── 검색 (SearchQuery · SearchMatcher) ────────────────────────────────────────

KIND_RANK = {"name": 0, "tag": 1, "person": 2, "record": 3}


def parse_query(raw: str) -> list[tuple[str, bool]]:
    terms = []
    for word in raw.split():
        tag_only = word.startswith("#")
        body = word[1:] if tag_only else word
        text = folded(body)
        if text:
            terms.append((text, tag_only))
    return terms


SNIPPET_WIDTH = 30
SNIPPET_LEAD = 10


def search_snippet(raw: str, term: str, width: int = SNIPPET_WIDTH) -> str:
    """찾기 결과의 글 조각 (이슈 158) — Swift `SearchSnippet.make` 와 같다(코드 포인트로 센다)."""
    text = collapsed_spaces(normalized(raw))
    if len(text) <= width:
        return text
    f = folded(text)
    position = 0
    if len(f) == len(text) and term and len(term) <= len(f):
        found = f.find(term)
        if found >= 0:
            position = found
    start = max(0, position - SNIPPET_LEAD)
    if start + width > len(text):
        start = len(text) - width
    end = start + width
    return ("…" if start > 0 else "") + text[start:end] + ("…" if end < len(text) else "")


def best_match(term: tuple[str, bool], person: dict):
    """(종류, 근거, 기록 id 또는 None)"""
    text, tag_only = term

    def has(value) -> bool:
        return value is not None and chosung_contains(folded(value), text)

    if not tag_only and has(person["name"]):
        return ("name", "이름 일치", None)
    for tag in person.get("tags", []):
        if has(tag):
            return ("tag", f"태그 #{tag} 일치", None)
    if not tag_only:
        for field, label in (("englishName", "영문 이름"), ("nickname", "별명"), ("organization", "소속"),
                             ("pastOrganizations", "지난 소속"), ("role", "직무"), ("relationshipType", "관계 유형"),
                             ("metThrough", "알게 된 경로"), ("firstNote", "첫 인연 메모"),
                             ("keyNote", "기억할 것")):
            if has(person.get(field)):
                # 칸 이름 · 걸린 글 조각 (이슈 158)
                return ("person", f"{label} · {search_snippet(person[field], text)}", None)
    for record in person.get("records", []):
        shown = record["displayTitle"]
        if not tag_only:
            if has(record.get("title")):
                return ("record", f"기록 '{shown}' 제목 일치", record["id"])
            if has(record.get("note")):
                return ("record", f"기록 '{shown}' 메모 일치", record["id"])
            if has(record.get("location")):
                return ("record", f"기록 '{shown}' 장소 일치", record["id"])
        for tag in record.get("tags", []):
            if has(tag):
                return ("record", f"기록 '{shown}' 태그 #{tag} 일치", record["id"])
    return None


def search(query: str, people: list[dict]) -> list[dict]:
    terms = parse_query(query)
    if not terms:
        return []
    hits = []
    for person in people:
        worst = None
        matched = True
        for term in terms:
            match = best_match(term, person)
            if match is None:
                matched = False
                break
            if worst is None or KIND_RANK[match[0]] > KIND_RANK[worst[0]]:
                worst = match
        if not matched or worst is None:
            continue
        hits.append({"personID": person["id"], "kind": worst[0], "evidence": worst[1], "recordID": worst[2],
                     "_sort": (KIND_RANK[worst[0]], folded(person["name"]), person["id"].upper())})
    hits.sort(key=lambda h: h["_sort"])
    for hit in hits:
        del hit["_sort"]
    return hits


# ── 모아서 적기 ──────────────────────────────────────────────────────────────

def build() -> dict:
    cases = json.loads(CASES.read_text(encoding="utf-8"))
    out: dict = {}

    out["tags"] = [{"name": c["name"], "input": c["input"], "expected": normalize_tags(c["input"])}
                   for c in cases["tags"]]
    out["tagSplit"] = [{"name": c["name"], "input": c["input"],
                        "expected": normalize_tags(split_tags(c["input"]))}
                       for c in cases["tagSplit"]]
    out["displayTitle"] = [{"name": c["name"], "title": c["title"], "note": c["note"],
                            "expected": display_title(c["title"], c["note"])}
                           for c in cases["displayTitle"]]
    out["nameSort"] = [{"name": c["name"], "people": c["people"], "expected": sort_people(c["people"])}
                       for c in cases["nameSort"]]
    from datetime import date
    out["relativeDay"] = [{"from": c["from"], "to": c["to"],
                           "expected": relative_day((date.fromisoformat(c["to"]) - date.fromisoformat(c["from"])).days)}
                          for c in cases["relativeDay"]]
    out["contactName"] = [{"given": c["given"], "family": c["family"], "expected": contact_name(c["given"], c["family"])}
                          for c in cases["contactName"]]
    out["contactNote"] = [{"phones": c["phones"], "emails": c["emails"], "expected": contact_note(c["phones"], c["emails"])}
                          for c in cases["contactNote"]]
    out["dyadMetrics"] = [{"name": c["name"], "records": c["records"], "firstMetDay": c.get("firstMetDay"),
                           "today": c["today"], "expected": dyad_metrics(c["records"], c.get("firstMetDay"), c["today"])}
                          for c in cases["dyadMetrics"]]
    out["spanText"] = [{"days": d, "expected": span_text(d)} for d in cases["spanText"]]
    out["networkOverview"] = [{"name": c["name"], "people": c["people"], "today": c["today"], "yearStart": c["yearStart"],
                               "yearEnd": c["yearEnd"], "neglectDays": c["neglectDays"],
                               "expected": network_overview(c["people"], c["today"], c["yearStart"], c["yearEnd"], c["neglectDays"])}
                              for c in cases["networkOverview"]]
    out["traitBuckets"] = [{"name": c["name"], "items": c["items"], "limit": c["limit"],
                            "expected": trait_buckets(c["items"], c["limit"])} for c in cases["traitBuckets"]]
    out["graphEdges"] = [{"name": c["name"], "people": c["people"], "records": c["records"], "cliqueLimit": c["cliqueLimit"],
                          "ties": c.get("ties", []),
                          "expected": graph_edges(c["people"], c["records"], c["cliqueLimit"], c.get("ties", []))} for c in cases["graphEdges"]]
    out["acquaintanceSuggestions"] = [{"name": c["name"], "people": c["people"], "records": c["records"], "ties": c.get("ties", []),
                                       "declined": c.get("declined", []), "limit": c.get("limit", SUGGESTION_LIMIT),
                                       "expected": acquaintance_suggestions(c["people"], c["records"], c.get("ties", []),
                                                                            c.get("declined", []), c.get("limit", SUGGESTION_LIMIT))}
                                      for c in cases["acquaintanceSuggestions"]]
    out["louvain"] = [{"name": c["name"], "nodeCount": c["nodeCount"], "links": c["links"],
                       "resolution": c.get("resolution", 1.0),
                       "expected": louvain(c["nodeCount"], c["links"], c.get("resolution", 1.0))} for c in cases["louvain"]]
    out["splitConnected"] = [{"name": c["name"], "nodeCount": c["nodeCount"], "links": c["links"], "communities": c["communities"],
                              "expected": split_connected(c["communities"], c["nodeCount"], c["links"])} for c in cases["splitConnected"]]
    out["repeatRule"] = [{"rule": c["rule"], "date": c["date"], "anchorDay": c.get("anchorDay"),
                          "next": repeat_next(c["rule"], c["date"], c.get("anchorDay")),
                          "describe": repeat_describe(c["rule"], c["date"], c.get("anchorDay")),
                          "upcoming": [{"today": t, "expected": repeat_next_upcoming(c["rule"], c["date"], t, c.get("anchorDay"))}
                                       for t in c.get("todays", [])]} for c in cases["repeatRule"]]
    out["repeatDue"] = [dict(c, expected=repeat_is_due(c["day"], c["updatedDay"], c["today"])) for c in cases["repeatDue"]]
    out["footnoteSplit"] = [{"text": t, "expected": footnote_split(t)} for t in cases["footnoteSplit"]]
    out["widgetDDay"] = [dict(c, expected=widget_dday(c["day"], c["today"])) for c in cases["widgetDDay"]]
    out["appLink"] = [{"url": u, "expected": app_link_parse(u)} for u in cases["appLink"]]
    out["recordFinder"] = [{"name": c["name"], "today": c["today"], "items": c["items"],
                            "ranges": [{"period": p, "from": record_range(p, c["today"])[0], "to": record_range(p, c["today"])[1],
                                        "today": _day_number(_dt.date.fromisoformat(c["today"]))}
                                       for p in ("week", "month", "thisYear", "lastYear")],
                            "queries": [{"period": q.get("period"), "place": q.get("place"), "query": q.get("query", ""),
                                         "expected": [it["id"] for it in c["items"]
                                                      if record_matches(it, record_range(q["period"], c["today"]) if q.get("period") else None,
                                                                        q.get("place"), q.get("query", ""))]}
                                        for q in c["queries"]]}
                           for c in cases["recordFinder"]]
    out["placeRecent"] = [{"name": c["name"], "locations": c["locations"], "current": c.get("current"),
                           "expected": place_recent(c["locations"], c.get("current"))} for c in cases["placeRecent"]]
    out["placeCatalog"] = [{"name": c["name"], "locations": c["locations"], "limit": c.get("limit", 6),
                            "expected": place_catalog(c["locations"], c.get("limit", 6))} for c in cases["placeCatalog"]]
    out["savedCommunityName"] = [{"name": c["name"], "members": c["members"], "labels": c["labels"],
                                  "expected": saved_community_name(c["members"], c["labels"])} for c in cases["savedCommunityName"]]
    out["communityName"] = [{"name": c["name"], "members": c["members"], "expected": community_name(c["members"])}
                            for c in cases["communityName"]]
    out["temporal"] = []
    for c in cases["temporal"]:
        sl = temporal_slices(c["people"], c["records"], c.get("ties", []), c["sliceDays"])
        out["temporal"].append({"name": c["name"], "people": c["people"], "records": c["records"],
                                "ties": c.get("ties", []), "sliceDays": c["sliceDays"],
                                "slices": sl, "changes": temporal_changes(sl),
                                # 짝짓기 문턱 비교 (빌드 16 · 조사 보고서 지금 3) — 0.1 · 0.2 에서의 판정도 Swift 와 대조한다.
                                "thresholdChanges": [{"threshold": th, "changes": temporal_changes(sl, th)} for th in (0.1, 0.2)]})
    out["inputReadiness"] = [{"name": c["name"], "input": c["input"], "expected": input_readiness(c["input"]),
                              "summary": readiness_summary(input_readiness(c["input"]))} for c in cases["inputReadiness"]]
    out["presetChoices"] = [{"name": c["name"], "presets": c["presets"], "used": c["used"],
                             "expected": preset_choices(c["presets"], c["used"])}
                            for c in cases["presetChoices"]]
    out["choiceEditing"] = [{"name": c["name"], "presets": c["presets"], "fixed": c["fixed"], "setting": c["setting"],
                             "used": c["used"], "hidden": choice_hidden(c["fixed"], c["setting"]),
                             "expected": choice_list(c["presets"], c["fixed"], c["setting"], c["used"])}
                            for c in cases["choiceEditing"]]
    out["choiceOps"] = [dict(c, expected=choice_op(c)) for c in cases["choiceOps"]]
    out["yearInReview"] = [dict(c, expected=year_review(c["year"], c["records"], c["people"], c["today"]),
                                years=year_review_years(c["records"], c["people"], c["today"], c["currentYear"]))
                           for c in cases["yearInReview"]]
    out["labelPriority"] = [dict(c, expected=label_priority(c["items"], c["first"])) for c in cases["labelPriority"]]
    out["communityColor"] = [{"name": n, "expected": community_color(n)} for n in cases["communityColor"]]
    out["communityColorAssign"] = [dict(c, expected=community_color_assign(c["groups"])) for c in cases["communityColorAssign"]]
    out["contactSplit"] = [{"text": t, "expected": contact_split(t)} for t in cases["contactSplit"]]
    out["contactFromContact"] = [{"phones": c["phones"], "emails": c["emails"],
                                  "expected": contact_from_contact(c["phones"], c["emails"])}
                                 for c in cases["contactFromContact"]]
    out["cardParse"] = [{"name": c["name"], "lines": c["lines"], "expected": parse_card(c["lines"])}
                        for c in cases["cardParse"]]
    out["cardMask"] = [{"text": t, "expected": card_mask(t)} for t in cases["cardMask"]]
    out["searchSnippet"] = [{"text": c["text"], "term": c["term"], "expected": search_snippet(c["text"], folded(c["term"]))}
                            for c in cases["searchSnippet"]]
    out["recordSnippet"] = [{"item": c["item"], "query": c["query"], "expected": record_snippet(c["item"], c["query"])}
                            for c in cases["recordSnippet"]]
    out["onThisDay"] = [{"name": c["name"], "items": c["items"], "today": c["today"], "expected": on_this_day(c["items"], c["today"])}
                        for c in cases["onThisDay"]]
    out["shortNames"] = [{"names": n, "expected": short_names(n)} for n in cases["shortNames"]]
    out["longTimeNoSee"] = [{"name": c["name"], "people": c["people"], "today": c["today"],
                             "expected": long_time_no_see(c["people"], c["today"])} for c in cases["longTimeNoSee"]]
    out["duplicateGroups"] = [{"name": c["name"], "people": c["people"], "distinct": c.get("distinct", []),
                               "expected": duplicate_groups(c["people"], c.get("distinct", []))}
                              for c in cases["duplicateGroups"]]
    out["cardEnglishName"] = [{"name": c["name"], "lines": c["lines"], "person": c["person"],
                               "expected": card_english_name(c["lines"], c["person"])} for c in cases["cardEnglishName"]]
    out["romanize"] = [{"hangul": c["hangul"], "spelling": c["spelling"],
                        "expected": c["spelling"] in dup_romanizations(c["hangul"])} for c in cases["romanize"]]
    out["phoneFormat"] = [{"text": t, "expected": phone_format(t)} for t in cases["phoneFormat"]]
    out["recencySort"] = [{"name": c["name"], "people": c["people"], "expected": sort_recency(c["people"])}
                          for c in cases["recencySort"]]
    out["recentCompanions"] = [{"name": c["name"], "records": c["records"], "excluding": c.get("excluding", []),
                                "limit": c.get("limit", 8),
                                "expected": recent_companions(c["records"], c.get("excluding", []), c.get("limit", 8))}
                               for c in cases["recentCompanions"]]
    out["plannedMeetings"] = [{"name": c["name"], "records": c["records"], "today": c["today"],
                               "window": c.get("window", PLANNED_WINDOW), "nowMinute": c.get("nowMinute"),
                               "expected": planned_meetings(c["records"], c["today"], c.get("window", PLANNED_WINDOW),
                                                            c.get("nowMinute")),
                               "followUps": planned_follow_ups(c["records"], c["today"]),
                               "dayReminders": planned_day_reminders(c["records"], c["today"]),
                               "phrases": [{"day": d, "expected": relative_day(c["today"] - d)} for d in c.get("phraseDays", [])]}
                              for c in cases["plannedMeetings"]]
    out["dayReminderMinute"] = [{"meeting": c.get("meeting"), "preferred": c["preferred"],
                                 "expected": day_reminder_minute(c.get("meeting"), c["preferred"])}
                                for c in cases["dayReminderMinute"]]
    out["timeOfDay"] = [{"minute": m, "text": time_text(m), "sortKey": time_key(m)} for m in cases["timeOfDay"]]
    out["milestones"] = [{"name": c["name"], "records": c["records"], "firstMetDay": c.get("firstMetDay"),
                          "firstMetYear": c.get("firstMetYear"), "today": c["today"],
                          "expected": milestones(c["records"], c.get("firstMetDay"), c.get("firstMetYear"), c["today"]),
                          "summary": milestone_summary(c["records"], c.get("firstMetDay"), c.get("firstMetYear"), c["today"])}
                         for c in cases["milestones"]]
    out["birthdays"] = [{"month": c[0], "day": c[1], "year": c[2], "valid": birthday_valid(c[0], c[1], c[2]),
                         "text": birthday_text(c[0], c[1], c[2])} for c in cases["birthdays"]]
    out["reminders"] = [{"name": c["name"], "people": c["people"], "today": c["today"], "options": c["options"],
                         "limit": c.get("limit", REMINDER_LIMIT),
                         "expected": reminder_plan(c["people"], c["today"], c["options"], c.get("limit", REMINDER_LIMIT))}
                        for c in cases["reminders"]]
    out["vcardEncode"] = [{"name": c["name"], "people": c["people"], "expected": vcard_encode(c["people"])} for c in cases["vcardEncode"]]
    out["vcardParse"] = [{"name": c["name"], "text": c["text"], "expected": vcard_parse(c["text"])} for c in cases["vcardParse"]]
    out["importMatch"] = [{"name": c["name"], "incoming": c["incoming"], "existing": c["existing"],
                           "expected": import_match(c["incoming"], c["existing"])} for c in cases["importMatch"]]
    out["timelineSort"] = [{"name": c["name"], "records": c["records"], "expected": sort_timeline(c["records"])}
                           for c in cases["timelineSort"]]
    out["validation"] = [{"name": c["name"], "expected": name_problem(c["name"])}
                         for c in cases["validation"]]
    out["recordSave"] = [{"title": c["title"], "note": c["note"],
                          "expected": can_save_record(c["title"], c["note"])}
                         for c in cases["recordSave"]]
    out["dayNoon"] = [{"iso": c["iso"], "timeZone": c["timeZone"],
                       "expectedEpoch": noon_epoch(c["iso"], c["timeZone"])}
                      for c in cases["dayNoon"]]
    out["approxDate"] = []
    for c in cases["approxDate"]:
        epoch, label = approx_noon(c["iso"], c["timeZone"], c["precision"])
        out["approxDate"].append({**c, "expectedEpoch": epoch, "expectedLabel": label})
    out["josa"] = [{"text": t, "expected": josa(t)} for t in cases["josa"]]
    out["folded"] = [{"input": t, "expected": folded(t)} for t in cases["folded"]]
    out["tagCatalog"] = []
    for c in cases["tagCatalog"]:
        entries = tag_catalog(c["personTags"], c["recordTags"])
        out["tagCatalog"].append({
            "name": c["name"], "personTags": c["personTags"], "recordTags": c["recordTags"], "expected": entries,
            "suggest": [{"input": s["input"], "chosen": s["chosen"],
                         "expected": tag_suggestions(entries, s["input"], s["chosen"])} for s in c["suggest"]],
        })
    out["tagRename"] = [{"name": c["name"], "tags": c["tags"], "from": c["from"], "to": c["to"],
                         "expected": tag_renamed(c["tags"], c["from"], c["to"])} for c in cases["tagRename"]]
    out["listFilter"] = [{"name": c["name"], "items": c["items"], "filters": [
        {"type": f.get("type"), "tag": f.get("tag"),
         "expected": [i for i, item in enumerate(c["items"])
                      if list_filter_matches(item.get("type"), item["tags"], f.get("type"), f.get("tag"))]}
        for f in c["filters"]]} for c in cases["listFilter"]]
    out["typeChoices"] = [{"input": c, "expected": type_choices(c)} for c in cases["typeChoices"]]
    out["detailLayout"] = [{"input": c, **detail_layout(c)} for c in cases["detailLayout"]]
    out["detailLabels"] = [{"key": k, "label": DETAIL_LABELS[k]} for k in DETAIL_SECTIONS]
    out["detailMove"] = [{"stored": c["stored"], "source": c["source"], "destination": c["destination"],
                          "expected": detail_move(c["stored"], c["source"], c["destination"])}
                         for c in cases["detailMove"]]
    out["personExport"] = [{"name": c["name"], "person": c["person"], "expected": person_export(c["person"])}
                           for c in cases["personExport"]]
    out["chosung"] = [{"text": c["text"], "initials": chosung_initials(folded(c["text"])),
                       "terms": [{"term": term, "expected": chosung_contains(folded(c["text"]), folded(term))}
                                 for term in c["terms"]]}
                      for c in cases["chosung"]]
    people = cases["search"]["people"]
    out["search"] = {
        "people": people,
        "queries": [{"query": q, "expected": search(q, people)} for q in cases["search"]["queries"]],
    }
    return out


def main() -> int:
    check = "--check" in sys.argv[1:]
    result = json.dumps(build(), ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if check:
        current = OUT.read_text(encoding="utf-8") if OUT.exists() else ""
        if current != result:
            print(f"::error::{OUT.relative_to(ROOT)} 가 최신이 아닙니다. "
                  "python3 Tools/golden/generate.py 를 돌리고 커밋하세요.")
            return 1
        print(f"✅ {OUT.relative_to(ROOT)} 최신")
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(result, encoding="utf-8")
    print(f"{OUT.relative_to(ROOT)} — {len(result)}바이트")
    return 0


if __name__ == "__main__":
    sys.exit(main())
