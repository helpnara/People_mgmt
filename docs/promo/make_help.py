#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 24 (1080 × 1920 · 30fps · 약 27초) — 컨셉: 올해 '좀 도와줘', 몇 번 주고받았어요? (2026-12-08).

일정표 12-28(월) 06:30 칸 — 12-05 8회차 방향(인연은 내가 한 일 + 횟수)으로 바꾼 칸(앞 주제 *아는 사이 후보* 는 추상적이라 바꿈).
앞 편과 겹치지 않게 **2026년 돌아보기의 `기록 유형`**(유형마다 그림 · 이름 · n건 · 막대, 많은 순)을 처음 보인다.
**준 것 · 받은 것을 앱이 갈라 세지 않는다** — 기록 유형은 `도움 주고받음` 하나다(설계서 상호성 FR-046 은 아직 없음). 누가 누구를 도왔는지는 메모에 적은 글이다.
앱 문구 그대로 다시 그렸다:
- `내 인맥 → 돌아보기 → 2026년 돌아보기`(`YearReviewView`) — 위 칸 `기록 · 함께한 사람 · 처음 만남`, `기록 유형` 구역(`TypeRow` — 그림 · 이름 · `n건` · 막대 · `YearInReview` 가 많은 순으로).
- 사람 화면 타임라인 머리글 `타임라인 · 기록 3 / 14건` · 유형 칩(`도움 주고받음` · Presets `help`).
견본: 기록 124건 = 식사 41 · 친목 28 · 대화 19 · 연락 15 · 도움 주고받음 12 · 회의 9(파이썬 합 124).
사람 · 기록은 모두 지어낸 것이다 (CLAUDE.md §2). **0초 장면에 질문 글이 이미 다 떠 있다.**
  python3 make_help.py <repo> <out.mp4>          영상
  python3 make_help.py <repo> <out.png> <초>     그 초의 한 장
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

search_bar = msr.search_bar

def people_icon(d, cx, cy, col, s=1.0):
    """함께한 사람 아이콘 (person.3 꼴) — 친목 유형."""
    for dx, r in ((-22, 11), (22, 11), (0, 13)):
        d.ellipse((cx + dx * s - r * s, cy - 18 * s - r * s, cx + dx * s + r * s, cy - 18 * s + r * s), outline=col, width=4)
    for dx, w in ((-22, 18), (22, 18), (0, 22)):
        d.arc((cx + dx * s - w * s, cy + 2 * s, cx + dx * s + w * s, cy + 40 * s), 180, 360, fill=col, width=4)


CHIP_ON = MINT
TYPES = [("식사", 41), ("친목", 28), ("대화", 19), ("연락", 15), ("도움 주고받음", 12), ("회의", 9)]
FRIEND = "이도윤"
HELPS = [("11월 8일", "이사 짐 나르기", "내가 도움 · 박스 서른 개"), ("8월 30일", "차 빌려줌", "도윤이 빌려줌 · 처가 가는 길"),
         ("3월 21일", "노트북 고쳐 줌", "도윤이 고쳐 줌 · 저녁은 내가")]


def hand(d, cx, cy, col, s=1.0, w=4):
    d.rounded_rectangle((cx - 12 * s, cy - 2 * s, cx + 12 * s, cy + 18 * s), radius=6 * s, outline=col, width=w)
    for k, dx in enumerate((-9, -3, 3, 9)):
        top = cy - (16 if k in (1, 2) else 12) * s
        d.line((cx + dx * s, cy, cx + dx * s, top), fill=col, width=w)


def chip(c, x, y, label, sel, a, w=None):
    d = ImageDraw.Draw(c)
    f = font(MED, 38)
    w = w or d.textlength(label, font=f) + 64
    fa = round(255 * a)
    d.rounded_rectangle((x, y, x + w, y + 76), radius=38, fill=(CHIP_ON if sel else CHIP_BG) + (fa,),
                        outline=(ACCENT + (fa,)) if sel else None, width=3)
    d.text((x + w / 2, y + 38), label, font=f, fill=(ACCENT if sel else BODY) + (fa,), anchor="mm")
    return w



def s_hook(t):
    c = DARK_BG.convert("RGBA")
    text(c, "이사 · 차 · 노트북 · 아이 픽업", 250, 50, GREY, t, SHOWN, path=MED)
    text(c, "올해 '좀 도와줘',\n몇 번\n주고받았어요?", 350, 100, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for k in range(12):
        col, row = k % 4, k // 4
        x, y = 230 + col * 207, 1160 + row * 190
        a = round(255 * (0.55 + 0.35 * (0.5 + 0.5 * math.sin(t * 3.0 + k * 0.5))))
        d.ellipse((x - 70, y - 70, x + 70, y + 70), fill=(38, 44, 52, 255))
        hand(d, x, y, (124, 196, 178, a), 2.0, 6)
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "받은 도움은 금방 잊고", 560, 80, WHITE, t, 0.1)
    text(c, "준 도움만 오래 기억나요", 690, 80, ACCENT_SOFT, t, 0.55)
    text(c, "연말에 고맙다고 할 사람, 몇 명인가요?", 900, 48, GREY, t, 1.2, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "도움도 한 줄 기록으로", 1040, 56, ACCENT, t, 0.8, path=MED)
    return c


