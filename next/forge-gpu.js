// 光影程式預先編譯。
// 引擎會一組一組編譯並等結果，獨立顯卡的電腦也要排隊一分鐘。這裡在下載遊戲時，就把清單裡的程式全部同時交給
// 顯示卡驅動編譯；引擎之後要用到一模一樣的程式時，直接換成已經編好的那一份。清單沒有的，照引擎原本的方式編譯。
window.ForgeGpu = (() => {
  const pool = new Map(), stat = {hit: 0, miss: 0, total: 0, done: 0, missed: []};
  let gl, ext, need = [];
  const KEY = (v, f, tf) => v.length + '|' + f.length + '|' + hash(v) + '|' + hash(f) + '|' + (tf || '');
  function hash(s) {      // 兩個 32 位元雜湊合用；長度也比對，不會認錯
    let a = 5381, b = 52711;
    for (let i = 0; i < s.length; i++) { const c = s.charCodeAt(i); a = Math.imul(a, 33) ^ c; b = Math.imul(b, 31) + c | 0; }
    return (a >>> 0).toString(36) + (b >>> 0).toString(36);
  }
  function guess() {      // 和 core/settings.gd 的判斷相同；猜錯只是少一點加速
    const q = new URLSearchParams(location.search).get('q');
    if (q) return q;
    try { const s = localStorage.getItem('forge_level'); if (s) return s; } catch (e) {}
    if (matchMedia('(hover: none) and (pointer: coarse)').matches) return 'low';
    const x = gl.getExtension('WEBGL_debug_renderer_info'), g = String(gl.getParameter(x ? x.UNMASKED_RENDERER_WEBGL : gl.RENDERER)).toLowerCase();
    if (/nvidia|geforce|arc\(tm\) a|radeon rx|radeon pro|apple/.test(g)) return 'high';
    return /intel|radeon\(tm\) graphics|vega|swiftshader|llvmpipe|basic render/.test(g) ? 'mid' : 'high';
  }
  function hook() {      // 只換掉這一個畫布的方法
    const P = WebGL2RenderingContext.prototype, src = new WeakMap(), kids = new WeakMap(), tfs = new WeakMap(), made = new WeakSet();
    const real = p => p && p._real || p;
    gl.shaderSource = (s, t) => { src.set(s, t); P.shaderSource.call(gl, s, t); };
    gl.compileShader = s => {};      // 等到要連結時才知道需不需要真的編譯
    const build = s => { if (!made.has(s)) { made.add(s); P.compileShader.call(gl, s); } };
    gl.getShaderParameter = (s, n) => {
      if (n === gl.COMPILE_STATUS && known.has(src.get(s))) return true;
      build(s); return P.getShaderParameter.call(gl, s, n);
    };
    gl.getShaderInfoLog = s => { if (known.has(src.get(s)) && !made.has(s)) return ''; build(s); return P.getShaderInfoLog.call(gl, s); };
    gl.attachShader = (p, s) => { (kids.get(p) || kids.set(p, []).get(p)).push(s); P.attachShader.call(gl, p, s); };
    gl.transformFeedbackVaryings = (p, v, m) => { tfs.set(p, v.join() + m); P.transformFeedbackVaryings.call(gl, p, v, m); };
    gl.linkProgram = p => {
      const k = kids.get(p) || [], tf = tfs.get(p) || '';
      let v, f;
      for (const s of k) P.getShaderParameter.call(gl, s, gl.SHADER_TYPE) === gl.VERTEX_SHADER ? v = s : f = s;
      const list = v && f && pool.get(KEY(src.get(v), src.get(f), tf));
      if (list && list.length) {
        const r = list.pop();
        if (P.getProgramParameter.call(gl, r, gl.LINK_STATUS)) { p._real = r; stat.hit++; return; }
      }
      stat.miss++; if (window.forgeRecord) stat.missed.push((src.get(f) || '').slice(0, 300));
      for (const s of k) build(s);
      P.linkProgram.call(gl, p);
    };
    for (const n of ['useProgram', 'getProgramParameter', 'getProgramInfoLog', 'getUniformLocation', 'getActiveUniform', 'getActiveAttrib', 'getAttribLocation',
      'getActiveUniforms', 'getUniformIndices', 'getUniformBlockIndex', 'uniformBlockBinding', 'getActiveUniformBlockParameter', 'getActiveUniformBlockName',
      'getTransformFeedbackVarying', 'getFragDataLocation', 'getUniform', 'validateProgram', 'getAttachedShaders', 'isProgram']) {
      const f = P[n];
      gl[n] = (p, a, b) => b !== undefined ? f.call(gl, real(p), a, b) : a !== undefined ? f.call(gl, real(p), a) : f.call(gl, real(p));
    }
    gl.deleteProgram = p => { if (p && p._real) P.deleteProgram.call(gl, p._real); P.deleteProgram.call(gl, p); };
  }
  const known = new Set();
  async function start(canvas) {
    gl = canvas.getContext('webgl2', {alpha: false, depth: true, stencil: false, antialias: false, premultipliedAlpha: true, preserveDrawingBuffer: true, powerPreference: 'high-performance'});
    if (!gl) return;
    ext = gl.getExtension('KHR_parallel_shader_compile');
    const stop = new AbortController(), t = setTimeout(() => stop.abort(), 8000);      // 網路太慢就不等了，照原本的方式開始
    const r = await fetch('shaders.bin', {signal: stop.signal});
    if (!r.ok) return;
    const d = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).json();
    clearTimeout(t);
    const lines = d.lines, text = d.shaders.map(run => { const o = []; for (let i = 0; i < run.length; i += 2) for (let j = 0; j < run[i + 1]; j++) o.push(lines[run[i] + j]); return o.join('\n'); });
    hook();
    const P = WebGL2RenderingContext.prototype, sh = new Map();
    const get = (i, type) => { let s = sh.get(i); if (!s) { s = P.createShader.call(gl, type); P.shaderSource.call(gl, s, text[i]); P.compileShader.call(gl, s); sh.set(i, s); known.add(text[i]); } return s; };
    const list = d.lists[guess()] || d.lists.high;
    stat.total = d.need[guess()] || list.length;      // 開場要用的排在前面；其餘在背景慢慢編
    let n = 0;
    for (const [v, f, tf] of list) {
      const p = P.createProgram.call(gl);
      P.attachShader.call(gl, p, get(v, gl.VERTEX_SHADER)); P.attachShader.call(gl, p, get(f, gl.FRAGMENT_SHADER));
      if (tf) P.transformFeedbackVaryings.call(gl, p, tf[0], tf[1]);
      P.linkProgram.call(gl, p);
      const k = KEY(text[v], text[f], tf ? tf[0].join() + tf[1] : '');
      (pool.get(k) || pool.set(k, []).get(k)).push(p); if (need.length < stat.total) need.push(p);
      if (++n % 24 === 0) await new Promise(r => setTimeout(r));
    }
    for (const s of sh.values()) P.deleteShader.call(gl, s);      // 連結完才會真的釋放
  }
  function poll() {      // 已經編好幾組（不會等待）
    if (ext) need = need.filter(p => gl.isContextLost() ? false : !WebGL2RenderingContext.prototype.getProgramParameter.call(gl, p, ext.COMPLETION_STATUS_KHR));
    else need = [];
    return stat.done = stat.total - need.length;
  }
  async function idle() { const t = performance.now(); while (poll() < stat.total && performance.now() - t < 60000) await new Promise(r => setTimeout(r, 100)); }
  return {start: c => start(c).catch(e => console.warn('預先編譯略過', e)), poll, stat, idle, left: () => { poll(); return need.length; }};
})();
