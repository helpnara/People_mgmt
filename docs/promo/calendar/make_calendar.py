#!/usr/bin/env python3
"""느린 나눔 홍보 달력 (쇼츠 · 블로그) — A4 가로 · 한 달 한 장 PDF (2026-11-21 사용자: 일정 관리용 출력 · 2026-11-30 사용자: 블로그도).

  python3 docs/promo/calendar/make_calendar.py            → docs/promo/calendar/shorts-calendar.html 을 만든다
  node docs/promo/calendar/pdf.mjs                        → shorts-calendar.pdf (A4 가로)

자료: 공개된 영상 = docs/promo-stats/ 의 가장 최근 JSON(제목 · 공개 시각 · 조회수) ·
예약 · 만들 것 · 수집 뒤 공개분 = schedule.json(손으로 고친다). 예약 시각이 지났으면 '공개'로 보인다(조회수는 다음 수집에).
고정 댓글 = schedule.json 의 "pin" — 달림 · 확인 필요 · 게시 뒤 (2026-11-22 사용자: 고정 댓글 완료도 일정표에 적어 리마인드).
  수집 자료에만 있는 옛 편은 달림으로 본다. 공개됐는데 달림이 아니면 칸에 '고정 댓글 달기' 가 뜨고, 실행하면 남은 목록을 찍는다.
블로그 = schedule.json 의 "kind": "blog" 항목(2026-11-30 사용자) — "at" 은 날짜만(YYYY-MM-DD) · 상태 쓸 것 · 초안 · 게시 · "doc" 은 글 문서.
  쇼츠 숫자(편 수 · 조회수 · 고정 댓글)에는 넣지 않는다. 네이버 조회수는 자동으로 못 가져온다.
글꼴: fonts/ 에 Noto Sans KR 500 · 700 · 900 (커밋 안 함 — README).
"""
import calendar
import datetime as dt
import html
import json
import pathlib
import re

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
K = dt.timezone(dt.timedelta(hours=9))
NOW = dt.datetime.now(K)
NOTES = {}
EN = ["", "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
APPS = {"부자": ("느린 부자", "#C8962E", "#FBF3E2"), "여백": ("느린 여백", "#4F8A3A", "#EEF5E9"), "인연": ("느린 인연", "#8B4C8C", "#F5ECF5")}
# 블로그만 — 여러 앱에 걸친 글(허브 · 느린 기술 노트 · 디자인 · 결산). 쇼츠 숫자 · 범례에는 넣지 않는다 (12-06 · slow-series-blog README 가 원본).
BLOG_ONLY = {"시리즈": ("느린 시리즈", "#46505A", "#EDF0F2")}


def app_of(t):
    if any(k in t for k in ["여백", "노트", "메모"]) or "slow margin" in t.lower():
        return "여백"
    if any(k in t for k in ["노후", "투자", "연금", "자산", "리밸런싱", "종목", "52번", "#Shorts", "퇴직", "부자"]):
        return "부자"
    return "인연"


def short(t):
    t = re.sub(r"[\U0001F300-\U0001FAFF]", "", t)
    for cut in [" — ", " | ", " ／ ", " #", "‘느린"]:
        if cut in t:
            t = t.split(cut)[0]
    return t.strip()


def load():
    stats = sorted((REPO / "docs/promo-stats").glob("2*.json"))[-1]
    data = json.loads(stats.read_text(encoding="utf-8"))
    items = []
    for v in data["videos"]:
        p = dt.datetime.fromisoformat(v["publishedAt"].replace("Z", "+00:00")).astimezone(K)
        hub = v["seconds"] > 180
        items.append(dict(at=p, app=app_of(v["title"]), title=("허브 · " if hub else "") + short(v["title"]),
                          status="공개", views=v["views"]))
    allsched = json.loads((HERE / "schedule.json").read_text(encoding="utf-8"))["items"]
    sched = [s for s in allsched if s.get("kind", "shorts") != "blog"]
    for b in (s for s in allsched if s.get("kind") == "blog"):
        day = dt.datetime.strptime(b["at"][:10], "%Y-%m-%d").replace(hour=23, minute=59, tzinfo=K)
        items.append(dict(at=day, app=b["app"], title=b["title"], status=b["status"], views=None, pin="달림",
                          kind="blog", where=b.get("where", "네이버 블로그")))
    # 앱은 일정표가 먼저 — 제목은 Studio 에서 바뀔 수 있다(12-27 부자 36편). 일정표에 없는 옛 편만 제목으로 가른다.
    by_time = {s["at"]: s["app"] for s in sched}
    for i in items:
        if i.get("kind") != "blog":
            i["app"] = by_time.get(i["at"].strftime("%Y-%m-%d %H:%M"), i["app"])
    pins = {(s["at"], s["app"]): s.get("pin", "게시 뒤") for s in sched}
    for i in items:
        i["pin"] = pins.get((i["at"].strftime("%Y-%m-%d %H:%M"), i["app"]), "달림")
    seen = {(i["at"].strftime("%Y-%m-%d %H:%M"), i["app"]) for i in items}
    for s in sched:
        at = dt.datetime.strptime(s["at"], "%Y-%m-%d %H:%M").replace(tzinfo=K)
        if (at.strftime("%Y-%m-%d %H:%M"), s["app"]) in seen:
            continue
        status = s["status"]
        if status == "예약" and at <= NOW:
            status = "공개"
        items.append(dict(at=at, app=s["app"], title=s["title"], status=status, views=None, pin=s.get("pin", "게시 뒤")))
    global NOTES
    NOTES = json.loads((HERE / "schedule.json").read_text(encoding="utf-8")).get("_방향", {})
    return sorted(items, key=lambda i: i["at"]), data["collectedAt"]


def is_blog(i):
    return i.get("kind") == "blog"


def chip(i):
    if is_blog(i):
        cls = {"게시": "pub", "초안": "res", "쓸 것": "todo"}.get(i["status"], "todo")
        return f'<span class="st {cls}">{i["status"]}</span>'
    if i["status"] == "공개":
        return f'<span class="st pub">{"공개 · " + format(i["views"], ",") if i["views"] is not None else "공개 · 집계 전"}</span>'
    if i["status"] == "예약":
        return '<span class="st res">예약</span>'
    if i["status"] == "후보":
        return '<span class="st cand">후보</span>'
    if i["status"] == "올릴 것":
        return '<span class="st up">올릴 것</span>'
    return '<span class="st todo">만들 것</span>'


def pin_pending(i):
    """공개됐는데 고정 댓글이 아직 달림이 아닌 편."""
    return not is_blog(i) and i["status"] == "공개" and i.get("pin", "달림") != "달림"


def pin_line(i):
    if pin_pending(i):
        word = "고정 댓글 — 달았나요?" if i["pin"] == "확인 필요" else "고정 댓글 달기"
        return f'<div class="pin due">● {word}</div>'
    if i["status"] == "예약" and not is_blog(i):
        return '<div class="pin">고정 댓글 · 게시 뒤</div>'
    return ""


def month_page(year, month, items, collected):
    mitems_all = [i for i in items if i["at"].year == year and i["at"].month == month]
    mitems = [i for i in mitems_all if not is_blog(i)]
    blogs = [i for i in mitems_all if is_blog(i)]
    by_day = {}
    for i in mitems_all:
        by_day.setdefault(i["at"].day, []).append(i)
    cal = calendar.Calendar(firstweekday=6)  # 일요일부터
    weeks = cal.monthdayscalendar(year, month)
    counts = {a: sum(1 for i in mitems if i["app"] == a) for a in APPS}
    st = {s: sum(1 for i in mitems if i["status"] == s) for s in ["공개", "예약", "올릴 것", "만들 것", "후보"]}
    views = sum(i["views"] or 0 for i in mitems)
    pin_left = sum(1 for i in mitems if pin_pending(i))
    bst = {s: sum(1 for i in blogs if i["status"] == s) for s in ["게시", "초안", "쓸 것"]}
    blog_meta = (" · 블로그 게시 <b>" + str(bst["게시"]) + "</b>" + "".join(f" · {k} <b>{v}</b>" for k, v in (("초안", bst["초안"]), ("쓸 것", bst["쓸 것"])) if v)) if blogs else ""
    legend = "".join(f'<span class="lg"><i style="background:{c}"></i>{n} <b>{counts[a]}</b></span>' for a, (n, c, _) in APPS.items())
    rows = []
    for w in weeks:
        cells = []
        for idx, d in enumerate(w):
            if d == 0:
                cells.append('<td class="empty"></td>')
                continue
            today = (year, month, d) == (NOW.year, NOW.month, NOW.day)
            cls = ["day"] + (["sun"] if idx == 0 else []) + (["sat"] if idx == 6 else []) + (["today"] if today else []) + (["dense"] if len(by_day.get(d, [])) >= 3 else []) + (["packed"] if len(by_day.get(d, [])) >= 4 else [])
            ents = []
            for i in by_day.get(d, []):
                name, color, soft = APPS.get(i["app"]) or BLOG_ONLY[i["app"]]
                kind = " blog" if is_blog(i) else ""
                when = "블로그" if is_blog(i) else f'{i["at"]:%H:%M}'
                # 여섯 줄 달(2027-01)은 칸이 낮다 — 둘이 든 날은 블로그를 한 줄로, 예약 편의 '게시 뒤' 줄은 뺀다 (12-26).
                tight = len(weeks) == 6 and len(by_day.get(d, [])) >= 2
                pin = pin_line(i) if not tight or pin_pending(i) else ""
                short_blog = tight and is_blog(i)  # 좁은 칸 — 앱은 색으로 알고 '연재 8편' 만 온전히
                ap = "" if short_blog else f'<span class="ap">{i["app"]}</span>'
                bt = i["title"].split(" · ")[0] if short_blog else i["title"]
                if len(by_day.get(d, [])) >= 4 or (tight and is_blog(i)):
                    # 칸이 넷 이상이면 한 줄로(시각 · 앱 · 제목 · 상태) — 칸 높이를 고정해서 아래 것이 잘렸다 (11-30 · 블로그를 더하며).
                    ents.append(
                        f'<div class="e {i["status"].replace(" ", "")}{kind}" style="--c:{color};--s:{soft}">'
                        f'<div class="l1"><b>{when}</b>{ap}<span class="bt">{html.escape(bt)}</span>{chip(i)}</div>{pin}</div>')
                    continue
                ents.append(
                    f'<div class="e {i["status"].replace(" ", "")}{kind}" style="--c:{color};--s:{soft}">'
                    f'<div class="l1"><b>{when}</b><span class="ap">{i["app"]}</span>{chip(i)}</div>'
                    f'<div class="l2">{html.escape(i["title"])}</div>{pin}</div>')
            cells.append(f'<td class="{" ".join(cls)}"><div class="in"><div class="dn">{d}{"<em>오늘</em>" if today else ""}</div>{"".join(ents)}</div></td>')
        rows.append("<tr>" + "".join(cells) + "</tr>")
    head = "".join(f'<th class="{c}">{n}</th>' for n, c in zip("일월화수목금토", ["sun", "", "", "", "", "", "sat"]))
    tiles = "".join(f'<div class="tile" style="--c:{c};--s:{soft}"><span>{n}</span><b>{counts[a]}</b></div>' for a, (n, c, soft) in APPS.items())
    note = NOTES.get(f"{year}-{month:02d}")
    strip = ""
    if note:
        strip = '<div class="dir"><span class="dh">이달의 방향</span>' + "".join(
            f'<div class="dc" style="--c:{APPS[a][1]}"><b>{APPS[a][0]}</b>{html.escape(note[a])}</div>' for a in APPS if a in note) + "</div>"
    return f'''<section class="page">
  <header>
    <div class="t"><div class="mn">{month}</div><div class="my"><span class="yr">{year}</span><span class="en">{EN[month]}</span><span class="ch">느린 나눔 · 홍보 달력</span></div></div>
    <div class="sum">
      <div class="tiles">{tiles}</div>
      <div class="meta">공개 <b>{st["공개"]}</b> · 예약 <b>{st["예약"]}</b>{" · 올릴 것 <b>" + str(st["올릴 것"]) + "</b>" if st["올릴 것"] else ""}{" · 만들 것 <b>" + str(st["만들 것"]) + "</b>" if st["만들 것"] else ""}{" · 후보 <b>" + str(st["후보"]) + "</b>" if st["후보"] else ""}{" · 공개분 조회수 합 <b>" + format(views, ",") + "</b>" if views else ""}{' · <span class="due">고정 댓글 남음 <b>' + str(pin_left) + '</b></span>' if pin_left else ''}{blog_meta}</div>
    </div>
  </header>
  <table class="cal rows{len(weeks)}{' withdir' if strip else ''}"><thead><tr>{head}</tr></thead><tbody>{"".join(rows)}</tbody></table>
  {strip}
  <footer><span>조회수 {collected[:16].replace("T", " ")} 수집 기준 · 한국 시간 · 공개 · 집계 전 = 다음 수집에 들어감{" · 후보 = 만들 때 바뀔 수 있는 주제" if st["후보"] else ""}</span><span>만든 날 {NOW:%Y-%m-%d %H:%M}</span></footer>
</section>'''


CSS = """
@font-face{font-family:K;font-weight:500;src:url('fonts/NotoSansKR-500.ttf')}
@font-face{font-family:K;font-weight:700;src:url('fonts/NotoSansKR-700.ttf')}
@font-face{font-family:K;font-weight:900;src:url('fonts/NotoSansKR-900.ttf')}
@font-face{font-family:S;font-weight:500;src:url('fonts/NotoSerifKR-500.ttf')}
@font-face{font-family:S;font-weight:700;src:url('fonts/NotoSerifKR-700.ttf')}
@font-face{font-family:S;font-weight:900;src:url('fonts/NotoSerifKR-900.ttf')}
/* 2027 판 (2026-12-19 사용자 — 27년에 맞게 개편): 종이 바탕 · 먹 글씨 · 명조 숫자 — 세 앱의 11월 디자인 정리(종이 · 먹 · 명조 제목)와 같은 말 */
@page{size:A4 landscape;margin:0}
*{box-sizing:border-box;margin:0;padding:0}
body{font-family:K,sans-serif;color:#23201C;-webkit-print-color-adjust:exact;print-color-adjust:exact}
.page{width:297mm;height:210mm;padding:8mm 10mm 6mm;display:flex;flex-direction:column;page-break-after:always;background:#F6F2EA}
header{display:flex;justify-content:space-between;align-items:flex-end;margin-bottom:3.2mm;padding-bottom:2.6mm;border-bottom:.3mm solid #23201C}
.t{display:flex;align-items:flex-end;gap:3.2mm}
.mn{font-family:S,serif;font-weight:900;font-size:46pt;line-height:.82;letter-spacing:-1.5pt}
.my{display:flex;flex-direction:column;gap:.4mm;padding-bottom:.6mm}
.yr{font-family:S,serif;font-weight:700;font-size:13pt;letter-spacing:.5pt}
.en{font-size:7pt;font-weight:700;letter-spacing:2.6pt;text-transform:uppercase;color:#8C8477}
.ch{font-size:7pt;font-weight:500;color:#8C8477}
.sum{display:flex;flex-direction:column;align-items:flex-end;gap:1.6mm}
.tiles{display:flex;gap:2mm}
.tile{min-width:27mm;background:#fff;border:.2mm solid #E4DCCD;border-top:1mm solid var(--c);border-radius:1.6mm;padding:1mm 2.2mm 1.1mm;display:flex;align-items:baseline;justify-content:space-between;gap:3mm}
.tile span{font-size:7pt;font-weight:700;color:var(--c)}.tile b{font-family:S,serif;font-weight:900;font-size:14pt;line-height:1}
.meta{font-size:7.4pt;color:#6E675D}.meta b{color:#23201C;font-weight:700}
table.cal{flex:1;width:100%;border-collapse:separate;border-spacing:1.3mm;table-layout:fixed;margin:-1.3mm}
.cal.rows4 tbody tr{height:39mm}.cal.rows5 tbody tr{height:31.5mm}.cal.rows6 tbody tr{height:26mm}
.cal.rows4 td .in{height:36.5mm;overflow:hidden}.cal.rows5 td .in{height:29mm;overflow:hidden}.cal.rows6 td .in{height:23.5mm;overflow:hidden}
.cal.withdir.rows4 tbody tr{height:35mm}.cal.withdir.rows5 tbody tr{height:28mm}.cal.withdir.rows6 tbody tr{height:23.2mm}
.cal.withdir.rows4 td .in{height:32.5mm}.cal.withdir.rows5 td .in{height:25.5mm}.cal.withdir.rows6 td .in{height:20.8mm}
th{font-size:7pt;font-weight:700;letter-spacing:1pt;color:#8C8477;text-align:left;padding:0 1.6mm .6mm;height:4.5mm}
th.sun,td.sun .dn{color:#B4513C} th.sat,td.sat .dn{color:#3D6896}
td{vertical-align:top;background:#fff;border-radius:2.6mm;padding:1.3mm 1.4mm 1mm;border:.2mm solid #E7E0D3;overflow:hidden}
td.empty{background:transparent;border:none}
td.today{border:.55mm solid #23201C}
.dn{font-family:S,serif;font-size:10.5pt;font-weight:900;color:#3C3832;margin-bottom:.7mm;display:flex;align-items:center;gap:1.5mm;line-height:1}
.dn em{font-family:K,sans-serif;font-style:normal;font-size:6pt;font-weight:700;background:#23201C;color:#fff;border-radius:1mm;padding:.3mm 1.2mm}
.e{border-left:.9mm solid var(--c);background:var(--s);border-radius:1.3mm;padding:.6mm 1.2mm .7mm 1.4mm;margin-bottom:.7mm}
.e.만들것{background:#fff;border:.2mm dashed var(--c);border-left:.9mm solid var(--c)}
.e.올릴것{background:#fff;border:.2mm solid var(--c);border-left:.9mm solid var(--c)}
.e.blog{background:#fff;border:.2mm solid var(--c);border-left:.9mm double var(--c);border-radius:1.3mm 2.6mm 2.6mm 1.3mm}
.e.blog .l1 b{font-weight:900;color:var(--c);letter-spacing:.3pt}
.e.blog.쓸것{border-style:dashed}
.l1 .bt{flex:1;min-width:0;overflow:hidden;white-space:nowrap;text-overflow:ellipsis;font-weight:500;color:#3A3631}
td.packed .e{padding:.4mm 1.2mm .5mm 1.4mm;margin-bottom:.5mm}
.e.후보{background:#FDFCF9;border:.2mm dashed #CFC6B6;border-left:.9mm solid var(--c)}
.l1{display:flex;align-items:center;gap:1.2mm;font-size:6.8pt;line-height:1.25}
.pin{font-size:5.8pt;font-weight:500;color:#8C8477;margin-top:.3mm}.pin.due,.due{color:#B4513C;font-weight:700}
.l1 b{font-weight:900}.l1 .ap{font-weight:700;color:var(--c)}
.st{margin-left:auto;font-size:5.8pt;font-weight:700;border-radius:.8mm;padding:.1mm 1mm;white-space:nowrap}
.st.pub{background:#23201C;color:#fff}.st.res{background:#fff;color:#23201C;border:.2mm solid #23201C}.st.todo{background:#fff;color:#B4513C;border:.2mm solid #B4513C}.st.up{background:#B4513C;color:#fff}.st.cand{background:#fff;color:#8C8477;border:.2mm dashed #8C8477}
.l2{font-size:6.5pt;font-weight:500;color:#3A3631;line-height:1.3;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;word-break:keep-all;margin-top:.2mm}
td.dense .l2{display:block;white-space:nowrap;text-overflow:ellipsis}
.dir{display:grid;grid-template-columns:18mm 1fr 1fr 1fr;gap:2mm;margin-top:2.4mm;background:#fff;border:.2mm solid #E4DCCD;border-radius:2.4mm;padding:1.8mm 2.4mm}
.dh{font-family:S,serif;font-weight:900;font-size:8.5pt;align-self:center}
.dc{font-size:6.6pt;line-height:1.4;color:#3A3631;border-left:.7mm solid var(--c);padding-left:1.8mm;word-break:keep-all}
.dc b{display:block;font-size:6.8pt;font-weight:900;color:var(--c);margin-bottom:.2mm}
footer{margin-top:2mm;font-size:6.4pt;color:#8C8477;display:flex;justify-content:space-between}
"""


def main():
    items, collected = load()
    months = sorted({(i["at"].year, i["at"].month) for i in items})
    pages = "".join(month_page(y, m, items, collected) for y, m in months)
    out = HERE / "shorts-calendar.html"
    out.write_text(f'<!doctype html><html lang="ko"><head><meta charset="utf-8"><title>느린 나눔 홍보 달력</title><style>{CSS}</style></head><body>{pages}</body></html>', encoding="utf-8")
    print(out, "·", sum(1 for i in items if not is_blog(i)), "편 · 블로그", sum(1 for i in items if is_blog(i)), "편 ·", ", ".join(f"{y}-{m:02d}" for y, m in months))
    due = [i for i in items if pin_pending(i)]
    soon = [i for i in items if i["status"] == "예약" and not is_blog(i)][:4]
    print("고정 댓글 남은 것:", "없음" if not due else "")
    for i in due:
        print(f"  - {i['at']:%m-%d %H:%M} {i['app']} · {i['title']} ({i['pin']})")
    if soon:
        print("게시 뒤 달 것(다가오는 예약):", " · ".join(f"{i['at']:%m-%d %H:%M} {i['app']}" for i in soon))
    blog_due = [i for i in items if is_blog(i) and i["status"] != "게시"]
    if blog_due:
        print("블로그 — 게시 전:", " · ".join(f"{i['at']:%m-%d} {i['app']} {i['title']} ({i['status']})" for i in blog_due))


if __name__ == "__main__":
    main()