def s_year(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "2026년 돌아보기 →\n기록 유형", 110, 76, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    y0 = 380
    card(c, (x0, y0, x1, y0 + 200), a)
    d = ImageDraw.Draw(c)
    for k, (v, lab) in enumerate(((124, "기록"), (38, "함께한 사람"), (7, "처음 만남"))):
        cx = x0 + (x1 - x0) * (k + 0.5) / 3
        d.text((cx, y0 + 80), str(v), font=font(BOLD, 64), fill=INK + (fa,), anchor="mm")
        d.text((cx, y0 + 150), lab, font=font(MED, 34), fill=MUTED + (fa,), anchor="mm")
    b = ease((t - 0.8) / 0.35)
    fb = round(255 * b)
    d.text((x0 + 30, 680), "기록 유형", font=font(MED, 40), fill=MUTED + (fb,), anchor="ls")
    y1, rh = 710, 128
    card(c, (x0, y1, x1, y1 + rh * len(TYPES) + 20), b)
    d = ImageDraw.Draw(c)
    top = TYPES[0][1]
    for k, (lab, n) in enumerate(TYPES):
        p = ease((t - 1.0 - k * 0.15) / 0.3) * b
        fp = round(255 * p)
        y = y1 + 30 + k * rh
        if lab == "도움 주고받음":
            hand(d, x0 + 70, y + 26, ACCENT + (fp,), 1.3)
        elif lab == "식사":
            d.line((x0 + 62, y + 8, x0 + 62, y + 44), fill=ACCENT + (fp,), width=4)
            d.line((x0 + 78, y + 8, x0 + 78, y + 44), fill=ACCENT + (fp,), width=4)
        else:
            people_icon(d, x0 + 70, y + 30, ACCENT + (fp,), 0.5)
        d.text((x0 + 120, y + 26), lab, font=font(BOLD if lab == "도움 주고받음" else MED, 42), fill=INK + (fp,), anchor="lm")
        d.text((x1 - 46, y + 26), f"{n}건", font=font(MED, 40), fill=MUTED + (fp,), anchor="rm")
        bx0, bx1 = x0 + 46, x1 - 46
        d.rounded_rectangle((bx0, y + 66, bx1, y + 78), radius=6, fill=(214, 232, 226, fp))
        d.rounded_rectangle((bx0, y + 66, bx0 + (bx1 - bx0) * n / top, y + 78), radius=6, fill=ACCENT + (fp,))
    if t > 2.6:
        r = ease((t - 2.6) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((x0 - 14, y1 + 16 + 4 * rh, x1 + 14, y1 + 30 + 5 * rh - 18), radius=30,
                                                outline=ACCENT + (round(255 * r),), width=8)
        c.alpha_composite(layer)
    text(c, "올해 도움 주고받음 12번", 1600, 52, ACCENT, t, 2.9, path=BOLD)
    return c


def s_person(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, FRIEND + " 화면에서\n도움만 거르면", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    picked = t > 1.2
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    head = "타임라인 · 기록 3 / 14건" if picked else "타임라인 · 기록 14건"
    d.text((x0 + 30, 400), head, font=font(MED, 40), fill=MUTED + (fa,), anchor="ls")
    x = x0 + 30
    for k, lab in enumerate(["전체", "도움 주고받음", "식사", "대화"]):
        sel = (k == 1) if picked else (k == 0)
        x += chip(c, x, 430, lab, sel, a) + 16
    tap_ring(c, x0 + 30 + 40 + 64 + 16 + 140, 468, t, 0.9)
    y0, rh = 560, 190
    card(c, (x0, y0, x1, y0 + 3 * rh + 10), a)
    for k, (dt_, ti, me) in enumerate(HELPS):
        b = ease((t - 1.4 - k * 0.15) / 0.3) if picked else 0
        if b <= 0:
            continue
        fb = round(255 * b * a)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        y = y0 + 20 + k * rh
        hand(d, x0 + 66, y + 50, ACCENT + (fb,), 1.3)
        d.text((x0 + 120, y + 30), dt_, font=font(MED, 34), fill=MUTED + (fb,), anchor="lm")
        d.text((x0 + 120, y + 88), ti, font=font(BOLD, 46), fill=INK + (fb,), anchor="lm")
        d.text((x0 + 120, y + 144), me, font=font(MED, 36), fill=BODY + (fb,), anchor="lm")
        if k < 2:
            d.line((x0 + 46, y + rh - 10, x1, y + rh - 10), fill=RULE + (fb,), width=2)
        c.alpha_composite(layer)
    text(c, "준 것 · 받은 것은 메모 한 줄에", 1240, 48, ACCENT, t, 2.4, path=BOLD)
    text(c, "앱은 둘을 갈라 세지 않아요 — 읽으면 보입니다", 1330, 38, MUTED, t, 2.8, path=MED)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "받은 도움을 기억하는 사람이", 600, 64, WHITE, t, 0.1)
    text(c, "먼저\n손을 내밀어요", 730, 100, ACCENT_SOFT, t, 0.6)
    text(c, "올해 받은 도움, 연말 인사 한 줄로", 1060, 50, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "고마운 사람에게\n올해 가기 전 한 줄", 280, 66, INK, t, 0.1)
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
        (4.8, s_year),
        (4.8, s_person),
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
