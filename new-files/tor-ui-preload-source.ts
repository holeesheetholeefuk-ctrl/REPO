// GENERATED from tor-ui-preload.js: plain CommonJS that tor-ui.ts writes to disk and registers as a
// preload script. Kept as a string so it needs no build-config changes.
export const TOR_UI_PRELOAD_SOURCE = String.raw`'use strict';
// Injected into every top-level window by tor-ui.ts. Draws a Tor status badge and a
// settings panel in a Shadow DOM so it cannot clash with the wallet's own styles.
// Uses textContent only (never innerHTML) for anything that comes from outside.
var electron = require('electron');
var ipcRenderer = electron.ipcRenderer;

if (window.top === window) {
  var snap = null;
  var els = {};

  var h = function (tag, props, kids) {
    var e = document.createElement(tag);
    if (props) {
      Object.keys(props).forEach(function (k) {
        if (k === 'text') e.textContent = props[k];
        else if (k.indexOf('on') === 0) e.addEventListener(k.slice(2), props[k]);
        else e.setAttribute(k, props[k]);
      });
    }
    (kids || []).forEach(function (c) { if (c) e.appendChild(c); });
    return e;
  };

  // Label with a hover/focus "?" tooltip.
  var tip = function (text) {
    return h('span', { class: 'tip', tabindex: '0', 'aria-label': text }, [
      h('span', { class: 'q', text: '?' }),
      h('span', { class: 'bubble', text: text })
    ]);
  };

  var CSS = [
    ':host{all:initial}',
    '*{box-sizing:border-box;font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}',
    '.bar{position:fixed;left:12px;bottom:12px;z-index:2147483646;display:flex;gap:8px;align-items:center}',
    '.badge{display:flex;align-items:center;gap:8px;',
    'padding:6px 12px;border-radius:999px;border:1px solid rgba(0,0,0,.25);background:#2b2b2b;color:#fff;',
    'font-size:12px;cursor:pointer;box-shadow:0 2px 8px rgba(0,0,0,.35)}',
    '.badge:hover{filter:brightness(1.15)}',
    '.price{padding:6px 12px;border-radius:999px;border:1px solid rgba(0,0,0,.25);background:#2b2b2b;color:#fff;',
    'font-size:12px;cursor:pointer;box-shadow:0 2px 8px rgba(0,0,0,.35)}',
    '.price.stale{opacity:.6}.price[hidden]{display:none}.pre{white-space:pre-line}',
    'input[type=checkbox]{width:auto}',
    '.dot{width:10px;height:10px;border-radius:50%;background:#888}',
    '.s-connected .dot{background:#2ecc71}',
    '.s-unreachable{background:#7a1f1a;border-color:#ff5a4f}',
    '.s-unreachable .dot{background:#ff5a4f;animation:p 1.2s infinite}',
    '.s-disabled{background:#6b4a00;border-color:#ffb020}',
    '.s-disabled .dot{background:#ffb020}',
    '@keyframes p{50%{opacity:.25}}',
    '.back{position:fixed;inset:0;z-index:2147483647;background:rgba(0,0,0,.55);display:flex;',
    'align-items:center;justify-content:center}',
    '.back[hidden]{display:none}',
    '.panel{width:min(560px,92vw);max-height:90vh;overflow:auto;background:#1e1e1e;color:#eee;',
    'border-radius:10px;padding:18px 20px;font-size:13px;line-height:1.45;box-shadow:0 10px 40px rgba(0,0,0,.6)}',
    '.panel h2{margin:0 0 10px;font-size:16px}',
    '.panel h3{margin:16px 0 6px;font-size:13px;text-transform:uppercase;letter-spacing:.04em;color:#aaa}',
    '.status{padding:10px 12px;border-radius:8px;background:#2a2a2a;border-left:4px solid #888}',
    '.status.s-connected{border-color:#2ecc71}',
    '.status.s-unreachable{border-color:#ff5a4f;background:#3a1f1d}',
    '.status.s-disabled{border-color:#ffb020;background:#3a2e12}',
    '.status b{display:block;margin-bottom:2px}',
    'label{display:flex;align-items:center;gap:6px;margin:10px 0 4px}',
    'input{width:100%;padding:7px 9px;border-radius:6px;border:1px solid #555;background:#111;color:#fff;font-size:13px}',
    'input:disabled{opacity:.6}',
    '.row{display:flex;gap:8px;flex-wrap:wrap;margin-top:12px}',
    'button{padding:7px 12px;border-radius:6px;border:1px solid #555;background:#333;color:#fff;cursor:pointer;font-size:13px}',
    'button:hover:not(:disabled){background:#444}',
    'button:disabled{opacity:.5;cursor:default}',
    'button.primary{background:#2d6cdf;border-color:#2d6cdf}',
    '.msg{margin-top:8px;min-height:1.2em;font-size:12px}',
    '.msg.err{color:#ff8a80}.msg.ok{color:#7ee2a8}',
    'ul{margin:0;padding:0;list-style:none}',
    'li{padding:7px 0;border-top:1px solid #333}',
    'li:first-child{border-top:0}',
    'li b{display:inline-flex;align-items:center;gap:6px}',
    '.risk{font-size:11px;padding:1px 6px;border-radius:4px;margin-left:6px;background:#444}',
    '.risk.warn{background:#7a5a00}',
    '.sub{color:#bbb;margin-top:2px}',
    '.tip{position:relative;display:inline-flex}',
    '.q{width:15px;height:15px;border-radius:50%;background:#444;color:#ddd;font-size:11px;',
    'display:inline-flex;align-items:center;justify-content:center;cursor:help}',
    '.bubble{display:none;position:absolute;left:20px;top:-6px;width:260px;padding:8px 10px;border-radius:6px;',
    'background:#000;color:#eee;font-size:12px;font-weight:normal;z-index:5;border:1px solid #555}',
    '.tip:hover .bubble,.tip:focus .bubble{display:block}',
    'code{background:#111;padding:1px 4px;border-radius:3px}'
  ].join('');

  var STATE_TEXT = {
    checking: ['Tor: checking\u2026', 'Checking the Tor proxy\u2026',
      'Looking for the SOCKS5 proxy the wallet is configured to use.'],
    connected: ['Tor proxy reachable', 'Tor proxy reachable',
      'The wallet\u2019s SOCKS5 proxy answers. All wallet network traffic is sent through it. ' +
      'This confirms the proxy is up, not that your Tor circuits are healthy.'],
    unreachable: ['Tor unreachable \u2013 not connecting', 'Tor unreachable \u2013 wallet is NOT connecting',
      'Nothing answers on the configured proxy address. The wallet is failing closed: it will not ' +
      'fall back to a direct connection, so it stays offline until Tor is reachable again. ' +
      'On Tails, wait for Tor to finish connecting; otherwise check the address in the settings below.'],
    disabled: ['Tor OFF \u2013 direct connection', 'Tor is DISABLED \u2013 traffic is NOT anonymised',
      'The wallet was started with PEARL_NO_TOR set. Peers, fee lookups and update checks use your real IP address. ' +
      'Unset PEARL_NO_TOR and restart to turn Tor protection back on.']
  };

  var build = function () {
    var host = h('div', { id: 'pearl-tor-ui-host' });
    var root = host.attachShadow({ mode: 'open' });
    root.appendChild(h('style', { text: CSS }));

    els.badgeDot = h('span', { class: 'dot' });
    els.badgeText = h('span', { text: 'Tor' });
    els.badge = h('div', { class: 'badge', role: 'button', tabindex: '0', title: 'Tor settings', onclick: open }, [
      els.badgeDot, els.badgeText
    ]);
    els.badge.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') open(); });

    els.price = h('div', { class: 'price', hidden: '', role: 'button', tabindex: '0', onclick: open });
    els.bar = h('div', { class: 'bar' }, [els.badge, els.price]);

    els.statusTitle = h('b', { text: '' });
    els.statusBody = h('div', { text: '' });
    els.status = h('div', { class: 'status' }, [els.statusTitle, els.statusBody]);

    els.input = h('input', { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: '127.0.0.1:9050' });
    els.sourceNote = h('div', { class: 'sub', text: '' });
    els.blocked = h('div', { class: 'sub', text: '' });
    els.save = h('button', { class: 'primary', text: 'Save & restart', onclick: function () { save(false); } });
    els.reset = h('button', { text: 'Reset to default', onclick: function () {
      els.input.value = snap ? snap.defaultProxy : '127.0.0.1:9050';
    } });
    els.recheck = h('button', { text: 'Re-check now', onclick: function () {
      ipcRenderer.invoke('tor-ui:recheck').then(function (s) { snap = s; update(); });
    } });
    els.msg = h('div', { class: 'msg' });
    els.priceToggle = h('input', { type: 'checkbox' });
    els.priceToggle.addEventListener('change', function () {
      ipcRenderer.invoke('tor-ui:price-toggle', els.priceToggle.checked).then(function (s) { snap = s; update(); });
    });
    els.priceInfo = h('div', { class: 'sub pre', text: '' });
    els.priceRefresh = h('button', { text: 'Refresh price', onclick: function () {
      ipcRenderer.invoke('tor-ui:price-refresh').then(function (s) { snap = s; update(); });
    } });

    var notes = h('ul', null, [
      note('Wallet sync (peers, DNS seeds)', 'via Tor',
        'Every peer connection goes through the SOCKS5 proxy with a separate Tor circuit per connection, and DNS seed ' +
        'names are resolved by Tor, not by your system. There is no direct fallback.', false),
      note('Custom peer address', 'via Tor',
        'The wallet never tests a custom peer directly (that would leak your IP). The address is only dialed ' +
        'through the proxy, so a typo shows up as a failed connection, not as a validation error.', false),
      note('Price lookup (CoinGecko)', 'via Tor, optional',
        'Asks api.coingecko.com for the price of PRL, BTC and XMR through Tor, only while the proxy is reachable. ' +
        'Nothing about your wallet is sent. Turn it off with the checkbox above.', false),
      note('Fee estimates, update checks, any other web request', 'switched off',
        'This build is a wallet and nothing else. It makes no fee-estimate lookups and no update checks, and the app ' +
        'blocks every web request to a non-local address except the price lookup.', false),
      note('Links that open in your system browser', 'not covered',
        'External links leave the wallet and use whatever browser your system opens. This wallet\u2019s proxy does not apply to it.', true)
    ]);

    var panel = h('div', { class: 'panel', role: 'dialog', 'aria-label': 'Tor settings' }, [
      h('h2', { text: 'Tor settings' }),
      els.status,
      h('h3', { text: 'Proxy' }),
      h('label', null, [
        h('span', { text: 'SOCKS5 proxy address' }),
        tip('Host and port of the Tor SOCKS5 proxy. On Tails this is 127.0.0.1:9050. Changes apply after a restart. ' +
            'Use a proxy on this computer; a remote one would see that you are using a wallet and expose it to its network.')
      ]),
      els.input,
      els.sourceNote,
      els.blocked,
      h('div', { class: 'row' }, [els.save, els.reset, els.recheck,
        h('button', { text: 'Close', onclick: close })]),
      els.msg,
      h('h3', { text: 'PRL price' }),
      h('label', null, [
        els.priceToggle,
        h('span', { text: 'Show PRL price' }),
        tip('Asks CoinGecko for the price of PRL, BTC and XMR through Tor. Only the coin names are sent: nothing about ' +
            'your wallet, addresses or balance. It only runs while the Tor proxy is reachable.')
      ]),
      els.priceInfo,
      h('div', { class: 'row' }, [els.priceRefresh]),
      h('h3', { text: 'What goes through Tor' }),
      notes
    ]);

    els.back = h('div', { class: 'back', hidden: '' }, [panel]);
    els.back.addEventListener('mousedown', function (e) { if (e.target === els.back) close(); });
    root.appendChild(els.bar);
    root.appendChild(els.back);
    document.documentElement.appendChild(host);
  };

  var note = function (title, riskText, body, warn) {
    return h('li', null, [
      h('b', null, [h('span', { text: title }), tip(body)]),
      h('span', { class: warn ? 'risk warn' : 'risk', text: riskText }),
      h('div', { class: 'sub', text: body })
    ]);
  };

  var setMsg = function (text, cls) {
    els.msg.textContent = text || '';
    els.msg.className = 'msg' + (cls ? ' ' + cls : '');
  };

  var update = function () {
    if (!els.badge || !snap) return;
    var t = STATE_TEXT[snap.state] || STATE_TEXT.checking;
    els.badge.className = 'badge s-' + snap.state;
    els.badgeText.textContent = t[0];
    els.badge.title = t[2] + (snap.activeProxy ? ' (' + snap.activeProxy + ')' : '');
    els.status.className = 'status s-' + snap.state;
    els.statusTitle.textContent = t[1] + (snap.activeProxy ? ' \u2014 ' + snap.activeProxy : '');
    els.statusBody.textContent = t[2];

    els.blocked.textContent = snap.blockedCount ? 'Blocked ' + snap.blockedCount + ' non-wallet web request(s) this session.' : '';
    renderPrice();
    var locked = snap.source === 'env' || snap.source === 'disabled';
    els.input.disabled = locked;
    els.save.disabled = locked;
    els.reset.disabled = locked;
    if (snap.source === 'env') {
      els.sourceNote.textContent = 'Set by the PEARL_TOR_PROXY environment variable; unset it to edit here.';
    } else if (snap.source === 'disabled') {
      els.sourceNote.textContent = 'Tor is disabled by PEARL_NO_TOR; there is no proxy to configure.';
    } else if (snap.restartRequired) {
      els.sourceNote.textContent = 'Saved address ' + snap.savedProxy + ' takes effect after a restart (running with ' +
        snap.activeProxy + ').';
    } else {
      els.sourceNote.textContent = snap.source === 'default' ? 'Using the default (Tails).' : 'Using your saved address.';
    }
  };

  var usdFmt = function (v) { return v >= 1 ? v.toFixed(2) : v.toFixed(4); };
  var renderPrice = function () {
    var pr = snap.price;
    if (!pr) return;
    els.priceToggle.checked = !!pr.enabled;
    els.priceRefresh.disabled = !pr.enabled;
    if (!pr.enabled) {
      els.price.setAttribute('hidden', '');
      els.priceInfo.textContent = 'Price display is off. No price requests are made.';
      return;
    }
    els.price.removeAttribute('hidden');
    els.price.className = 'price' + (pr.status === 'stale' ? ' stale' : '');
    var lines = [];
    if (pr.usd) {
      var when = pr.updatedAt ? new Date(pr.updatedAt).toLocaleTimeString() : '?';
      els.price.textContent = 'PRL $' + usdFmt(pr.usd) + (pr.status === 'stale' ? ' (old)' : '');
      els.price.title = 'PRL price, updated ' + when + '. Click for details.';
      lines.push('1 PRL = $' + usdFmt(pr.usd) + (pr.eur ? '  /  \u20ac' + usdFmt(pr.eur) : ''));
      if (pr.btc) lines.push('= ' + pr.btc.toFixed(8) + ' BTC');
      if (pr.xmr) lines.push('= ' + pr.xmr.toFixed(5) + ' XMR');
      lines.push('Updated ' + when + (pr.status === 'stale' ? ' (older than 15 min' +
        (pr.error ? '; last refresh failed: ' + pr.error : '') + ')' : ''));
    } else {
      els.price.textContent = 'PRL \u2014';
      if (pr.status === 'error') {
        els.price.title = 'Price unavailable: ' + pr.error;
        lines.push('Price unavailable: ' + pr.error);
      } else {
        els.price.title = 'Waiting for Tor before asking for the price.';
        lines.push('Waiting for Tor. No request is made until the proxy is reachable.');
      }
    }
    lines.push('Source: CoinGecko (' + pr.coinId + '), through Tor. Indicative only: PRL trades on a few small ' +
      'exchanges, so the price you actually get when selling can differ.');
    els.priceInfo.textContent = lines.join('\n');
  };

  var open = function () {
    if (!els.back || !snap) return;
    els.input.value = snap.savedProxy || snap.activeProxy || snap.defaultProxy;
    setMsg('');
    els.back.removeAttribute('hidden');
    ipcRenderer.invoke('tor-ui:recheck').then(function (s) { snap = s; update(); });
    update();
  };
  var close = function () { if (els.back) els.back.setAttribute('hidden', ''); };

  var save = function (confirmed) {
    setMsg('Saving\u2026');
    ipcRenderer.invoke('tor-ui:save', els.input.value, confirmed).then(function (r) {
      if (r && r.needsConfirm) {
        if (window.confirm(r.message)) save(true); else setMsg('Not saved.', 'err');
        return;
      }
      if (!r || !r.ok) { setMsg((r && r.message) || 'Could not save.', 'err'); return; }
      setMsg('Saved. Restarting\u2026', 'ok');
      ipcRenderer.invoke('tor-ui:restart');
    }).catch(function (e) { setMsg(String(e && e.message || e), 'err'); });
  };

  var boot = function () {
    build();
    ipcRenderer.invoke('tor-ui:get').then(function (s) { snap = s; update(); }).catch(function () {});
  };

  ipcRenderer.on('tor-ui:status', function (_e, s) { snap = s; update(); });
  window.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
}
`;
