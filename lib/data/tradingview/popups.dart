import 'dart:convert';

import 'cdp_client.dart';

/// TradingView offer popups (2026-11-28, ported from tradingMT5 v1.6.83/84,
/// per the user: "trading view can have some offer dialogs where it may
/// affect the loading of indicators ... app should close those dialogs by
/// pressing the X ... once app shift from one pair to another pair, app
/// should close all those dialogs ... app should be able to check if those
/// dialogs appeared or not" - general, all popups, all pairs). Seen live in
/// tradingMT5's tab on 2026-11-28 (class names carry build hashes, so only
/// their stable prefixes are matched):
///
/// - `dialog`: any visible modal with an X, e.g. `data-name="gopro"` "Get
///   results from more complex scripts - Your script exceeded your plan's
///   time limit ..."; X = `button[aria-label="Close"]`.
/// - `toast`: ad toasts in the chart's toast list ("Multiple charts per
///   tab"); X = the BUTTON inside `closeButtonWrapper-*` (a scripted click
///   on the wrapper DIV does nothing).
/// - `floating`: a card attached straight to the page body ("Get AI Copilot
///   at 60% off"); X = its `closeButton-*` button, never one inside the
///   chart layout, legend, chart container, toast list or a dialog.
///
/// Only the X is ever pressed - never an offer button. Runs only through the
/// [CdpClient] connected to THIS app's tagged tab, so tradingMT5's tab is
/// never touched.
class TvPopup {
  const TvPopup({required this.kind, required this.text, required this.x, required this.y});

  final String kind;
  final String text;
  final double x;
  final double y;

  /// "exceeded your plan's time limit" - TradingView stopped calculating one
  /// of our scripts, so its plot data may be missing or stale.
  bool get scriptTimeLimit => text.toLowerCase().contains('time limit');

  @override
  String toString() => '$kind "$text"';
}

/// Finds every visible popup and tags its X button with `data-tp-popup-x`
/// (index into the returned list). Read-only otherwise.
const _findPopupsExpr = r'''(function(){
  function vis(el){if(!el)return false;var r=el.getBoundingClientRect();return r.width>0&&r.height>0;}
  function txt(el){return String((el&&el.innerText)||'').trim().replace(/\s+/g,' ').slice(0,120);}
  document.querySelectorAll('[data-tp-popup-x]').forEach(function(e){e.removeAttribute('data-tp-popup-x');});
  var out=[];var seen=[];
  function add(kind,box,btn){
    if(!vis(btn)||seen.indexOf(btn)>=0)return;seen.push(btn);
    var r=btn.getBoundingClientRect();
    btn.setAttribute('data-tp-popup-x',String(out.length));
    out.push({kind:kind,text:txt(box),x:r.left+r.width/2,y:r.top+r.height/2});
  }
  // 1) any modal dialog with an X (close) button - general, not only the
  //    offers seen so far
  document.querySelectorAll('[class*="dialog-"],[role="dialog"],[data-dialog-name],[data-name="gopro"]').forEach(function(d){
    if(!vis(d))return;
    var b=d.querySelector('button[aria-label="Close"],button[aria-label="Close dialog"],[data-name="close"]');
    if(!b)d.querySelectorAll('button,[role="button"]').forEach(function(x){
      if(!b&&vis(x)&&(/close/i.test(x.getAttribute('aria-label')||'')||/(^|\s)close-/.test(String(x.className))))b=x;});
    if(b)add('dialog',d,b);
  });
  // 2) toasts (ads/notices) in the toast list
  document.querySelectorAll('section[class*="toastList-"] [class*="toast-"]').forEach(function(t){
    if(!vis(t)||!/(^|\s)toast-/.test(String(t.className)))return;
    // The button itself first - the wrapper DIV ignores a scripted click.
    var b=t.querySelector('[class*="closeButtonWrapper-"] button')||t.querySelector('[class*="closeButtonWrapper-"]');
    if(b)add('toast',t,b);
  });
  // 3) floating cards attached to the page body (not part of the chart
  //    layout, legend, toolbars or side panels)
  document.querySelectorAll('button[class*="closeButton-"]').forEach(function(b){
    if(!vis(b))return;
    if(b.closest('[class*="layout__area"],[data-name="legend"],.chart-container,[class*="toastList-"],[class*="dialog-"]'))return;
    var box=b.parentElement;
    for(var i=0;i<4&&box&&box.parentElement&&txt(box).length<20;i++)box=box.parentElement;
    add('floating',box,b);
  });
  return JSON.stringify(out);
})()''';

const _clickTaggedExpr = r'''(function(){var n=0;
  document.querySelectorAll('[data-tp-popup-x]').forEach(function(b){try{b.click();n++;}catch(e){}});
  return n;})()''';

/// Lists the popups visible on this app's tab right now (the "check").
Future<List<TvPopup>> findTvPopups(CdpClient cdp) async {
  final raw = await cdp.evaluate(_findPopupsExpr);
  if (raw is! String) return const [];
  return (jsonDecode(raw) as List)
      .cast<Map<String, dynamic>>()
      .map((m) => TvPopup(
            kind: m['kind'] as String,
            text: m['text'] as String? ?? '',
            x: (m['x'] as num).toDouble(),
            y: (m['y'] as num).toDouble(),
          ))
      .toList();
}

/// Closes every popup on this app's tab by pressing its X: a scripted click
/// first, then a real mouse click (on this tab only) for any that stayed - up
/// to 3 rounds. Returns what was found; [log] gets one line per popup and per
/// leftover. Never throws - a popup must never stop a reading.
Future<List<TvPopup>> closeTvPopups(
  CdpClient cdp, {
  void Function(String message, String level)? log,
}) async {
  final found = <TvPopup>[];
  try {
    for (var round = 0; round < 3; round++) {
      final popups = await findTvPopups(cdp);
      if (popups.isEmpty) break;
      found.addAll(popups);
      for (final p in popups) {
        log?.call(
          p.scriptTimeLimit
              ? 'TV POPUP: closing $p - TradingView says a script hit the plan\'s time limit; its data may be incomplete.'
              : 'TV POPUP: closing $p',
          p.scriptTimeLimit ? 'WARNING' : 'INFO',
        );
      }
      await cdp.evaluate(_clickTaggedExpr);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final left = await findTvPopups(cdp);
      for (final p in left) {
        await cdp.send('Input.dispatchMouseEvent', {'type': 'mouseMoved', 'x': p.x, 'y': p.y, 'button': 'none'});
        await cdp.send('Input.dispatchMouseEvent',
            {'type': 'mousePressed', 'x': p.x, 'y': p.y, 'button': 'left', 'clickCount': 1});
        await cdp.send('Input.dispatchMouseEvent',
            {'type': 'mouseReleased', 'x': p.x, 'y': p.y, 'button': 'left', 'clickCount': 1});
      }
      if (left.isEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    final still = await findTvPopups(cdp);
    if (still.isNotEmpty) {
      log?.call('TV POPUP: still open after pressing X: ${still.join(', ')}', 'WARNING');
    }
  } catch (e) {
    log?.call('TV POPUP: check failed: $e', 'WARNING');
  }
  return found;
}
