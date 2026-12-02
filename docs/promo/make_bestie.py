#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 20 (1080 × 1920 · 30fps · 약 30초) — 컨셉: '베프'라는 그 친구, 올해 몇 번 만났어요? (2026-12-03).

일정표 12-14(월) 06:30 칸. 원래 후보 *올해 도움 준 사람* 은 상호성(FR-046) 셈이 앱에 없어 바꿨다 — 12-02 브레인스토밍 B안.
앞 편과 겹치지 않게 **사람 화면의 인연 연표 · 관계 돌아보기** 를 처음 보인다(10편은 연락 주기 · 전체 돌아보기).
**0초 장면에 질문 글이 이미 다 떠 있다** (`README.md` 문안 규칙).
앱 문구 그대로 다시 그렸다:
- 인연 연표(`MilestoneSection`) — 한 줄 `2011년부터 · 인연 15년 9개월 · 기록 38건`(`RelationshipMilestones.summary`),
  표식 `처음 만남`(2011년 3월) · `첫 기록` · `10번째 기록` · `가장 많이 만난 해`(2019년 · 9건) · `마지막 기록`(7개월 전).
- 관계 돌아보기(`RelationshipReviewSection`) — `기록 38건 · 최근 12개월 2건` · `마지막 기록 7개월 전` ·
  `인연 기간 15년 2개월 · 처음 만난 날부터`(마지막 기록까지) · `만남 빈도 1년에 약 2번` · `흐름 줄었습니다 · 최근 6개월 0건 · 그 전 6개월 2건`.
  숫자는 오늘 2026-12-14 · 처음 만난 날 2011-03 · 첫 기록 2011-04-02 · 최근 기록 2026-02-21 · 2026-05-09 로 파이썬 대조(DyadMetrics 셈).
사람은 지어낸 것이다 (CLAUDE.md §2). 사람을 점수화하지 않는다 — 숫자는 내 기록이 센 사실뿐(ADR-0004).
  python3 make_bestie.py <repo> <out.mp4>          영상
  python3 make_bestie.py <repo> <out.png> <초>     그 초의 한 장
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



NAME = "서지안"
MILES = [("처음 만남", "2011년 3월", "star"), ("첫 기록", "2011. 4. 2.", "flag"), ("10번째 기록", "2014. 6. 7.", "rosette"),
         ("가장 많이 만난 해", "2019년 · 9건", "cal"), ("마지막 기록", "7개월 전", "clock")]


def s_hook(t):
    c = DARK_BG.convert("RGBA")
    text(c, "15년 된 '베프'", 250, 54, GREY, t, SHOWN, path=MED)
    text(c, "그 친구,\n올해 몇 번\n만났어요?", 350, 108, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # 열두 달 동그라미 — 2월 · 5월만 켜지고 나머지는 빈칸
    for k in range(12):
        col, row = k % 4, k // 4
        x, y = 240 + col * 200, 1180 + row * 200
        on = k in (1, 4)
        a = round(255 * (0.55 + 0.35 * (0.5 + 0.5 * math.sin(t * 3.0 + k * 0.5)))) if not on else 255
        d.ellipse((x - 62, y - 62, x + 62, y + 62), fill=((124, 196, 178) if on else (70, 80, 88)) + (a,))
        d.text((x, y), f"{k + 1}월", font=font(BOLD, 36), fill=((20, 24, 29) if on else (200, 206, 210)) + (a,), anchor="mm")
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "다음에 밥 한번 먹자", 560, 84, WHITE, t, 0.1)
    text(c, "그 다음이 7개월째", 690, 84, ACCENT_SOFT, t, 0.55)
    text(c, "베프라는 이름은 그대로인데", 900, 50, GREY, t, 1.2, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "한 사람과의 시간을 연표로", 1040, 56, ACCENT, t, 0.8, path=MED)
    return c


def mark(d, cx, cy, kind, col):
    if kind == "star":
        pts = []
        for k in range(10):
            r = 14 if k % 2 == 0 else 6
            ang = -math.pi / 2 + k * math.pi / 5
            pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
        d.polygon(pts, fill=col)
    elif kind == "flag":
        d.line((cx - 8, cy - 13, cx - 8, cy + 13), fill=col, width=4)
        d.polygon([(cx - 6, cy - 13), (cx + 12, cy - 7), (cx - 6, cy - 1)], fill=col)
    elif kind == "rosette":
        d.ellipse((cx - 10, cy - 13, cx + 10, cy + 7), outline=col, width=4)
        d.polygon([(cx - 8, cy + 4), (cx - 12, cy + 15), (cx - 2, cy + 9)], fill=col)
        d.polygon([(cx + 8, cy + 4), (cx + 12, cy + 15), (cx + 2, cy + 9)], fill=col)
    elif kind == "cal":
        d.rounded_rectangle((cx - 13, cy - 11, cx + 13, cy + 13), radius=3, outline=col, width=3)
        d.line((cx - 13, cy - 4, cx + 13, cy - 4), fill=col, width=3)
    else:
        d.arc((cx - 13, cy - 13, cx + 13, cy + 13), 40, 330, fill=col, width=4)
        d.line((cx, cy - 6, cx, cy + 1, cx + 6, cy + 5), fill=col, width=3)


