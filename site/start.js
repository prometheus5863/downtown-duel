// Haldwani Crowd Planner, browser version: what happens before Godot starts, and between Godot and the graphics card.
//
// 1. Godot prepares four to six variants of every shader and draws with one or two of them. A browser needs up to four seconds for one variant, so the
//    ones that are never used (they are marked USE_RADIANCE_MAP: Godot's own light and sky) are only pretended to be there.
// 2. The variants that are used are known beforehand (shaders.json, written by tools/plan/web_shaders.py). They are prepared all at once while the
//    files are still coming. When Godot asks for one of them it gets the finished one. Whatever isn't known is prepared as usual.
// 3. The large files come packed and are unpacked here, so that the page can say how far it is.
// 4. The town around the event is built meanwhile, on other threads (town.js); Godot finds it finished (scripts/twin/builder.gd).
// 5. While it runs, only what changes something reaches the graphics card. Two of three calls of Godot set what is set already, and one question per
//    picture makes the browser wait until the whole picture is drawn; the answer is known here.
"use strict";
window.planner = (() => {
  const P = WebGL2RenderingContext.prototype, own = {}, pool = new Map(), used = [], q = new URLSearchParams(location.search);
  const keep = q.has("record"), log = q.has("times") ? (...a) => console.log((performance.now() / 1000).toFixed(2) + " s ", ...a) : () => {};
  for (const k of Object.getOwnPropertyNames(P)) { try { if (typeof P[k] === "function") own[k] = P[k]; } catch (e) { /* a value, not a function */ } }
  const real = p => p && p._to ? p._to : p, stats = { skipped: 0, found: 0, made: 0, ms: 0 };
  let ctx = null, attributes = null;

  P.shaderSource = function (s, text) { s._text = text; s._made = false; };
  P.compileShader = function (s) { s._wish = true; };
  P.getShaderParameter = function (s, k) { return k === this.COMPILE_STATUS && !s._made ? true : own.getShaderParameter.call(this, s, k); };
  P.getShaderInfoLog = function (s) { return s._made ? own.getShaderInfoLog.call(this, s) : ""; };
  P.attachShader = function (p, s) { (p._s = p._s || []).push(s); };
  P.detachShader = function (p, s) { if (s._made && p._linked) own.detachShader.call(this, p, s); };
  P.bindAttribLocation = function (p, i, name) { (p._b = p._b || []).push([i, name]); };
  P.transformFeedbackVaryings = function (p, names, mode) { p._t = [names, mode]; };

  const make = (gl, s) => { if (!s._made) { own.shaderSource.call(gl, s, s._text); own.compileShader.call(gl, s); s._made = true; } };
  const link = (gl, p) => {
    for (const s of p._s) { make(gl, s); own.attachShader.call(gl, p, s); }
    for (const [i, name] of p._b || []) own.bindAttribLocation.call(gl, p, i, name);
    if (p._t) own.transformFeedbackVaryings.call(gl, p, p._t[0], p._t[1]);
    own.linkProgram.call(gl, p); p._linked = true;
  };
  const both = p => { const a = p._s || [], gl = WebGL2RenderingContext; return ["", ""].map((_, k) => (a.find(s => s._kind === (k ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER)) || {})._text || ""); };
  P.createShader = function (kind) { const s = own.createShader.call(this, kind); if (s) s._kind = kind; return s; };

  P.linkProgram = function (p) {
    if (p._linked) return own.linkProgram.call(this, p);
    const [v, f] = both(p);
    if (/^#define USE_RADIANCE_MAP$/m.test(f.slice(0, 600))) { p._skip = true; stats.skipped++; return; }
    if (keep) used.push({ v, f, b: p._b || [], t: p._t || null });
    const key = v + "\0" + f, there = pool.get(key);
    if (there) { pool.delete(key); p._to = there; stats.found++; return; }
    const t = performance.now(); link(this, p); stats.made++;
    if (own.getProgramParameter.call(this, p, this.LINK_STATUS)) { stats.ms += performance.now() - t; log("prepared a shader that wasn't known, " + Math.round(performance.now() - t) + " ms"); }
  };
  P.getProgramParameter = function (p, k) { return p._skip ? (k === this.LINK_STATUS ? true : 0) : own.getProgramParameter.call(this, real(p), k); };
  P.getProgramInfoLog = function (p) { return p._skip ? "" : own.getProgramInfoLog.call(this, real(p)); };
  P.getUniformBlockIndex = function (p, name) { return p._skip ? 0xffffffff : own.getUniformBlockIndex.call(this, real(p), name); };
  P.getUniformLocation = function (p, name) { return p._skip ? null : own.getUniformLocation.call(this, real(p), name); };
  P.getAttribLocation = function (p, name) { return p._skip ? -1 : own.getAttribLocation.call(this, real(p), name); };
  P.uniformBlockBinding = function (p, i, k) { if (!p._skip) own.uniformBlockBinding.call(this, real(p), i, k); };
  for (const k of ["getActiveUniform", "getActiveAttrib", "getActiveUniforms", "getActiveUniformBlockName", "getActiveUniformBlockParameter", "getTransformFeedbackVarying", "getUniform", "getAttachedShaders", "validateProgram"])
    P[k] = function (p, ...a) { return own[k].call(this, real(p), ...a); };
  P.useProgram = function (p) { own.useProgram.call(this, p && p._skip ? null : real(p)); };
  P.deleteProgram = function (p) { if (p) { if (p._to) own.deleteProgram.call(this, p._to); own.deleteProgram.call(this, p); } };

  function lean(gl) {
    if (!gl || gl._lean) return gl;
    gl._lean = true;
    const state = () => ({ on: 0, every: new Int32Array(16), at: [] }), none = state(), caps = new Map(), bound = [], a = {};
    let va = none, vao = null, buffer, program, unit = 0, draw = null, read = null;
    for (const k of ["bindVertexArray", "deleteVertexArray", "enableVertexAttribArray", "disableVertexAttribArray", "vertexAttribDivisor", "vertexAttribPointer", "vertexAttribIPointer", "bindBuffer", "deleteBuffer",
      "activeTexture", "bindTexture", "deleteTexture", "useProgram", "enable", "disable", "bindFramebuffer", "deleteFramebuffer", "getParameter", "uniform3fv", "uniform4fv"]) a[k] = P[k];
    gl.bindVertexArray = v => { v = v || null; if (v === vao) return; vao = v; va = v ? v._s || (v._s = state()) : none; a.bindVertexArray.call(gl, v); };
    gl.deleteVertexArray = v => { if (v && v === vao) { vao = null; va = none; } a.deleteVertexArray.call(gl, v); };
    gl.enableVertexAttribArray = i => { if (va.on & 1 << i) return; va.on |= 1 << i; a.enableVertexAttribArray.call(gl, i); };
    gl.disableVertexAttribArray = i => { if (!(va.on & 1 << i)) return; va.on &= ~(1 << i); a.disableVertexAttribArray.call(gl, i); };
    gl.vertexAttribDivisor = (i, n) => { if (va.every[i] === n) return; va.every[i] = n; a.vertexAttribDivisor.call(gl, i, n); };
    const pointer = (i, n, type, norm, stride, from) => {                  // true if it points there already
      const p = va.at[i];
      if (!buffer) { va.at[i] = null; return false; }
      if (!p) { va.at[i] = [buffer, n, type, norm, stride, from]; return false; }
      if (p[0] === buffer && p[1] === n && p[2] === type && p[3] === norm && p[4] === stride && p[5] === from) return true;
      p[0] = buffer; p[1] = n; p[2] = type; p[3] = norm; p[4] = stride; p[5] = from; return false;
    };
    gl.vertexAttribPointer = (i, n, type, norm, stride, from) => { if (!pointer(i, n, type, !!norm, stride, from)) a.vertexAttribPointer.call(gl, i, n, type, norm, stride, from); };
    gl.vertexAttribIPointer = (i, n, type, stride, from) => { if (!pointer(i, n, type, null, stride, from)) a.vertexAttribIPointer.call(gl, i, n, type, stride, from); };
    gl.bindBuffer = (t, b) => { if (t === 34962) { b = b || null; if (b === buffer) return; buffer = b; } a.bindBuffer.call(gl, t, b); };
    gl.deleteBuffer = b => { if (b === buffer) buffer = undefined; a.deleteBuffer.call(gl, b); };
    let told = 0;                                                          // the unit the graphics card knows of: it only hears of one where something happens
    const there = () => { if (told !== unit) { told = unit; a.activeTexture.call(gl, unit + 33984); } };
    gl.activeTexture = u => { unit = u - 33984; };
    gl.bindTexture = (t, x) => {
      const k = unit * 4 + (t === 3553 ? 0 : t === 35866 ? 1 : t === 34067 ? 2 : 3); x = x || null;
      if (bound[k] === x) return; bound[k] = x; there(); a.bindTexture.call(gl, t, x);
    };
    for (const k of ["texParameterf", "texParameteri", "getTexParameter", "texImage2D", "texSubImage2D", "compressedTexImage2D", "compressedTexSubImage2D", "copyTexImage2D", "copyTexSubImage2D", "generateMipmap",
      "texStorage2D", "texStorage3D", "texImage3D", "texSubImage3D", "copyTexSubImage3D", "compressedTexImage3D", "compressedTexSubImage3D"]) { const f = P[k]; gl[k] = (...x) => { there(); return f.apply(gl, x); }; }
    gl.deleteTexture = x => { for (let k = 0; k < bound.length; k++) if (bound[k] === x) bound[k] = undefined; a.deleteTexture.call(gl, x); };
    gl.useProgram = p => { p = p || null; if (p === program) return; program = p; a.useProgram.call(gl, p); };
    gl.enable = c => { if (caps.get(c) === true) return; caps.set(c, true); a.enable.call(gl, c); };
    gl.disable = c => { if (caps.get(c) === false) return; caps.set(c, false); a.disable.call(gl, c); };
    gl.bindFramebuffer = (t, x) => { x = x || null; if (t !== 36008) draw = x; if (t !== 36009) read = x; a.bindFramebuffer.call(gl, t, x); };
    gl.deleteFramebuffer = x => { if (x === draw) draw = null; if (x === read) read = null; a.deleteFramebuffer.call(gl, x); };
    gl.getParameter = k => k === 3089 ? caps.get(k) === true : k === 36006 ? draw : k === 36010 ? read : a.getParameter.call(gl, k);
    for (const k of ["uniform1i", "uniform1ui", "uniform1f"]) { const f = P[k]; gl[k] = (l, v) => { if (!l || l._v === v) return; l._v = v; f.call(gl, l, v); }; }
    for (const [k, n] of [["uniform3fv", 3], ["uniform4fv", 4]]) gl[k] = (l, heap, from = 0, many = heap.length) => {
      if (!l) return;
      if (many === n) {
        const o = l._a || (l._a = new Float32Array(4).fill(NaN));
        if (o[0] === heap[from] && o[1] === heap[from + 1] && o[2] === heap[from + 2] && (n === 3 || o[3] === heap[from + 3])) return;
        o[0] = heap[from]; o[1] = heap[from + 1]; o[2] = heap[from + 2]; if (n === 4) o[3] = heap[from + 3];
      } else if (l._a) l._a[0] = NaN;
      a[k].call(gl, l, heap, from, many);
    };
    return gl;
  }

  const canvasOf = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function (kind, a) { if (keep && kind === "webgl2") attributes = a; const c = canvasOf.call(this, kind, a); return kind === "webgl2" && !q.has("plain") ? lean(c) : c; };

  // The lines of all shaders are stored once; each shader is a list of pieces [first line, how many]
  const unfold = (book, who) => book.shaders.filter(s => !s.who || s.who.includes(who)).map(s => ({ b: s.b, t: s.t, v: s.v.map(([i, n]) => book.lines.slice(i, i + n).join("\n")).join("\n"), f: s.f.map(([i, n]) => book.lines.slice(i, i + n).join("\n")).join("\n") }));

  let waiting = [];
  function warm(canvas, book, phone) {
    log("the book of shaders is there");
    ctx = canvas.getContext("webgl2", book.attributes);
    if (!ctx) return;
    log("the graphics card answers");
    const quick = ctx.getExtension("KHR_parallel_shader_compile"), all = unfold(book, phone ? "p" : "c");
    const text = s => {
      const p = own.createProgram.call(ctx); p._s = []; p._b = s.b; p._t = s.t; p._key = s.v + "\0" + s.f;
      for (const [kind, t] of [[ctx.VERTEX_SHADER, s.v], [ctx.FRAGMENT_SHADER, s.f]]) { const x = own.createShader.call(ctx, kind); x._kind = kind; x._text = t; make(ctx, x); p._s.push(x); }
      return p;
    };
    const join = p => { link(ctx, p); pool.set(p._key, p); waiting.push(p); };
    if (quick) {                                                           // all texts first: they are translated side by side, and joining waits for them
      const l = all.map(text); log("the texts are handed over"); l.forEach(join);
      waiting.done = () => waiting.filter(p => own.getProgramParameter.call(ctx, p, quick.COMPLETION_STATUS_KHR)).length;
    } else {                                                               // one after the other, so that the page can still draw
      let k = 0; const next = () => { if (k < all.length && !window.planner.started) { join(text(all[k++])); setTimeout(next, 4); } }; next(); waiting.done = () => waiting.length;
    }
    waiting.all = all.length; log(all.length + " shaders begun, " + (quick ? "all at once" : "one by one"));
  }
  let asked = 0, part = 0;                                                // the question has to wait in the queue of the graphics card, so it isn't asked for every picture
  const readiness = () => { const t = performance.now(); if (waiting.all && t - asked > 400) { asked = t; part = waiting.done() / waiting.all; } return waiting.all ? part : 1; };

  // files that are packed on the server: name -> promise of a Response
  const packed = {}, sizes = {}, come = {}, plain = window.fetch.bind(window);
  let missed = 0;                                                         // tries in a row that brought nothing
  // A file that survives a lost connection: it goes on where it stopped, and gives up after half a minute without anything new.
  function steady(name, file) {
    let got = 0, skip = 0, from = null, tries = 0;
    return new ReadableStream({
      async pull(to) {
        for (;;) try {
          if (!from) {
            const r = await plain(file, got ? { headers: { Range: "bytes=" + got + "-" } } : {});
            if (!r.ok) throw Object.assign(new Error(file + ": " + r.status), { final: r.status < 500 });
            skip = got && r.status !== 206 ? got : 0; from = r.body.getReader();          // 206: the server goes on where we were, else it began again
          }
          let { done, value } = await from.read();
          if (done) return to.close();
          const n = Math.min(skip, value.length); skip -= n;
          if (n === value.length) continue;
          tries = missed = 0;
          if (n) value = value.subarray(n);
          got += value.length; come[name] = got; return to.enqueue(value);
        } catch (e) {
          from = null; missed = ++tries; log(file + " stopped after " + got + ": " + e.message);
          if (e.final || tries > 7) { to.error(e); if (window.planner.lost) window.planner.lost(); return; }
          await new Promise(r => setTimeout(r, Math.min(400 * 2 ** tries, 6000)));
        }
      }
    });
  }
  function bring(name, size, type) {
    sizes[name] = size; come[name] = 0;
    packed[name] = Promise.resolve(new Response(steady(name, name + ".gz").pipeThrough(new DecompressionStream("gzip")), { headers: { "Content-Type": type } }));
    if (type === "application/wasm" && WebAssembly.compileStreaming) {     // the browser translates Godot while it is still coming
      const ready = WebAssembly.compileStreaming(packed[name]).then(m => { log("Godot is translated"); return m; }), usual = WebAssembly.instantiateStreaming;
      ready.catch(() => {});
      packed[name] = Promise.resolve(new Response(new Uint8Array(1), { headers: { "Content-Type": type } }));
      WebAssembly.instantiateStreaming = async (r, imports) => { WebAssembly.instantiateStreaming = usual; const module = await ready; return { module, instance: await WebAssembly.instantiate(module, imports) }; };
    }
    packed[name].catch(() => {});
  }
  window.fetch = (what, how) => { const n = String(what && what.url || what).split("?")[0].split("/").pop(), r = packed[n]; if (r) { delete packed[n]; return r; } return plain(what, how); };
  const loaded = () => { let a = 0, b = 0; for (const n in sizes) { a += Math.min(come[n], sizes[n]); b += sizes[n]; } return [a, b]; };

  function open(name, size) {                                             // the same for a file that isn't packed: name -> promise of its bytes
    if (size) sizes[name] = size;
    return new Response(steady(name, name)).arrayBuffer();
  }

  // ------------------------------------------------------------------ the town, tile by tile
  const town = (() => {
    const T = 256, hands = [], made = new Map(), wanted = new Set(), done = []; let map = null, era = 0, left = 0, whole = "", code = "town.js";
    const tools = () => open("town.js").then(b => { code = URL.createObjectURL(new Blob([b], { type: "text/javascript" })); });       // what the threads run
    const key = (x, z, level) => x + "," + z + "," + level;
    const send = (x, z, level) => { let h = hands[0]; for (const o of hands) if (o.jobs < h.jobs) h = o; h.jobs++; left++; made.set(key(x, z, level), null); h.postMessage({ x, z, level, era }); };
    function begin(bytes) {                                               // a map: the middle of the town, later all of it
      map = bytes; era++; made.clear(); wanted.clear(); done.length = 0; left = 0;
      if (!hands.length) for (let i = Math.min(Math.max((navigator.hardwareConcurrency || 2) - 2, 1), 4); i > 0; i--) {
        const h = new Worker(code); hands.push(h);
        h.onmessage = e => {
          const r = e.data; if (r.ready) { log("a thread has the map"); return; }
          h.jobs--; if (r.era !== era) return;
          const k = key(r.x, r.z, r.level); left--; if (r.error) console.error(r.error);
          if (wanted.delete(k)) { made.delete(k); done.push(r); } else made.set(k, r);
        };
      }
      for (const h of hands) { h.jobs = 0; h.postMessage({ town: bytes }); }
    }
    function ahead(x, z, reach) {                                         // what world.gd _plan() will ask for around x, z; the nearest first
      const cx = Math.floor(x / T), cz = Math.floor(z / T), n = Math.floor(reach[2] / T) + 1, l = [];
      for (let j = cz - n; j <= cz + n; j++) for (let i = cx - n; i <= cx + n; i++) {
        const g = Math.hypot(Math.max(i * T - x, x - i * T - T, 0), Math.max(j * T - z, z - j * T - T, 0));
        if (g <= reach[2]) l.push([g, i, j, g < reach[0] ? 0 : g < reach[1] ? 1 : 2]);
      }
      l.sort((a, b) => a[0] - b[0]); for (const [, i, j, level] of l) send(i, j, level);
      log(l.length + " tiles begun on " + hands.length + " threads"); const see = () => { if (left > 0) setTimeout(see, 100); else log("all of them are built"); }; if (q.has("times")) see();
    }
    function ask(x, z, level) { const k = key(x, z, level), r = made.get(k); if (r) { made.delete(k); done.push(r); } else { wanted.add(k); if (r === undefined) send(x, z, level); } }
    function all(name) {                                                  // the whole map in place of its middle, for whoever travels
      whole = "coming";
      open(name).then(b => { begin(b); whole = "there"; }).catch(() => { whole = "failed"; });
    }
    return { tools, begin, ahead, ask, all, next: () => done.shift() || null, state: () => whole, map: () => { const m = map; map = null; return m; } };      // Godot takes the map once
  })();

  return { warm, readiness, bring, open, loaded, stats, used, log, town, started: false, lost: null, get missed() { return missed; }, get attributes() { return attributes; } };
})();
