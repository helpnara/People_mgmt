#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 25 (1080 × 1920 · 30fps · 약 27초) — 컨셉: 올해 새로 만난 7명, 쉬어 간 12명 (2026-12-08).

일정표 12-31(목) 12:40 칸 — 12월 마지막 날 · 같은 날 부자 32편 06:30 과 6시간 넘게 띄움(8회차 — 18:00 새로 안 잡음).
앞 편과 겹치지 않게 **2026년 돌아보기의 `사람의 흐름`**(새로 · 다시 · 쉬어 간)과 **쉬어 간 사람 명단**을 처음 보인다(24편은 같은 화면의 기록 유형).
앱 문구 그대로 다시 그렸다:
- `내 인맥 → 돌아보기 → 2026년 돌아보기`(`YearReviewView`) — 위 칸 `기록 · 함께한 사람 · 처음 만남` · 아래 글 `올해는 오늘까지 센 수입니다. 2025년 118건보다 6건 많습니다.`(`comparisonText`),
  `사람의 흐름` — `새로 함께한 사람 7명` · `다시 함께한 사람 31명` · `쉬어 간 사람 12명`(`flowRow` · 누르면 명단).
- 명단 `2026년 쉬어 간 사람`(`YearReviewData.Lists.resting`) — 줄마다 `마지막 2025년 3월 14일`, 지난해 마지막으로 함께한 날이 오래된 사람부터, 아래 글 `2025년엔 함께했는데 이 해엔 기록이 없는 사람입니다. …`.
견본: 함께한 38 = 새로 7 + 다시 31 · 기록 124 = 118 + 6(파이썬).
사람은 모두 지어낸 것이다 (CLAUDE.md §2). **0초 장면에 질문 글이 이미 다 떠 있다.**
  python3 make_flow.py <repo> <out.mp4>          영상
  python3 make_flow.py <repo> <out.png> <초>     그 초의 한 장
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
REST = [("문", "문하준", "마지막 2025년 2월 8일"), ("오", "오세린", "마지막 2025년 4월 19일"),
        ("강", "강태오", "마지막 2025년 7월 5일"), ("정", "정유진", "마지막 2025년 9월 27일")]


def s_hook(t):
    c = DARK_BG.convert("RGBA")
    text(c, "2026년 마지막 날", 250, 54, GREY, t, SHOWN, path=MED)
    text(c, "올해 새로 만난 7명,\n쉬어 간 12명", 350, 96, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for k in range(7):
        x, y = 170 + k * 124, 900
        d.ellipse((x - 46, y - 46, x + 46, y + 46), fill=(124, 196, 178, 255))
    for k in range(12):
        col, row = k % 6, k // 6
        x, y = 230 + col * 124, 1180 + row * 140
        a = round(255 * (0.35 + 0.25 * (0.5 + 0.5 * math.sin(t * 2.4 + k * 0.5))))
        d.ellipse((x - 46, y - 46, x + 46, y + 46), outline=(150, 158, 165, a), width=5)
    d.text((W / 2, 990), "새로 함께한 사람", font=font(MED, 38), fill=(124, 196, 178, 255), anchor="mm")
    d.text((W / 2, 1420), "쉬어 간 사람", font=font(MED, 38), fill=(150, 158, 165, 255), anchor="mm")
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "새로 만난 사람은 기억나는데", 560, 72, WHITE, t, 0.1)
    text(c, "멀어진 사람은\n세어 본 적 없죠", 690, 84, ACCENT_SOFT, t, 0.55)
    text(c, "한 해의 끝, 사람의 흐름", 1000, 50, GREY, t, 1.3, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "한 해를 사람으로 돌아봅니다", 1040, 56, ACCENT, t, 0.8, path=MED)
    return c