def person_card(c, a, y0=440):
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    card(c, (x0, y0, x1, y0 + 200), a)
    d = ImageDraw.Draw(c)
    d.ellipse((x0 + 40, y0 + 40, x0 + 160, y0 + 160), fill=MINT + (fa,))
    d.ellipse((x0 + 78, y0 + 60, x0 + 122, y0 + 104), fill=ACCENT + (fa,))
    d.chord((x0 + 62, y0 + 108, x0 + 138, y0 + 180), 180, 360, fill=ACCENT + (fa,))
    d.text((x0 + 200, y0 + 80), NAME, font=font(BOLD, 60), fill=INK + (fa,), anchor="lm")
    for k, (s_, w) in enumerate((("친구", 110), ("#대학", 130))):
        cx0 = x0 + 200 + k * 140
        d.rounded_rectangle((cx0, y0 + 125, cx0 + w, y0 + 175), radius=25,
                            fill=(MINT if k == 0 else CHIP_BG) + (fa,), outline=(ACCENT + (fa,)) if k == 0 else None, width=2)
        d.text((cx0 + w / 2, y0 + 150), s_, font=font(MED, 30), fill=(ACCENT if k == 0 else BODY) + (fa,), anchor="mm")


def s_timeline(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "사람 화면 맨 위,\n인연 연표", 110, 76, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    person_card(c, a)
    b = ease((t - 0.7) / 0.35)
    fb = round(255 * b)
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    d.text((x0 + 30, 735), "인연 연표", font=font(MED, 40), fill=MUTED + (fb,), anchor="ls")
    y0 = 765
    card(c, (x0, y0, x1, y0 + 420), b)
    d = ImageDraw.Draw(c)
    d.text((x0 + 46, y0 + 70), "2011년부터 · 인연 15년 9개월 · 기록 38건", font=font(MED, 38), fill=BODY + (fb,), anchor="lm")
    n = len(MILES)
    gx = (x1 - x0 - 40) / n
    ly = y0 + 200
    for k, (title, sub, kind) in enumerate(MILES):
        cx = x0 + 20 + gx * k + gx / 2
        p = ease((t - 1.0 - k * 0.3) / 0.3) * b
        if p <= 0:
            continue
        fp = round(255 * p)
        if k > 0:
            d.line((cx - gx + 34, ly, cx - 34, ly), fill=(150, 190, 180, fp), width=4)
        d.ellipse((cx - 34, ly - 34, cx + 34, ly + 34), fill=ACCENT + (fp,))
        mark(d, cx, ly, kind, (247, 249, 248, fp))
        lines = title.split(" ") if len(title) > 6 else [title]
        if len(lines) > 2:
            lines = [" ".join(lines[:2]), " ".join(lines[2:])]
        for j, s_ in enumerate(lines):
            d.text((cx, ly + 70 + j * 40), s_, font=font(BOLD, 30), fill=INK + (fp,), anchor="mm")
        d.text((cx, ly + 70 + len(lines) * 40 + 4), sub, font=font(MED, 25), fill=MUTED + (fp,), anchor="mm")
    if t > 2.9:
        r = ease((t - 2.9) / 0.35)
        cx = x0 + 20 + gx * 4 + gx / 2
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((cx - gx / 2 - 6, ly - 54, cx + gx / 2 + 6, ly + 190), radius=30,
                                                outline=ACCENT + (round(255 * r),), width=7)
        c.alpha_composite(layer)
    text(c, "가장 많이 만난 해는 2019년, 9번\n마지막은 7개월 전", 1290, 48, ACCENT, t, 3.2, path=MED)
    return c


def s_review(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "관계 돌아보기는\n흐름까지", 110, 76, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    d.text((x0 + 30, 440), "관계 돌아보기", font=font(MED, 40), fill=MUTED + (fa,), anchor="ls")
    rows = [("기록", "38건 · 최근 12개월 2건"), ("마지막 기록", "7개월 전"), ("인연 기간", "15년 2개월 · 처음 만난 날부터"),
            ("만남 빈도", "1년에 약 2번"), ("흐름", "줄었습니다 · 최근 6개월 0건 · 그 전 6개월 2건")]
    y0, rh = 470, 150
    card(c, (x0, y0, x1, y0 + rh * len(rows)), a)
    d = ImageDraw.Draw(c)
    for k, (lab, val) in enumerate(rows):
        p = ease((t - 0.5 - k * 0.25) / 0.3) * a
        fp = round(255 * p)
        y = y0 + rh / 2 + k * rh
        d.text((x0 + 46, y - 28), lab, font=font(MED, 32), fill=MUTED + (fp,), anchor="lm")
        d.text((x0 + 46, y + 24), val, font=font(MED, 40), fill=INK + (fp,), anchor="lm")
        chevron(d, x1 - 50, y, MUTED + (fp,))
        if k < len(rows) - 1:
            d.line((x0 + 46, y + rh / 2, x1, y + rh / 2), fill=RULE + (fp,), width=2)
    if t > 2.2:
        r = ease((t - 2.2) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((x0 - 14, y0 + rh * 4 - 8, x1 + 14, y0 + rh * 5 + 8), radius=36,
                                                outline=ACCENT + (round(255 * r),), width=8)
        c.alpha_composite(layer)
    text(c, "15년에 38번 — 최근 6개월은 0번", 1340, 50, ACCENT, t, 2.6, path=BOLD)
    text(c, "점수가 아니라, 내가 적은 기록의 사실", 1440, 40, MUTED, t, 3.0, path=MED)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "베프는 그대로예요", 600, 70, WHITE, t, 0.1)
    text(c, "비어 있는 건\n다음 약속 날짜", 730, 96, ACCENT_SOFT, t, 0.6)
    text(c, "밥 한번 먹자 대신, 오늘 날짜를", 1040, 52, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "그 친구와의 15년,\n연표로 보세요", 280, 66, INK, t, 0.1)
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
        (5.0, s_timeline),
        (5.0, s_review),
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
