#!/usr/bin/env python3
"""학사 길잡이 자료 만들기(assets/academic/).

    python -I tool/build_academic.py <원문 PDF 폴더> --part regulations
    python -I tool/build_academic.py <원문 PDF 폴더> --part requirements

원문 PDF는 저장소에 넣지 않는다(학교 문서). PyMuPDF(pymupdf)가 필요하다 —
도구 전용이고 앱 의존성이 아니다. 사람이 고친 값은 tool/academic_src/fixes.json.
결정적이다: 같은 입력이면 같은 파일이 나온다.
"""
import argparse
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIXES = os.path.join(ROOT, 'tool', 'academic_src', 'fixes.json')
OUT = os.path.join(ROOT, 'assets', 'academic')
SCHEMA = 1

# 2026학년도 참고자료(규정 및 지침)에서 쓰는 문서. 제목 줄 → id.
REG_DOCS = [
    ('한국교원대학교 학칙', 'charter', '학칙'),
    ('한국교원대학교 학사관리 규정', 'academic', '학사관리 규정'),
    ('한국교원대학교 타대학과의 학점인정에 관한 규정', 'transfer_credit', '타대학과의 학점인정에 관한 규정'),
    ('한국교원대학교 복수전공 이수자 선발 및 이수에 관한 지침', 'double_major', '복수전공 이수자 선발 및 이수에 관한 지침'),
    ('한국교원대학교 편입학자 학점인정 등에 관한 지침', 'transfer_student', '편입학자 학점인정 등에 관한 지침'),
    ('한국교원대학교 교육실습 운영 지침', 'practicum', '교육실습 운영 지침'),
    ('한국교원대학교 계절수업 운영 지침', 'seasonal', '계절수업 운영 지침'),
    ('한국교원대학교 학사학위취득 및 수료의 유예 제도 운영 지침', 'deferral', '학사학위취득 및 수료의 유예 제도 운영 지침'),
    ('한국교원대학교 소단위 전공과정 이수 및 운영 지침', 'micro_major', '소단위 전공과정 이수 및 운영 지침'),
]
# 문서 사이에 끼어 있지만 넣지 않는 것(구간 끝을 정하는 데만 쓴다).
REG_STOPS = ['대학 강좌 개설 세부 기준']

ARTICLE = re.compile(r'^제\s?(\d+)\s?조(?:의\s?(\d+))?\s*(?:\((.*?)\))?\s*(.*)$')
PARA_START = re.compile(r'^(?:[①-⑳]|\d{1,2}\.(?:\s|(?=[“"‘가-힣]))|[가-하]\.\s|\d{1,2}\)\s|[가-하]\)\s)')
NOTE = re.compile(r'[<〈\[](?:[^<>〈〉\[\]]*?)(?:개정|신설|삭제|본조신설|제목개정|전문개정)[^<>〈〉\[\]]*[>〉\]]'
                  r'|[<〈]\s*\d{4}\s*\.[^<>〈〉]*[>〉]')
HEADER_LINE = re.compile(r'^\s*(?:제정|개정|일부개정|전면개정|전부개정)\s')
CHAPTER = re.compile(r'^\s*제\s?\d+\s?(?:장|절)\s')
SUPPLEMENT = re.compile(r'^\s*부\s*칙')
PAGE = re.compile(r'^=== PAGE (\d+) ===$')
PAGE_NO = re.compile(r'^\s*-\s*\d+\s*-\s*$')


def pdf_text(folder, needle):
    import pymupdf  # 도구 전용
    hits = [p for p in glob.glob(os.path.join(folder, '*.pdf')) if needle in os.path.basename(p)]
    if len(hits) != 1:
        sys.exit(f'{needle}: PDF가 하나가 아님 {hits}')
    doc = pymupdf.open(hits[0])
    lines = []
    for i, page in enumerate(doc):
        lines.append(f'=== PAGE {i + 1} ===')
        lines.extend(page.get_text().split('\n'))
    return lines


def clean_lines(lines):
    """쪽 머리(옆 탭 한 글자 줄)·쪽 번호를 뺀다. 각 줄에 쪽 번호를 붙인다."""
    page = 0
    out = []
    for raw in lines:
        m = PAGE.match(raw)
        if m:
            page = int(m.group(1))
            continue
        s = raw.rstrip('\n')
        t = s.strip()
        if not t or len(t) == 1 or PAGE_NO.match(t):
            continue
        out.append((page, s))
    return out


def join_text(prev, line):
    # PyMuPDF는 줄 끝 공백을 남긴다: 공백이 있으면 낱말 경계, 없으면 낱말 중간에서 끊긴 줄.
    if not prev:
        return line.strip()
    if prev.endswith((' ', '\t')):
        return prev.rstrip() + ' ' + line.strip()
    return prev + line.strip()


