// The ZigGate invite page (landing/i/index.html), loaded in its <head>: no
// inline script there, for the page's strict CSP (landing/_headers). The
// handoff stays hidden until the page's language is set.
document.documentElement.className = 'pending';
document.addEventListener('DOMContentLoaded', function () {
  var he = {
    title: 'הוזמנת לפתוח שער',
    lead: 'באפליקציית ZigDash. בחינם.',
    log: 'הפתיחות שלך נרשמות עם שמך אצל בעל הבית. אם את/ה עובד/ת בבית או אורח/ת, זה כולל גם אותך.',
    open: 'פתיחת ההזמנה',
    iphone: 'התקינו את ZigDash, הקישו על "הוזמנתם לשער? כניסה" והיכנסו עם כתובת המייל שאליה הגיעה ההזמנה.',
    appstore: 'ZigDash ב-App Store',
    computer: 'פתחו את הקישור בטלפון: סרקו את הקוד במצלמה.',
    bad: 'הקישור להזמנה לא שלם. בקשו קישור חדש.',
    privacy: 'מדיניות פרטיות'
  };
  if (/^he\b/i.test(navigator.language || '')) {
    document.documentElement.lang = 'he';
    document.documentElement.dir = 'rtl';
    document.title = he.title + ' · ZigDash';
    [].forEach.call(document.querySelectorAll('[data-t]'), function (el) {
      var t = he[el.getAttribute('data-t')];
      if (t) el.textContent = t;
    });
  }
  document.documentElement.className = '';
  var show = function (id) { document.getElementById(id).hidden = false; };
  var m = /^\/i\/([A-Za-z0-9_-]{22})\/?$/.exec(location.pathname);
  if (!m) {
    document.querySelector('.lead').hidden = true;
    return show('bad');
  }
  var token = m[1];
  var ua = navigator.userAgent;
  if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) return show('iphone');
  if (/Android/.test(ua)) {
    // Google Play hands this to ZigDash once, on its first start.
    var play = 'https://play.google.com/store/apps/details?id=com.giladtamam.zigdash&referrer=' +
      encodeURIComponent('zigdash_invite=' + token);
    // One button: Chrome opens ZigDash with the invite when it's installed
    // (an in-app browser didn't by itself), else Google Play, which hands the
    // invite to ZigDash on its first start.
    document.getElementById('open').href = 'intent://zigdash.app/i/' + token +
      '#Intent;scheme=https;package=com.giladtamam.zigdash;S.browser_fallback_url=' +
      encodeURIComponent(play) + ';end';
    return show('android');
  }
  var qr = qrcode(0, 'M');
  qr.addData(location.origin + '/i/' + token);
  qr.make();
  document.getElementById('qr').innerHTML = qr.createSvgTag(4, 0);
  show('computer');
});
