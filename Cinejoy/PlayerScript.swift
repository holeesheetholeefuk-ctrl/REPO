// Custom in-app video player UI, injected into every page and frame.
// It takes over a playing <video>, hides the site's own controls and draws its own overlay.
enum PlayerScript {
    static let source = #"""
(function () {
  'use strict';
  if (window.__cj) return;

  var IS_TOP = (window.top === window);
  var S = { active: false, video: null, parent: null, next: null, saved: null,
            meta: null, scrub: false, hideTimer: null, tracks: [], uiOn: true };
  var root = null, sh = null, el = {};
  var FS = [];
  var MEDIA_EVENTS = ['play', 'pause', 'playing', 'timeupdate', 'progress', 'durationchange',
                      'loadedmetadata', 'waiting', 'canplay', 'seeking', 'seeked', 'volumechange',
                      'ratechange', 'ended'];

  function post(msg) { try { window.webkit.messageHandlers.player.postMessage(msg); } catch (e) {} }
  function up(msg) { try { window.parent.postMessage(msg, '*'); } catch (e) {} }
  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function fmt(t) {
    if (!isFinite(t) || t < 0) t = 0;
    var h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), s = Math.floor(t % 60);
    return (h ? h + ':' + (m < 10 ? '0' : '') + m : m) + ':' + (s < 10 ? '0' : '') + s;
  }

  /* ---------- title / episode guess from the page ---------- */
  function pageMeta() {
    var og = document.querySelector('meta[property="og:title"]');
    var h1 = document.querySelector('h1');
    var raw = (h1 && h1.textContent.trim()) || (og && og.content) || document.title || '';
    var hay = raw + ' ' + document.title + ' ' + location.pathname;
    var sub = '';
    var m = hay.match(/\bS(?:eason)?[\s._-]*0?(\d{1,2})[\s._-]*E(?:p(?:isode)?)?[\s._-]*0?(\d{1,3})\b/i) ||
            hay.match(/season[-_\/ ]*0?(\d{1,2})[-_\/ ]*episode[-_\/ ]*0?(\d{1,3})/i);
    if (m) sub = 'S' + m[1] + ' E' + m[2];
    var title = raw.replace(/\bS(?:eason)?[\s._-]*\d{1,2}[\s._-]*E(?:p(?:isode)?)?[\s._-]*\d{1,3}\b.*$/i, '')
                   .replace(/\s+[-|\u2013\u2014]\s+.*$/, '').trim();
    return { title: title || raw, sub: sub };
  }

  /* ---------- icons ---------- */
  var STROKE = 'fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"';
  function skipIcon(back) {
    var g = back ? '<g transform="translate(24 0) scale(-1 1)">' : '<g>';
    return '<svg viewBox="0 0 24 24" ' + STROKE + '>' + g +
      '<path d="M12 5.5A7.5 7.5 0 1 0 18.5 9.25"/><path d="M9.8 3.3L12.4 5.5 9.8 7.7"/></g>' +
      '<text x="12" y="15.6" font-size="7.4" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none" ' +
      'font-family="-apple-system,system-ui,sans-serif">10</text></svg>';
  }
  var SPK = '<path d="M4 9.5v5h3.5L12 18.5v-13L7.5 9.5z" fill="currentColor" stroke="none"/>';
  var ICON = {
    back: '<svg viewBox="0 0 24 24" ' + STROKE + '><path d="M19 12H5M11 6l-6 6 6 6"/></svg>',
    play: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5.6v12.8a1 1 0 0 0 1.5.86l10.4-6.4a1 1 0 0 0 0-1.72L9.5 4.74A1 1 0 0 0 8 5.6z"/></svg>',
    pause: '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="5" width="4" height="14" rx="1.2"/><rect x="14" y="5" width="4" height="14" rx="1.2"/></svg>',
    rew: skipIcon(true),
    fwd: skipIcon(false),
    vol: '<svg viewBox="0 0 24 24" ' + STROKE + '>' + SPK + '<path d="M15.5 9a4.2 4.2 0 0 1 0 6M17.8 6.7a7.5 7.5 0 0 1 0 10.6"/></svg>',
    mute: '<svg viewBox="0 0 24 24" ' + STROKE + '>' + SPK + '<path d="M16 9.5l5 5M21 9.5l-5 5"/></svg>',
    eps: '<svg viewBox="0 0 24 24" ' + STROKE + '><path d="M7 4.5h10M5 8h14"/><rect x="3.5" y="11" width="17" height="9" rx="2"/></svg>',
    subs: '<svg viewBox="0 0 24 24" ' + STROKE + '><rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M7 11h3M12.5 11H17M7 15h5M14 15h3"/></svg>',
    set: '<svg viewBox="0 0 24 24" ' + STROKE + '><circle cx="12" cy="12" r="3"/><path d="M12 2.8v2.4M12 18.8v2.4M2.8 12h2.4M18.8 12h2.4M5.5 5.5l1.7 1.7M16.8 16.8l1.7 1.7M18.5 5.5l-1.7 1.7M7.2 16.8l-1.7 1.7"/><circle cx="12" cy="12" r="6.6"/></svg>',
    fs: '<svg viewBox="0 0 24 24" ' + STROKE + '><path d="M9 4v4a1 1 0 0 1-1 1H4M15 4v4a1 1 0 0 0 1 1h4M9 20v-4a1 1 0 0 0-1-1H4M15 20v-4a1 1 0 0 1 1-1h4"/></svg>'
  };

  var CSS = '' +
    ':host{all:initial}' +
    '*{box-sizing:border-box;-webkit-tap-highlight-color:transparent;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}' +
    '.stage{position:absolute;top:0;left:0;right:0;bottom:0;background:#000;overflow:hidden}' +
    '.tap{position:absolute;top:0;left:0;right:0;bottom:0;touch-action:manipulation}' +
    '.shade{position:absolute;left:0;right:0;pointer-events:none;transition:opacity .25s}' +
    '.shade.t{top:0;height:130px;background:linear-gradient(rgba(0,0,0,.65),rgba(0,0,0,0))}' +
    '.shade.b{bottom:0;height:200px;background:linear-gradient(rgba(0,0,0,0),rgba(0,0,0,.78))}' +
    '.ui{position:absolute;top:0;left:0;right:0;bottom:0;pointer-events:none;color:#fff;font:500 14px -apple-system,system-ui,sans-serif;transition:opacity .25s}' +
    '.off .ui,.off .shade{opacity:0}' +
    'button{all:unset;display:flex;align-items:center;justify-content:center;width:44px;height:44px;border-radius:50%;color:#fff;cursor:pointer;pointer-events:auto}' +
    'button:active{opacity:.55}' +
    'button svg{width:26px;height:26px;display:block}' +
    '.off button,.off .bar{pointer-events:none}' +
    '.top{position:absolute;top:0;left:0;right:0;padding-top:calc(env(safe-area-inset-top,0px) + 14px);text-align:center}' +
    '.back{position:absolute;top:calc(env(safe-area-inset-top,0px) + 8px);left:calc(env(safe-area-inset-left,0px) + 12px)}' +
    '.titles{display:inline-block;max-width:58%}' +
    '.t{font-size:16px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;text-shadow:0 1px 6px rgba(0,0,0,.6)}' +
    '.s{font-size:12px;color:rgba(255,255,255,.66);margin-top:2px}' +
    '.bottom{position:absolute;left:0;right:0;bottom:0;padding:0 calc(env(safe-area-inset-right,0px) + 18px) calc(env(safe-area-inset-bottom,0px) + 8px) calc(env(safe-area-inset-left,0px) + 18px)}' +
    '.bar{position:relative;height:30px;display:flex;align-items:center;touch-action:none;pointer-events:auto}' +
    '.track{position:relative;height:3px;width:100%;background:rgba(255,255,255,.25);border-radius:3px;transition:height .15s}' +
    '.bar.on .track{height:6px}' +
    '.buf{position:absolute;left:0;top:0;bottom:0;width:0;background:rgba(255,255,255,.38);border-radius:3px}' +
    '.prog{position:absolute;left:0;top:0;bottom:0;width:0;background:#69ff3d;border-radius:3px}' +
    '.thumb{position:absolute;top:50%;left:0;width:14px;height:14px;margin:-7px 0 0 -7px;border-radius:50%;background:#69ff3d;transform:scale(0);transition:transform .15s}' +
    '.bar.on .thumb{transform:scale(1)}' +
    '.row{display:flex;align-items:center;justify-content:space-between}' +
    '.grp{display:flex;align-items:center;gap:2px}' +
    '.time{font-size:13px;margin-left:8px;font-variant-numeric:tabular-nums}' +
    '.menu{display:none;position:absolute;right:calc(env(safe-area-inset-right,0px) + 18px);bottom:calc(env(safe-area-inset-bottom,0px) + 92px);min-width:200px;max-height:55%;overflow:auto;padding:6px;border-radius:18px;background:rgba(30,30,32,.82);-webkit-backdrop-filter:blur(26px) saturate(1.6);backdrop-filter:blur(26px) saturate(1.6);pointer-events:auto}' +
    '.menu.open{display:block}' +
    '.menu h4{margin:8px 12px 4px;font-size:11px;font-weight:600;letter-spacing:.05em;text-transform:uppercase;color:rgba(255,255,255,.55)}' +
    '.it{display:flex;justify-content:space-between;gap:16px;padding:10px 12px;border-radius:12px;font-size:14px}' +
    '.it:active{background:rgba(255,255,255,.14)}' +
    '.it.sel{color:#69ff3d}.it.dis{color:rgba(255,255,255,.45)}' +
    '.flash{position:absolute;top:50%;margin-top:-20px;padding:10px 16px;border-radius:999px;background:rgba(0,0,0,.5);font-size:15px;font-weight:600;opacity:0;transition:opacity .2s;pointer-events:none}' +
    '.flash.l{left:16%}.flash.r{right:16%}.flash.show{opacity:1}' +
    '.spin{display:none;position:absolute;top:50%;left:50%;width:44px;height:44px;margin:-22px 0 0 -22px;border:3px solid rgba(255,255,255,.25);border-top-color:#69ff3d;border-radius:50%;animation:sp .8s linear infinite;pointer-events:none}' +
    '.spin.on{display:block}@keyframes sp{to{transform:rotate(360deg)}}';

  function html() {
    return '<div class="wrap">' +
      '<div class="stage"></div>' +
      '<div class="tap"></div>' +
      '<div class="shade t"></div><div class="shade b"></div>' +
      '<div class="spin"></div>' +
      '<div class="flash l"></div><div class="flash r"></div>' +
      '<div class="ui">' +
        '<div class="top"><button class="back" data-act="back">' + ICON.back + '</button>' +
          '<div class="titles"><div class="t"></div><div class="s"></div></div></div>' +
        '<div class="menu"></div>' +
        '<div class="bottom">' +
          '<div class="bar"><div class="track"><div class="buf"></div><div class="prog"></div><div class="thumb"></div></div></div>' +
          '<div class="row">' +
            '<div class="grp">' +
              '<button data-act="play"></button>' +
              '<button data-act="rew">' + ICON.rew + '</button>' +
              '<button data-act="fwd">' + ICON.fwd + '</button>' +
              '<button data-act="mute"></button>' +
              '<span class="time"></span>' +
            '</div>' +
            '<div class="grp">' +
              '<button data-act="eps">' + ICON.eps + '</button>' +
              '<button data-act="subs">' + ICON.subs + '</button>' +
              '<button data-act="set">' + ICON.set + '</button>' +
              '<button data-act="fs">' + ICON.fs + '</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div></div>';
  }

  /* ---------- build the overlay once ---------- */
  function build() {
    if (root) return;
    root = document.createElement('div');
    root.id = 'cj-player-root';
    root.style.cssText = 'position:fixed;top:0;left:0;right:0;bottom:0;width:100%;height:100%;z-index:2147483647;background:#000;margin:0;padding:0;border:0;';
    sh = root.attachShadow({ mode: 'open' });
    sh.innerHTML = '<style>' + CSS + '</style>' + html();
    var q = function (s) { return sh.querySelector(s); };
    el.wrap = q('.wrap'); el.stage = q('.stage'); el.tap = q('.tap');
    el.title = q('.t'); el.sub = q('.s'); el.menu = q('.menu');
    el.bar = q('.bar'); el.track = q('.track'); el.buf = q('.buf'); el.prog = q('.prog'); el.thumb = q('.thumb');
    el.play = q('[data-act=play]'); el.mute = q('[data-act=mute]'); el.time = q('.time');
    el.spin = q('.spin'); el.fl = q('.flash.l'); el.fr = q('.flash.r');

    el.wrap.style.cssText = 'position:absolute;top:0;left:0;right:0;bottom:0;';

    sh.addEventListener('click', function (e) {
      var b = e.target.closest ? e.target.closest('[data-act]') : null;
      if (b) { act(b.getAttribute('data-act')); keepUI(); return; }
      var it = e.target.closest ? e.target.closest('[data-pick]') : null;
      if (it) { pick(it.getAttribute('data-pick')); }
    });

    var lastTap = 0, tapTimer = null;
    el.tap.addEventListener('click', function (e) {
      if (el.menu.classList.contains('open')) { closeMenu(); return; }
      var now = Date.now(), w = root.clientWidth || window.innerWidth;
      if (now - lastTap < 300) {
        clearTimeout(tapTimer); lastTap = 0;
        if (e.clientX < w * 0.35) skip(-10); else if (e.clientX > w * 0.65) skip(10); else act('play');
      } else {
        lastTap = now;
        tapTimer = setTimeout(function () { setUI(!S.uiOn); }, 300);
      }
    });

    function frac(e) {
      var r = el.track.getBoundingClientRect();
      return Math.min(1, Math.max(0, (e.clientX - r.left) / (r.width || 1)));
    }
    var scrubFrac = 0;
    el.bar.addEventListener('pointerdown', function (e) {
      var v = S.video; if (!v || !isFinite(v.duration)) return;
      S.scrub = true; el.bar.classList.add('on');
      try { el.bar.setPointerCapture(e.pointerId); } catch (x) {}
      scrubFrac = frac(e); paint(scrubFrac); keepUI();
    });
    el.bar.addEventListener('pointermove', function (e) {
      if (!S.scrub) return; scrubFrac = frac(e); paint(scrubFrac);
    });
    function endScrub() {
      if (!S.scrub) return;
      S.scrub = false; el.bar.classList.remove('on');
      var v = S.video; if (v && isFinite(v.duration)) v.currentTime = scrubFrac * v.duration;
      keepUI();
    }
    el.bar.addEventListener('pointerup', endScrub);
    el.bar.addEventListener('pointercancel', endScrub);
  }

  /* ---------- painting ---------- */
  function paint(p) {
    var v = S.video; if (!v) return;
    el.prog.style.width = (p * 100) + '%';
    el.thumb.style.left = (p * 100) + '%';
    var d = v.duration;
    el.time.textContent = fmt(S.scrub && isFinite(d) ? p * d : v.currentTime) + ' / ' + (isFinite(d) ? fmt(d) : 'LIVE');
  }
  function update() {
    var v = S.video; if (!v || !root) return;
    var d = v.duration, c = v.currentTime;
    if (!S.scrub) paint(isFinite(d) && d > 0 ? c / d : 0);
    var end = 0;
    for (var i = 0; i < v.buffered.length; i++) {
      if (v.buffered.start(i) <= c + 0.5 && v.buffered.end(i) >= c) end = v.buffered.end(i);
    }
    el.buf.style.width = (isFinite(d) && d > 0 ? Math.min(100, end / d * 100) : 0) + '%';
    el.play.innerHTML = v.paused ? ICON.play : ICON.pause;
    el.mute.innerHTML = v.muted ? ICON.mute : ICON.vol;
  }
  function onMedia(e) {
    if (e.type === 'waiting' || e.type === 'seeking') el.spin.classList.add('on');
    if (e.type === 'playing' || e.type === 'canplay' || e.type === 'seeked') el.spin.classList.remove('on');
    if (e.type === 'play' || e.type === 'playing') scheduleHide();
    if (e.type === 'pause' || e.type === 'ended') setUI(true);
    update();
  }
  function refreshMeta() {
    var m = S.meta || pageMeta();
    el.title.textContent = m.title || '';
    el.sub.textContent = m.sub || '';
  }

  /* ---------- controls visibility ---------- */
  function setUI(on) {
    S.uiOn = on;
    el.wrap.classList.toggle('off', !on);
    if (!on) closeMenu();
    clearTimeout(S.hideTimer);
    if (on) scheduleHide();
  }
  function scheduleHide() {
    clearTimeout(S.hideTimer);
    S.hideTimer = setTimeout(function () {
      var v = S.video;
      if (v && !v.paused && !S.scrub && !el.menu.classList.contains('open')) setUI(false);
    }, 3500);
  }
  function keepUI() { if (!S.uiOn) setUI(true); else scheduleHide(); }

  /* ---------- actions ---------- */
  function flash(side, text) {
    var f = side === 'l' ? el.fl : el.fr;
    f.textContent = text; f.classList.add('show');
    setTimeout(function () { f.classList.remove('show'); }, 550);
  }
  function skip(sec) {
    var v = S.video; if (!v) return;
    var d = isFinite(v.duration) ? v.duration : Infinity;
    v.currentTime = Math.max(0, Math.min(d, v.currentTime + sec));
    flash(sec < 0 ? 'l' : 'r', (sec < 0 ? '\u2212' : '+') + Math.abs(sec) + 's');
    keepUI();
  }
  function act(a) {
    var v = S.video; if (!v) return;
    if (a === 'play') { if (v.paused) { var p = v.play(); if (p && p.catch) p.catch(function () {}); } else v.pause(); }
    else if (a === 'rew') skip(-10);
    else if (a === 'fwd') skip(10);
    else if (a === 'mute') { v.muted = !v.muted; }
    else if (a === 'back') exit({ pause: true });
    else if (a === 'fs') exit({});
    else if (a === 'eps') { exit({}); if (IS_TOP) scrollEpisodes(); else up({ cj: 'episodes' }); }
    else if (a === 'subs') openMenu('subs');
    else if (a === 'set') openMenu('speed');
    update();
  }
  function scrollEpisodes() {
    var e = document.querySelector('[id*="episode" i],[class*="episode" i]');
    if (e && e.scrollIntoView) e.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }

  /* ---------- menus ---------- */
  function closeMenu() { el.menu.classList.remove('open'); el.menu.innerHTML = ''; }
  function openMenu(kind) {
    var v = S.video; if (!v) return;
    if (el.menu.classList.contains('open')) { closeMenu(); return; }
    var h = '';
    if (kind === 'subs') {
      S.tracks = [].filter.call(v.textTracks || [], function (t) { return t.kind === 'subtitles' || t.kind === 'captions'; });
      h = '<h4>Subtitles</h4>';
      if (!S.tracks.length) {
        h += '<div class="it dis">None available</div>';
      } else {
        var any = S.tracks.some(function (t) { return t.mode === 'showing'; });
        h += '<div class="it' + (any ? '' : ' sel') + '" data-pick="sub:-1">Off</div>';
        S.tracks.forEach(function (t, i) {
          h += '<div class="it' + (t.mode === 'showing' ? ' sel' : '') + '" data-pick="sub:' + i + '">' +
               esc(t.label || t.language || ('Track ' + (i + 1))) + '</div>';
        });
      }
    } else {
      h = '<h4>Playback speed</h4>';
      [0.5, 0.75, 1, 1.25, 1.5, 2].forEach(function (r) {
        h += '<div class="it' + (v.playbackRate === r ? ' sel' : '') + '" data-pick="rate:' + r + '">' +
             (r === 1 ? 'Normal' : r + '\u00d7') + '</div>';
      });
    }
    el.menu.innerHTML = h;
    el.menu.classList.add('open');
    clearTimeout(S.hideTimer);
  }
  function pick(val) {
    var v = S.video; if (!v) return;
    var p = val.split(':');
    if (p[0] === 'rate') v.playbackRate = parseFloat(p[1]);
    if (p[0] === 'sub') {
      var idx = parseInt(p[1], 10);
      S.tracks.forEach(function (t, i) { t.mode = (i === idx) ? 'showing' : 'disabled'; });
    }
    closeMenu(); scheduleHide();
  }

  /* ---------- take over / give back the <video> ---------- */
  function enter(v) {
    if (S.active) return;
    build();
    S.active = true; S.video = v;
    S.parent = v.parentNode; S.next = v.nextSibling;
    S.saved = { style: v.getAttribute('style'), controls: v.hasAttribute('controls') };
    document.documentElement.appendChild(root);
    el.stage.appendChild(v);                      // same tick => playback is not interrupted
    v.removeAttribute('controls'); v.controls = false;
    v.setAttribute('playsinline', ''); v.setAttribute('webkit-playsinline', '');
    v.style.cssText = 'position:absolute;top:0;left:0;width:100%;height:100%;max-width:none;max-height:none;margin:0;padding:0;object-fit:contain;background:#000;transform:none;';
    MEDIA_EVENTS.forEach(function (t) { v.addEventListener(t, onMedia); });
    S.meta = pageMeta();
    refreshMeta();
    closeMenu();
    setUI(true);
    update();
    if (!IS_TOP) { up({ cj: 'fs', on: true }); up({ cj: 'meta?' }); }
    post({ type: 'fullscreen', on: true, landscape: !(v.videoWidth && v.videoHeight && v.videoHeight > v.videoWidth) });
  }

  function exit(opts) {
    if (!S.active) return;
    var v = S.video;
    S.active = false;
    clearTimeout(S.hideTimer);
    MEDIA_EVENTS.forEach(function (t) { v.removeEventListener(t, onMedia); });
    if (opts && opts.pause) { try { v.pause(); } catch (e) {} }
    var p = S.parent;
    try {
      if (p && p.isConnected) {
        var nx = (S.next && S.next.parentNode === p) ? S.next : null;
        p.insertBefore(v, nx);
      }
    } catch (e) {}
    if (S.saved) {
      if (S.saved.style === null) v.removeAttribute('style'); else v.setAttribute('style', S.saved.style);
      if (S.saved.controls) v.setAttribute('controls', '');
    }
    if (root.parentNode) root.parentNode.removeChild(root);
    v.__cjDismissed = true;
    S.video = null; S.parent = null; S.next = null;
    if (!IS_TOP) up({ cj: 'fs', on: false });
    post({ type: 'fullscreen', on: false });
  }

  /* ---------- when does a video get taken over? ---------- */
  function eligible(v) {
    if (v.loop) return false;
    var r = v.getBoundingClientRect();
    if (r.width < 160 || r.height < 90) return false;
    if (isFinite(v.duration) && v.duration < 90) return false;
    var activated = !!(navigator.userActivation && navigator.userActivation.isActive);
    if (v.muted && !activated) return false;
    return true;
  }
  document.addEventListener('playing', function (e) {
    var v = e.target;
    if (!(v instanceof HTMLVideoElement) || S.active || v.__cjDismissed) return;
    if (eligible(v)) enter(v);
  }, true);
  document.addEventListener('pause', function (e) {
    if (e.target && e.target.__cjDismissed) e.target.__cjDismissed = false;
  }, true);
  window.addEventListener('pagehide', function () { exit({}); });

  /* ---------- iframe <-> parent cooperation ---------- */
  function setImp(n, map) { for (var k in map) n.style.setProperty(k, map[k], 'important'); }
  var FRAME_CSS = { position: 'fixed', top: '0', left: '0', right: '0', bottom: '0', width: '100%', height: '100%',
                    'max-width': 'none', 'max-height': 'none', margin: '0', padding: '0', border: '0',
                    'z-index': '2147483646', transform: 'none', background: '#000' };
  var ANC_CSS = { transform: 'none', filter: 'none', 'backdrop-filter': 'none', perspective: 'none',
                  contain: 'none', overflow: 'visible', 'z-index': 'auto', 'will-change': 'auto', 'clip-path': 'none' };
  function restoreFS() {
    FS.forEach(function (p) { if (p[1] === null) p[0].removeAttribute('style'); else p[0].setAttribute('style', p[1]); });
    FS = [];
  }
  function frameFullscreen(win, on) {
    restoreFS();
    if (!on) return;
    var frames = document.getElementsByTagName('iframe'), f = null;
    for (var i = 0; i < frames.length; i++) { if (frames[i].contentWindow === win) { f = frames[i]; break; } }
    if (!f) return;
    for (var n = f; n && n !== document.documentElement; n = n.parentElement) {
      FS.push([n, n.getAttribute('style')]);
      setImp(n, n === f ? FRAME_CSS : ANC_CSS);
    }
    FS.push([document.documentElement, document.documentElement.getAttribute('style')]);
    setImp(document.documentElement, { overflow: 'hidden' });
  }
  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d !== 'object' || !d.cj) return;
    if (d.cj === 'fs') { frameFullscreen(e.source, d.on); if (!IS_TOP) up(d); }
    else if (d.cj === 'meta?') { try { e.source.postMessage({ cj: 'meta', meta: pageMeta() }, '*'); } catch (x) {} }
    else if (d.cj === 'meta') { if (S.active) { S.meta = d.meta; refreshMeta(); } }
    else if (d.cj === 'episodes') { if (IS_TOP) scrollEpisodes(); else up(d); }
  });

  window.__cj = { enter: enter, exit: exit, pageMeta: pageMeta };
})();

"""#
}
