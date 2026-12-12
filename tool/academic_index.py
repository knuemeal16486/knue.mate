"""학사 덮어쓰기 폴더의 index.json을 파일 해시로 다시 쓴다(collect-notices 워크플로).

앱(lib/academic_store.dart)은 해시가 바뀐 파일만 받는다.
"""
import hashlib
import json
import os
import sys

folder = sys.argv[1]
files = {
    name: hashlib.sha256(open(os.path.join(folder, name), 'rb').read()).hexdigest()[:16]
    for name in ('requirements.json', 'topics.json', 'regulations.json', 'courses.json')
    if os.path.exists(os.path.join(folder, name))
}
with open(os.path.join(folder, 'index.json'), 'w') as f:
    json.dump({'schema': 1, 'files': files}, f)
print('academic', files)