def split_notes(text):
    notes = [n.strip() for n in NOTE.findall(text)]
    body = NOTE.sub('', text)
    body = re.sub(r'\s{2,}', ' ', body).strip()
    return body, notes


def parse_articles(seg):
    """seg: [(page, line)] — 부칙 전까지 조문으로 자른다."""
    arts = []
    cur = None
    last = (0, 0)
    started = False
    for page, line in seg:
        t = line.strip()
        # 복수전공 지침의 "제2조2(복수전공위원회)"는 제2조의2다.
        t = re.sub(r'^제(\d+)조(\d+)\(', r'제\1조의\2(', t)
        if SUPPLEMENT.match(t) and started:
            break
        if CHAPTER.match(t):
            continue
        m = ARTICLE.match(t)
        if m:
            num = (int(m.group(1)), int(m.group(2) or 0))
            title, rest = m.group(3), m.group(4)
            deleted = title is None and re.match(r'^[<〈]?삭제', rest) is not None
            # 제목 없는 조문(교육실습 지침 제19조)은 번호가 바로 다음일 때만 받는다 —
            # "제19조제3항에 따라"처럼 줄 첫머리에 온 인용을 조문으로 읽지 않게.
            untitled = (title is None and not deleted and rest
                        and num == (last[0] + 1, 0)
                        and not re.match(r'^(제|에|의|및|부터|까지|와|과|를|을|는|은|ㆍ|·|,|\)|각|단서|중|또는)', rest))
            if (title is not None or deleted or untitled) and num > last:
                cur = {
                    'id': f'{num[0]}' + (f'의{num[1]}' if num[1] else ''),
                    'no': f'제{num[0]}조' + (f'의{num[1]}' if num[1] else ''),
                    'title': title if title is not None else ('삭제' if deleted else ''),
                    'page': page,
                    'buf': [],
                }
                arts.append(cur)
                last = num
                started = True
                if rest:
                    cur['buf'].append(rest + (' ' if line.endswith(' ') else ''))
                continue
        if not started:
            continue
        # 개정 표기 "<개정 2008. 3. 1, 2009.\n3. 1.>"처럼 괄호가 안 닫힌 채 줄이 바뀌면 이어 붙인다.
        open_note = cur['buf'] and cur['buf'][-1].count('<') + cur['buf'][-1].count('〈') > \
            cur['buf'][-1].count('>') + cur['buf'][-1].count('〉')
        if (PARA_START.match(t) and not open_note) or not cur['buf']:
            cur['buf'].append(line.strip() + (' ' if line.endswith(' ') else ''))
        else:
            cur['buf'][-1] = join_text(cur['buf'][-1], line) + (' ' if line.endswith(' ') else '')
    out = []
    for a in arts:
        paras, notes = [], []
        for p in a['buf']:
            body, ns = split_notes(p)
            notes.extend(ns)
            # "② <삭제 2012. 5. 1.>"는 표기를 notes로 옮기면 번호만 남는다.
            if re.fullmatch(r'[①-⑳]|\d{1,2}\.', body) and any('삭제' in n for n in ns):
                body += ' 삭제'
            # "…요구한\n다. <개정…>"처럼 줄 끝에서 끊긴 "다."는 문단이 아니라 앞 문단의 끝이다.
            if re.fullmatch(r'[가-하]\.', body) and paras:
                paras[-1] += body
                continue
            if body:
                paras.append(body)
        title, tnotes = split_notes(a['title'])
        notes = tnotes + notes
        if not paras and (a['title'] == '삭제' or any('삭제' in n for n in notes)):
            paras = ['(삭제)']
        out.append({'id': a['id'], 'no': a['no'], 'title': title,
                    'page': a['page'], 'paras': paras, 'notes': notes})
    return out


def last_amended(seg):
    dates = []
    for _, line in seg[:120]:
        m = re.match(r'^\s*(?:제\s*\d+\s*차\s*)?(?:제\s*정|개정|일부개정|전면개정|전부개정)\s+(\d{4})\.\s*(\d)\s*(\d)?\.\s*(\d{1,2})', line)
        if m:
            month = int(m.group(2) + (m.group(3) or ''))
            dates.append(f'{m.group(1)}-{month:02d}-{int(m.group(4)):02d}')
    return max(dates) if dates else ''


def apply_text_fixes(doc, fixes):
    for f in fixes.get('text', {}).get(doc['id'], []):
        hit = False
        for a in doc['articles']:
            if f.get('article') and a['id'] != f['article']:
                continue
            for i, p in enumerate(a['paras']):
                if f['find'] in p:
                    # cut: 찾은 곳부터 문단 끝까지(표가 글자로 붙은 것)를 replace로 바꾼다.
                    if f.get('cut'):
                        a['paras'][i] = p[:p.index(f['find'])].rstrip() + f['replace']
                    else:
                        a['paras'][i] = p.replace(f['find'], f['replace'])
                    hit = True
        if not hit:
            sys.exit(f"고침을 못 붙임: {doc['id']} {f}")


