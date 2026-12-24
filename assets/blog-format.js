// Blog (App 24) and Forum (App 25): turn plain text into safe HTML. Shared by HQ, the public blog page and the portal.
// Everything is escaped first; then only these are recognised:
//   a blank line starts a new paragraph · "## " starts a heading · "- " lines make a list
//   **bold** · [link text](https://address) (https links only; they open in a new tab)
(function (root) {
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function inline(t) {
    return esc(t).replace(/\*\*([^*]{1,200})\*\*/g, '<strong>$1</strong>')
      .replace(/\[([^\]]{1,200})\]\((https:\/\/[^\s)"<>]{3,500})\)/g, function (m, a, u) { return '<a href="' + u + '" target="_blank" rel="noopener nofollow ugc">' + a + '</a>'; });
  }
  function format(text) {
    var out = [], list = null, para = [];
    function flush() { if (para.length) { out.push('<p>' + para.map(inline).join('<br>') + '</p>'); para = []; } if (list) { out.push('<ul>' + list.map(function (x) { return '<li>' + inline(x) + '</li>'; }).join('') + '</ul>'); list = null; } }
    String(text == null ? '' : text).replace(/\r\n?/g, '\n').split('\n').forEach(function (line) {
      var l = line.replace(/\s+$/, '');
      if (!l.trim()) { flush(); return; }
      if (/^##\s+/.test(l)) { flush(); out.push('<h2>' + inline(l.replace(/^##\s+/, '')) + '</h2>'); return; }
      if (/^[-*]\s+/.test(l)) { if (para.length) { out.push('<p>' + para.map(inline).join('<br>') + '</p>'); para = []; } (list = list || []).push(l.replace(/^[-*]\s+/, '')); return; }
      if (list) flush();
      para.push(l);
    });
    flush();
    return out.join('\n');
  }
  root.LZFormat = { format: format, esc: esc };
})(window);
