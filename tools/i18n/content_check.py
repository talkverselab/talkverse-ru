"""뜻풀이 번역 한 줄 검사 — todo_content.py(합칠 때)와 pack_content.py(묶을 때)가 같이 쓴다."""
import re

HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]')  # 자모 낱자(ㅏ·ㅍ)도 한글로 본다
NAME = re.compile(r'\{name\}')
MARK = re.compile(r'\{[^{}|]+\|(\d+)\}')  # 언어감각 색칠 {낱말|번호}
CYR = re.compile(r'[А-Яа-яЁё́]+(?:-[А-Яа-яЁё́]+)*')
# 한국어 조사를 뜻으로 옮기지 않고 로마자로 적어 온 것(-eul·-reul·-eseo …)
ROMAN_PARTICLE = re.compile(r'(?<![A-Za-z])-(eul|reul|eseo|neun|eun|euro|ege|hante|kkaji|buteo|ida|yo)\b')


def problems(ko, tr):
    """번역 tr 의 문제 목록(빈 값은 문제 아님 — 한국어로 나온다)."""
    if not isinstance(tr, str):
        return ['값이 문자열이 아님']
    if not tr:
        return []
    out = []
    if HAN.search(tr):
        out.append('한글이 남음')
    if len(NAME.findall(ko)) != len(NAME.findall(tr)):
        out.append('{name} 수가 다름')
    if sorted(MARK.findall(ko)) != sorted(MARK.findall(tr)):
        out.append('{낱말|번호} 표시의 번호·개수가 다름')
    miss = [w for w in set(CYR.findall(ko)) if len(w.replace('́', '')) > 1 and w not in tr]
    if miss:
        out.append(f'러시아어가 빠짐(줄 밀림?) {miss[:3]}')
    if ROMAN_PARTICLE.search(tr):
        out.append('한국어 조사를 로마자로 적음')
    return out
