import http from 'node:http';
import { WebSocketServer, WebSocket } from 'ws';

const PORT = Number(process.env.PORT || 8787);
const HOST = process.env.HOST || '0.0.0.0';

/**
 * Room registry:
 * hostId -> Map<peerId, WebSocket>
 * peerId is "host" for the laptop host, or a client's device_id.
 */
const rooms = new Map();

function getRoom(hostId) {
  let room = rooms.get(hostId);
  if (!room) {
    room = new Map();
    rooms.set(hostId, room);
  }
  return room;
}

function sendJson(ws, data) {
  if (ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(data));
  }
}

function removePeer(hostId, peerId, ws) {
  const room = rooms.get(hostId);
  if (!room) return;
  if (room.get(peerId) !== ws) return;

  room.delete(peerId);
  console.log(`[signal] left room=${hostId.slice(0, 8)} peer=${peerId}`);

  // Notify remaining peers so they can react immediately during roaming
  for (const [otherId, otherWs] of room.entries()) {
    sendJson(otherWs, {
      type: 'peer_left',
      v: 1,
      host_id: hostId,
      peer_id: peerId,
    });
    void otherId;
  }

  if (room.size === 0) {
    rooms.delete(hostId);
  }
}

const server = http.createServer((req, res) => {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(
      JSON.stringify({
        ok: true,
        rooms: rooms.size,
        uptime_s: Math.floor(process.uptime()),
      }),
    );
    return;
  }

  res.writeHead(200, { 'Content-Type': 'text/plain' });
  res.end('UntouchDesk signaling server is running.\n');
});

const wss = new WebSocketServer({ server, path: '/ws' });

// Keep-alive ping to clean dead mobile sockets promptly after WiFi/cell switch
const heartbeat = setInterval(() => {
  for (const ws of wss.clients) {
    if (ws.isAlive === false) {
      ws.terminate();
      continue;
    }
    ws.isAlive = false;
    ws.ping();
  }
}, 15_000);

wss.on('close', () => clearInterval(heartbeat));

wss.on('connection', (ws, req) => {
  const url = new URL(req.url || '/ws', `http://${req.headers.host || 'localhost'}`);
  let registeredHostId = null;
  let registeredPeerId = null;

  ws.isAlive = true;
  ws.on('pong', () => {
    ws.isAlive = true;
  });

  function register(hostId, peerId) {
    if (!hostId || !peerId || typeof hostId !== 'string' || typeof peerId !== 'string') {
      sendJson(ws, { type: 'error', v: 1, message: 'Invalid host_id or peer_id' });
      return false;
    }

    if (hostId.length > 128 || peerId.length > 128) {
      sendJson(ws, { type: 'error', v: 1, message: 'Identifier too long' });
      return false;
    }

    // If re-registering same socket cleanly, remove old entry first
    if (registeredHostId && registeredPeerId && (registeredHostId !== hostId || registeredPeerId !== peerId)) {
      removePeer(registeredHostId, registeredPeerId, ws);
    }

    const room = getRoom(hostId);
    const existing = room.get(peerId);
    if (existing && existing !== ws) {
      // Seamless roaming: new socket replaces stale socket from previous WiFi/IP
      sendJson(existing, { type: 'replaced', v: 1, reason: 'new_connection' });
      existing.close(4000, 'replaced_by_new_connection');
    }

    registeredHostId = hostId;
    registeredPeerId = peerId;
    room.set(peerId, ws);

    const peers = [...room.keys()].filter((id) => id !== peerId);
    console.log(`[signal] joined room=${hostId.slice(0, 8)} peer=${peerId} peers=${peers.length}`);

    sendJson(ws, {
      type: 'joined',
      v: 1,
      host_id: hostId,
      peer_id: peerId,
      peers,
    });

    for (const [otherId, otherWs] of room.entries()) {
      if (otherId !== peerId) {
        sendJson(otherWs, {
          type: 'peer_joined',
          v: 1,
          host_id: hostId,
          peer_id: peerId,
        });
      }
    }
    return true;
  }

  // Optional query-param registration: /ws?host_id=...&peer_id=...
  const qHostId = url.searchParams.get('host_id');
  const qPeerId = url.searchParams.get('peer_id');
  if (qHostId && qPeerId) {
    register(qHostId, qPeerId);
  }

  ws.on('message', (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString('utf8'));
    } catch {
      sendJson(ws, { type: 'error', v: 1, message: 'Invalid JSON' });
      return;
    }

    if (!msg || typeof msg !== 'object') return;

    if (msg.type === 'register') {
      register(msg.host_id, msg.peer_id);
      return;
    }

    if (msg.type === 'ping') {
      sendJson(ws, { type: 'pong', v: 1, ts: msg.ts ?? Date.now() });
      return;
    }

    if (msg.type === 'relay') {
      if (!registeredHostId || !registeredPeerId) {
        sendJson(ws, { type: 'error', v: 1, message: 'Not registered' });
        return;
      }

      const targetId = msg.to;
      const room = rooms.get(registeredHostId);
      const targetWs = room?.get(targetId);

      if (!targetWs || targetWs.readyState !== WebSocket.OPEN) {
        sendJson(ws, {
          type: 'peer_offline',
          v: 1,
          host_id: registeredHostId,
          peer_id: targetId,
        });
        return;
      }

      // Forward opaque E2E-encrypted envelope untouched
      sendJson(targetWs, {
        type: 'relay',
        v: 1,
        host_id: registeredHostId,
        from: registeredPeerId,
        to: targetId,
        nonce: msg.nonce,
        ciphertext: msg.ciphertext,
        eph_pub: msg.eph_pub,
        kind: msg.kind,
      });
      return;
    }

    sendJson(ws, { type: 'error', v: 1, message: `Unknown type: ${msg.type}` });
  });

  ws.on('close', () => {
    if (registeredHostId && registeredPeerId) {
      removePeer(registeredHostId, registeredPeerId, ws);
    }
  });

  ws.on('error', (err) => {
    console.warn(`[signal] ws error: ${err.message}`);
  });
});

server.listen(PORT, HOST, () => {
  console.log(`UntouchDesk signaling server listening on ws://${HOST}:${PORT}/ws`);
});
