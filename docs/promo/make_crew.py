#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 19 (1080 × 1920 · 30fps · 약 32초) — 컨셉: 3년 전 매일 보던 그 무리, 지금도 만나는 사람은 몇 명? (2026-12-02).

일정표 12-11(금) 06:30 칸. 원래 후보 *아이 친구 부모님 이름* 이 흥미가 약해 사용자가 더 자극적인 주제로 바꿨다(12-02 · 브레인스토밍 A안).
앞 편과 겹치지 않게 **관계도 시점 막대 · 돌아보기의 모임의 변화** 를 처음 보인다 — 2편(지도)은 지금 관계도만, 10편은 사람 하나의 마지막 기록.
**0초 장면에 질문 글이 이미 다 떠 있다** (`README.md` 문안 규칙).
앱 문구 그대로 다시 그렸다 (screenshots/16 · 22 · 23 의 꼴):
- `내 인맥` 위 칸 `관계도 · 특성 · 돌아보기 · 입력 상태`.
- 관계도 아래 시점 막대(`RelationGraphView`) — 왼쪽 위 고른 시점 이름(`2023년` · 맨 오른쪽이면 `지금`), 지난 시점이면 오른쪽 `지금으로`,
  막대 양 끝 `2023년` · `지금`. 지난 시점에는 모임 칩 줄 `모임 #이름 n`. 해마다 그 해 12개월의 함께한 기록으로 다시 그린다(`TemporalNetwork`).
- 가운데 큰 점은 나(앱 주인) — 나와 잇는 선은 그리지 않는다. 선은 함께 나온 기록 · 아는 사이 · 소개.
- 돌아보기(`OverviewView`) — `최근 6개월 넘게 기록 없음 n명`, `모임의 변화` 줄 `이름 — 사람이 줄었습니다` · 아래 `2025년 · n명`.
사람 · 모임은 모두 지어낸 것이다 (CLAUDE.md §2). 사람을 점수화하지 않는다 — 숫자는 내 기록이 센 사실뿐(ADR-0004).
  python3 make_crew.py <repo> <out.mp4>          영상
  python3 make_crew.py <repo> <out.png> <초>     그 초의 한 장
