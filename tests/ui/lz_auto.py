# Test helper: answers Lytmoz dialogs (assets/lz-ui.js) the way the older tests answered browser pop-ups.
# auto_js(default, queue): a dialog with fields gets the next queued answer (else `default`) in its first field; with no
# answer it is cancelled. A dialog without fields is confirmed (a queued False cancels it). Type-to-confirm is typed.
# Titles of every dialog seen are kept in window.__LZD. Browser pop-ups are reported as page errors by NATIVE.
import json
def auto_js(default=None, queue=None):
  return """(function(){window.__LZQ=%s;window.__LZD=[];var DEF=%s;
  new MutationObserver(function(){document.querySelectorAll('.lz-dlg-wrap:not(.out):not([data-auto])').forEach(function(w){w.dataset.auto='1';setTimeout(function(){
    var d=w.querySelector('.lz-dlg');if(!d)return;window.__LZD.push((d.querySelector('.lz-dlg-title')||{}).textContent||'');
    var fs=w.querySelectorAll('.lz-field textarea,.lz-field input:not([name=__type]),.lz-field select'),c=w.querySelector('[data-lz-cancel]');
    if(!fs.length){var q0=window.__LZQ.length&&window.__LZQ[0]===false?window.__LZQ.shift():null;if(q0===false&&c){c.click();return}}
    else{var ans=window.__LZQ.length?window.__LZQ.shift():DEF;if(ans==null||ans===false){if(c)c.click();return}
      var f=fs[0];if(f.tagName!=='SELECT'){f.value=String(ans);f.dispatchEvent(new Event('input',{bubbles:true}))}}
    var ty=w.querySelector('input[name=__type]');if(ty){ty.value=w.querySelector('.lz-type b').textContent;ty.dispatchEvent(new Event('input',{bubbles:true}))}
    var ok=w.querySelector('[data-lz-ok]');if(ok&&!ok.disabled)ok.click();},60)})}).observe(document,{childList:true,subtree:true});})();""" % (json.dumps(list(queue or [])), json.dumps(default))
def native(errs):
  import asyncio
  return lambda d: (errs.append("browser pop-up used: "+d.type+": "+d.message), asyncio.ensure_future(d.dismiss()))
