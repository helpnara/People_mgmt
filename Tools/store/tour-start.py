#!/usr/bin/env python3
"""앱 미리보기 원본에서 **둘러보기가 시작되는 때**(초)를 찍는다 — `ios.yml` 의 encode 가 그 앞을 자른다.

녹화를 먼저 붙이고 앱을 띄우므로 원본 앞에는 시뮬레이터 홈 화면 → 앱이 뜨는 빈 화면이 있다. 러너가 느린 날은 빈 화면이
십몇 초라(2026-12-28 · 아이폰 16초) 정한 초로 자르면 둘러보기가 뒤에서 잘린다. 빈 화면(밝기가 거의 고른 장면)의 마지막을 찾아
그 바로 뒤를 시작으로 삼는다. 빈 화면을 못 찾으면 2초.

    python3 Tools/store/tour-start.py build/preview/iphone.mov
"""
import subprocess
import sys

FPS = 4          # 초당 장면 수 — 0.25초 눈금이면 충분하다
W, H = 32, 64    # 작게 줄여 밝기만 본다 — 위 15%(상태 막대 · 카메라 섬)는 빈 화면에서도 검어 잘라 낸다
BLANK = 6.0      # 밝기 표준편차가 이보다 작으면 빈 화면 (빈 화면은 0~3)
WINDOW = 40      # 앞 40초 안에서만 찾는다


def deviations(path):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-t", str(WINDOW), "-i", path, "-vf", f"fps={FPS},crop=iw:ih*0.85:0:ih*0.15,scale={W}:{H},format=gray",
         "-f", "rawvideo", "-"], check=True, capture_output=True).stdout
    size = W * H
    result = []
    for start in range(0, len(raw) - size + 1, size):
        frame = raw[start:start + size]
        mean = sum(frame) / size
        result.append((sum((value - mean) ** 2 for value in frame) / size) ** 0.5)
    return result


def tour_start(values):
    """1초 넘게 이어진 첫 빈 화면이 끝난 바로 뒤. 화면을 넘기는 사이의 짧은 빈 장면은 세지 않는다."""
    run = 0
    for index, value in enumerate(values):
        if value < BLANK:
            run += 1
        else:
            if run >= FPS:
                return index / FPS + 0.25
            run = 0
    return 2.0


if __name__ == "__main__":
    values = deviations(sys.argv[1])
    if "--dump" in sys.argv:
        print(" ".join(f"{value:.0f}" for value in values), file=sys.stderr)
    print(f"{tour_start(values):.2f}")
