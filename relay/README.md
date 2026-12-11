# Co-op relay (internet play)

Phones on mobile data sit behind carrier NAT and cannot reach each other directly, so internet
co-op goes through this tiny relay. It only forwards bytes between the players of one game; the
host's phone still runs the battle. Protocol: `src/relay_core.js`. Game side:
`scripts/net/relay_peer.gd` (a Godot `MultiplayerPeer`), URL in `NetSession.RELAY_URL`.

- `src/worker.js` + `wrangler.toml`: Cloudflare Workers, one Durable Object per game room
  (Workers Free plan: about 7 hours of 4-pilot play a day; WebSocket hibernation keeps idle
  lobbies free). Deployed by `.github/workflows/relay.yml` on every change here, or by hand:
  `npm ci && npx wrangler deploy`.
- `node_server.js`: the same relay as a plain Node program, for a VPS or local tests:
  `npm ci && node node_server.js 8787`. `tools/coop_test.sh relay` uses it.

Game codes are 6 digits, made by the relay. A room ends when its host leaves.
