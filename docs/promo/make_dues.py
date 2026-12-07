#!/usr/bin/env python3
"""느린 인연 유튜브 쇼츠 23 (1080 × 1920 · 30fps · 약 28초) — 컨셉: 올해 동창 모임 6번, 회비 · 밥값 누구와 얼마 냈더라? (2026-12-07).

일정표 12-25(금) 06:30 칸 — 8회차 방향(인연은 축의금 틀 · 내가 한 일 + 금액). 15편(축의금 · `#경조사` 태그 찾기)과 겹치지 않게
**메모 낱말 찾기**(`회비`) → **사람 화면 타임라인 `친목` 거르기**(18편 꼴)로 잇는다.
**금액 칸은 없다** — 금액은 기록 메모에 적은 글이고, 앱이 더해 주지 않는다(영상 · 설명에 밝힌다 · CLAUDE.md §7).
앱 문구 그대로 다시 그렸다:
- 찾기 칸 안내 `이름 · 소속 · 메모 · 태그 · 초성`, 결과 근거 `기록 '동창 송년회' 메모 일치`(`Core.SearchMatcher` — 메모 일치).
- 사람 화면 타임라인 머리글 `타임라인 · 기록 6 / 11건` · 유형 칩 `전체 · 친목 · …`(유형이 둘 이상일 때만 · 친목은 Presets `social`).
- 타임라인 줄 — 유형 아이콘 · 날짜 · 제목 · 메모 첫 줄.
메모 금액 합 50,000 + 32,000 + 50,000 + 80,000 + 50,000 + 70,000 = 332,000(파이썬) — 앱이 아니라 사람이 더한 것으로 보인다.
사람 · 기록은 모두 지어낸 것이다 (CLAUDE.md §2). **0초 장면에 질문 글이 이미 다 떠 있다.**
  python3 make_dues.py <repo> <out.mp4>          영상
  python3 make_dues.py <repo> <out.png> <초>     그 초의 한 장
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
FRIEND = "김하늘"
MEETS = [("12월 5일", "동창 송년회", "회비 7만원"), ("10월 17일", "동창 모임", "회비 5만원"),
         ("8월 22일", "동창 모임", "2차는 내가 냄 8만원"), ("6월 20일", "동창 모임", "회비 5만원"),
         ("4월 18일", "동창 모임", "밥값 3만 2천원 · 하늘이 계산"), ("2월 14일", "동창 모임", "회비 5만원")]
HITS = [("김", "김하늘", "기록 '동창 송년회' 메모 일치"), ("박", "박서연", "기록 '동창 송년회' 메모 일치"),
        ("이", "이도윤", "기록 '동창 모임' 메모 일치")]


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
    text(c, "1년에 여섯 번 보는 얼굴들", 250, 54, GREY, t, SHOWN, path=MED)
    text(c, "올해 동창 모임 6번,\n회비 · 밥값\n누구와 얼마 냈더라?", 350, 92, WHITE, t, SHOWN)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for k, m in enumerate(["2월", "4월", "6월", "8월", "10월", "12월"]):
        col, row = k % 3, k // 3
        x, y = 260 + col * 280, 1180 + row * 260
        a = round(255 * (0.6 + 0.3 * (0.5 + 0.5 * math.sin(t * 3.0 + k * 0.6))))
        d.rounded_rectangle((x - 110, y - 90, x + 110, y + 90), radius=28, fill=(38, 44, 52, 255))
        d.text((x, y - 36), m, font=font(BOLD, 44), fill=(200, 206, 210, 255), anchor="mm")
        d.text((x, y + 34), "₩ ?", font=font(BOLD, 52), fill=(124, 196, 178, a), anchor="mm")
    c.alpha_composite(layer)
    return c


def s_why(t):
    c = DARK_BG.convert("RGBA")
    text(c, "총무 정리는 단톡방에", 560, 80, WHITE, t, 0.1)
    text(c, "내가 낸 건 나만 몰라요", 690, 84, ACCENT_SOFT, t, 0.55)
    text(c, "회비 · N빵 · 2차 · 선물 회비…", 900, 50, GREY, t, 1.2, path=MED)
    return c


def s_reveal(t):
    c = LIGHT_BG.convert("RGBA")
    ms.icon_at(c, 300, 620, ease(t / 0.5), scale=0.85 + 0.15 * ease(t / 0.6))
    text(c, "느린 인연", 840, 120, INK, t, 0.35)
    text(c, "그 자리에 메모 한 줄, 찾기로 모읍니다", 1040, 52, ACCENT, t, 0.8, path=MED)
    return c


def s_find(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "찾기 칸에\n회비", 150, 82, INK, t, 0.05)
    a = ease((t - 0.2) / 0.35)
    if a <= 0:
        return c
    q = "회비"[:max(0, min(2, round((t - 0.7) * 4)))]
    search_bar(c, t, q, a)
    b = ease((t - 1.4) / 0.35) * a
    if b > 0:
        fb = round(255 * b)
        x0, x1, y0 = 60, W - 60, 620
        d = ImageDraw.Draw(c)
        d.text((x0 + 36, y0 - 26), "5명", font=font(MED, 44), fill=MUTED + (fb,), anchor="ls")
        card(c, (x0, y0, x1, y0 + 3 * 210), b)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for k, (initial, name, ev) in enumerate(HITS):
            y = y0 + k * 210
            d.ellipse((x0 + 40, y + 55, x0 + 140, y + 155), fill=MINT + (fb,))
            d.text((x0 + 90, y + 105), initial, font=font(BOLD, 44), fill=ACCENT + (fb,), anchor="mm")
            d.text((x0 + 175, y + 70), name, font=font(BOLD, 50), fill=INK + (fb,), anchor="lm")
            d.text((x0 + 175, y + 140), ev, font=font(MED, 36), fill=ACCENT + (fb,), anchor="lm")
            chevron(d, x1 - 60, y + 105, MUTED + (fb,))
            if k < 2:
                d.line((x0 + 175, y + 209, x1, y + 209), fill=RULE + (fb,), width=2)
        c.alpha_composite(layer)
        d = ImageDraw.Draw(c)
        d.text((W / 2, y0 + 3 * 210 + 50), "… 2명 더", font=font(MED, 38), fill=MUTED + (fb,), anchor="mm")
        tap_ring(c, 400, y0 + 105, t, 3.0)
    text(c, "메모에 적은 낱말로도 찾습니다", 1420, 46, ACCENT, t, 2.2, path=MED)
    return c


def s_filter(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, FRIEND + " 화면에서\n친목만 거르면", 110, 80, INK, t, 0.05)
    a = ease((t - 0.25) / 0.35)
    if a <= 0:
        return c
    fa = round(255 * a)
    picked = t > 1.3
    x0, x1 = 60, W - 60
    d = ImageDraw.Draw(c)
    head = "타임라인 · 기록 6 / 11건" if picked else "타임라인 · 기록 11건"
    d.text((x0 + 30, 400), head, font=font(MED, 40), fill=MUTED + (fa,), anchor="ls")
    x = x0 + 30
    for k, lab in enumerate(["전체", "친목", "식사", "연락"]):
        sel = (k == 1) if picked else (k == 0)
        x += chip(c, x, 430, lab, sel, a) + 16
    tap_ring(c, x0 + 30 + 40 + 64 + 16 + 70, 468, t, 1.0)
    rows = MEETS if picked else [("12월 1일", "안부 전화", "다음 모임 장소 얘기")] + MEETS[:5]
    y0, rh = 540, 150
    card(c, (x0, y0, x1, y0 + 6 * rh + 10), a)
    d = ImageDraw.Draw(c)
    for k, (dt_, ti, me) in enumerate(rows):
        y = y0 + 14 + k * rh
        b = ease((t - 1.5 - k * 0.12) / 0.3) if picked else 1
        fb = round(255 * min(a, b))
        if ti == "안부 전화":
            d.rounded_rectangle((x0 + 44, y + 28, x0 + 80, y + 76), radius=8, outline=ACCENT + (fb,), width=4)
        else:
            people_icon(d, x0 + 62, y + 58, ACCENT + (fb,), 0.55)
        d.text((x0 + 120, y + 22), dt_, font=font(MED, 32), fill=MUTED + (fb,), anchor="lm")
        d.text((x0 + 120, y + 68), ti, font=font(BOLD, 42), fill=INK + (fb,), anchor="lm")
        d.text((x0 + 120, y + 114), me, font=font(MED, 34), fill=BODY + (fb,), anchor="lm")
        if k < 5:
            d.line((x0 + 46, y + rh - 4, x1, y + rh - 4), fill=RULE + (fb,), width=2)
    text(c, "올해 여섯 번, 낸 돈은 메모에 그대로", 1560, 46, ACCENT, t, 2.6, path=BOLD)
    text(c, "더해 보면 33만 2천원 — 앱이 더해 주지는 않아요", 1650, 38, MUTED, t, 3.1, path=MED)
    return c


def s_msg(t):
    c = DARK_BG.convert("RGBA")
    text(c, "모임은 즐겁게", 600, 76, WHITE, t, 0.1)
    text(c, "계산은\n메모 한 줄로", 730, 100, ACCENT_SOFT, t, 0.6)
    text(c, "누가 냈는지 아는 사람이, 다음 모임도 편합니다", 1060, 46, GREY, t, 1.3, path=MED)
    return c


def s_end(t):
    c = LIGHT_BG.convert("RGBA")
    text(c, "올해 마지막 모임도\n메모 한 줄", 280, 66, INK, t, 0.1)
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
        (4.6, s_find),
        (5.0, s_filter),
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
