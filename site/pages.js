// Copy buttons for templates.html and install.html.
// A button copies either its data-copy text or the text of the element named by data-target.
(function () {
  function legacyCopy(text) {
    var t = document.createElement('textarea');
    t.value = text;
    t.setAttribute('readonly', '');
    t.style.position = 'fixed';
    t.style.opacity = '0';
    document.body.appendChild(t);
    t.select();
    var ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    t.remove();
    return ok;
  }

  function copyText(text) {
    try {
      if (navigator.clipboard && window.isSecureContext) {
        return navigator.clipboard.writeText(text).then(function () { return true; }, function () { return legacyCopy(text); });
      }
    } catch (e) { /* fall through to the legacy path */ }
    return Promise.resolve(legacyCopy(text));
  }

  function flash(btn, label) {
    if (!btn.dataset.idle) btn.dataset.idle = btn.textContent;
    btn.textContent = label;
    btn.classList.toggle('done', label === 'Copied');
    clearTimeout(btn._reset);
    btn._reset = setTimeout(function () {
      btn.textContent = btn.dataset.idle;
      btn.classList.remove('done');
    }, 1600);
  }

  // Templates: "Add to Spotter" opens the file in the native app, which shows what it reads and asks before adding it.
  document.querySelectorAll('button.copy[data-target^="src-"]').forEach(function (btn) {
    var src = document.getElementById(btn.getAttribute('data-target'));
    if (!src) return;
    var a = document.createElement('a');
    a.className = 'copy';
    a.href = 'spotter://add?json=' + encodeURIComponent(src.textContent);
    a.textContent = 'Add to Spotter';
    a.title = 'Opens in the native app, which asks before adding it';
    btn.parentNode.insertBefore(a, btn);
  });

  document.addEventListener('click', function (e) {
    var btn = e.target.closest && e.target.closest('button.copy');
    if (!btn) return;
    var text, src = null;
    if (btn.hasAttribute('data-copy')) {
      text = btn.getAttribute('data-copy');
    } else {
      src = document.getElementById(btn.getAttribute('data-target'));
      text = src ? src.textContent : '';
    }
    if (!text) return;
    copyText(text).then(function (ok) {
      if (!ok && src) {
        // Clipboard refused: select the file so Cmd+C still works.
        var r = document.createRange();
        r.selectNodeContents(src);
        var s = window.getSelection();
        s.removeAllRanges();
        s.addRange(r);
      }
      flash(btn, ok ? 'Copied' : 'Copy failed');
    });
  });
})();
