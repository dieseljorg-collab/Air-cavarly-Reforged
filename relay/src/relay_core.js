// Aerial Assault co-op relay: routing rules shared by the Cloudflare Worker (worker.js) and the
// plain Node server (node_server.js). No game logic here: the relay only forwards bytes between
// the players of one game ("room"), so the host's phone still runs the battle.
//
// A room has one host (peer id 1) and up to MAX_PLAYERS - 1 others (random ids). Phones connect
// with a WebSocket:
//   GET /host           -> a new room; the server picks a 6-digit code
//   GET /join/<code>    -> join that room
// Server -> phone, text (JSON):
//   {"t":"welcome","id":<your id>,"code":"123456"}
//   {"t":"join","id":N} / {"t":"leave","id":N}         (host only)
//   {"t":"error","why":"..."}                          (then the socket closes)
// Phone -> server, text: "ping" (answered "pong"), {"t":"kick","id":N} (host only).
// Binary frames, both ways, carry one or more records:
//   int32 LE peer, uint8 channel/mode, uint32 LE length, <length> bytes
// Phone -> server, peer is the destination (1 = host; from the host, 0 = everyone, -N = everyone
// but N). Server -> phone, peer is who sent it. Players other than the host may only send to it.

export const MAX_PLAYERS = 4;
export const MAX_FRAME = 1 << 20;       // a phone never needs to send more than this at once
export const HEADER = 9;

export function newCode() {
  return String(Math.floor(Math.random() * 1000000)).padStart(6, "0");
}

export function validCode(code) {
  return typeof code === "string" && /^[0-9]{6}$/.test(code);
}

export function newPeerId(used) {
  for (;;) {
    const id = 2 + Math.floor(Math.random() * 0x7ffffff0);
    if (!used.has(id)) return id;
  }
}

// Split one frame from `from` into per-recipient frames.
// `peers`: array of ids in the room. `hostId`: 1. Returns Map(recipient id -> Uint8Array).
export function route(from, data, peers) {
  const out = new Map();
  const bytes = data instanceof Uint8Array ? data : new Uint8Array(data);
  if (bytes.length > MAX_FRAME) return out;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const parts = new Map();          // recipient -> array of [mode, Uint8Array]
  let at = 0;
  while (at + HEADER <= bytes.length) {
    let to = view.getInt32(at, true);
    const mode = bytes[at + 4];
    const len = view.getUint32(at + 5, true);
    at += HEADER;
    if (at + len > bytes.length) break;         // cut short: ignore the rest
    const body = bytes.subarray(at, at + len);
    at += len;
    let targets;
    if (from !== 1) {
      targets = [1];                          // players only talk to the host
    } else if (to === 0) {
      targets = peers.filter((p) => p !== from);
    } else if (to < 0) {
      targets = peers.filter((p) => p !== from && p !== -to);
    } else {
      targets = peers.includes(to) && to !== from ? [to] : [];
    }
    for (const t of targets) {
      if (!peers.includes(t)) continue;
      if (!parts.has(t)) parts.set(t, []);
      parts.get(t).push([mode, body]);
    }
  }
  for (const [t, list] of parts) {
    let size = 0;
    for (const [, b] of list) size += HEADER + b.length;
    const frame = new Uint8Array(size);
    const fv = new DataView(frame.buffer);
    let p = 0;
    for (const [mode, b] of list) {
      fv.setInt32(p, from, true);
      frame[p + 4] = mode;
      fv.setUint32(p + 5, b.length, true);
      frame.set(b, p + HEADER);
      p += HEADER + b.length;
    }
    out.set(t, frame);
  }
  return out;
}

export function msg(obj) {
  return JSON.stringify(obj);
}
