// Aerial Assault co-op relay on Cloudflare Workers (free plan): one Durable Object per game
// room, using WebSocket hibernation so an idle lobby costs nothing. See relay_core.js for the
// protocol and README.md for deploying.
import { DurableObject } from "cloudflare:workers";
import { MAX_PLAYERS, newCode, validCode, newPeerId, route, msg } from "./relay_core.js";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const parts = url.pathname.split("/").filter((s) => s !== "");
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Aerial Assault co-op relay is running.\n", { status: 200 });
    }
    let code, role;
    if (parts.length === 1 && parts[0] === "host") {
      code = newCode();
      role = "host";
    } else if (parts.length === 2 && parts[0] === "join" && validCode(parts[1])) {
      code = parts[1];
      role = "join";
    } else {
      return new Response("not found", { status: 404 });
    }
    const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
    const headers = new Headers(request.headers);
    headers.set("X-Role", role);
    headers.set("X-Code", code);
    return stub.fetch(new Request(request.url, { headers }));
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    // keep-alive pings are answered without waking the room up
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  _sockets(except) {
    const out = new Map();
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === except) continue;
      const a = ws.deserializeAttachment();
      if (a && a.id) out.set(a.id, ws);
    }
    return out;
  }

  async fetch(request) {
    const role = request.headers.get("X-Role");
    const code = request.headers.get("X-Code");
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    this.ctx.acceptWebSocket(server);
    const others = this._sockets(server);
    const refuse = (why) => {
      server.send(msg({ t: "error", why }));
      server.close(4002, why);
    };
    if (role === "host") {
      if (others.has(1)) refuse("retry");
      else {
        server.serializeAttachment({ id: 1, code });
        server.send(msg({ t: "welcome", id: 1, code }));
      }
    } else if (!others.has(1)) {
      refuse("No game with that code. Check the code on the host's screen.");
    } else if (others.size >= MAX_PLAYERS) {
      refuse(`The game is full (${MAX_PLAYERS} pilots)`);
    } else {
      const id = newPeerId(new Set(others.keys()));
      server.serializeAttachment({ id, code });
      server.send(msg({ t: "welcome", id, code }));
      others.get(1).send(msg({ t: "join", id }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, message) {
    const me = ws.deserializeAttachment();
    if (!me || !me.id) return;
    const socks = this._sockets(null);
    if (typeof message === "string") {
      let m;
      try { m = JSON.parse(message); } catch { return; }
      if (me.id === 1 && m && m.t === "kick" && socks.has(m.id) && m.id !== 1) {
        const k = socks.get(m.id);
        k.serializeAttachment({ id: 0 });
        try { k.close(4001, "Removed by the host"); } catch {}
        ws.send(msg({ t: "leave", id: m.id }));
      }
      return;
    }
    const frames = route(me.id, message, [...socks.keys()]);
    for (const [to, frame] of frames) {
      try { socks.get(to).send(frame); } catch {}
    }
  }

  async webSocketClose(ws, code, reason) {
    this._left(ws);
    try { ws.close(1000, "bye"); } catch {}
  }

  async webSocketError(ws) {
    this._left(ws);
  }

  _left(ws) {
    const me = ws.deserializeAttachment();
    if (!me || !me.id) return;
    ws.serializeAttachment({ id: 0 });
    const socks = this._sockets(ws);
    if (me.id === 1) {
      for (const [, s] of socks) {
        s.serializeAttachment({ id: 0 });
        try { s.close(4000, "The host has left"); } catch {}
      }
    } else if (socks.has(1)) {
      try { socks.get(1).send(msg({ t: "leave", id: me.id })); } catch {}
    }
  }
}