def s_flow(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "2026년 돌아보기 →\n사람의 흐름", 110, 76, INK, t, 0.05)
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
    d.text((x0 + 30, y0 + 250), "올해는 오늘까지 센 수입니다. 2025년 118건보다 6건 많습니다.", font=font(MED, 30), fill=MUTED + (fa,), anchor="lm")
    b = ease((t - 0.8) / 0.35)
    fb = round(255 * b)
    d.text((x0 + 30, 720), "사람의 흐름", font=font(MED, 40), fill=MUTED + (fb,), anchor="ls")
    y1, rh = 750, 130
    card(c, (x0, y1, x1, y1 + rh * 3), b)
    d = ImageDraw.Draw(c)
    rows = [("새로 함께한 사람", 7, "spark"), ("다시 함께한 사람", 31, "loop"), ("쉬어 간 사람", 12, "moon")]
    for k, (lab, n, ic) in enumerate(rows):
        p = ease((t - 1.0 - k * 0.2) / 0.3) * b
        fp = round(255 * p)
        y = y1 + rh / 2 + k * rh
        cx = x0 + 70
        if ic == "spark":
            for ang in range(0, 360, 45):
                r = 22 if ang % 90 == 0 else 12
                d.line((cx, y, cx + r * math.cos(math.radians(ang)), y + r * math.sin(math.radians(ang))), fill=ACCENT + (fp,), width=4)
        elif ic == "loop":
            d.arc((cx - 20, y - 20, cx + 20, y + 20), 30, 330, fill=ACCENT + (fp,), width=5)
        else:
            d.ellipse((cx - 20, y - 20, cx + 20, y + 20), fill=ACCENT + (fp,))
            d.ellipse((cx - 8, y - 26, cx + 28, y + 10), fill=CARD + (fp,))
        d.text((x0 + 120, y), lab, font=font(MED, 42), fill=INK + (fp,), anchor="lm")
        d.text((x1 - 90, y), f"{n}명", font=font(MED, 42), fill=MUTED + (fp,), anchor="rm")
        chevron(d, x1 - 50, y, MUTED + (fp,))
        if k < 2:
            d.line((x0 + 120, y + rh / 2, x1, y + rh / 2), fill=RULE + (fp,), width=2)
    if t > 2.3:
        r = ease((t - 2.3) / 0.35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle((x0 - 14, y1 + 2 * rh - 8, x1 + 14, y1 + 3 * rh + 8), radius=34,
                                                outline=ACCENT + (round(255 * r),), width=8)
        c.alpha_composite(layer)
        tap_ring(c, 500, y1 + 2.5 * rh, t, 3.3)
    text(c, "작년엔 함께했는데, 올해는 한 번도", 1300, 48, ACCENT, t, 2.7, path=BOLD)
    return c


def s_list(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "2026년\n쉬어 간 사람", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    x0, x1, y0, rh = 60, W - 60, 420, 190
    card(c, (x0, y0, x1, y0 + rh * len(REST)), a)
    for k, (ini, name, note) in enumerate(REST):
        p = ease((t - 0.5 - k * 0.2) / 0.3) * a
        if p <= 0:
            continue
        fp = round(255 * p)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        y = y0 + k * rh
        d.ellipse((x0 + 40, y + 45, x0 + 140, y + 145), fill=MINT + (fp,))
        d.text((x0 + 90, y + 95), ini, font=font(BOLD, 44), fill=ACCENT + (fp,), anchor="mm")
        d.text((x0 + 175, y + 70), name, font=font(BOLD, 50), fill=INK + (fp,), anchor="lm")
        d.text((x0 + 175, y + 130), note, font=font(MED, 36), fill=MUTED + (fp,), anchor="lm")
        chevron(d, x1 - 60, y + 95, MUTED + (fp,))
        if k < len(REST) - 1:
            d.line((x0 + 175, y + rh - 1, x1, y + rh - 1), fill=RULE + (fp,), width=2)
        c.alpha_composite(layer)
    d = ImageDraw.Draw(c)
    fa = round(255 * a)
    d.multiline_text((x0 + 30, y0 + rh * len(REST) + 40), "2025년엔 함께했는데 이 해엔 기록이 없는 사람입니다.\n2025년에 마지막으로 함께한 날이 오래된 사람부터 놓습니다.",
                     font=font(MED, 30), fill=MUTED + (fa,), spacing=10)
    text(c, "… 8명 더", 1400, 40, MUTED, t, 1.5, path=MED)
    text(c, "누르면 그 사람 화면 — 마지막으로 함께한 날까지", 1520, 44, ACCENT, t, 2.2, path=MED)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "쉬어 간 열두 명에게", 600, 72, WHITE, t, 0.1)
    text(c, "새해 첫 인사를", 730, 104, ACCENT_SOFT, t, 0.6)
    text(c, "내년 이맘때는 다시 함께한 사람에", 900, 50, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "2026년,\n함께한 사람들에게", 280, 66, INK, t, 0.1)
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
        (5.0, s_flow),
        (4.6, s_list),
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