def build_regulations(folder, fixes):
    lines = pdf_text(folder, '2026학년도 참고자료')
    cl = clean_lines(lines)
    titles = [t for t, _, _ in REG_DOCS] + REG_STOPS
    starts = {}
    for i, (_, s) in enumerate(cl):
        t = s.strip()
        if t in titles and t not in starts:
            starts[t] = i
    missing = [t for t in titles if t not in starts]
    if missing:
        sys.exit(f'문서 제목을 못 찾음: {missing}')
    order = sorted(starts.items(), key=lambda kv: kv[1])
    docs = []
    for title, did, short in REG_DOCS:
        i = starts[title]
        nxt = min([j for _, j in order if j > i] + [len(cl)])
        seg = cl[i + 1:nxt]
        arts = parse_articles(seg)
        pages = [p for p, _ in seg]
        doc = {
            'id': did,
            'title': short,
            'amended': last_amended(seg),
            'source': f'2026학년도 참고자료(규정 및 지침) {min(pages)}~{max(pages)}쪽',
            'articles': arts,
            'tables': fixes.get('tables', {}).get(did, []),
        }
        apply_text_fixes(doc, fixes)
        docs.append(doc)
    return {'schema': SCHEMA, 'asOf': fixes['asOf'], 'docs': docs}


# ---------------------------------------------------------------- 졸업요건

YEARS = {
    2022: 'cts555_2022',
    2023: 'cts555_2023',
    2024: 'cts555_2024',
    2025: '2025학년도_교육과정',
    2026: '2026학년도 교육과정',
}
TEMPLATE_TITLES = {
    'kindergarten': '유아교육과',
    'elementary': '초등교육과',
    'secondary': '중등학과',
    'education': '교육학과',
    'specialKinder': '특수교육과(유아특수)',
    'specialElem': '특수교육과(초등특수)',
    'specialSecondary': '특수교육과(중등특수)',
}
# (id, 목차 이름, 틀, 대학). 틀이 None이면 중등. 연계전공·공유대학은 주전공으로 고를 수 없다.
DEPTS = [
    ('edu', '교육학과', 'education', 1),
    ('early_childhood', '유아교육과', 'kindergarten', 1),
    ('elementary', '초등교육과', 'elementary', 1),
    ('special_kinder', '특수교육과', 'specialKinder', 1),
    ('special_elem', '특수교육과', 'specialElem', 1),
    ('special_secondary', '특수교육과', 'specialSecondary', 1),
    ('korean', '국어교육과', None, 2),
    ('english', '영어교육과', None, 2),
    ('german', '독어교육과', None, 2),
    ('french', '불어교육과', None, 2),
    ('chinese', '중국어교육과', None, 2),
    ('social_integrated', '통합사회교육전공', None, 2),
    ('ethics', '윤리교육과', None, 2),
    ('social_studies', '일반사회교육과', None, 2),
    ('geography', '지리교육과', None, 2),
    ('history', '역사교육과', None, 2),
    ('math', '수학교육과', None, 3),
    ('science_integrated', '통합과학교육전공', None, 3),
    ('physics', '물리교육과', None, 3),
    ('chemistry', '화학교육과', None, 3),
    ('biology', '생물교육과', None, 3),
    ('earth_science', '지구과학교육과', None, 3),
    ('home_economics', '가정교육과', None, 3),
    ('environment', '환경교육과', None, 3),
    ('technology', '기술교육과', None, 3),
    ('computer', '컴퓨터교육과', None, 3),
    ('music', '음악교육과', None, 4),
    ('art', '미술교육과', None, 4),
    ('physical_education', '체육교육과', None, 4),
    ('semiconductor', '반도체학과', None, None),
    ('bio_pharma', '바이오의약학과', None, None),
]
TRACK_NAMES = {'special_kinder': '특수교육과(유아특수)', 'special_elem': '특수교육과(초등특수)',
               'special_secondary': '특수교육과(중등특수)'}
NOT_MAIN = {'social_integrated': '연계전공은 입학 학과가 아니라 복수전공으로만 이수한다.',
            'science_integrated': '연계전공은 입학 학과가 아니라 복수전공으로만 이수한다.',
            'semiconductor': '공유대학 공동교육과정 — 선발된 학생만 부전공·복수전공으로 이수한다.',
            'bio_pharma': '공유대학 공동교육과정 — 선발된 학생만 부전공·복수전공으로 이수한다.'}

