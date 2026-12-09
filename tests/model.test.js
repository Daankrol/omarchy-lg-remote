// node tests/model.test.js
const fs = require("fs"), vm = require("vm"), assert = require("assert")
const src = fs.readFileSync(__dirname + "/../Model.js", "utf8").replace(".pragma library", "")
const M = {}; vm.runInNewContext(src, M)

const s = M.parseState(JSON.stringify({ type: "state", state: "on", app: "netflix", volume: 59, muted: false,
  apps: [{ id: "com.webos.app.discovery", title: "Apps" }, { id: "netflix", title: "Netflix" }, { id: "cdp-30", title: "Plex" }],
  inputs: [{ id: "HDMI_4", label: "PS5", connected: true, appId: "com.webos.app.hdmi4" }], error: "" }))
assert.strictEqual(s.state, "on"); assert.strictEqual(s.volume, 59); assert.strictEqual(s.apps.length, 3)
assert.strictEqual(M.appTitle(s), "Netflix")
assert.strictEqual(M.appTitle(Object.assign({}, s, { app: "com.webos.app.hdmi4" })), "PS5")
assert.strictEqual(M.shortcuts(s.apps, 8).map(a => a.id).join(), "netflix,cdp-30")

assert.strictEqual(M.parseState("nope"), null)
assert.strictEqual(M.parseState('{"type":"state","state":"pwned"}'), null)
assert.strictEqual(M.parseState("x".repeat(70000)), null)
assert.strictEqual(M.parseState('{"type":"state","state":"off","volume":null}').volume, -1)

// Markup-shaped values never reach the UI.
const evil = M.parseState(JSON.stringify({ type: "state", state: "on", app: "<img src=x>", volume: 500,
  apps: [{ id: "a b", title: "x" }, { id: "ok", title: "<img src=\"https://e.invalid/t\">" }],
  inputs: [{ id: "HDMI_1", label: "<b>x</b>", appId: "<x>" }], error: "<img src=x>" }))
assert.strictEqual(evil.app, ""); assert.strictEqual(evil.volume, -1); assert.strictEqual(evil.apps.length, 1)
assert.ok(!/[<>]/.test(evil.apps[0].title)); assert.ok(!/[<>]/.test(evil.inputs[0].label))
assert.strictEqual(evil.inputs[0].appId, ""); assert.ok(!/[<>]/.test(evil.error))

assert.strictEqual(M.commandForKey(16777235, ""), "key UP")
assert.strictEqual(M.commandForKey(16777219, ""), "key BACK")
assert.strictEqual(M.commandForKey(0, "H"), "key HOME")
assert.strictEqual(M.commandForKey(0, "q"), "")
console.log("ok")
assert.strictEqual(M.parseState('{"type":"state","state":"on","apps":[{"id":"spotify-beehive","title":"Spotify: muziek en podcasts"}]}').apps[0].title, "Spotify")
console.log("ok titles")
assert.strictEqual(M.parsePairStep('{"step":"prompt"}').step, "prompt")
assert.strictEqual(M.parsePairStep('{"step":"connecting","ip":"<b>"}').ip, "")
assert.strictEqual(M.parsePairStep('{"step":"error","reason":"notfound"}').reason, "notfound")
assert.strictEqual(M.parsePairStep('{"step":"error","reason":"<img>"}').reason, "failed")
assert.strictEqual(M.parsePairStep('{"step":"rm -rf"}'), null)
console.log("ok pair")
