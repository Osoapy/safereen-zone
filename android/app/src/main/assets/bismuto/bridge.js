/*
 * Roda na página do Bismuto e completa o que o WebView não faz sozinho: entrar com o Google, guardar arquivos,
 * transmitir a tela, mostrar avisos e dizer que há uma chamada. TOKEN vem do app: os quadros de vídeo de outros sites não o conhecem.
 */
((TOKEN) => {
  if (window.__safereen) return;
  window.__safereen = true;
  const app = window.SafereenBismuto;

  // O Google não aceita login dentro de WebView. O próprio Bismuto sabe entrar pelo navegador, com um código.
  document.addEventListener('click', (e) => {
    const button = e.target.closest && e.target.closest('button');
    if (!button) return;
    if (button.matches('#gate [data-google]')) {
      e.preventDefault();
      e.stopImmediatePropagation();
      const go = document.createElement('button');
      go.type = 'button';
      go.hidden = true;
      go.dataset.app = '';
      document.getElementById('gate').append(go);
      go.click();
    } else if (button.matches('dialog [data-g].g-goo')) {
      e.preventDefault();
      e.stopImmediatePropagation();
      alert('Pra confirmar com o Google, abra o Bismuto no navegador.');
    }
  }, true);

  // Arquivos das conversas são abertos na página (blob): o WebView não sabe baixar isso.
  const blobs = new Map();
  const create = URL.createObjectURL.bind(URL);
  const revoke = URL.revokeObjectURL.bind(URL);
  URL.createObjectURL = (o) => { const url = create(o); if (o instanceof Blob) blobs.set(url, o); return url; };
  URL.revokeObjectURL = (url) => { blobs.delete(url); revoke(url); };
  const read = (blob) => new Promise((ok, no) => {
    const r = new FileReader();
    r.onload = () => ok(r.result.slice(r.result.indexOf(',') + 1));
    r.onerror = () => no(r.error);
    r.readAsDataURL(blob);
  });
  let saving = Promise.resolve(); // um arquivo por vez
  async function save(blob, name) {
    if (!app.saveStart(TOKEN, name, blob.type || '')) return;
    let done = false;
    try {
      const PART = 768 * 1024;
      for (let at = 0; at < blob.size; at += PART) if (!app.savePart(TOKEN, await read(blob.slice(at, at + PART)))) return;
      done = true;
    } finally { app.saveEnd(TOKEN, done); }
  }
  const click = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    const blob = this.hasAttribute('download') && blobs.get(this.href);
    if (!blob) return click.call(this);
    saving = saving.then(() => save(blob, this.download || 'arquivo')).catch((e) => console.warn('[safereen]', e));
  };

  // A tela vem do Android em H.264, quadro a quadro, e vira uma faixa de vídeo comum. O gerador entrega os quadros
  // mesmo com a página escondida, que é quando se mostra outro app.
  if (window.VideoDecoder && window.MediaStreamTrackGenerator && navigator.mediaDevices) {
    let share = null; // { ok, no, track, writer, decoder, codec, stop }
    const refuse = () => new DOMException('Permission denied', 'NotAllowedError');
    const finish = (told) => {
      const s = share;
      if (!s) return;
      share = null;
      if (s.decoder && s.decoder.state !== 'closed') s.decoder.close();
      if (!s.track) s.no(refuse());
      else { s.writer.close().catch(() => {}); s.stop(); if (told) s.track.dispatchEvent(new Event('ended')); }
      if (!told) app.screenStop(TOKEN);
    };
    const decoder = (s) => new VideoDecoder({
      output: (frame) => { if (share === s && s.writer.desiredSize > 0) s.writer.write(frame).catch(() => frame.close()); else frame.close(); },
      error: (e) => { console.warn('[safereen] tela:', e.message); if (share === s) { s.decoder = null; app.screenKey(TOKEN); } },
    });
    navigator.mediaDevices.getDisplayMedia = () => new Promise((ok, no) => {
      if (share) return no(refuse());
      share = { ok, no };
      app.screenStart(TOKEN);
    });
    window.__safereenScreen = () => finish(true); // recusou, ou parou pela barra do Android
    window.__safereenFrame = (key, time, codec, text) => {
      const s = share;
      if (!s) return;
      if (!s.track) {
        s.track = new MediaStreamTrackGenerator({ kind: 'video' });
        s.writer = s.track.writable.getWriter();
        s.stop = s.track.stop.bind(s.track);
        s.track.stop = () => { if (share === s) finish(false); else s.stop(); };
        s.ok(new MediaStream([s.track]));
      }
      if (!s.decoder || (key && s.codec !== codec)) {
        if (!key) return;
        if (s.decoder) s.decoder.close();
        s.decoder = decoder(s);
        s.decoder.configure({ codec: (s.codec = codec), optimizeForLatency: true });
      }
      const raw = atob(text);
      const data = new Uint8Array(raw.length);
      for (let i = 0; i < raw.length; i++) data[i] = raw.charCodeAt(i);
      s.decoder.decode(new EncodedVideoChunk({ type: key ? 'key' : 'delta', timestamp: time, data }));
    };
  }

  // Avisos do navegador viram notificações do celular.
  let asking = [];
  const picture = async (url) => {
    try {
      const r = url && await fetch(url);
      const blob = r && r.ok && await r.blob();
      return blob && blob.size < 400000 ? await read(blob) : '';
    } catch { return ''; }
  };
  const notice = async (title, { body = '', icon = '', tag = '', silent = false, data } = {}) => {
    app.notice(TOKEN, String(tag || title), String(title), String(body || ''), await picture(icon), String((data && data.path) || '/'), !!silent);
  };
  window.Notification = class extends EventTarget {
    static get permission() { return app.noticePermission(TOKEN); }
    static requestPermission(done) {
      const p = new Promise((ok) => { asking.push(ok); app.noticeAsk(TOKEN); });
      if (done) p.then(done);
      return p;
    }
    constructor(title, options = {}) { super(); this.title = title; this.tag = options.tag || title; notice(title, options); }
    close() { app.noticeClose(TOKEN, String(this.tag)); }
  };
  if (window.ServiceWorkerRegistration) ServiceWorkerRegistration.prototype.showNotification = notice;
  window.__safereenNotices = (state) => { for (const ok of asking) ok(state); asking = []; };
  // tocou na notificação: o mesmo recado que o service worker do site manda
  window.__safereenGo = (path) => navigator.serviceWorker && navigator.serviceWorker.dispatchEvent(new MessageEvent('message', { data: { t: 'go', path } }));

  // Em chamada, o app segura o microfone com uma notificação enquanto está minimizado.
  const watch = () => {
    const box = document.getElementById('call');
    if (!box) return;
    let was = false;
    const tell = () => { const on = !box.classList.contains('hidden'); if (on !== was) app.call(TOKEN, (was = on)); };
    new MutationObserver(tell).observe(box, { attributes: true, attributeFilter: ['class'] });
    tell();
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watch); else watch();
})
