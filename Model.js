.pragma library

// Parsing for the LG remote widget, kept free of QML so it can be tested with
// plain node (tests/model.test.js).

var STATES = ["connecting", "on", "off", "standby", "screenoff", "waking", "unpaired"]

function clip(value, max) {
  return typeof value === "string" ? value.slice(0, max) : ""
}

// Text from the TV goes into plain-text sinks only, but strip anything
// markup-shaped anyway so it is safe in tooltips and notifications too.
function plain(value, max) {
  return clip(value, max).replace(/[<>&\u0000-\u001f]/g, "")
}

function empty() {
  return { state: "unknown", app: "", volume: -1, muted: false, apps: [], inputs: [], error: "" }
}

// One `tvctl serve` JSON line into a checked state object, or null.
function parseState(text) {
  if (typeof text !== "string" || text.length > 65536) return null
  var raw
  try { raw = JSON.parse(text.trim()) } catch (e) { return null }
  if (!raw || typeof raw !== "object" || raw.type !== "state" || STATES.indexOf(raw.state) < 0) return null
  var out = empty()
  out.state = raw.state
  out.app = /^[A-Za-z0-9._-]{1,120}$/.test(raw.app || "") ? raw.app : ""
  var v = Number(raw.volume)
  out.volume = raw.volume !== null && isFinite(v) && v >= 0 && v <= 100 ? Math.round(v) : -1
  out.muted = raw.muted === true
  out.error = plain(raw.error, 200)
  if (Array.isArray(raw.apps)) {
    for (var i = 0; i < raw.apps.length && out.apps.length < 60; i++) {
      var a = raw.apps[i]
      if (a && /^[A-Za-z0-9._-]{1,120}$/.test(a.id || "")) out.apps.push({ id: a.id, title: plain(String(a.title || "").split(/: | - /)[0], 40) || a.id })
    }
  }
  if (Array.isArray(raw.inputs)) {
    for (var j = 0; j < raw.inputs.length && out.inputs.length < 12; j++) {
      var d = raw.inputs[j]
      if (d && /^[A-Za-z0-9_]{1,40}$/.test(d.id || "")) {
        out.inputs.push({ id: d.id, label: plain(d.label, 30) || d.id, connected: d.connected === true,
                          appId: /^[A-Za-z0-9._-]{1,120}$/.test(d.appId || "") ? d.appId : "" })
      }
    }
  }
  return out
}

// Launcher entries worth a button: drop the system tiles.
var HIDDEN = /^com\.webos\.app\.(discovery|sportsteamsettings|homeconnect|lifeonscreen|mediadiscovery|lgchannels|livetv|tvguide|notificationcenter|self-diagnosis|ism)/

function shortcuts(apps, max) {
  var out = []
  for (var i = 0; i < apps.length && out.length < max; i++) if (!HIDDEN.test(apps[i].id)) out.push(apps[i])
  return out
}

// Friendly name of what is on screen.
function appTitle(state) {
  if (!state.app) return ""
  for (var i = 0; i < state.inputs.length; i++) if (state.inputs[i].appId === state.app) return state.inputs[i].label
  for (var j = 0; j < state.apps.length; j++) if (state.apps[j].id === state.app) return state.apps[j].title
  if (state.app === "com.webos.chromecast") return "Chromecast"
  if (state.app === "com.webos.app.home") return ""
  return state.app.split(".").pop()
}

// A key press in the panel to a tvctl command, or "".
// key: Qt key code; text: the typed text. Codes are Qt.Key_* values.
var KEYS = {
  16777235: "key UP", 16777237: "key DOWN", 16777234: "key LEFT", 16777236: "key RIGHT",
  16777220: "key ENTER", 16777221: "key ENTER", 16777219: "key BACK"
}
var TEXT = {
  "h": "key HOME", "m": "mute", "+": "volume up", "=": "volume up", "-": "volume down",
  "s": "key MENU", "i": "key INFO", ",": "key REWIND", ".": "key FASTFORWARD", "p": "key PLAY", "k": "key PAUSE",
  "0": "key 0", "1": "key 1", "2": "key 2", "3": "key 3", "4": "key 4", "5": "key 5", "6": "key 6", "7": "key 7", "8": "key 8", "9": "key 9"
}

function commandForKey(key, text) {
  if (KEYS[key]) return KEYS[key]
  var t = typeof text === "string" ? text.toLowerCase() : ""
  return TEXT[t] || ""
}

// One `tvctl pair --progress` JSON line into { step, ip }, or null.
var PAIR_STEPS = ["searching", "connecting", "prompt", "paired", "error"]
function parsePairStep(text) {
  if (typeof text !== "string" || text.length > 4096) return null
  var raw
  try { raw = JSON.parse(text.trim()) } catch (e) { return null }
  if (!raw || PAIR_STEPS.indexOf(raw.step) < 0) return null
  var ip = /^[0-9.]{7,15}$/.test(raw.ip || "") ? raw.ip : ""
  return { step: raw.step, ip: ip, reason: raw.reason === "notfound" ? "notfound" : (raw.step === "error" ? "failed" : "") }
}
