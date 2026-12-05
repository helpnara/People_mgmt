#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 22 (1080 × 1920 · 30fps · 약 29초) — 컨셉: '다음에 보자', 올해 몇 번 미뤘어요? (2026-12-05).

일정표 12-21(월) 06:30 칸 — 12-03 다시 고른 9칸 · 8회차 방향(내가 한 일 + 횟수).
앞 편과 겹치지 않게 **안 만난 약속 · 다른 날로 다시 잡기**(13판 · 이슈 117 · D-81)를 처음 보인다(5편은 약속 다음 결과 적기).
**0초 장면에 질문 글이 이미 다 떠 있다** (`README.md` 문안 규칙).
앱 문구 그대로 다시 그렸다:
- 기록 상세의 예정 띠(`RecordDetailView.awaitingBanner`) — `예정이던 만남입니다` · 안내 · `결과 적기` · `그대로 만났어요` · `안 만났어요`.
- `안 만났어요` → 확인 창 `안 만난 약속` — `안 만남으로 남기기` · `다른 날로 다시 잡기` · `기록 지우기` · `취소`,
  설명 `남겨 두면 타임라인에 흐리게 보이고, 만남을 세는 곳에서는 빠집니다.`
- `다른 날로 다시 잡기` 시트(`RescheduleSheet`) — `날짜` · `시각 넣기` · 안내 `지금 기록은 안 만난 약속으로 남고, 같은 사람 · 제목 · 장소로
  새 약속을 만듭니다. 사진은 옮기지 않습니다.` · `취소` · `다시 잡기`.
- 타임라인 줄(`TimelineRow`) — 안 만난 약속은 날짜 줄에 `안 만남` 이 붙고 줄 전체가 흐리게(0.5). 앞으로의 약속은 `예정 2주 후`.
- 올해 4번 잡고 3번 미룸은 견본 타임라인의 사실(앱이 미룬 횟수를 따로 세어 주지는 않는다 — 타임라인에 흐리게 남아 눈으로 센다).
사람은 지어낸 것이다 (CLAUDE.md §2).
  python3 make_later.py <repo> <out.mp4>          영상
  python3 make_later.py <repo> <out.png> <초>     그 초의 한 장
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





NAME = "윤서아"
ROWS = [("2027. 1. 9.", "예정 2주 후", "저녁 약속", "다시 잡은 약속", False),
        ("2026. 12. 5.", "안 만남", "저녁 약속", "", True),
        ("2026. 9. 20.", "안 만남", "점심 약속", "", True),
        ("2026. 6. 13.", "안 만남", "저녁 약속", "", True),
        ("2026. 3. 7.", "", "저녁 약속", "다음엔 일찍 보자", False)]


def toggle(d, x, y, on, a):
    fa = round(255 * a)
    d.rounded_rectangle((x - 46, y - 28, x + 46, y + 28), radius=28, fill=((52, 199, 120) if False else (ACCENT if on else (214, 220, 222))) + (fa,))
    cx = x + 18 if on else x - 18
    d.ellipse((cx - 24, y - 24, cx + 24, y + 24), fill=(255, 255, 255, fa))


def fork(d, cx, cy, col):
    d.line((cx - 7, cy - 14, cx - 7, cy + 14), fill=col, width=3)
    for dx in (-11, -7, -3):
        d.line((cx + dx, cy - 14, cx + dx, cy - 4), fill=col, width=2)
    d.line((cx + 8, cy - 14, cx + 8, cy + 14), fill=col, width=3)
    d.ellipse((cx + 4, cy - 15, cx + 12, cy - 2), fill=col)


def s_hook(t):
    c = DARK_BG.convert("RGBA")
    text(c, "올해 약속 4번 중", 250, 54, GREY, t, SHOWN, path=MED)
    text(c, "'다음에 보자',\n올해 몇 번\n미뤘어요?", 350, 104, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    labels = ["3월", "6월", "9월", "12월"]
    for k, lab in enumerate(labels):
        x, y = 210 + k * 220, 1300
        miss = k > 0
        d.ellipse((x - 80, y - 80, x + 80, y + 80), fill=((70, 80, 88) if miss else (124, 196, 178)) + (255,))
        d.text((x, y - 12), lab, font=font(BOLD, 44), fill=((200, 206, 210) if miss else (20, 24, 29)) + (255,), anchor="mm")
        d.text((x, y + 36), "미룸" if miss else "만남", font=font(MED, 30), fill=((200, 206, 210) if miss else (20, 24, 29)) + (255,), anchor="mm")
        if miss:
            p = 0.5 + 0.5 * math.sin(t * 3.0 + k)
            d.line((x - 70, y + 70, x + 70, y - 70), fill=(230, 120, 100, round(200 + 55 * p)), width=8)
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "미룬 약속은", 560, 84, WHITE, t, 0.1)
    text(c, "어디에도 안 남아요", 690, 84, ACCENT_SOFT, t, 0.55)
    text(c, "그래서 또 '다음에'", 900, 56, GREY, t, 1.2, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "미룬 약속도 남겨 둡니다", 1040, 56, ACCENT, t, 0.8, path=MED)
    return c


