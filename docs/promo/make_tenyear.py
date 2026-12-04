#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 21 (1080 × 1920 · 30fps · 약 28초) — 컨셉: 그 친구 만난 지 딱 10년 되는 날, 알고 있었어요? (2026-12-04).

일정표 12-18(금) 06:30 칸 — 12-03 다시 고른 9칸의 첫 편(사용자 — 호기심을 자극하는 주제로).
앞 편과 겹치지 않게 **알게 된 지 n주년 알림** 을 처음 보인다(6편은 사람 수정의 기념일 · 생일).
**0초 장면에 질문 글이 이미 다 떠 있다** (`README.md` 문안 규칙).
앱 문구 그대로 다시 그렸다:
- 사람 수정(`PersonEditView`) `첫 인연` 구역 — `처음 만난 날짜` 스위치 · 정밀도 `날짜까지 · 월까지 · 연도만` · `날짜` · `어떤 계기로 알게 되었나요?`.
  n주년 알림은 **날짜까지** 적은 사람만(`Reminders.knowsFirstMetDay`).
- 설정(`SettingsView`) `알림` 구역 — `생일 당일` · `기념일 당일` · `알게 된 지 n주년` · `연락 주기 (고른 사람만)` · … · `알림 시각`(기본 오전 9시). 모두 기본은 꺼짐.
- 알림(`ReminderPlanner`) — 제목 `한지우 님과 알게 된 지 10년이 되었습니다` · 본문 `처음 만난 날 2016년 12월 18일`.
- 2016-12-18 → 2026-12-18 = 3,652일(파이썬). 2026-12-18 은 금요일 — 게시하는 날이 그 10년 되는 날이다.
사람은 지어낸 것이다 (CLAUDE.md §2).
  python3 make_tenyear.py <repo> <out.mp4>          영상
  python3 make_tenyear.py <repo> <out.png> <초>     그 초의 한 장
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




NAME = "한지우"


def toggle(d, x, y, on, a):
    fa = round(255 * a)
    d.rounded_rectangle((x - 46, y - 28, x + 46, y + 28), radius=28, fill=((52, 199, 120) if False else (ACCENT if on else (214, 220, 222))) + (fa,))
    cx = x + 18 if on else x - 18
    d.ellipse((cx - 24, y - 24, cx + 24, y + 24), fill=(255, 255, 255, fa))


def s_hook(t):
    c = DARK_BG.convert("RGBA")
    text(c, "처음 만난 날", 250, 54, GREY, t, SHOWN, path=MED)
    text(c, "그 친구 만난 지\n딱 10년 되는 날,\n알고 있었어요?", 350, 96, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # 달력 한 장 — 12월 18일
    x0, y0, x1, y1 = 300, 1080, 780, 1640
    d.rounded_rectangle((x0, y0, x1, y1), radius=40, fill=(38, 44, 52, 255))
    d.rounded_rectangle((x0, y0, x1, y0 + 130), radius=40, fill=(124, 196, 178, 255))
    d.rectangle((x0, y0 + 90, x1, y0 + 130), fill=(124, 196, 178, 255))
    d.text(((x0 + x1) / 2, y0 + 68), "2026년 12월", font=font(BOLD, 52), fill=(20, 24, 29, 255), anchor="mm")
    p = 0.5 + 0.5 * math.sin(t * 3.0)
    d.text(((x0 + x1) / 2, y0 + 300), "18", font=font(BOLD, 220), fill=WHITE + (255,), anchor="mm")
    d.text(((x0 + x1) / 2, y0 + 470), "10년 전 오늘", font=font(BOLD, 50), fill=ACCENT_SOFT + (round(255 * (0.6 + 0.4 * p)),), anchor="mm")
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "생일은 달력이 알려 주는데", 560, 76, WHITE, t, 0.1)
    text(c, "처음 만난 날은\n아무도 몰라요", 690, 92, ACCENT_SOFT, t, 0.55)
    text(c, "둘 다 모른 채 지나가는 날", 1000, 50, GREY, t, 1.3, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "처음 만난 날을 기억해 둡니다", 1040, 56, ACCENT, t, 0.8, path=MED)
    return c


