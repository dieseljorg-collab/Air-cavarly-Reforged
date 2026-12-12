// Checks a running relay end to end: a host opens a game, a player joins with the code, and a
// packet goes each way. Usage: node smoke_test.js wss://aerial-assault-relay.<you>.workers.dev
import WebSocket from "ws";

const url = (process.argv[2] || "ws://127.0.0.1:8787").replace(/\/$/, "");
const frame = (peer, text) => {
  const body = Buffer.from(text);
  const b = Buffer.alloc(9 + body.length);
  b.writeInt32LE(peer, 0); b[4] = 0; b.writeUInt32LE(body.length, 5); body.copy(b, 9);
  return b;
};
const read = (b) => ({ peer: b.readInt32LE(0), text: b.subarray(9, 9 + b.readUInt32LE(5)).toString() });
const next = (ws, want) => new Promise((ok, bad) => {
  const t = setTimeout(() => bad(new Error("timeout waiting for " + want)), 10000);
  ws.once("message", (d, bin) => { clearTimeout(t); ok(bin ? read(d) : JSON.parse(d.toString())); });
});
const open = (path) => new Promise((ok, bad) => {
  const ws = new WebSocket(url + path);
  const first = next(ws, "welcome on " + path);
  ws.once("error", bad);
  ws.once("open", () => ok({ ws, first }));
});

const t0 = Date.now();
const host = await open("/host");
const hw = await host.first;
if (hw.t !== "welcome" || hw.id !== 1 || !/^\d{6}$/.test(hw.code)) throw new Error("bad host welcome " + JSON.stringify(hw));
console.log("host got code", hw.code);
const bad = await open("/join/000000".replace("000000", hw.code === "000000" ? "111111" : "000000"));
const bw = await bad.first;
if (bw.t !== "error") throw new Error("wrong code was not refused");
console.log("wrong code refused:", bw.why);
const joinedMsg = next(host.ws, "join notice");
const pl = await open("/join/" + hw.code);
const pw = await pl.first;
const jn = await joinedMsg;
if (pw.t !== "welcome" || jn.t !== "join" || jn.id !== pw.id) throw new Error("join failed");
console.log("player joined as", pw.id);
const toHost = next(host.ws, "packet at host");
pl.ws.send(frame(1, "hello host"));
const a = await toHost;
if (a.peer !== pw.id || a.text !== "hello host") throw new Error("player->host packet wrong");
const toPl = next(pl.ws, "packet at player");
const sent = Date.now();
host.ws.send(frame(0, "hello pilots"));
const b = await toPl;
if (b.peer !== 1 || b.text !== "hello pilots") throw new Error("host->player packet wrong");
console.log(`packets both ways OK (one trip ${Date.now() - sent} ms, all ${Date.now() - t0} ms)`);
const closed = new Promise((ok) => pl.ws.once("close", (code, why) => ok(why.toString())));
host.ws.close();
console.log("host left, player told:", await closed);
process.exit(0);
