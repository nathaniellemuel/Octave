(function() {
  if (window.__octave) return;

  try {
    Object.defineProperty(document, 'hidden', {
      configurable: true,
      get: function() { return false; }
    });
    Object.defineProperty(document, 'visibilityState', {
      configurable: true,
      get: function() { return 'visible'; }
    });
    document.hasFocus = function() { return true; };
  } catch (e) {}

  try {
    if (navigator.mediaSession && typeof navigator.mediaSession.setActionHandler === 'function') {
      navigator.mediaSession.setActionHandler = function() {};
    }
  } catch (e) {}

  window.__octaveAllowJsPause = false;
  window.__octaveUserMuted = false;

  var origMediaPause = HTMLMediaElement.prototype.pause;
  try {
    HTMLMediaElement.prototype.pause = function() {
      var want = window.__octaveWant;
      if (!window.__octaveAllowJsPause && want && want.wantPlay && !this.ended && !isAdShowing()) {
        return;
      }
      return origMediaPause.apply(this, arguments);
    };
  } catch (e) {}

  ['visibilitychange', 'webkitvisibilitychange', 'pagehide', 'freeze'].forEach(function(evt) {
    document.addEventListener(evt, function(e) {
      e.stopImmediatePropagation();
    }, true);
    window.addEventListener(evt, function(e) {
      e.stopImmediatePropagation();
    }, true);
  });

  function send(type, data) {
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('octave', JSON.stringify({
          type: type,
          data: data || {}
        }));
      }
    } catch (e) {}
  }

  function stripAds(obj) {
    if (!obj || typeof obj !== 'object') return obj;
    try {
      delete obj.adPlacements;
      delete obj.playerAds;
      delete obj.adSlots;
      delete obj.adBreakHeartbeatParams;
      if (obj.playerResponse && typeof obj.playerResponse === 'object') {
        delete obj.playerResponse.adPlacements;
        delete obj.playerResponse.playerAds;
        delete obj.playerResponse.adSlots;
        delete obj.playerResponse.adBreakHeartbeatParams;
      }
    } catch (e) {}
    return obj;
  }

  function isAdUrl(url) {
    if (typeof url !== 'string') return false;
    return (
      url.indexOf('doubleclick.net') !== -1 ||
      url.indexOf('googlesyndication.com') !== -1 ||
      url.indexOf('googleadservices.com') !== -1 ||
      url.indexOf('/pagead/') !== -1 ||
      url.indexOf('/api/stats/ads') !== -1 ||
      url.indexOf('/ptracking') !== -1 ||
      url.indexOf('/youtubei/v1/ad_break') !== -1
    );
  }

  try {
    var _ipr = window.ytInitialPlayerResponse;
    if (_ipr) stripAds(_ipr);
    Object.defineProperty(window, 'ytInitialPlayerResponse', {
      configurable: true,
      get: function() { return _ipr; },
      set: function(v) {
        stripAds(v);
        _ipr = v;
      }
    });
  } catch (e) {}

  function getMoviePlayer() {
    return document.getElementById('movie_player');
  }

  function getVideo() {
    return document.querySelector('video');
  }

  function getCurrentVideoId() {
    try {
      var mp = getMoviePlayer();
      if (mp && typeof mp.getVideoData === 'function') {
        var vd = mp.getVideoData();
        if (vd && vd.video_id) return vd.video_id;
      }
    } catch (e) {}
    try {
      var params = new URLSearchParams(window.location.search);
      var v = params.get('v');
      if (v) return v;
    } catch (e) {}
    return '';
  }

  function isAdShowing() {
    var mp = getMoviePlayer();
    if (!mp) return false;
    return mp.classList.contains('ad-showing') || mp.classList.contains('ad-interrupting');
  }

  var lastStateSent = 0;
  var attachedVideo = null;
  var observedPlayer = null;
  var wasAd = false;
  var qualitySetForId = '';
  var readySent = false;
  var reportedStreams = {};

  function reportAudioUrl(rawUrl) {
    try {
      if (typeof rawUrl !== 'string') return;
      if (rawUrl.indexOf('googlevideo.com/videoplayback') === -1) return;
      if (rawUrl.indexOf('mime=audio') === -1 && rawUrl.indexOf('mime%3Daudio') === -1) return;
      if (rawUrl.indexOf('ump=1') !== -1) return;

      var u = new URL(rawUrl);
      var mime = u.searchParams.get('mime') || '';
      if (mime.indexOf('audio/') !== 0) return;
      var clen = parseInt(u.searchParams.get('clen') || '0', 10) || 0;
      var itag = u.searchParams.get('itag') || '';
      var vid = getCurrentVideoId();
      if (!vid) return;

      var dedupeKey = vid + ':' + itag + ':' + clen;
      if (reportedStreams[dedupeKey]) return;
      reportedStreams[dedupeKey] = true;

      send('audioStream', {
        videoId: vid,
        url: rawUrl,
        mime: mime,
        clen: clen
      });
    } catch (e) {}
  }

  try {
    if (typeof window.fetch === 'function') {
      var origFetch = window.fetch;
      window.fetch = function(input, init) {
        var url = '';
        try {
          url = typeof input === 'string' ? input : (input && input.url) || '';
          if (url) {
            if (isAdUrl(url)) {
              return Promise.resolve(new Response('', { status: 204 }));
            }
            reportAudioUrl(url);
          }
        } catch (e) {}

        var p = origFetch.apply(this, arguments);
        if (url && url.indexOf('/youtubei/v1/player') !== -1) {
          return p.then(function(resp) {
            try {
              var clone = resp.clone();
              return clone.text().then(function(text) {
                try {
                  var json = JSON.parse(text);
                  stripAds(json);
                  return new Response(JSON.stringify(json), {
                    status: resp.status,
                    statusText: resp.statusText,
                    headers: resp.headers
                  });
                } catch (e) {
                  return resp;
                }
              }).catch(function() { return resp; });
            } catch (e) {
              return resp;
            }
          });
        }
        return p;
      };
    }
  } catch (e) {}

  try {
    if (window.XMLHttpRequest && window.XMLHttpRequest.prototype) {
      var origOpen = window.XMLHttpRequest.prototype.open;
      var origSend = window.XMLHttpRequest.prototype.send;
      var respTextDesc = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, 'responseText');
      var respDesc = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, 'response');

      window.XMLHttpRequest.prototype.open = function(method, url) {
        try {
          if (typeof url === 'string') {
            this.__octaveIsAd = isAdUrl(url);
            this.__octaveIsPlayer = url.indexOf('/youtubei/v1/player') !== -1;
            reportAudioUrl(url);
          }
        } catch (e) {}
        return origOpen.apply(this, arguments);
      };

      window.XMLHttpRequest.prototype.send = function() {
        if (this.__octaveIsAd) {
          return;
        }
        if (this.__octaveIsPlayer && respTextDesc && respTextDesc.get) {
          try {
            var xhr = this;
            var cachedClean = null;
            Object.defineProperty(xhr, 'responseText', {
              configurable: true,
              get: function() {
                var raw = respTextDesc.get.call(xhr);
                if (xhr.readyState !== 4 || typeof raw !== 'string') return raw;
                if (cachedClean !== null) return cachedClean;
                try {
                  var parsed = JSON.parse(raw);
                  stripAds(parsed);
                  cachedClean = JSON.stringify(parsed);
                  return cachedClean;
                } catch (e) {
                  return raw;
                }
              }
            });
            if (respDesc && respDesc.get) {
              Object.defineProperty(xhr, 'response', {
                configurable: true,
                get: function() {
                  var raw = respDesc.get.call(xhr);
                  if (xhr.readyState !== 4) return raw;
                  if (typeof raw === 'string') {
                    return xhr.responseText;
                  }
                  if (raw && typeof raw === 'object') {
                    stripAds(raw);
                  }
                  return raw;
                }
              });
            }
          } catch (e) {}
        }
        return origSend.apply(this, arguments);
      };
    }
  } catch (e) {}

  function emitState(force) {
    var now = Date.now();
    if (!force && now - lastStateSent < 450) return;
    lastStateSent = now;

    var video = getVideo();
    var ad = isAdShowing();
    var videoId = getCurrentVideoId();
    if (!video) {
      send('state', {
        videoId: videoId,
        position: 0,
        duration: 0,
        playing: false,
        buffering: false,
        ended: false,
        ad: ad
      });
      return;
    }

    var dur = isFinite(video.duration) ? video.duration : 0;
    var pos = isFinite(video.currentTime) ? video.currentTime : 0;
    var buffering = !video.paused && !video.ended && video.readyState < 3;

    send('state', {
      videoId: videoId,
      position: pos,
      duration: dur,
      playing: !video.paused && !video.ended,
      buffering: buffering,
      ended: !!video.ended,
      ad: ad
    });
  }

  function handleAds(video) {
    var ad = isAdShowing();
    if (ad) {
      wasAd = true;
      if (video) {
        video.muted = true;
        try { video.playbackRate = 16; } catch (e) {}
        if (isFinite(video.duration) && video.duration > 0 && video.currentTime < video.duration - 0.05) {
          try { video.currentTime = video.duration; } catch (e) {}
        }
      }
      var skipSelectors = [
        '.ytp-ad-skip-button',
        '.ytp-ad-skip-button-modern',
        '.ytp-skip-ad-button',
        '.ytp-ad-skip-button-slot button',
        'button[class*="skip"]'
      ];
      for (var i = 0; i < skipSelectors.length; i++) {
        var btn = document.querySelector(skipSelectors[i]);
        if (btn) {
          try { btn.click(); } catch (e) {}
        }
      }
    } else if (wasAd) {
      wasAd = false;
      if (video) {
        try { video.playbackRate = 1; } catch (e) {}
        video.muted = !!window.__octaveUserMuted;
      }
      emitState(true);
    }
  }

  function attachPlayerObserver() {
    var mp = getMoviePlayer();
    if (!mp || mp === observedPlayer) return;
    observedPlayer = mp;
    try {
      var obs = new MutationObserver(function() {
        handleAds(getVideo());
      });
      obs.observe(mp, { attributes: true, attributeFilter: ['class'] });
    } catch (e) {}
  }

  function attachVideoListeners(video) {
    if (!video || video === attachedVideo) return;
    attachedVideo = video;

    var events = ['play', 'pause', 'ended', 'waiting', 'stalled', 'playing', 'loadedmetadata'];
    events.forEach(function(ev) {
      video.addEventListener(ev, function() {
        if (ev === 'play' || ev === 'playing') {
          if (window.__octaveWant && video.currentTime > 0.25) {
            window.__octaveWant.hasStarted = true;
          }
        } else if (ev === 'pause') {
          if (window.__octaveWant && window.__octaveWant.hasStarted) {
            window.__octaveWant.wantPlay = false;
          }
        } else if (ev === 'loadedmetadata') {
          var want = window.__octaveWant;
          if (want && want.wantPlay && !want.hasStarted) {
            try {
              var p = video.play();
              if (p && typeof p.catch === 'function') p.catch(function() {});
            } catch (e) {}
          }
          video.muted = !!window.__octaveUserMuted;
        }
        handleAds(video);
        emitState(true);
      });
    });
  }

  var readyTimer = setInterval(function() {
    if (readySent) {
      clearInterval(readyTimer);
      return;
    }
    try {
      if (window.ytcfg && typeof window.ytcfg.get === 'function' && window.ytcfg.get('INNERTUBE_CONTEXT')) {
        readySent = true;
        clearInterval(readyTimer);
        send('ready', {});
      }
    } catch (e) {}
  }, 250);

  setInterval(function() {
    attachPlayerObserver();
    var video = getVideo();
    if (video) {
      handleAds(video);
    }
  }, 350);

  var lastWatchId = '';
  var lastWatchPos = -1;
  var stallStartMs = 0;
  var stallNudged = false;
  var stallReloads = 0;

  setInterval(function() {
    var video = getVideo();
    if (video) {
      attachVideoListeners(video);

      var want = window.__octaveWant;
      var curId = getCurrentVideoId();
      if (curId !== lastWatchId) {
        lastWatchId = curId;
        lastWatchPos = -1;
        stallStartMs = 0;
        stallNudged = false;
        stallReloads = 0;
      }

      if (want && !video.paused && !video.ended && video.currentTime > 0.25) {
        if (!want.id || curId === want.id) {
          want.hasStarted = true;
        }
      }
      if (want && want.wantPlay && !want.hasStarted && video.paused && !video.ended && video.readyState >= 2) {
        if (!want.id || curId === want.id) {
          try {
            var p = video.play();
            if (p && typeof p.catch === 'function') p.catch(function() {});
          } catch (e) {}
        }
      }

      if (want && want.wantPlay && !video.paused && !video.ended && !isAdShowing()) {
        if (isFinite(video.currentTime) && Math.abs(video.currentTime - lastWatchPos) > 0.15) {
          lastWatchPos = video.currentTime;
          stallStartMs = 0;
          stallNudged = false;
        } else if (isFinite(video.currentTime) && video.currentTime > 0.5) {
          if (stallStartMs === 0) {
            stallStartMs = Date.now();
          }
          var elapsed = Date.now() - stallStartMs;
          if (elapsed >= 5000 && !stallNudged) {
            stallNudged = true;
            try {
              video.currentTime = Math.max(0, video.currentTime - 0.15);
              var np = video.play();
              if (np && typeof np.catch === 'function') np.catch(function() {});
            } catch (e) {}
          } else if (elapsed >= 10000 && stallReloads < 2 && curId) {
            stallReloads++;
            stallStartMs = 0;
            stallNudged = false;
            var mp = getMoviePlayer();
            if (mp && typeof mp.loadVideoById === 'function') {
              try {
                mp.loadVideoById({
                  videoId: curId,
                  startSeconds: Math.floor(video.currentTime)
                });
              } catch (e) {}
            }
          }
        }
      } else {
        stallStartMs = 0;
        stallNudged = false;
      }

      if (!video.paused || isAdShowing()) {
        emitState(false);
      }
    }
  }, 500);

  window.__octave = {
    api: async function(endpoint, body) {
      var ctx = window.ytcfg && typeof window.ytcfg.get === 'function'
        ? window.ytcfg.get('INNERTUBE_CONTEXT')
        : null;
      if (!ctx) {
        throw new Error('INNERTUBE_CONTEXT not ready');
      }
      var clonedCtx = JSON.parse(JSON.stringify(ctx));
      if (clonedCtx && clonedCtx.client) {
        clonedCtx.client.hl = 'en';
      }
      var payload = Object.assign({ context: clonedCtx }, body || {});
      var resp = await fetch('/youtubei/v1/' + endpoint + '?prettyPrint=false', {
        method: 'POST',
        credentials: 'include',
        headers: {
          'Content-Type': 'application/json'
        },
        body: JSON.stringify(payload)
      });
      if (!resp.ok) {
        throw new Error('HTTP ' + resp.status + ' on ' + endpoint);
      }
      return await resp.text();
    },

    play: function(videoId) {
      window.__octaveWant = { id: videoId, wantPlay: true, hasStarted: false };
      var mp = getMoviePlayer();
      if (mp && typeof mp.loadVideoById === 'function') {
        try {
          mp.loadVideoById(videoId);
          return true;
        } catch (e) {}
      }
      window.location.href = 'https://music.youtube.com/watch?v=' + encodeURIComponent(videoId);
      return true;
    },

    pause: function() {
      window.__octaveWant = { id: getCurrentVideoId(), wantPlay: false, hasStarted: true };
      var video = getVideo();
      if (video) {
        window.__octaveAllowJsPause = true;
        try { origMediaPause.call(video); } catch (e) {}
        window.__octaveAllowJsPause = false;
      }
      emitState(true);
    },

    setMuted: function(muted) {
      window.__octaveUserMuted = !!muted;
      var video = getVideo();
      if (video && !isAdShowing()) {
        try { video.muted = !!muted; } catch (e) {}
      }
    },

    resume: function() {
      window.__octaveWant = { id: getCurrentVideoId(), wantPlay: true, hasStarted: true };
      var video = getVideo();
      if (video) {
        try {
          var p = video.play();
          if (p && typeof p.catch === 'function') p.catch(function() {});
        } catch (e) {}
      }
      emitState(true);
    },

    seek: function(seconds) {
      var video = getVideo();
      if (video && isFinite(seconds)) {
        try {
          video.currentTime = Math.max(0, seconds);
        } catch (e) {}
      }
      emitState(true);
    }
  };
})();