# 학과 과목표 아래 ※ 문장. 키(띄어쓰기 없앤 원문)가 그 학과 쪽에 있을 때만 붙인다.
STAR_KEY = '별표(★)가표시된'  # 과목표 속 ※ 문장은 표 칸에 걸려 잘려 나오는 일이 많아 머리만 본다.
STAR_RULE = '별표(★)가 표시된 교과목은 교과교육영역으로서 모두 이수하여야 함'
DEPT_NOTES = [
    ('포함하여8학점이상',
     '별표(★)가 표시된 교과목은 교과교육영역으로서, 주전공 이수자는 「초등교육론」·「아동발달의 교육적이해」·'
     '「초등교직및교과논술특강」을 포함하여 8학점 이상, 복수전공 이수자는 이 세 과목을 이수하여야 함', ['elementary']),
    ('교과교육및실기영역이수학점(37학점)에는음악·미술·체육실기심화교과목중1개교과목만인정됨',
     '교과교육 및 실기 영역 이수학점(37학점)에는 음악·미술·체육 실기심화 교과목 중 1개 교과목만 인정됨', None),
    ('초등특수교육이수자는초등교육과전공중기본영역(24학점),초등교직및교과논술특강(2학점),교과교육및실기영역(별표★가표시된교과목중12학점이상)을이수하여야함',
     '초등특수교육 이수자는 초등교육과 전공 중 기본 영역(24학점), 초등교직및교과논술특강(2학점), '
     '교과교육 및 실기 영역(별표★가 표시된 교과목 중 12학점 이상)을 이수하여야 함', ['elementary', 'special_elem']),
    ('별표(★)가표시된교과목은특수교육교원자격증취득을위해반드시이수하여야함',
     '별표(★)가 표시된 교과목은 특수교육 교원자격증 취득을 위해 반드시 이수하여야 함', None),
    ('연주I~VI(6개과목)은학점은없고P/F제로성적반영함',
     '연주 I~VI(6개 과목)은 학점은 없고 P/F제로 성적 반영함', None),
    ('교과내용영역의이론과실기를합하여30학점을이수하여야함',
     '교과내용 영역의 이론과 실기를 합하여 30학점을 이수하여야 함', None),
    ('공유대학공동교육과정부전공이수자는해당전공에서정한교과목18학점이상,복수전공이수자는36학점이상을이수하여야함',
     '공유대학 공동교육과정 부전공 이수자는 해당 전공에서 정한 교과목 18학점 이상, 복수전공 이수자는 36학점 이상을 이수하여야 함', None),
]
CONTENT_AREAS = re.compile(r'교과내용기본\(1\)~\((\d)\)분야중각분야에서1과목이상이수하여야함')

# 지침 문장: (규칙, 원문 키 후보들(띄어쓰기 없앰), 연도, 필수)
YEAR_RULES = [
    ('교양·교직·전공 기준학점을 넘긴 학점은 자유선택 학점으로 인정한다.',
     ['기준학점을초과한학점은자유선택학점으로인정한다'], None, True),
    ('전공 기본 영역 기준을 넘긴 학점은 선택 영역 학점으로 인정할 수 있다.',
     ['기본영역의기준학점을초과하여이수한학점은선택영역의학점으로인정할수있다'], None, True),
    ('초등교육과 학생이 유아·중등 학과를 복수전공하면 주전공 심화과정을 이수하지 않아도 된다.',
     ['초등교육과인학생이유아또는중등학과를복수전공할경우주전공의심화과정을이수하지않아도된다'], (2022, 2024), True),
    ('초등교육과 학생이 복수전공을 하면 주전공 심화과정을 이수하지 않아도 된다.',
     ['주전공이초등교육과인학생이복수전공이수시에는주전공의심화과정을이수하지않아도된다'], (2025, 2026), True),
    ('복수전공을 포기하면 이미 들은 복수전공 과목을 자유선택으로 인정받을 수 있다.',
     ['복수전공을포기할경우기이수한복수전공교과목은자유선택으로인정할수있으며'], None, True),
    ('교육학을 주전공·복수전공으로 하면 전공으로 들은 교직이론 과목을 6과목(12학점)까지 교직이론으로도 인정받을 수 있다.',
     ['전공과목으로이수한교직이론과목은6과목(12학점)범위내에서중복인정할수있다'], (2022, 2024), True),
    ('교육학을 주전공·복수전공으로 하면 전공으로 들은 교직이론 과목을 입학연도의 교직이론 이수학점까지 교직이론으로도 인정받을 수 있다.',
     ['전공과목으로이수한교직이론과목은입학연도에따른교직이론과목이수학점이내'], (2025, 2026), True),
    ('응급처치 및 심폐소생술 실습을 2회(4시간) 이상 이수한다(계절학기를 빼고 같은 학기에 두 번은 안 된다).',
     ['응급처치및심폐소생술실습:2회(4시간)이상이수'], None, False),
]
RULE_135 = ('2025. 2. 17. 개정 지침 부칙 ②는 2024학년도 이전 입학자에게 졸업학점(135학점)과 복수전공 이수 기준을 '
            '"적용할 수 있다"고만 한다. 140학점과 135학점 중 어느 쪽인지 학과 사무실·학사관리과에 확인하세요.',
            '2024학년도이전입학자는입학당시교양,교직(학교현장실습포함),전공교육과정을적용하되,제11조(졸업이수학점)및제15조(복수전공의이수)를적용할수있다')


