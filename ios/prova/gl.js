(() => {
  const P = WebGL2RenderingContext.prototype, S = window.lumoraGL = { tex: 0, buf: 0, rb: 0, nTex: 0, grandi: {}, errori: 0, lente: 0, disegni: 0 };
  const F = { 32856: 4, 35907: 4, 34842: 8, 34836: 16, 33321: 1, 33323: 2, 35898: 4, 33325: 2, 33326: 4, 33327: 4, 33328: 8, 32849: 3, 6408: 4, 6407: 3, 36012: 4, 35056: 4, 36013: 8, 33189: 2, 32857: 4, 36194: 2 };
  const mb = b => (b / 1048576).toFixed(1), log = s => console.log('LUMORA gl: ' + s);
  const somma = (k, n, chi) => { S[k] += n; if (n >= 1048576) { S.grandi[chi] = (S.grandi[chi] || 0) + 1; } };
  const avvolgi = (nome, prima) => { const v = P[nome]; if (!v) return; P[nome] = function (...a) {
    const t = performance.now(), r = v.apply(this, a), d = performance.now() - t; try { if (prima) prima.call(this, a); } catch (e) { }
    if (d > 300 && S.lente++ < 25) log(nome + ' lenta ' + Math.round(d) + ' ms');
    if (S.errori < 6 && !nome.startsWith('draw')) { const e = v2.call(this); if (e) { S.errori++; log('errore ' + e + ' da ' + nome + '(' + a.map(x => x && x.byteLength ? 'dati ' + x.byteLength : typeof x === 'object' ? 'ogg' : x).join(',') + '), texture ' + mb(S.tex) + ' MB, buffer ' + mb(S.buf) + ' MB'); } }
    return r; }; };
  const v2 = P.getError;
  avvolgi('texImage2D', a => { if (a.length >= 9) { S.nTex++; somma('tex', a[3] * a[4] * (F[a[2]] || 4), a[3] + 'x' + a[4] + ' f' + a[2]); } });
  avvolgi('texStorage2D', a => { S.nTex++; somma('tex', a[3] * a[4] * (F[a[2]] || (a[2] > 33700 && a[2] < 38000 ? 1 : 4)) * (a[0] === 34067 ? 6 : 1) * (a[1] > 1 ? 1.33 : 1), a[3] + 'x' + a[4] + ' f' + a[2] + ' livelli ' + a[1]); });
  avvolgi('texStorage3D', a => { S.nTex++; somma('tex', a[3] * a[4] * a[5] * (F[a[2]] || 4), a[3] + 'x' + a[4] + 'x' + a[5] + ' f' + a[2]); });
  avvolgi('compressedTexImage2D', a => { S.nTex++; somma('tex', (a[6] && a[6].byteLength) || 0, a[3] + 'x' + a[4] + ' c' + a[2]); });
  avvolgi('renderbufferStorage', a => somma('rb', a[2] * a[3] * (F[a[1]] || 4), 'rb ' + a[2] + 'x' + a[3]));
  avvolgi('renderbufferStorageMultisample', a => somma('rb', a[1] * a[3] * a[4] * (F[a[2]] || 4), 'rb ' + a[3] + 'x' + a[4] + ' ms' + a[1]));
  avvolgi('bufferData', a => somma('buf', typeof a[1] === 'number' ? a[1] : (a[4] || (a[1] && a[1].byteLength) || 0), 'buffer'));
  ['texSubImage2D', 'bufferSubData', 'linkProgram', 'getProgramParameter', 'getShaderParameter', 'readPixels', 'generateMipmap', 'blitFramebuffer', 'clientWaitSync', 'finish', 'framebufferTexture2D', 'clear'].forEach(n => avvolgi(n));
  ['drawElements', 'drawArrays', 'drawElementsInstanced', 'drawArraysInstanced'].forEach(n => avvolgi(n, () => { S.disegni++; }));
  window.lumoraGLstato = () => { const c = document.querySelector('#unity-canvas'), g = c && c.getContext('webgl2');
    log('texture ' + S.nTex + ' = ' + mb(S.tex) + ' MB, render ' + mb(S.rb) + ' MB, buffer ' + mb(S.buf) + ' MB, disegni ' + S.disegni + ', massima ' + (g && g.getParameter(3379)) + ', compresse ' + (g && (g.getSupportedExtensions() || []).filter(x => /compress/.test(x)).join(' ')) + ', grandi ' + JSON.stringify(S.grandi)); };
  let n = 0; const t = setInterval(() => { window.lumoraGLstato(); if (++n > 12) clearInterval(t); }, 10000);
})();
