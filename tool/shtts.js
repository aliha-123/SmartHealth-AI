(function () {
  var s = window.speechSynthesis;
  var keep = [];        // holding each sentence stops the browser dropping it halfway
  var current = null;   // the sentence being read now
  function list() { try { return s ? s.getVoices() : []; } catch (e) { return []; } }
  function norm(l) { return (l || '').replace('_', '-').toLowerCase(); }
  function pick(lang) {
    var want = norm(lang), base = want.split('-')[0];
    var all = list().filter(function (v) { return norm(v.lang).split('-')[0] === base; });
    if (!all.length) return null;
    function best(arr) {
      var exact = arr.filter(function (v) { return norm(v.lang) === want; });
      return exact[0] || arr[0] || null;
    }
    // built-in voices start at once and work offline; online voices only if there is no other
    var local = all.filter(function (v) { return v.localService; });
    return best(local) || best(all);
  }
  function ready() {
    return new Promise(function (res) {
      if (!s) return res(false);
      if (list().length) return res(true);
      var done = false;
      var finish = function () { if (!done) { done = true; res(list().length > 0); } };
      try { s.addEventListener('voiceschanged', finish); } catch (e) { s.onvoiceschanged = finish; }
      setTimeout(finish, 3000);
    });
  }
  function stop() {
    if (current) { current.cancelled = true; current.finish(false); current = null; }
    try { s && s.cancel(); } catch (e) {}
  }
  function speak(text, lang, rate) {
    return ready().then(function () {
      return new Promise(function (resolve) {
        if (!s || !text) return resolve(false);
        stop();
        var job = { cancelled: false, started: false, done: false };
        current = job;
        var timers = [];
        function make() {
          var u = new SpeechSynthesisUtterance(text);
          u.lang = lang;
          var v = pick(lang);
          if (v) u.voice = v;
          u.rate = rate || 0.95;
          u.onstart = function () { job.started = true; };
          u.onend = function () { if (job.u === u) job.finish(true); };
          u.onerror = function () { if (job.u === u && !job.retrying) job.finish(job.started); };
          keep.push(u);
          job.u = u;
          return u;
        }
        job.finish = function (ok) {
          if (job.done) return;
          job.done = true;
          timers.forEach(clearTimeout);
          clearInterval(job.poll);
          keep = keep.filter(function (x) { return x !== job.u; });
          if (current === job) current = null;
          resolve(ok);
        };
        // a short gap after cancel(); Chrome and Edge drop a sentence started straight after one
        timers.push(setTimeout(function () {
          if (job.done) return;
          s.speak(make());
          // some browsers never send "end": finish once the voice has been quiet for half a second
          var quiet = 0;
          job.poll = setInterval(function () {
            if (!job.started) return;
            quiet = (!s.speaking && !s.pending) ? quiet + 1 : 0;
            if (quiet >= 2) job.finish(true);
          }, 250);
        }, 120));
        // never started (voice still connecting, or dropped): try once more
        timers.push(setTimeout(function () {
          if (job.done || job.started) return;
          job.retrying = true;
          try { s.cancel(); } catch (e) {}
          setTimeout(function () { if (!job.done) { job.retrying = false; s.speak(make()); } }, 200);
        }, 5000));
        // hard limit so the app can never get stuck
        timers.push(setTimeout(function () { job.finish(job.started); }, 15000 + text.length * 110));
      });
    });
  }
  window.shTts = { ready: ready, speak: speak, stop: stop };
})();
