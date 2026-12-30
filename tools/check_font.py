"""檢查遊戲文字用到的字，字型檔裡是不是都有。網頁版沒有系統字型可以補，缺字會變方框。"""
import glob, re, sys
from fontTools.ttLib import TTFont
text = set()
for f in glob.glob('data/*.json') + [x for x in glob.glob('**/*.gd', recursive=True) if not x.startswith(('tests/', 'build/'))]:
    for line in open(f, encoding='utf8'):
        text |= set(line.split('#')[0] if f.endswith('.gd') and '"' not in line else line)
text = {c for c in text if ord(c) > 32}
bad = 0
for f in sorted(glob.glob('assets/fonts/*.otf')):
    miss = sorted(text - {chr(c) for c in TTFont(f).getBestCmap()})
    print(f, len(TTFont(f).getBestCmap()), '缺', ''.join(miss))
    bad += len(miss)
sys.exit(bad > 0)
