#!/usr/bin/env python3
"""부록 「생활 낱말 그림 카드」 묶음 — assets/data/wordsets/picture_ru.json 을 만든다(2026-12-03, 베트남어앱 부록 구조).

  python3 tools/picture_words_ru.py [manifest.json]

· 낱말은 이 앱이 고른 생활 주제(사람·몸·집·음식·도시·자연·시간·일·동물)의 이름씨로, 절벽 L0~L2(1~1,195위)이고
  단어 그림(talkverse.uk 공용 그림 목록)이 있는 것만 넣는다. 시험 교재·외부 목록에서 가져온 것은 없다.
· 파일에는 낱말만 적는다 — 뜻·독음·강세는 앱이 절벽 낱말(cliff/words_ru.json)에서 붙인다(한 곳에서 고치게).
· 그림 목록을 못 받으면(인자 없음·네트워크 실패) 그림 확인 없이 절벽 범위만 본다.
"""
import json
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORDS = ROOT / 'assets/data/cliff/words_ru.json'
OUT = ROOT / 'assets/data/wordsets/picture_ru.json'
MANIFEST = 'https://auth.talkverse.uk/art/ru/manifest'
CAP = 1195  # L2 끝(levels_ru.json)

THEMES = [
    ('people', '👪', 'человек друг мама папа отец мать ребёнок жена муж сын дочь брат сестра женщина мужчина девушка парень '
                    'мальчик девочка бабушка дедушка дядя тётя семья гость сосед подруга родитель родственник старик'),
    ('body', '🖐️', 'рука голова глаз нога сердце лицо нос ухо зуб палец спина рот голос'),
    ('home', '🏠', 'дом квартира комната дверь окно стол стена ключ телефон часы книга письмо газета журнал бумага фотография '
                  'картина чемодан карман платье сапог подарок вещь двор сад ворота дача'),
    ('food', '🍞', 'вода чай кофе молоко хлеб рыба еда обед'),
    ('town', '🏙️', 'город улица дорога машина школа магазин ресторан больница театр кино станция поезд самолёт билет вагон '
                  'лодка корабль мост адрес выход деревня завод институт цирк страна карта'),
    ('nature', '🌳', 'земля море лес гора река небо солнце звезда ветер дождь снег огонь цветок дерево камень поле берег остров природа воздух'),
    ('time', '🕰️', 'год день время час минута ночь утро вечер неделя месяц весна лето праздник свадьба сутки'),
    ('work', '📚', 'работа врач доктор учитель урок класс вопрос ответ слово имя язык музыка песня игра танец сказка '
                  'искусство художник артист профессор инженер директор'),
    ('animals', '🐾', 'собака кот конь лошадь птица корова волк медведь зверь'),
]


def art_words():
    try:
        src = sys.argv[1] if len(sys.argv) > 1 else None
        raw = Path(src).read_text() if src else urllib.request.urlopen(MANIFEST, timeout=20).read().decode()
        return {i['word'] for i in json.loads(raw)['items']}
    except Exception as e:  # noqa: BLE001
        print('그림 목록 없음 — 그림 확인 생략:', e)
        return None


def main():
    cliff = {w['word']: w for w in json.loads(WORDS.read_text())['words']}
    art = art_words()
    units, seen, drop = [], set(), []
    for tid, emoji, words in THEMES:
        keep = []
        for w in words.split():
            c = cliff.get(w)
            ok = c and c['rank'] <= CAP and not c.get('x') and c.get('ko') and (art is None or w in art) and w not in seen
            (keep if ok else drop).append(w)
            seen.add(w)
        units.append({'id': tid, 'emoji': emoji, 'words': keep})
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({'units': units}, ensure_ascii=False, indent=1) + '\n')
    print(f'{sum(len(u["words"]) for u in units)}낱말 {len(units)}주제 → {OUT.relative_to(ROOT)}', '· 뺀 것:', drop or '없음')


if __name__ == '__main__':
    main()
