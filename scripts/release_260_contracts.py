"""Check the Android 2.6.0 inputs against captured responses or a running portal."""

import argparse
from html.parser import HTMLParser
import json
from pathlib import Path
import sys
from urllib.request import urlopen


FIXTURES = Path(__file__).resolve().parents[1] / 'test/fixtures/release_260'
REQUESTS = {
    'dec10': '/api/v2/calendar/2026-12-10',
    'dec11': '/api/v2/calendar/2026-12-11',
    'dec17': '/api/v2/calendar/2026-12-17',
    'friday': '/api/v2/calendar/2026-04-10',
    'pascha': '/api/v2/calendar/2026-04-12',
    'twelve-july': '/api/v2/calendar/2026-07-12',
    'compound': '/api/v2/calendar/2034-04-07',
    'tolkovyy-apostol': '/api/v2/calendar/2026-06-08',
    'day-expanded': '/api/v2/days/strastnaja-pt?expand=content',
    'antipascha': '/api/v2/days/antipascha?expand=content',
    'acts-continuation': '/api/v2/days/63d16fa3bec689206fc697d8',
    'engine-catalog': '/library/catalog.json',
    'georgian-meta': '/library/common-menaion-ka/reader-meta.json',
    'georgian-script-meta': '/library/common-menaion-ka/reader-meta.json?script=Geor',
    'horologion-meta': '/library/chasoslov-grc/reader-meta.json',
    'horologion': '/api/library/reader/chasoslov-grc',
    'horologion-section': '/api/library/reader/chasoslov-grc?section=s21',
    'horologion-record': '/api/library/reader/chasoslov-grc?view=records'
    '&key=occurrence%3Achasoslov-grc-venice-1845%3As21%3A1'
    '&version=e9ad83d3f31209378260e088490f8a8d7afab3af24a6ecd2f4fa5ebfcf5f9c5a',
    'service-day': '/api/ordo/web/day?date=2026-12-10',
    'service-standing': '/api/ordo/web/service?date=2026-12-10&service=vespers'
    '&part=2026-12-09%3Avecher&variant=znamenie-james',
}
BOOK_FAMILIES = {
    'chasoslov': 'chasoslov-grc',
    'octoechos': 'octoechos-ro',
    'menaion-01': 'menaion-01-cs',
    'common-menaion': 'common-menaion-ka',
    'festal-menaion': 'festal-menaion-cs-oldrite',
    'lenten-triodion': 'lenten-triodion-cs',
    'pentecostarion': 'pentecostarion-cs',
    'typikon': 'typikon-cs',
    'psalter': 'psalter-cs-oldrite',
    'sluzhebnik': 'sluzhebnik-en',
    'prayer-book': 'prayer-book-cv',
}


def read_replies(base_url, timeout):
    replies = {}
    for name, path in REQUESTS.items():
        try:
            if base_url:
                with urlopen(base_url.rstrip('/') + path, timeout=timeout) as response:
                    if response.headers.get_content_type() != 'application/json':
                        raise ValueError(f'expected JSON, got {response.headers.get_content_type()}')
                    replies[name] = json.load(response)
            else:
                replies[name] = json.loads((FIXTURES / f'{name}.json').read_bytes())
        except (OSError, ValueError) as error:
            print(f'FAIL {name} ({path}): {error}', file=sys.stderr)
    return replies


def calendar_slots(reply):
    assert reply['readingUstav'] == 'jerusalem/rus-synodal', reply['readingUstav']
    sections = reply['day']['readings']
    assert all(section['slot'] and section['title'] and section['items'] for section in sections)
    return {section['slot']: section['items'] for section in sections}


def december(replies):
    for name, expected in (
        ('dec10', ([320, 233], [54, 50])),
        ('dec11', ([291], [37])),
    ):
        slots = calendar_slots(replies[name])
        for slot, own_numbers in zip(('apostleLiturgy', 'gospelLiturgy'), expected):
            first, *own = slots[slot]
            assert first['readingAssignment']['kind'] == 'regular', (name, slot)
            assert [item['pericope']['number'] for item in own] == own_numbers, (name, slot)
            assert all(item['readingAssignment']['kind'] == 'saint' for item in own), (name, slot)
            assert all(item['readingAssignment']['memoryId'] for item in own), (name, slot)
            if name == 'dec10':
                assert own[0]['readingAssignment']['underSameReading'] is True, slot
    shifted = calendar_slots(replies['dec17'])
    for slot in ('apostleLiturgy', 'gospelLiturgy'):
        assignments = [item['readingAssignment'] for item in shifted[slot]]
        transferred = [item for item in assignments if item['kind'] == 'transferred']
        assert [item['date'] for item in transferred] == ['2026-12-18', '2026-12-19'], slot
        assert all(item['underSameReading'] for item in transferred), slot