def s_first(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "첫 인연에\n날짜 하나", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    d.text((W / 2, 400), "사람 수정", font=font(BOLD, 44), fill=INK + (fa,), anchor="mm")
    d.text((x0 + 30, 500), "첫 인연", font=font(MED, 40), fill=MUTED + (fa,), anchor="ls")
    y0 = 530
    card(c, (x0, y0, x1, y0 + 560), a)
    d = ImageDraw.Draw(c)
    on = t > 1.0
    d.text((x0 + 46, y0 + 70), "처음 만난 날짜", font=font(MED, 42), fill=INK + (fa,), anchor="lm")
    toggle(d, x1 - 90, y0 + 70, on, a)
    tap_ring(c, x1 - 90, y0 + 70, t, 0.75)
    d = ImageDraw.Draw(c)
    b = ease((t - 1.15) / 0.3) * a
    fb = round(255 * b)
    d.line((x0 + 46, y0 + 140, x1, y0 + 140), fill=RULE + (fa,), width=2)
    # 정밀도
    sx0, sx1, sy = x0 + 46, x1 - 46, y0 + 175
    d.rounded_rectangle((sx0, sy, sx1, sy + 70), radius=20, fill=(232, 236, 238, fb))
    w = (sx1 - sx0) / 3
    for k, s_ in enumerate(("날짜까지", "월까지", "연도만")):
        if k == 0:
            d.rounded_rectangle((sx0 + 5, sy + 5, sx0 + w - 5, sy + 65), radius=16, fill=(255, 255, 255, fb))
        d.text((sx0 + k * w + w / 2, sy + 35), s_, font=font(BOLD if k == 0 else MED, 32), fill=INK + (fb,), anchor="mm")
    d.line((x0 + 46, y0 + 280, x1, y0 + 280), fill=RULE + (fb,), width=2)
    d.text((x0 + 46, y0 + 345), "날짜", font=font(MED, 42), fill=INK + (fb,), anchor="lm")
    d.rounded_rectangle((x1 - 400, y0 + 312, x1 - 46, y0 + 378), radius=16, fill=(232, 236, 238, fb))
    d.text((x1 - 223, y0 + 345), "2016. 12. 18.", font=font(MED, 38), fill=INK + (fb,), anchor="mm")
    d.line((x0 + 46, y0 + 420, x1, y0 + 420), fill=RULE + (fb,), width=2)
    note = "신입 연수 때 같은 조, 밤새 발표 준비"
    n = int(max(0.0, min(1.0, (t - 1.8) / 1.6)) * len(note))
    shown = note[:n]
    d.text((x0 + 46, y0 + 490), shown if shown else "어떤 계기로 알게 되었나요?", font=font(MED, 38),
           fill=(INK if shown else MUTED) + (fb,), anchor="lm")
    if t > 3.6:
        r = ease((t - 3.6) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((sx0 - 16, sy - 14, sx1 + 16, y0 + 392), radius=30,
                                                outline=ACCENT + (round(255 * r),), width=7)
        c.alpha_composite(layer)
    text(c, "날짜까지 적어 두면", 1220, 50, ACCENT, t, 3.7, path=BOLD)
    return c


def s_settings(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "설정 → 알림에서\n하나만 켜면", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    d.text((x0 + 30, 470), "알림", font=font(MED, 40), fill=MUTED + (fa,), anchor="ls")
    rows = ["생일 당일", "기념일 당일", "알게 된 지 n주년", "연락 주기 (고른 사람만)", "약속 당일", "만난 뒤 결과 적기", "달마다 돌아보기"]
    y0, rh = 500, 112
    card(c, (x0, y0, x1, y0 + rh * len(rows) + rh), a)
    d = ImageDraw.Draw(c)
    on = t > 1.1
    for k, s_ in enumerate(rows):
        y = y0 + rh / 2 + k * rh
        d.text((x0 + 46, y), s_, font=font(BOLD if k == 2 and on else MED, 40), fill=INK + (fa,), anchor="lm")
        toggle(d, x1 - 90, y, k == 2 and on, a)
        d.line((x0 + 46, y + rh / 2, x1, y + rh / 2), fill=RULE + (fa,), width=2)
    y = y0 + rh / 2 + len(rows) * rh
    d.text((x0 + 46, y), "알림 시각", font=font(MED, 40), fill=INK + (fa,), anchor="lm")
    d.rounded_rectangle((x1 - 230, y - 32, x1 - 46, y + 32), radius=16, fill=(232, 236, 238, fa))
    d.text((x1 - 138, y), "오전 9:00", font=font(MED, 34), fill=INK + (fa,), anchor="mm")
    tap_ring(c, x1 - 90, y0 + rh / 2 + 2 * rh, t, 0.85)
    if t > 1.4:
        r = ease((t - 1.4) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((x0 - 14, y0 + 2 * rh - 6, x1 + 14, y0 + 3 * rh + 6), radius=34,
                                                outline=ACCENT + (round(255 * r),), width=8)
        c.alpha_composite(layer)
    text(c, "기본은 모두 꺼져 있어요", 1560, 46, MUTED, t, 1.8, path=MED)
    return c


def s_notice(t):
    c = DARK_BG.convert("RGBA")
    text(c, "10년 되는 날 아침", 160, 64, GREY, t, 0.05, path=MED)
    text(c, "9:00", 300, 220, WHITE, t, 0.1)
    text(c, "12월 18일 금요일", 560, 50, GREY, t, 0.2, path=MED)
    a = ease((t - 0.8) / 0.4)
    if a > 0:
        fa = round(255 * a)
        x0, x1, y0 = 60, W - 60, 760 + (1 - a) * 40
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        d.rounded_rectangle((x0, y0, x1, y0 + 250), radius=44, fill=(236, 240, 238, round(235 * a)))
        ic = ms.ICON.resize((76, 76))
        layer.alpha_composite(ic.point(lambda v: v) if False else ic, (x0 + 36, round(y0 + 36)))
        d.text((x0 + 132, y0 + 74), "느린 인연", font=font(MED, 34), fill=MUTED + (fa,), anchor="lm")
        d.text((x1 - 40, y0 + 74), "지금", font=font(MED, 32), fill=MUTED + (fa,), anchor="rm")
        d.text((x0 + 40, y0 + 150), NAME + " 님과 알게 된 지 10년이 되었습니다", font=font(BOLD, 40), fill=INK + (fa,), anchor="lm")
        d.text((x0 + 40, y0 + 205), "처음 만난 날 2016년 12월 18일", font=font(MED, 36), fill=BODY + (fa,), anchor="lm")
        c.alpha_composite(layer)
    text(c, "3,652일 만의 알림", 1200, 72, ACCENT_SOFT, t, 1.8)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "10년 전 오늘, 우리 처음 만났어", 600, 66, WHITE, t, 0.1)
    text(c, "이 한 줄을\n보내는 사람", 730, 100, ACCENT_SOFT, t, 0.6)
    text(c, "생일 축하보다 오래 남는 인사", 1060, 52, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "처음 만난 날,\n오늘 적어 두세요", 280, 66, INK, t, 0.1)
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
        (3.4, s_why),
        (2.4, s_reveal),
        (5.0, s_first),
        (3.8, s_settings),
        (4.0, s_notice),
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
