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
        sys.exit('requirements: Task 3')
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name), 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write('\n')
    print(f'{name}: ' + ', '.join(f"{d['id']} {len(d['articles'])}조" for d in data.get('docs', [])))


if __name__ == '__main__':
    main()