def s_noshow(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "약속 날이 지나면\n안 만났어요", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    y0 = 430
    card(c, (x0, y0, x1, y0 + 420), a)
    d = ImageDraw.Draw(c)
    d.text((x0 + 46, y0 + 70), "예정이던 만남입니다", font=font(BOLD, 44), fill=ACCENT + (fa,), anchor="lm")
    d.multiline_text((x0 + 46, y0 + 120), "만난 결과를 메모 · 함께한 사람 · 장소에 적어 두세요.\n고칠 것이 없으면 그대로 만났어요를 누르면 됩니다.",
                     font=font(MED, 32), fill=BODY + (fa,), spacing=10)
    d.rounded_rectangle((x0 + 46, y0 + 240, x0 + 280, y0 + 316), radius=20, fill=ACCENT + (fa,))
    d.text((x0 + 163, y0 + 278), "결과 적기", font=font(BOLD, 34), fill=(255, 255, 255, fa), anchor="mm")
    d.rounded_rectangle((x0 + 300, y0 + 240, x0 + 610, y0 + 316), radius=20, fill=MINT + (fa,))
    d.text((x0 + 455, y0 + 278), "그대로 만났어요", font=font(MED, 34), fill=ACCENT + (fa,), anchor="mm")
    d.text((x0 + 46, y0 + 370), "안 만났어요", font=font(MED, 32), fill=MUTED + (fa,), anchor="lm")
    tap_ring(c, x0 + 130, y0 + 370, t, 1.0)
    b = ease((t - 1.4) / 0.35)
    if b > 0:
        fb = round(255 * b)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        dd = ImageDraw.Draw(layer)
        dd.rectangle((0, 0, W, H), fill=(0, 0, 0, round(90 * b)))
        c.alpha_composite(layer)
        y1 = 940 + (1 - b) * 60
        card(c, (x0, y1, x1, y1 + 640), b)
        d = ImageDraw.Draw(c)
        d.text((W / 2, y1 + 60), "안 만난 약속", font=font(BOLD, 36), fill=MUTED + (fb,), anchor="mm")
        d.text((W / 2, y1 + 120), "남겨 두면 타임라인에 흐리게 보이고, 만남을 세는 곳에서는 빠집니다.", font=font(MED, 27), fill=MUTED + (fb,), anchor="mm")
        opts = [("안 만남으로 남기기", ACCENT), ("다른 날로 다시 잡기", ACCENT), ("기록 지우기", (200, 70, 60)), ("취소", ACCENT)]
        for k, (s_, col) in enumerate(opts):
            y = y1 + 200 + k * 110
            d.line((x0, y - 55, x1, y - 55), fill=RULE + (fb,), width=2)
            d.text((W / 2, y), s_, font=font(BOLD if k == 3 else MED, 42), fill=col + (fb,), anchor="mm")
        if t > 2.6:
            r = ease((t - 2.6) / 0.3)
            layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(layer).rounded_rectangle((x0 + 20, y1 + 255, x1 - 20, y1 + 365), radius=30,
                                                    outline=ACCENT + (round(255 * r),), width=7)
            c.alpha_composite(layer)
    return c


def s_resched(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "그 자리에서\n다른 날로 다시 잡기", 110, 76, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    d.text((x0 + 20, 420), "취소", font=font(MED, 38), fill=ACCENT + (fa,), anchor="lm")
    d.text((W / 2, 420), "다른 날로 다시 잡기", font=font(BOLD, 40), fill=INK + (fa,), anchor="mm")
    d.text((x1 - 20, 420), "다시 잡기", font=font(BOLD, 38), fill=ACCENT + (fa,), anchor="rm")
    y0 = 500
    card(c, (x0, y0, x1, y0 + 340), a)
    d = ImageDraw.Draw(c)
    picked = t > 1.3
    d.text((x0 + 46, y0 + 70), "날짜", font=font(MED, 42), fill=INK + (fa,), anchor="lm")
    d.rounded_rectangle((x1 - 360, y0 + 36, x1 - 46, y0 + 104), radius=16, fill=(232, 236, 238, fa))
    d.text((x1 - 203, y0 + 70), "2027. 1. 9." if picked else "2026. 12. 21.", font=font(MED, 38), fill=(ACCENT if picked else INK) + (fa,), anchor="mm")
    d.line((x0 + 46, y0 + 140, x1, y0 + 140), fill=RULE + (fa,), width=2)
    d.text((x0 + 46, y0 + 200), "시각 넣기", font=font(MED, 42), fill=INK + (fa,), anchor="lm")
    toggle(d, x1 - 90, y0 + 200, True, a)
    d.line((x0 + 46, y0 + 260, x1, y0 + 260), fill=RULE + (fa,), width=2)
    d.text((x0 + 46, y0 + 300), "시각", font=font(MED, 42), fill=INK + (fa,), anchor="lm")
    d.text((x1 - 46, y0 + 300), "오후 7:00", font=font(MED, 38), fill=INK + (fa,), anchor="rm")
    d.multiline_text((x0 + 30, y0 + 380), "지금 기록은 안 만난 약속으로 남고, 같은 사람 · 제목 · 장소로\n새 약속을 만듭니다. 사진은 옮기지 않습니다.",
                     font=font(MED, 30), fill=MUTED + (fa,), spacing=10)
    tap_ring(c, x1 - 203, y0 + 70, t, 0.9)
    tap_ring(c, x1 - 100, 420, t, 2.4)
    text(c, "미룬 날은 남고, 새 날짜가 잡힙니다", 1150, 50, ACCENT, t, 2.7, path=BOLD)
    return c


def s_timeline(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, NAME + " 타임라인", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    d.text((x0 + 30, 330), "타임라인", font=font(MED, 38), fill=MUTED + (round(255 * a),), anchor="ls")
    y0, rh = 360, 180
    card(c, (x0, y0, x1, y0 + rh * len(ROWS)), a)
    for k, (date, badge, title, memo, miss) in enumerate(ROWS):
        p = ease((t - 0.5 - k * 0.2) / 0.3) * a
        op = 0.5 if miss else 1.0
        fp = round(255 * p * op)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        y = y0 + 40 + k * rh
        fork(d, x0 + 60, y + 30, ACCENT + (fp,))
        head = date + ("  ·  " + badge if badge else "")
        d.text((x0 + 110, y + 10), head, font=font(MED, 32), fill=((ACCENT if badge.startswith("예정") else MUTED)) + (fp,), anchor="lm")
        d.text((x0 + 110, y + 62), title, font=font(BOLD, 42), fill=INK + (fp,), anchor="lm")
        if memo:
            d.text((x0 + 110, y + 112), memo, font=font(MED, 32), fill=BODY + (fp,), anchor="lm")
        if k < len(ROWS) - 1:
            d.line((x0 + 110, y0 + (k + 1) * rh, x1, y0 + (k + 1) * rh), fill=RULE + (round(255 * p),), width=2)
        c.alpha_composite(layer)
    if t > 1.9:
        r = ease((t - 1.9) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((x0 - 14, y0 + rh - 6, x1 + 14, y0 + rh * 4 + 6), radius=36,
                                                outline=(200, 90, 60, round(255 * r)), width=8)
        c.alpha_composite(layer)
    text(c, "흐린 줄 세 개 — 올해 미룬 약속 3번", 1330, 50, ACCENT, t, 2.3, path=BOLD)
    text(c, "만난 횟수에는 안 들어가고, 지워지지도 않습니다", 1420, 40, MUTED, t, 2.7, path=MED)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "'다음에'가 세 번이면", 600, 70, WHITE, t, 0.1)
    text(c, "이번엔\n날짜부터", 730, 104, ACCENT_SOFT, t, 0.6)
    text(c, "미룬 약속을 지우지 말고, 다시 잡으세요", 1070, 50, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "올해 가기 전,\n미룬 약속 하나", 280, 66, INK, t, 0.1)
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
        (4.0, s_noshow),
        (4.0, s_resched),
        (4.6, s_timeline),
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
