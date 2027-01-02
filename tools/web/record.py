"""把匯出的網頁版實際跑一遍，記下引擎用到的所有光影程式，做成 shaders.bin 給 forge-gpu.js 預先編譯。
用法：python3 tools/web/record.py 網頁資料夾      匯出新版本後都要重跑一次（tools/web/build.sh 會自動做）"""
import asyncio, http.server, threading, functools, sys, json, gzip, os
from playwright.async_api import async_playwright
D = sys.argv[1]
class Q(http.server.SimpleHTTPRequestHandler):
  def log_message(self, *a): pass
  def do_GET(self):
    if 'shaders.bin' in self.path: return self.send_error(404)      # 錄製時不能用舊清單
    return super().do_GET()
HOOK = '''
window.PR=[];const P=WebGL2RenderingContext.prototype,src=new WeakMap(),pg=new WeakMap();
const on=(n,fn)=>{const f=P[n];P[n]=function(...a){fn.apply(this,a);return f.apply(this,a)}};
on('shaderSource',(s,t)=>src.set(s,t));
on('attachShader',function(p,s){const o=pg.get(p)||{s:[],tf:null};o.s[P.getShaderParameter.call(this,s,35663)===35633?0:1]=src.get(s);pg.set(p,o)});
on('transformFeedbackVaryings',(p,v,m)=>{pg.get(p).tf=[v,m]});
on('linkProgram',p=>{const o=pg.get(p);if(o)PR.push(o)});
const c=HTMLCanvasElement.prototype.getContext;HTMLCanvasElement.prototype.getContext=function(k,o){if(this.id==='canvas')window.ATTR=JSON.stringify(o);return c.call(this,k,o)};
'''
async def main():
  srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Q, directory=D)); threading.Thread(target=srv.serve_forever, daemon=True).start()
  async def one(b, arg, mobile=False):
    c = await b.new_context(viewport={'width': 320, 'height': 180}, has_touch=mobile, is_mobile=mobile)
    g = await c.new_page(); await g.add_init_script(HOOK)
    await g.goto('http://127.0.0.1:%d/index.html?%s' % (srv.server_port, arg))
    await g.wait_for_function('window.PR.length&&(!document.getElementById("load")||document.getElementById("go").style.display==="block")', timeout=240000)
    n = await g.evaluate('PR.length')
    if 'bench' in arg: await g.wait_for_function('window.forgeBench', timeout=1500000)
    r = await g.evaluate('PR'); print(arg, '載入用', n, '連同遊玩', len(r), await g.evaluate('window.ATTR'), flush=True)
    await c.close(); return r
  async with async_playwright() as p:
    b = await p.chromium.launch(args=['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
    Q3 = ['low', 'mid', 'high']; first, every = {}, {}
    for tail, arg in [('_s', '&shrink=1'), ('', '')]:      # 大視窗會把 3D 畫面縮小再放大，是另一批程式
      r = await asyncio.gather(*[one(b, 'q=' + q + arg, q == 'low') for q in Q3])      # 開場必須
      first.update({q + tail: x for q, x in zip(Q3, r)})
      r = await asyncio.gather(*[one(b, 'record=1&bench=1&q=' + q + arg, q == 'low') for q in Q3])      # 之後才會用到
      every.update({q + tail: x for q, x in zip(Q3, r)})
    await b.close()
  lines, where, shaders, ids, lists = [], {}, [], {}, {}
  def sid(s):      # 每段程式存成「共用行表」的區段，幾十 MB 的重複內容可以縮到幾百 KB
    if s in ids: return ids[s]
    t = s.split('\n'); i = 0; run = []
    while i < len(t):
      best = (0, 0)
      for w in where.get(t[i], [])[-40:]:
        k = 0
        while i + k < len(t) and w + k < len(lines) and lines[w + k] == t[i + k]: k += 1
        if k > best[1]: best = (w, k)
      if best[1] == 0:
        best = (len(lines), 1); where.setdefault(t[i], []).append(len(lines)); lines.append(t[i])
      if run and run[-2] + run[-1] == best[0]: run[-1] += best[1]
      else: run += list(best)
      i += best[1]
    ids[s] = len(shaders); shaders.append(run); return ids[s]
  need = {}
  for q in first:
    left = [json.dumps(x) for x in first[q]]; need[q] = len(left); pr = list(first[q])
    for x in every[q]:
      k = json.dumps(x)
      if k in left: left.remove(k)
      else: pr.append(x)
    # 功能全開的版本在 Direct3D 上最慢（一組要好幾秒），最先送出，才不會最後只等它們
    head = lambda x: x['s'][1].split('#define samplerExternalOES')[0]
    slow = lambda x: 0 if 'BASE_PASS' in head(x) and 'DISABLE_LIGHT' not in head(x) and 'MODE_UNSHADED' not in head(x) else 1
    pr = sorted(pr[:need[q]], key=lambda x: (slow(x), 'SPECULAR_SCHLICK_GGX' not in head(x))) + pr[need[q]:]
    lists[q] = []
    for x in pr:
      v, f = x['s']      # 頂點、像素
      lists[q].append([sid(v), sid(f)] + ([x['tf']] if x['tf'] else []))
  raw = json.dumps({'lines': lines, 'shaders': shaders, 'lists': lists, 'need': need}, separators=(',', ':'), ensure_ascii=False).encode()
  open(D + '/shaders.bin', 'wb').write(gzip.compress(raw, 9, mtime=0))
  print('開場', need, '程式片段', len(shaders), {q: len(l) for q, l in lists.items()}, 'shaders.bin', os.path.getsize(D + '/shaders.bin'))
asyncio.run(main())