def _ns(s):
    # 2022 안내서는 별표를 ⋆로 찍었다.
    return re.sub(r'[\s\x00-\x1f]+', '', s or '').replace('⋆', '★')


def _cell(s):
    return re.sub(r'\s+', ' ', (s or '').replace('\n', ' ')).strip()


def _label(s):
    s = re.sub(r'\*+', '', _cell(s)).strip()
    return {'중등표시 과목교육': '중등표시과목교육', '교양 소계': '교양 소계'}.get(s, s)


def _num(v):
    v = v.replace('*', '').strip()
    return int(v) if v.isdigit() else None


def _prefix(paths):
    out = []
    for parts in zip(*paths):
        if all(p == parts[0] for p in parts):
            out.append(parts[0])
        else:
            break
    return out


def _double_id(label):
    if '제외' in label or '상이' in label or label.count('·') >= 1:
        return 'general'
    kind = 'Kinder' if '유아' in label else 'Elem' if '초등' in label else 'Secondary'
    if '특수' in label:
        return 'special' + kind
    return {'Kinder': 'kindergarten', 'Elem': 'elementary', 'Secondary': 'secondary'}[kind]


def _double_label(label):
    m = re.match(r'^(.*?)\*\s*\*\s*(.*)$', label)
    return f'{m.group(1).strip()} ({m.group(2).strip()})' if m else label


