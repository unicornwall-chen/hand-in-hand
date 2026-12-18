/* Hand in Hand Adventure - WebRTC (PeerJS) + QR Camera Scanner + Save Bridge */
(function () {
  "use strict";

  /* P21：iPhone 靜音模式下網頁聲音預設會被關掉；
     把聲音類型設成 playback（跟影片／音樂 App 一樣），靜音模式也能播放（iOS 17 / Safari 16.4 以上） */
  try {
    if (navigator.audioSession) navigator.audioSession.type = "playback";
  } catch (e) {}

  const PREFIX = "hiha-starlight-room-";
  const state = {
    peer: null,
    conn: null,
    isHost: false,
    roomCode: "",
    status: "idle", // idle, opening, waiting, connecting, connected, disconnected, error
    errorMsg: "",
    inbox: [],
    qrResult: "",
    qrActive: false,
    qrStream: null,
    attemptAt: 0
  };

  function pushEvent(type, payload) {
    state.inbox.push(JSON.stringify({ _sys: true, type: type, payload: payload || {} }));
  }

  function cleanupConn() {
    if (state.conn) {
      const old = state.conn;
      state.conn = null; // 先解除綁定，舊連線的 close 事件就不會再回報（P4）
      try { old.close(); } catch (e) {}
    }
  }

  function cleanupPeer() {
    cleanupConn();
    if (state.peer) {
      try { state.peer.destroy(); } catch (e) {}
      state.peer = null;
    }
    state.status = "idle";
  }

  function bindConn(conn) {
    state.conn = conn;
    conn.on("open", function () {
      if (state.conn !== conn) return;
      state.status = "connected";
      state.errorMsg = "";
      pushEvent("connected", { isHost: state.isHost, roomCode: state.roomCode });
    });
    conn.on("data", function (data) {
      if (state.conn !== conn) return;
      if (typeof data === "string") {
        state.inbox.push(data);
      } else {
        try { state.inbox.push(JSON.stringify(data)); } catch (e) {}
      }
    });
    conn.on("close", function () {
      if (state.conn !== conn) return;
      if (state.status === "connected" || state.status === "connecting") {
        state.status = "disconnected";
        pushEvent("disconnected", { reason: "close" });
      }
    });
    conn.on("error", function (err) {
      if (state.conn !== conn) return;
      state.errorMsg = String(err && err.message ? err.message : err);
      state.status = "disconnected";
      pushEvent("disconnected", { reason: state.errorMsg });
    });
  }

  function legacyCopy(txt) {
    try {
      const ta = document.createElement("textarea");
      ta.value = txt;
      ta.setAttribute("readonly", "");
      ta.style.cssText = "position:fixed;left:-9999px;top:0;";
      document.body.appendChild(ta);
      ta.select();
      const ok = document.execCommand("copy");
      document.body.removeChild(ta);
      return !!ok;
    } catch (e) {
      return false;
    }
  }

  function createPeer(id) {
    const opts = {
      debug: 0,
      config: {
        iceServers: [
          { urls: "stun:stun.l.google.com:19302" },
          { urls: "stun:stun1.l.google.com:19302" },
          { urls: "stun:stun.cloudflare.com:3478" }
        ]
      }
    };
    return id ? new window.Peer(id, opts) : new window.Peer(opts);
  }

  window.HIHANet = {
    getInitialRoomFromUrl: function () {
      try {
        const params = new URLSearchParams(window.location.search);
        const r = (params.get("room") || "").replace(/[^0-9]/g, "");
        return r.length === 4 ? r : "";
      } catch (e) {
        return "";
      }
    },

    getShareUrl: function (roomCode) {
      try {
        const u = new URL(window.location.href);
        u.searchParams.set("room", roomCode);
        return u.toString();
      } catch (e) {
        return "https://unicornwall-chen.github.io/hand-in-hand/?room=" + roomCode;
      }
    },

    copyText: function (txt) {
      try {
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(txt).catch(function () { legacyCopy(txt); });
          return true;
        }
      } catch (e) {}
      return legacyCopy(txt);
    },

    hostRoom: function (roomCode) {
      cleanupPeer();
      if (typeof window.Peer === "undefined") {
        state.status = "error";
        state.errorMsg = "WebRTC 模組載入失敗，請重新整理網頁。";
        pushEvent("error", { message: state.errorMsg });
        return false;
      }
      state.isHost = true;
      state.roomCode = String(roomCode);
      state.status = "opening";
      state.errorMsg = "";

      const peer = createPeer(PREFIX + state.roomCode);
      state.peer = peer;

      peer.on("open", function () {
        state.status = "waiting";
        pushEvent("room_ready", { roomCode: state.roomCode });
      });
      peer.on("connection", function (conn) {
        // 夥伴重新連線時舊連線可能還沒被瀏覽器判定斷開：改成以新連線取代舊連線
        cleanupConn();
        bindConn(conn);
      });
      peer.on("error", function (err) {
        const etype = err && err.type ? err.type : "";
        if (etype === "unavailable-id") {
          state.errorMsg = "房號使用中，正在自動換一個新房號…";
          pushEvent("room_taken", {});
        } else {
          state.errorMsg = "連線配對失敗：" + (err && err.message ? err.message : etype);
          state.status = "error";
          pushEvent("error", { message: state.errorMsg });
        }
      });
      peer.on("disconnected", function () {
        try { if (!peer.destroyed) peer.reconnect(); } catch (e) {}
      });
      return true;
    },

    joinRoom: function (roomCode) {
      cleanupPeer();
      if (typeof window.Peer === "undefined") {
        state.status = "error";
        state.errorMsg = "WebRTC 模組載入失敗，請重新整理網頁。";
        pushEvent("error", { message: state.errorMsg });
        return false;
      }
      state.isHost = false;
      state.roomCode = String(roomCode);
      state.status = "connecting";
      state.attemptAt = Date.now();
      state.errorMsg = "";

      const peer = createPeer(null);
      state.peer = peer;

      peer.on("open", function () {
        const conn = peer.connect(PREFIX + state.roomCode, { reliable: true });
        bindConn(conn);
      });
      peer.on("error", function (err) {
        const etype = err && err.type ? err.type : "";
        if (etype === "peer-unavailable") {
          state.errorMsg = "找不到房號 " + state.roomCode + "，請確認對方已建立房間！";
        } else {
          state.errorMsg = "加入房間失敗：" + (err && err.message ? err.message : etype);
        }
        state.status = "error";
        pushEvent("error", { message: state.errorMsg });
      });
      return true;
    },

    reconnect: function () {
      if (!state.roomCode) return false;
      if (state.isHost) {
        if (state.peer && !state.peer.destroyed) {
          try { state.peer.reconnect(); } catch (e) {}
          return true;
        }
        return this.hostRoom(state.roomCode);
      } else {
        // 上一次嘗試還在配對中（9 秒內）就不要砍掉重來（P4）
        if (state.status === "connecting" && Date.now() - state.attemptAt < 9000) return true;
        return this.joinRoom(state.roomCode);
      }
    },

    /* 心跳逾時：舊連線當作已失效（P5） */
    markStale: function () {
      cleanupConn();
      if (state.status === "connected") state.status = "disconnected";
    },

    send: function (jsonStr) {
      if (state.conn && state.conn.open) {
        try {
          state.conn.send(jsonStr);
          return true;
        } catch (e) {
          return false;
        }
      }
      return false;
    },

    pollMessages: function () {
      if (state.inbox.length === 0) return "";
      const batch = state.inbox.splice(0, state.inbox.length);
      return JSON.stringify(batch);
    },

    getStatus: function () {
      return state.status;
    },

    getError: function () {
      return state.errorMsg;
    },

    disconnect: function () {
      cleanupPeer();
    },

    /* In-browser Camera QR Scanner using jsQR */
    startQrScanner: function () {
      if (state.qrActive) return true;
      state.qrResult = "";
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        state.qrResult = "ERR:瀏覽器不支援相機掃碼，請直接用手機相機掃描或輸入 4 碼房號";
        return false;
      }
      state.qrActive = true;

      const overlay = document.createElement("div");
      overlay.id = "hiha-qr-overlay";
      overlay.style.cssText = "position:fixed;inset:0;z-index:99999;background:rgba(40,32,48,0.92);display:flex;flex-direction:column;align-items:center;justify-content:center;font-family:sans-serif;color:#FFF3D6;padding:20px;";

      const title = document.createElement("div");
      title.textContent = "請對準對方的房間 QR Code";
      title.style.cssText = "font-size:20px;font-weight:bold;margin-bottom:14px;";

      const video = document.createElement("video");
      video.setAttribute("playsinline", "true");
      video.style.cssText = "width:min(82vw,340px);height:min(82vw,340px);object-fit:cover;border-radius:20px;border:5px solid #F6C85F;background:#000;";

      const cancelBtn = document.createElement("button");
      cancelBtn.textContent = "取消掃描";
      cancelBtn.style.cssText = "margin-top:18px;padding:12px 32px;font-size:18px;font-weight:bold;border-radius:24px;border:3px solid #6B4A32;background:#F4A08C;color:#6B4A32;";

      const canvas = document.createElement("canvas");
      const ctx = canvas.getContext("2d");

      function stopScan(res) {
        state.qrActive = false;
        if (res) state.qrResult = res;
        if (state.qrStream) {
          state.qrStream.getTracks().forEach(function (t) { t.stop(); });
          state.qrStream = null;
        }
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
      }

      cancelBtn.onclick = function () { stopScan("CANCEL"); };
      overlay.appendChild(title);
      overlay.appendChild(video);
      overlay.appendChild(cancelBtn);
      document.body.appendChild(overlay);

      navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } })
        .then(function (stream) {
          if (!state.qrActive) {
            stream.getTracks().forEach(function (t) { t.stop(); });
            return;
          }
          state.qrStream = stream;
          video.srcObject = stream;
          video.play();

          function tick() {
            if (!state.qrActive) return;
            if (video.readyState === video.HAVE_ENOUGH_DATA && typeof window.jsQR === "function") {
              canvas.width = video.videoWidth;
              canvas.height = video.videoHeight;
              ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
              const imgData = ctx.getImageData(0, 0, canvas.width, canvas.height);
              const code = window.jsQR(imgData.data, imgData.width, imgData.height);
              if (code && code.data) {
                const m = String(code.data).match(/(?:room=|HIHA:|^)(\d{4})/);
                if (m && m[1]) {
                  stopScan(m[1]);
                  return;
                }
              }
            }
            requestAnimationFrame(tick);
          }
          requestAnimationFrame(tick);
        })
        .catch(function (err) {
          const inFrame = window.self !== window.top;
          stopScan(inFrame
            ? "ERR:嵌入頁面無法使用相機，請在新分頁開啟遊戲，或直接輸入 4 碼房號"
            : "ERR:無法開啟相機，請允許相機權限或直接輸入房碼");
        });
      return true;
    },

    pollQrResult: function () {
      const r = state.qrResult;
      state.qrResult = "";
      return r;
    },

    saveLocal: function (key, val) {
      try { localStorage.setItem("hiha_" + key, val); return true; } catch (e) { return false; }
    },

    loadLocal: function (key) {
      try { return localStorage.getItem("hiha_" + key) || ""; } catch (e) { return ""; }
    }
  };
})();
