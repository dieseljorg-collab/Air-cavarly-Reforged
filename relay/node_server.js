// Aerial Assault co-op relay as a plain Node program, for a VPS or for local tests:
//   npm install && node node_server.js [port]       (default port 8787)
// Same protocol and rules as the Cloudflare Worker (see src/relay_core.js).
import { WebSocketServer } from "ws";
import { MAX_PLAYERS, newCode, validCode, newPeerId, route, msg } from "./src/relay_core.js";

const port = Number(process.argv[2] || process.env.PORT || 8787);
const rooms = new Map();               // code -> Map(id -> ws)
const wss = new WebSocketServer({ port, maxPayload: 1 << 20 });

wss.on("connection", (ws, req) => {
  const parts = new URL(req.url, "http://x").pathname.split("/").filter((s) => s !== "");
  const refuse = (why) => { ws.send(msg({ t: "error", why })); ws.close(4002, why); };
  let code, id;
  if (parts.length === 1 && parts[0] === "host") {
    do { code = newCode(); } while (rooms.has(code));
    id = 1;
    rooms.set(code, new Map([[1, ws]]));
  } else if (parts.length === 2 && parts[0] === "join" && validCode(parts[1])) {
    code = parts[1];
    const room = rooms.get(code);
    if (!room) return refuse("No game with that code. Check the code on the host's screen.");
    if (room.size >= MAX_PLAYERS) return refuse(`The game is full (${MAX_PLAYERS} pilots)`);
    id = newPeerId(new Set(room.keys()));
    room.set(id, ws);
    room.get(1).send(msg({ t: "join", id }));
  } else {
    return ws.close(4004, "not found");
  }
  ws.send(msg({ t: "welcome", id, code }));

  ws.on("message", (data, isBinary) => {
    const room = rooms.get(code);
    if (!room || room.get(id) !== ws) return;
    if (!isBinary) {
      const text = data.toString();
      if (text === "ping") return ws.send("pong");
      let m;
      try { m = JSON.parse(text); } catch { return; }
      if (id === 1 && m && m.t === "kick" && m.id !== 1 && room.has(m.id)) {
        const k = room.get(m.id);
        room.delete(m.id);
        k.close(4001, "Removed by the host");
        ws.send(msg({ t: "leave", id: m.id }));
      }
      return;
    }
    for (const [to, frame] of route(id, data, [...room.keys()])) room.get(to)?.send(frame);
  });

  ws.on("close", () => {
    const room = rooms.get(code);
    if (!room || room.get(id) !== ws) return;
    room.delete(id);
    if (id === 1) {
      rooms.delete(code);
      for (const [, s] of room) s.close(4000, "The host has left");
    } else {
      room.get(1)?.send(msg({ t: "leave", id }));
    }
  });
});

console.log(`relay listening on ${port}`);