def parse_req_table(raw):
    """[별표1] 표 하나 → 틀들. 숫자는 표에서만 오고, 소계·합계와 맞는지 확인한다."""
    rows = [[_cell(c) for c in r] for r in raw]
    h = next(i for i, r in enumerate(rows) if r[0].startswith('교양'))
    ncol = len(rows[0])
    p = next(c for c in range(ncol) if '이' in rows[0][c])
    q = next(c for c in range(p, ncol) if '복수전공' in rows[1][c])
    last = ncol - 1
    mains = list(range(p, q))
    main_labels = [rows[h - 1][c] for c in mains]
    groups = []
    for c in range(q, last):
        lab = rows[h - 1][c]
        if lab or not groups:
            groups.append({'label': _double_label(lab), 'cols': [c]})
        else:
            groups[-1]['cols'].append(c)

    data = []
    prev = [''] * p
    for r in rows[h:]:
        path_cells = r[:p]
        if path_cells[0]:
            prev = list(path_cells)
        else:
            filled = [prev[0]]
            for k in range(1, p):
                deeper = any(path_cells[k + 1:]) if k + 1 < p else False
                filled.append(path_cells[k] or (prev[k] if deeper or (k < p - 1 and path_cells[k + 1]) else ''))
            if not path_cells[1] and path_cells[2:] and any(path_cells[2:]):
                filled[1] = prev[1]
            prev = filled[:1] + [filled[k] or prev[k] for k in range(1, p)]
            path_cells = filled
        labels = [_label(x) for x in path_cells]
        kind = 'total' if _ns(labels[0]) == '합계' else 'sub' if '소계' in labels[1] else 'row'
        data.append({'path': [x for x in labels if x], 'kind': kind, 'cells': r, 'note': r[last]})

    def coverage(i, col, also=()):
        """i행 값이 덮는 행들(다음 값·소계·다른 영역까지, '융합' 행은 뺀다).
        also: 이 열들에 값이 있는 행에서도 멈춘다(특수교육 표의 두 칸짜리 주전공)."""
        cov = [data[i]]
        for k in range(i + 1, len(data)):
            d = data[k]
            if (d['kind'] != 'row' or d['path'][0] != data[i]['path'][0] or d['cells'][col]
                    or any(d['cells'][c] for c in also)):
                break
            if d['path'][-1] == '융합':
                continue
            cov.append(d)
        return cov

    def section(d):
        return d['path'][0]

    def emit_single(col, fallback=None):
        out = []
        for i, d in enumerate(data):
            if d['kind'] != 'row':
                continue
            v = d['cells'][col] or (d['cells'][fallback] if fallback is not None and section(d) != '전공' else '')
            if not v:
                continue
            if fallback is not None and section(d) != '전공':
                cov = [x for x in coverage_f(i, fallback)]
            else:
                cov = coverage(i, col)
            path = _prefix([x['path'] for x in cov])
            c = _num(v)
            out.append({'path': path, 'credits': c, 'printed': v, 'note': d['note'] or None, 'input': c is not None})
        return out

    coverage_f = coverage

    def emit_pair(c0, c1):
        out = []
        for i, d in enumerate(data):
            if d['kind'] != 'row':
                continue
            a, b = d['cells'][c0], d['cells'][c1]
            if not a:
                continue
            if b:
                cov = coverage(i, c1, also=(c0,))
                owners = {tuple(x['path'][:2]) for x in cov[1:]}
                if len(owners) == 1 and list(owners)[0] != tuple(d['path'][:2]):
                    group = list(list(owners)[0])
                    base = group + [d['path'][-1]]
                else:
                    group = _prefix([x['path'] for x in cov])
                    base = d['path']
                na, nb = _num(a), _num(b)
                out.append({'path': base, 'credits': na, 'printed': a,
                            'note': f'{group[-1]} {nb}학점 중 {d["path"][-1]} {na}학점 이상', 'input': True})
                out.append({'path': group + ['그 밖'], 'credits': nb - na, 'printed': f'{nb - na}',
                            'note': f'{group[-1]} {nb}학점에서 {d["path"][-1]} {na}학점을 뺀 나머지', 'input': True})
            else:
                cov = coverage(i, c0)
                c = _num(a)
                out.append({'path': _prefix([x['path'] for x in cov]), 'credits': c, 'printed': a,
                            'note': d['note'] or None, 'input': c is not None})
        return out

    def check(rows_out, col):
        for d in data:
            if d['kind'] == 'row':
                continue
            want = _num(d['cells'][col] or '')
            if want is None:
                continue
            sec = None if d['kind'] == 'total' else d['path'][0]
            got = sum(r['credits'] for r in rows_out
                      if r['input'] and r['credits'] is not None and (sec is None or r['path'][0] == sec))
            if got != want:
                sys.exit(f'요건표 합이 안 맞음: {d["path"]} 표 {want} / 행 합 {got}')

    def doubles():
        cols = []
        for g in groups:
            credits, printed, total, odd = {}, {}, None, False
            for d in data:
                vals = [d['cells'][c] for c in g['cols'] if d['cells'][c]]
                if not vals:
                    continue
                if any('(' in v or '*' in v for v in vals):
                    odd = True
                if d['kind'] == 'row':
                    printed['>'.join(d['path'])] = ' / '.join(vals)
                elif d['kind'] == 'sub':
                    n = _num(vals[0]) if '(' not in vals[0] else None
                    if n is not None:
                        credits[d['path'][0]] = n
                    printed[d['path'][0]] = vals[0]
                else:
                    total = _num(vals[0])
            # 소계가 없는 영역(교직 칸만 있는 경우)은 행 값으로
            for d in data:
                if d['kind'] != 'row' or d['path'][0] in credits:
                    continue
                vals = [d['cells'][c] for c in g['cols'] if d['cells'][c]]
                if vals and '(' not in vals[0] and _num(vals[0]) is not None and not any(
                        x['kind'] == 'sub' and x['path'][0] == d['path'][0] and any(x['cells'][c] for c in g['cols'])
                        for x in data):
                    credits[d['path'][0]] = credits.get(d['path'][0], 0) + _num(vals[0])
            if total is not None and sum(credits.values()) != total:
                odd = True
            cols.append({'id': _double_id(g['label']), 'label': g['label'], 'credits': credits,
                         'printed': printed, 'uncertain': odd})
        return cols

    sub_c1 = {d['path'][1] for d in data if len(d['path']) > 1}
    labels_all = ' '.join(g['label'] for g in groups)
    if len(mains) == 2 and not any(main_labels):
        tid = ('specialKinder' if '유아교육' in sub_c1 else 'specialElem' if '초등교육' in sub_c1
               else 'specialSecondary')
        rows_out = emit_pair(mains[0], mains[1])
        check(rows_out, mains[0])
        return {tid: (rows_out, doubles())}
    if '유아 특수' in labels_all or '유아특수' in labels_all:
        tid = 'kindergarten'
    elif '초등 특수' in labels_all or '초등특수' in labels_all:
        tid = 'elementary'
    else:
        tid = 'secondary'
    out = {}
    rows_out = emit_single(mains[0])
    check(rows_out, mains[0])
    out[tid] = (rows_out, doubles())
    if len(mains) == 2:
        if '교육' not in _ns(main_labels[1]):
            sys.exit(f'모르는 주전공 열: {main_labels}')
        edu = emit_single(mains[1], fallback=mains[0])
        total = next(_num(d['cells'][mains[0]]) for d in data if d['kind'] == 'total')
        got = sum(r['credits'] for r in edu if r['input'] and r['credits'] is not None)
        if got != total:
            sys.exit(f'교육학과 열 합이 안 맞음: {got} != {total}')
        out['education'] = (edu, out[tid][1])
    return out


