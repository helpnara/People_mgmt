#!/usr/bin/env python3
"""앱 미리보기 원본에서 **둘러보기가 시작되는 때**(초)를 찍는다 — `ios.yml` 의 encode 가 그 앞을 자른다.

녹화를 먼저 붙이고 앱을 띄우므로 원본 앞에는 시뮬레이터 홈 화면 → 앱이 뜨는 빈 화면이 있다. 러너가 느린 날은 빈 화면이
십몇 초라(2026-12-28 · 아이폰 16초) 정한 초로 자르면 둘러보기가 뒤에서 잘린다. 빈 화면(밝기가 거의 고른 장면)의 마지막을 찾아
그 뒤를 시작으로 삼는다. 빈 화면을 못 찾으면 2초.

빈 화면 바로 뒤에서 자르면 홈이 자리를 잡는 것(`확인할 것` 칸이 뒤늦게 끼어들어 줄이 밀린다 · 0.3~0.5초)이 영상 첫머리에
찍혀 첫 장면이 곧바로 바뀌는 것처럼 보인다(2026-12-28 사용자). 그래서 빈 화면 뒤 **화면이 0.75초 동안 멈춘 첫 때**를 시작으로 삼는다.

    python3 Tools/store/tour-start.py build/preview/iphone.mov
"""
import subprocess
import sys

FPS = 4          # 초당 장면 수 — 0.25초 눈금이면 충분하다
W, H = 32, 64    # 작게 줄여 밝기만 본다 — 위 15%(상태 막대 · 카메라 섬)는 빈 화면에서도 검어 잘라 낸다
BLANK = 6.0      # 밝기 표준편차가 이보다 작으면 빈 화면 (빈 화면은 0~3)
WINDOW = 40      # 앞 40초 안에서만 찾는다
STILL = 1.5      # 이웃한 두 장면의 화소 차이 평균이 이보다 작으면 멈춘 화면
SETTLE = 3       # 멈춘 장면이 이만큼(0.75초) 이어져야 자리를 잡은 것
SEARCH = 12      # 빈 화면 뒤 3초 안에서만 기다린다 — 그 뒤는 둘러보기가 화면을 넘긴다


def frames(path):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-t", str(WINDOW), "-i", path, "-vf", f"fps={FPS},crop=iw:ih*0.85:0:ih*0.15,scale={W}:{H},format=gray",
         "-f", "rawvideo", "-"], check=True, capture_output=True).stdout
    size = W * H
    return [raw[start:start + size] for start in range(0, len(raw) - size + 1, size)]


def deviation(frame):
    mean = sum(frame) / len(frame)
    return (sum((value - mean) ** 2 for value in frame) / len(frame)) ** 0.5


def difference(one, other):
    return sum(abs(a - b) for a, b in zip(one, other)) / len(one)


def settled(shots, first):
    """`first` 뒤에서 화면이 0.75초 동안 멈춘 첫 장면. 못 찾으면 `first`."""
    for index in range(first, min(first + SEARCH, len(shots) - SETTLE)):
        if all(difference(shots[index + step], shots[index + step + 1]) < STILL for step in range(SETTLE)):
            return index
    return first


def tour_start(shots):
    """1초 넘게 이어진 첫 빈 화면이 끝나고 홈이 자리를 잡은 때. 화면을 넘기는 사이의 짧은 빈 장면은 세지 않는다."""
    run = 0
    for index, shot in enumerate(shots):
        if deviation(shot) < BLANK:
            run += 1
        else:
            if run >= FPS:
                return (settled(shots, index + 1) + 1) / FPS
            run = 0
    return 2.0


if __name__ == "__main__":
    shots = frames(sys.argv[1])
    if "--dump" in sys.argv:
        print(" ".join(f"{deviation(shot):.0f}" for shot in shots), file=sys.stderr)
        print(" ".join(f"{difference(a, b):.1f}" for a, b in zip(shots, shots[1:])), file=sys.stderr)
    print(f"{tour_start(shots):.2f}")