def day_sections(replies):
    friday = calendar_slots(replies['friday'])
    slots = list(friday)
    assert slots.index('before50') < slots.index('song6') < slots.index('h1') < slots.index('h3')
    pascha = list(calendar_slots(replies['pascha']))
    assert pascha.index('apolutikaTroparia') < pascha.index('gospelLiturgy') < pascha.index('gospelVespers')
    july = list(calendar_slots(replies['twelve-july']))
    assert july.index('gospelMatins') < july.index('apostleLiturgy')
    matins = calendar_slots(replies['twelve-july'])['gospelMatins']
    assert matins[0]['readingAssignment']['sundayGospel'] == 6
    detail = replies['day-expanded']
    assert detail['alias'] == 'strastnaja-pt'
    assert any((item.get('text') or {}).get('content') for section in detail['readings'] for item in section['items'])
    compound = calendar_slots(replies['compound'])
    matins_numbers = [item['pericope']['number'] for item in compound['gospelMatins']]
    assert matins_numbers == [46, 58, 109, 59, 111, 67, 113, 4, 111, 61, 69, 62, 114]
    last_gospel = compound['gospelLiturgy'][-1]['pericope']
    assert last_gospel['number'] == 110
    assert [part['bookSlug'] for part in last_gospel['passages']] == [
        'matfeya', 'luki', 'matfeya', 'ioanna', 'matfeya',
    ]
    assert all(part['ranges'] for part in last_gospel['passages'])
    article = calendar_slots(replies['tolkovyy-apostol'])['song3']
    assert any((item.get('text') or {}).get('alias') == 'tolkovyy-apostol-sobornye-001' for item in article)
    for name in ('antipascha', 'acts-continuation'):
        vigil = next(section for section in replies[name]['readings'] if section['slot'] == 'vigil')
        reading = vigil['items'][0]['continuousReading']
        assert reading['bookSlug'] == 'deyaniya' and reading['sourceUrl']
        if name == 'antipascha':
            assert reading['fromChapter'] == 1 and reading['href'] == '/bible/deyaniya/1'
        else:
            assert 'fromChapter' not in reading and reading['href'] == '/bible#book-deyaniya'


class ImageSources(HTMLParser):
    def __init__(self):
        super().__init__()
        self.urls = []

    def handle_starttag(self, tag, attrs):
        if tag == 'img':
            self.urls.append(dict(attrs).get('src', ''))


def books(replies):
    catalog = replies['engine-catalog']
    assert catalog['schema_version'] == 1, catalog['schema_version']
    available = {book['alias']: book for book in catalog['books'] if book['available']}
    for family, alias in BOOK_FAMILIES.items():
        assert available[alias]['book'] == family, alias
        assert available[alias]['edition_id'], alias
    greek = replies['horologion-meta']
    section = replies['horologion-section']
    assert greek['alias'] == section['alias'] == 'chasoslov-grc'
    assert greek['version'] == section['version'] and section['version']
    assert 's21' in {entry['id'] for entry in greek['sections']}
    assert all(section[key].strip() for key in ('aside', 'main', 'css'))
    opening = replies['horologion']
    assert opening['alias'] == greek['alias'] and opening['version'] == greek['version']
    images = ImageSources()
    images.feed(opening['main'])
    assert any('asset=' in url for url in images.urls)
    record = replies['horologion-record']
    assert record['alias'] == greek['alias'] and record['version']
    assert record['html'].strip() and record['css'].strip()
    georgian = replies['georgian-meta']
    assert georgian['alias'] == 'common-menaion-ka'
    assert georgian['script'] == 'Geok'
    assert {script['id'] for script in georgian['scripts']} >= {'Geok', 'Geor'}
    alternate = replies['georgian-script-meta']
    assert alternate['alias'] == georgian['alias'] and alternate['version'] == georgian['version']
    assert alternate['script'] == 'Geor'
    assert alternate['sections'] == georgian['sections']


def service_day(replies):
    day = replies['service-day']['day']
    assert day['date'] == '2026-12-10'
    variant = next(item for item in day['variants'] if item['key'] == 'znamenie-james')
    evening = next(item for item in variant['stoyaniya'] if item['part'] == 'vecher')
    assert evening['civil'] == '2026-12-09'
    assert any(item['key'] == 'vespers' for item in evening['services'])
    response = replies['service-standing']
    assert response['ustav'] == 'jerusalem/rus-synodal'
    service = response['service']
    assert service['key'] == 'vespers' and service['stoyanie'] == evening['key']
    assert service['civil'] == evening['civil'] and service['steps'] and not service['error']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--base-url', help='Check a running portal instead of the committed captures')
    parser.add_argument('--timeout', type=float, default=20, help='HTTP timeout per request in seconds')
    args = parser.parse_args()
    replies = read_replies(args.base_url, args.timeout)
    failed = len(replies) != len(REQUESTS)
    for check in (december, day_sections, books, service_day):
        try:
            check(replies)
        except (AssertionError, KeyError, TypeError, IndexError, ValueError, StopIteration) as error:
            failed = True
            print(f'FAIL {check.__name__}: {error or "unexpected response"}', file=sys.stderr)
        else:
            print(f'OK {check.__name__}')
    return int(failed)


if __name__ == '__main__':
    sys.exit(main())