"""
import math
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
REPO = pathlib.Path(sys.argv[1])
OUT = pathlib.Path(sys.argv[2])
import make_short as ms  # noqa: E402  (같은 인자를 읽는다)
import make_quiet as mq  # noqa: E402
import make_search as msr  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

W, H, FPS, XF = ms.W, ms.H, ms.FPS, ms.XF
ease, text, font = ms.ease, ms.text, ms.font
INK, WHITE, GREY, ACCENT, ACCENT_SOFT = ms.INK, ms.WHITE, ms.GREY, ms.ACCENT, ms.ACCENT_SOFT
BOLD, MED = ms.BOLD, ms.MED
LIGHT_BG, DARK_BG = ms.LIGHT_BG, ms.DARK_BG
CARD, RULE, MUTED, BODY, MINT, DARK_CARD = mq.CARD, mq.RULE, mq.MUTED, mq.BODY, mq.MINT, mq.DARK_CARD
CHIP_BG = (236, 240, 241)
card, tap_ring = mq.card, mq.tap_ring
chevron = msr.chevron
SHOWN = -1.0


# 지어낸 이름 — 첫 회사 동기 8명 (가나다순)
CREW = ["강태오", "김하늘", "문하준", "박서연", "서지안", "오세린", "이도윤", "정유진"]
STAY = {"김하늘", "박서연"}           # 지금도 함께 만나는 둘
ME = "윤다온"
GROUP = "#첫회사동기"
HULL = (250, 240, 205)
HULL_LINE = (222, 196, 120)
NODE = (47, 107, 94)
NODE_DIM = (176, 186, 190)
EDGE = (120, 150, 140)
# 관계도 안 자리 (그림 칸 기준) — 한 덩어리
POS = {"강태오": (330, 760), "김하늘": (470, 690), "문하준": (610, 750), "박서연": (650, 880),
       "서지안": (560, 990), "오세린": (400, 1010), "이도윤": (290, 900), "정유진": (470, 860)}
EDGES = [("강태오", "김하늘"), ("김하늘", "문하준"), ("문하준", "박서연"), ("박서연", "서지안"), ("서지안", "오세린"),
         ("오세린", "이도윤"), ("이도윤", "강태오"), ("정유진", "강태오"), ("정유진", "김하늘"), ("정유진", "문하준"),
         ("정유진", "박서연"), ("정유진", "서지안"), ("정유진", "오세린"), ("정유진", "이도윤"), ("김하늘", "박서연"),
         ("강태오", "오세린")]
GY = 560  # 관계도 칸이 시작하는 높이


def crowd(d, cx, cy, t, k, a, dim=False):
    col = (NODE_DIM if dim else (124, 196, 178))
    d.ellipse((cx - 40, cy - 40, cx + 40, cy + 40), fill=col + (round(255 * a),))


def s_hook(t):
    c = DARK_BG.convert("RGBA")
    text(c, "졸업 · 첫 회사 · 동아리", 250, 54, GREY, t, SHOWN, path=MED)
    text(c, "3년 전 매일 보던\n그 무리, 지금도\n만나는 사람은?", 350, 100, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy, R = W / 2, 1380, 280
    pts = []
    for k in range(8):
        ang = -math.pi / 2 + k * 2 * math.pi / 8
        pts.append((cx + R * math.cos(ang), cy + R * math.sin(ang)))
    # 선은 천천히 사라지고, 둘만 남는다
    for i in range(8):
        for j in range(i + 1, 8):
            keep = (i, j) == (0, 1)
            fade = 1.0 if keep else max(0.0, 1 - ease((t - 0.4 - ((i * 3 + j) % 7) * 0.25) / 0.6))
            if fade > 0:
                d.line((*pts[i], *pts[j]), fill=(124, 196, 178, round(150 * fade)), width=4)
    for k, (x, y) in enumerate(pts):
        on = k in (0, 1)
        d.ellipse((x - 44, y - 44, x + 44, y + 44), fill=((124, 196, 178) if on else (70, 80, 88)) + (255,))
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "단톡방은 그대로인데", 560, 84, WHITE, t, 0.1)
    text(c, "만나는 사람은 8명 중 2명", 690, 84, ACCENT_SOFT, t, 0.55)
    text(c, "언제부터 멀어졌는지는 아무도 몰라요", 900, 50, GREY, t, 1.2, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "그때의 관계도를 다시 그립니다", 1040, 56, ACCENT, t, 0.8, path=MED)
    return c


def tabs(d, a, sel):
    fa = round(255 * a)
    x0, x1, y = 60, W - 60, 340
    d.rounded_rectangle((x0, y, x1, y + 84), radius=42, fill=(230, 234, 236, fa))
    labs = ["관계도", "특성", "돌아보기", "입력 상태"]
    w = (x1 - x0) / 4
    for k, s_ in enumerate(labs):
        if k == sel:
            d.rounded_rectangle((x0 + k * w + 6, y + 6, x0 + (k + 1) * w - 6, y + 78), radius=36, fill=(255, 255, 255, fa))
        d.text((x0 + k * w + w / 2, y + 42), s_, font=font(BOLD if k == sel else MED, 34), fill=INK + (fa,), anchor="mm")


def graph(c, t, a, p):
    """p = 0 이면 2023년, 1 이면 지금. 선 · 둘레가 p 에 따라 사라진다."""
    fa = round(255 * a)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # 판
    d.rectangle((0, 450, W, 1500), fill=(255, 255, 255, fa))
    tabs(d, a, 0)
    # 모임 칩 줄 — 지난 시점에만
    chip = 1 - ease(p / 0.3)
    if chip > 0:
        fc = round(255 * a * chip)
        d.text((70, 500), "모임", font=font(MED, 34), fill=MUTED + (fc,), anchor="lm")
        d.rounded_rectangle((160, 470, 470, 530), radius=30, fill=(236, 240, 241, fc))
        d.text((315, 500), GROUP + " 8", font=font(MED, 34), fill=INK + (fc,), anchor="mm")
    # 둘레
    hull = 1 - ease(p / 0.5)
    if hull > 0:
        fh = round(255 * a * hull)
        d.rounded_rectangle((220, 670, 730, 1110), radius=150, fill=HULL + (round(fh * 0.8),), outline=HULL_LINE + (fh,), width=3)
        d.rounded_rectangle((180, 600, 400, 654), radius=27, fill=(250, 228, 170, fh))
        d.text((290, 627), GROUP, font=font(MED, 30), fill=(150, 110, 20, fh), anchor="mm")
    # 선
    for u, v in EDGES:
        keep = u in STAY and v in STAY
        f = 1.0 if keep else max(0.0, 1 - ease((p - (EDGES.index((u, v)) % 5) * 0.08) / 0.45))
        if f <= 0:
            continue
        (x0, y0), (x1, y1) = POS[u], POS[v]
        d.line((x0, y0 + 40, x1, y1 + 40), fill=EDGE + (round(fa * f),), width=4)
    # 점
    for name, (x, y) in POS.items():
        y += 40
        dim = name not in STAY and p > 0.5
        col = NODE_DIM if dim else NODE
        d.ellipse((x - 18, y - 18, x + 18, y + 18), fill=col + (fa,))
        d.text((x, y + 44), name, font=font(MED, 30), fill=(MUTED if dim else BODY) + (fa,), anchor="mm")
    # 나
    mx, my = 860, 1300
    d.ellipse((mx - 34, my - 34, mx + 34, my + 34), fill=(255, 255, 255, fa), outline=(140, 146, 150, fa), width=5)
    d.ellipse((mx - 22, my - 22, mx + 22, my + 22), fill=(120, 126, 130, fa))
    d.text((mx, my + 62), ME, font=font(BOLD, 32), fill=INK + (fa,), anchor="mm")
    # 시점 막대
    label = "지금" if p > 0.97 else ("2023년" if p < 0.34 else ("2024년" if p < 0.67 else "2025년"))
    d.rectangle((0, 1500, W, 1720), fill=(246, 248, 247, fa))
    d.text((70, 1560), label, font=font(BOLD, 42), fill=INK + (fa,), anchor="lm")
    if label != "지금":
        d.text((W - 70, 1560), "지금으로", font=font(MED, 38), fill=ACCENT + (fa,), anchor="rm")
    d.text((70, 1640), "2023년", font=font(MED, 26), fill=MUTED + (fa,), anchor="lm")
    d.text((W - 70, 1640), "지금", font=font(MED, 26), fill=MUTED + (fa,), anchor="rm")
    sx0, sx1 = 240, W - 190
    kx = sx0 + (sx1 - sx0) * p
    d.rounded_rectangle((sx0, 1634, sx1, 1646), radius=6, fill=(220, 226, 228, fa))
    d.rounded_rectangle((sx0, 1634, kx, 1646), radius=6, fill=ACCENT + (fa,))
    d.rounded_rectangle((kx - 44, 1614, kx + 44, 1666), radius=26, fill=(255, 255, 255, fa), outline=(210, 214, 216, fa), width=2)
    c.alpha_composite(layer)
    return kx


def s_then(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "관계도 시점을\n2023년으로", 90, 72, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a > 0:
        graph(c, t, a, 0.0)
    text(c, "함께한 기록으로 이어진 8명", 1790, 46, ACCENT, t, 1.4, path=MED)
    return c


def s_now(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "막대를 지금으로\n옮기면", 90, 72, INK, t, 0.05)
    p = ease((t - 0.8) / 2.2)
    kx = graph(c, t, 1.0, p)
    tap_ring(c, 240, 1640, t, 0.5)
    text(c, "선이 남은 건 2명", 1790, 50, ACCENT, t, 3.2, path=BOLD)
    return c


def s_changes(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "돌아보기는\n언제부터인지 알려 줘요", 90, 72, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    d = ImageDraw.Draw(c)
    tabs(d, a, 2)
    x0, x1 = 60, W - 60
    y0 = 470
    card(c, (x0, y0, x1, y0 + 120), a)
    d = ImageDraw.Draw(c)
    d.text((x0 + 46, y0 + 60), "최근 6개월 넘게 기록 없음", font=font(MED, 40), fill=INK + (fa,), anchor="lm")
    d.text((x1 - 90, y0 + 60), "6명", font=font(MED, 40), fill=MUTED + (fa,), anchor="rm")
    chevron(d, x1 - 50, y0 + 60, MUTED + (fa,))
    b = ease((t - 0.8) / 0.35)
    fb = round(255 * b)
    d.text((x0 + 30, 720), "모임의 변화", font=font(MED, 40), fill=MUTED + (fb,), anchor="ls")
    # 최근 것이 위 (changes.reversed()) · 최근 기록 없음은 앞 시점 모임의 사람
    rows = [(GROUP + " — 최근 기록 없음", "2025년 · 5명"), (GROUP + " — 사람이 줄었습니다", "2024년 · 5명")]
    y1 = 750
    card(c, (x0, y1, x1, y1 + 2 * 150), b)
    d = ImageDraw.Draw(c)
    for k, (s_, sub) in enumerate(rows):
        y = y1 + 75 + k * 150
        d.text((x0 + 46, y - 22), s_, font=font(MED, 40), fill=INK + (fb,), anchor="lm")
        d.text((x0 + 46, y + 30), sub, font=font(MED, 30), fill=MUTED + (fb,), anchor="lm")
        chevron(d, x1 - 50, y, MUTED + (fb,))
        if k < 1:
            d.line((x0 + 46, y + 75, x1, y + 75), fill=RULE + (fb,), width=2)
    if t > 1.8:
        r = ease((t - 1.8) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((x0 - 14, y1 - 10, x1 + 14, y1 + 150 + 4), radius=36,
                                                outline=ACCENT + (round(255 * r),), width=8)
        c.alpha_composite(layer)
    text(c, "8명 → 5명 → 2명\n언제부터 뜸해졌는지 보입니다", 1180, 50, ACCENT, t, 2.4, path=MED)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "멀어진 건 누구 탓도 아니에요", 600, 64, WHITE, t, 0.1)
    text(c, "다시 잇는 건\n연락 한 번", 730, 96, ACCENT_SOFT, t, 0.6)
    text(c, "올해 가기 전, 한 명에게 먼저", 1040, 52, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "그때의 우리를\n다시 그려 보세요", 280, 66, INK, t, 0.1)
    ms.icon_at(c, 220, 790, ease((t - 0.6) / 0.5), scale=0.9 + 0.1 * ease((t - 0.6) / 0.6))
    text(c, "느린 인연", 930, 100, INK, t, 0.8)
    a = ease((t - 1.3) / 0.45)
    if a > 0:
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        f = font(BOLD, 46)
        chips = ["무료", "회원가입 없음", "광고 없음"]
        widths = [d.textlength(s_, font=f) + 70 for s_ in chips]
        x = (W - (sum(widths) + 24 * (len(chips) - 1))) / 2
        y = 1090 + (1 - a) * 30
        for s_, w in zip(chips, widths):
            d.rounded_rectangle((x, y, x + w, y + 92), radius=46, fill=ACCENT + (round(255 * a),))
            d.text((x + w / 2, y + 46), s_, font=f, fill=(255, 255, 255, round(255 * a)), anchor="mm")
            x += w + 24
        c.alpha_composite(layer)
    text(c, "App Store 에서\n느린 인연 검색", 1250, 72, ACCENT, t, 1.9)
    return c


def scenes():
    return [
        (3.6, s_hook),
        (3.2, s_why),
        (2.4, s_reveal),
        (4.2, s_then),
        (5.0, s_now),
        (5.2, s_changes),
        (3.4, s_msg),
        (5.0, s_end),
    ]


def main():
    sc = scenes()
    total = sum(d for d, _ in sc) - XF * (len(sc) - 1)
    n = round(total * FPS)
    starts, acc = [], 0.0
    for d, _ in sc:
        starts.append(acc)
        acc += d - XF
    if len(sys.argv) > 3:
        t = float(sys.argv[3])
        live = [(i, t - s) for i, s in enumerate(starts) if 0 <= t - s < sc[i][0]]
        i, lt = live[-1]
        sc[i][1](lt).convert("RGB").save(OUT)
        return
    enc = subprocess.Popen([
        "ffmpeg", "-v", "error", "-y",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
        "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
        "-map", "0:v", "-map", "1:a", "-shortest",
        "-c:v", "libx264", "-profile:v", "high", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", str(OUT)], stdin=subprocess.PIPE)
    for k in range(n):
        t = k / FPS
        live = [(i, t - s) for i, s in enumerate(starts) if 0 <= t - s < sc[i][0]]
        i, lt = live[-1]
        img = sc[i][1](lt).convert("RGB")
        if len(live) > 1:
            j, jt = live[-2]
            img = Image.blend(sc[j][1](jt).convert("RGB"), img, ease(lt / XF))
        enc.stdin.write(img.tobytes())
    enc.stdin.close()
    enc.wait()
    print(f"{OUT} — {total:.1f}초 · {n}장")


if __name__ == "__main__":
    main()
