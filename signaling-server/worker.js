import { DurableObject } from 'cloudflare:workers';

/**
 * Cloudflare Workers + SQLite-backed Durable Objects signaling relay for UntouchDesk.
 * Uses the WebSocket Hibernation API so idle rooms cost near-zero duration and
 * stay compatible with the Workers Free plan.
 *
 * Zero video/audio passes through this worker — only small E2E-encrypted envelopes.
 */
export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === '/health') {
      return Response.json({ ok: true, runtime: 'cloudflare-workers' });
    }

    if (url.pathname === '/ws') {
      if (request.headers.get('Upgrade') !== 'websocket') {
        return new Response('Expected Upgrade: websocket', { status: 426 });
      }
      const hostId = url.searchParams.get('host_id');
      if (!hostId || hostId.length > 128) {
        return new Response('Missing or invalid host_id query parameter', { status: 400 });
      }
      const id = env.SIGNALING_ROOM.idFromName(hostId);
      const stub = env.SIGNALING_ROOM.get(id);
      return stub.fetch(request);
    }

    return new Response('UntouchDesk signaling worker is running.\n', { status: 200 });
  },
};

export class SignalingRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
  }

  _send(ws, obj) {
    try {
      ws.send(JSON.stringify(obj));
    } catch {
      // Ignore already-closed sockets
    }
  }

  _meta(ws) {
    try {
      return ws.deserializeAttachment() || {};
    } catch {
      return {};
    }
  }

  _findPeer(peerId) {
    for (const ws of this.ctx.getWebSockets()) {
      const m = this._meta(ws);
      if (m.peerId === peerId) return ws;
    }
    return null;
  }

  _register(ws, hostId, newPeerId) {
    if (!newPeerId || typeof newPeerId !== 'string' || newPeerId.length > 128) {
      this._send(ws, { type: 'error', v: 1, message: 'Invalid peer_id' });
      return;
    }

    // Idempotent guard: avoid emitting duplicate `joined` events that could
    // cause a client to send its one-time pair_token twice.
    if (this._meta(ws).peerId === newPeerId) {
      return;
    }

    // Replace stale socket if the same peer reconnects after switching WiFi/4G
    for (const other of this.ctx.getWebSockets()) {
      if (other !== ws && this._meta(other).peerId === newPeerId) {
        this._send(other, { type: 'replaced', v: 1, reason: 'new_connection' });
        try {
          other.close(4000, 'replaced_by_new_connection');
        } catch {
          // Ignore
        }
      }
    }

    ws.serializeAttachment({ hostId, peerId: newPeerId });

    const peers = [];
    for (const other of this.ctx.getWebSockets()) {
      const otherId = this._meta(other).peerId;
      if (other !== ws && otherId && otherId !== newPeerId) {
        peers.push(otherId);
        this._send(other, {
          type: 'peer_joined',
          v: 1,
          host_id: hostId,
          peer_id: newPeerId,
        });
      }
    }

    this._send(ws, {
      type: 'joined',
      v: 1,
      host_id: hostId,
      peer_id: newPeerId,
      peers,
    });
  }

  async fetch(request) {
    if (request.headers.get('Upgrade') !== 'websocket') {
      return new Response('Expected Upgrade: websocket', { status: 426 });
    }

    const url = new URL(request.url);
    const hostId = url.searchParams.get('host_id') || '';
    const initialPeerId = url.searchParams.get('peer_id') || '';

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);

    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ hostId, peerId: null });

    if (initialPeerId) {
      this._register(server, hostId, initialPeerId);
    }

    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, message) {
    if (typeof message !== 'string') return;
    let msg;
    try {
      msg = JSON.parse(message);
    } catch {
      this._send(ws, { type: 'error', v: 1, message: 'Invalid JSON' });
      return;
    }

    if (!msg || typeof msg !== 'object') return;
    const meta = this._meta(ws);
    const hostId = meta.hostId || msg.host_id || '';

    if (msg.type === 'register') {
      this._register(ws, hostId, msg.peer_id);
      return;
    }

    if (msg.type === 'ping') {
      this._send(ws, { type: 'pong', v: 1, ts: msg.ts ?? Date.now() });
      return;
    }

    if (msg.type === 'relay') {
      const fromId = meta.peerId;
      if (!fromId) {
        this._send(ws, { type: 'error', v: 1, message: 'Not registered' });
        return;
      }

      const target = this._findPeer(msg.to);
      if (!target) {
        this._send(ws, {
          type: 'peer_offline',
          v: 1,
          host_id: hostId,
          peer_id: msg.to,
        });
        return;
      }

      // Forward opaque E2E-encrypted envelope untouched
      this._send(target, {
        type: 'relay',
        v: 1,
        host_id: hostId,
        from: fromId,
        to: msg.to,
        nonce: msg.nonce,
        ciphertext: msg.ciphertext,
        eph_pub: msg.eph_pub,
        kind: msg.kind,
      });
    }
  }

  async webSocketClose(ws) {
    const meta = this._meta(ws);
    const peerId = meta.peerId;
    const hostId = meta.hostId || '';
    if (!peerId) return;

    // Only notify peer_left if no newer socket replaced this peerId
    for (const other of this.ctx.getWebSockets()) {
      const otherId = this._meta(other).peerId;
      if (other !== ws && otherId === peerId) {
        return;
      }
    }

    for (const other of this.ctx.getWebSockets()) {
      if (other !== ws) {
        this._send(other, {
          type: 'peer_left',
          v: 1,
          host_id: hostId,
          peer_id: peerId,
        });
      }
    }
  }

  async webSocketError(ws) {
    await this.webSocketClose(ws);
  }
}