def _page_footnotes(page, tables, spaced):
    """표 아래 각주(*, **, ※). PDF에 띄어쓰기가 없어서 fixes.json의 footnotes(띄어쓰기 없앤 원문 → 고친 글)로 바꾼다."""
    bottom = max(t.bbox[3] for t in tables)
    blocks = sorted((b for b in page.get_text('blocks') if b[1] >= bottom - 1), key=lambda b: (b[1], b[0]))
    text = ' '.join(_cell(b[4]) for b in blocks)
    parts = [x.strip() for x in re.split(r'(?=※)|(?<!\*)(?=\*{1,3}\s)', text) if x.strip()]
    out = []
    for x in parts:
        if not (x.startswith('*') or x.startswith('※')):
            continue
        key = re.sub(r'(?:\d+l\d{4}학년도교육과정안내|교육과정l\d+)$', '', _ns(x))  # 쪽 아래 머리글
        if key not in spaced:
            sys.exit(f'각주 띄어쓰기를 fixes.json footnotes에 넣어야 함: {key}')
        out.append(spaced[key])
    return out


def build_requirements(folder, fixes):
    import pymupdf  # 도구 전용
    years = {}
    for year, needle in YEARS.items():
        hits = [p for p in glob.glob(os.path.join(folder, '*.pdf')) if needle in os.path.basename(p)]
        if len(hits) != 1:
            sys.exit(f'{needle}: PDF가 하나가 아님 {hits}')
        doc = pymupdf.open(hits[0])
        pages_ns = [_ns(pg.get_text()) for pg in doc]
        full = ''.join(pages_ns)

        def find_page(key):
            for i, t in enumerate(pages_ns):
                if key in t:
                    return i + 1
            return None

        m = re.search(r'졸업에필요한이수학점은(\d+)학점이상', full)
        grad = int(m.group(1))
        templates = {}
        for pi in range(20, 50):
            page = doc[pi]
            tabs = page.find_tables().tables
            for t in tabs:
                raw = t.extract()
                if not raw or not _cell(raw[0][0]).startswith('영'):
                    continue
                if not any(_ns(r[0] or '') == '합계' for r in raw):
                    continue
                for tid, (rows_out, cols) in parse_req_table(raw).items():
                    if tid in templates:
                        sys.exit(f'{year} {tid} 틀이 두 번 나옴')
                    total = sum(r['credits'] for r in rows_out if r['input'] and r['credits'] is not None)
                    if total != grad:
                        sys.exit(f'{year} {tid}: 합계 {total} != 졸업학점 {grad}')
                    templates[tid] = {'title': TEMPLATE_TITLES[tid], 'page': pi + 1, 'rows': rows_out,
                                      'doubleColumns': cols, 'footnotes': _page_footnotes(page, tabs, fixes.get('footnotes', {}))}
        want = {'kindergarten', 'elementary', 'secondary', 'specialKinder', 'specialElem', 'specialSecondary'}
        if want - set(templates):
            sys.exit(f'{year}: 틀이 빠짐 {want - set(templates)}')

        # 학과 쪽 범위: "학과이름" 제목 다음에 소개("…은/는" 또는 "▣ 학과(전공) 소개")가 오는 쪽부터 다음 학과 앞까지.
        names = []
        for did, name, tpl, college in DEPTS:
            if name not in [n for n, _ in names]:
                pg = next((i + 1 for i, t in enumerate(pages_ns) if i > 40 and re.search(
                    re.escape(name) + r'(?:(?:본|한국교원대학교)?' + re.escape(name) + r'[은는]|' + re.escape(name[:-1]) + r'[은는]|▣학과)',
                    t)), None)
                names.append((name, pg))
        starts = sorted(pg for _, pg in names if pg)
        rng, span = {}, {}
        for name, pg in names:
            if pg:
                nxt = next((s for s in starts if s > pg), pg + 8)
                rng[name] = ''.join(pages_ns[pg - 1:nxt - 1])
                span[name] = (pg, nxt)

        def page_in(name, key):
            a, b = span[name]
            return next((i + 1 for i in range(a - 1, b - 1) if key in pages_ns[i]), None)
        depts = []
        for did, name, tpl, college in DEPTS:
            if name not in rng:
                continue
            tpl = tpl or 'secondary'
            if tpl == 'education' and 'education' not in templates:
                tpl = 'secondary'
            rules = []
            if not did.startswith('special') and did != 'elementary' and STAR_KEY in rng[name]:
                rules.append({'text': STAR_RULE, 'cite': {'doc': f'curriculum{year}', 'page': page_in(name, STAR_KEY),
                                                           'label': f'{year}학년도 교육과정 안내 {name} 과목표'}})
            for key, text, only in DEPT_NOTES:
                if only is not None and did not in only:
                    continue
                src = rng[name] if only is None else ''.join(rng.get(n, '') for n in ('초등교육과',))
                # 2022 안내서는 "…하여야한다."로 끝난다 — 끝말은 보지 않는다.
                if key.removesuffix('함') in src:
                    rules.append({'text': text, 'cite': {'doc': f'curriculum{year}', 'page': find_page(key),
                                                          'label': f'{year}학년도 교육과정 안내 {name} 과목표'}})
            m2 = CONTENT_AREAS.search(rng[name])
            if m2:
                rules.append({'text': f'교과내용 기본 (1)~({m2.group(1)}) 분야 중 각 분야에서 1과목 이상 이수하여야 함',
                              'cite': {'doc': f'curriculum{year}', 'page': find_page(m2.group(0)),
                                       'label': f'{year}학년도 교육과정 안내 {name} 과목표'}})
            for fx in fixes.get('deptRules', []):
                if did in fx['depts'] and year in fx['years']:
                    rules.append(fx['rule'])
            d = {'id': did, 'name': TRACK_NAMES.get(did, name), 'template': tpl, 'college': college, 'rules': rules}
            if did in NOT_MAIN:
                d['selectable'] = False
                d['rules'] = [{'text': NOT_MAIN[did], 'cite': {'doc': f'curriculum{year}',
                               'label': f'{year}학년도 교육과정 안내 목차 7. 전공과정'}}] + rules
            depts.append(d)

        rules = []
        for text, keys, span, required in YEAR_RULES:
            if span and not (span[0] <= year <= span[1]):
                continue
            key = next((k for k in keys if k in full), None)
            if key is None:
                if required:
                    sys.exit(f'{year}: 지침 문장을 못 찾음 {keys}')
                continue
            rules.append({'text': text, 'cite': {'doc': f'curriculum{year}', 'page': find_page(key),
                                                  'label': f'{year}학년도 교육과정 운영지침'}})
        rules.insert(0, {'text': f'졸업하려면 {grad}학점 이상을 이수한다.',
                         'cite': {'doc': f'curriculum{year}', 'page': find_page(f'졸업에필요한이수학점은{grad}학점이상'),
                                  'label': f'{year}학년도 교육과정 운영지침 제11조'}})
        years[year] = {'graduationCredits': grad, 'source': f'{year}학년도 교육과정 안내 [별표1]',
                       'rules': rules, 'templates': templates, 'departments': depts,
                       'checks': {'firstAid': 2, 'aptitude': 2, 'genderEquality': 4, 'serviceHours': 60,
                                  'gpaTotal': 2.1, 'gpaTeaching': 2.5, 'gpaMajor': 2.1,
                                  'majorScore': 75, 'teachingScore': 80}}
        years[year]['_full'] = full
    # 2024 이전 입학자의 135학점 경과조치(2025 지침 부칙 ②).
    src = years[2025]['_full']
    if RULE_135[1] not in src:
        sys.exit('2025 부칙 ② 문장을 못 찾음')
    for y in (2022, 2023, 2024):
        years[y]['rules'].insert(1, {'text': RULE_135[0], 'uncertain': True,
                                     'uncertainWhy': '"적용할 수 있다"가 학생이 고르는 것인지 학교가 정하는 것인지 문구로 알 수 없다.',
                                     'cite': {'doc': 'curriculum2025', 'label': '2025학년도 교육과정 운영지침 부칙(2025. 2. 17.) ②'}})
    for y in years.values():
        del y['_full']
    for y, extra in fixes.get('yearRules', {}).items():
        years[int(y)]['rules'].extend(extra)
    return {'schema': SCHEMA, 'asOf': fixes['asOf'], 'years': {str(k): v for k, v in years.items()}}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('pdf_dir')
    ap.add_argument('--part', choices=['regulations', 'requirements'], required=True)
    a = ap.parse_args()
    fixes = json.load(open(FIXES, encoding='utf-8'))
    if a.part == 'regulations':
        data = build_regulations(a.pdf_dir, fixes)
        name = 'regulations.json'
    else:
        data = build_requirements(a.pdf_dir, fixes)
        name = 'requirements.json'
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name), 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write('\n')
    if 'docs' in data:
        print(f'{name}: ' + ', '.join(f"{d['id']} {len(d['articles'])}조" for d in data['docs']))
    else:
        print(f'{name}: ' + ', '.join(f"{y} 틀 {len(v['templates'])}·학과 {len(v['departments'])}"
                                      for y, v in data['years'].items()))


if __name__ == '__main__':
    main()
