(function () {
  var s = window.speechSynthesis;
  var keep = [];          // holding each sentence stops the browser dropping it halfway
  var current = null;     // the sentence being read now
  var voicesWaited = false;
  var unlocked = false;   // phone browsers only allow speech after it has started once inside a tap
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
  // waits for the voice list once (at most 1.5 s); after that it never waits again
  function ready() {
    return new Promise(function (res) {
      if (!s) return res(false);
      if (list().length || voicesWaited) { voicesWaited = true; return res(list().length > 0); }
      var done = false;
      var finish = function () { if (!done) { done = true; voicesWaited = true; res(list().length > 0); } };
      try { s.addEventListener('voiceschanged', finish); } catch (e) { s.onvoiceschanged = finish; }
      setTimeout(finish, 1500);
    });
  }
  // On phones the first sentence must start inside a tap. Every tap until then plays a silent,
  // empty sentence, which unlocks speech for the rest of the visit.
  var touch = false;
  try { touch = ('ontouchstart' in window) || (navigator.maxTouchPoints || 0) > 0; } catch (e) {}
  function unlock() {
    unlockAudio();
    // computers allow speech after any click; only phones and tablets need the silent sentence
    if (unlocked || !s || !touch) return;
    try {
      if (s.speaking || s.pending) { unlocked = true; return; }
      var u = new SpeechSynthesisUtterance(' ');
      u.volume = 0;
      u.onstart = u.onend = function () { unlocked = true; };
      keep.push(u);
      s.speak(u);
    } catch (e) {}
  }

  // Recorded Dr. Sehat clips (Microsoft AI voices made at build time). One audio element is reused,
  // because iPhone Safari only lets an element play sound after it was first played inside a tap.
  var SILENT = 'data:audio/wav;base64,UklGRrQBAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YZABAACAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICA';
  var audio = null, audioUnlocked = false, audioJob = null;
  function el() {
    if (!audio) { try { audio = new Audio(); audio.preload = 'auto'; } catch (e) { audio = null; } }
    return audio;
  }
  function unlockAudio() {
    if (audioUnlocked || audioJob) return;
    var a = el();
    if (!a) return;
    audioUnlocked = true;
    try { a.src = SILENT; var p = a.play(); if (p && p.catch) p.catch(function () { audioUnlocked = false; }); } catch (e) { audioUnlocked = false; }
  }
  function stopAudio() {
    if (audioJob) { var j = audioJob; audioJob = null; j(false); }
    try { if (audio) audio.pause(); } catch (e) {}
  }
  // plays a clip and resolves true when it ends, false if it is missing or blocked
  function play(url) {
    stop();
    stopAudio();
    return new Promise(function (resolve) {
      var a = el();
      if (!a) return resolve(false);
      var started = false, done = false, t1 = null, t2 = null;
      function finish(ok) {
        if (done) return;
        done = true;
        clearTimeout(t1); clearTimeout(t2);
        a.onended = a.onerror = a.onplaying = null;
        if (audioJob === finish) audioJob = null;
        resolve(ok);
      }
      audioJob = finish;
      a.onplaying = function () { started = true; };
      a.onended = function () { finish(true); };
      a.onerror = function () { finish(false); };
      try {
        a.src = url;
        var p = a.play();
        if (p && p.catch) p.catch(function () { finish(false); });
      } catch (e) { finish(false); }
      t1 = setTimeout(function () { if (!started) { try { a.pause(); } catch (e) {} finish(false); } }, 6000);
      t2 = setTimeout(function () { finish(started); }, 60000);
    });
  }
  try {
    ['pointerup', 'touchend', 'click', 'keydown'].forEach(function (ev) {
      window.addEventListener(ev, unlock, true);
    });
  } catch (e) {}
  // only cancel when something is playing: on Android, cancel() on an idle engine can jam it
  function quiet() {
    try { if (s && (s.speaking || s.pending)) s.cancel(); } catch (e) {}
  }
  function stop() {
    if (current) { current.cancelled = true; current.finish(false); current = null; }
    quiet();
  }
  function speak(text, lang, rate) {
    return ready().then(function () {
      return new Promise(function (resolve) {
        if (!s || !text) return resolve(false);
        stop();
        stopAudio();
        var job = { cancelled: false, started: false, done: false, tries: 0 };
        current = job;
        var timers = [];
        function make() {
          var u = new SpeechSynthesisUtterance(text);
          u.lang = lang;
          var v = pick(lang);
          if (v) u.voice = v;
          u.rate = rate || 0.95;
          u.onstart = function () { job.started = true; unlocked = true; };
          u.onend = function () { if (job.u === u) job.finish(true); };
          u.onerror = function () {
            if (job.u !== u || job.retrying) return;
            // blocked (no tap yet) or cut off: give up on this sentence quickly so the app moves on
            job.finish(job.started);
          };
          keep.push(u);
          job.u = u;
          return u;
        }
        function say() {
          if (job.done) return;
          job.tries++;
          try { if (s.paused) s.resume(); } catch (e) {}
          s.speak(make());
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
          say();
          // some browsers never send "end": finish once the voice has been quiet for half a second
          var q = 0;
          job.poll = setInterval(function () {
            if (!job.started) return;
            q = (!s.speaking && !s.pending) ? q + 1 : 0;
            if (q >= 2) job.finish(true);
          }, 250);
        }, 120));
        // never started (voice still connecting, or dropped): try once more
        timers.push(setTimeout(function () {
          if (job.done || job.started) return;
          job.retrying = true;
          quiet();
          setTimeout(function () { job.retrying = false; say(); }, 200);
        }, 4000));
        // still silent after the retry: move on instead of keeping the screen waiting
        timers.push(setTimeout(function () { if (!job.started) job.finish(false); }, 8500));
        // hard limit so the app can never get stuck
        timers.push(setTimeout(function () { job.finish(job.started); }, 15000 + text.length * 110));
      });
    });
  }
  window.shTts = { ready: ready, speak: speak, stop: function () { stop(); stopAudio(); }, unlock: unlock, play: play };
})();
