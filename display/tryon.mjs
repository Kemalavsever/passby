import { flareKey, renderFlare } from './flare.mjs';
import { apiKey, renderFit } from './fashn.mjs';
import { randomUUID } from 'node:crypto';

const bottom = new Set(['trousers', 'denim', 'skirt']);
const full = new Set(['dress', 'suit']);

export function createTryOn({ sessions, mirrorView, broadcast, touch, readBody, sendJSON, isLocal, isTV }) {
  let job;
  let heartbeat = 0;

  function update(session, state) {
    session.fitState = state;
    broadcast(session.storeId, { type: 'fit', state });
  }

  function finish(current, image) {
    if (job !== current) return;
    clearTimeout(current.timeout);
    current.controller.abort();
    job = null;
    const session = current.session;
    if (!sessions.has(session.id) || !session.mirror.on) return;
    session.fitImage = image;
    update(session, image ? 'ready' : 'failed');
    touch(session);
  }

  async function capture(current) {
    const { session, item } = current;
    if (job !== current) return;
    if (!session.frame || !session.mirror.on || !sessions.has(session.id)) return finish(current);
    current.person = session.frame.jpeg;
    update(session, 'processing');
    touch(session);
    try {
      const url = new URL(item.image);
      if (url.protocol !== 'https:') throw new Error('Invalid product URL');
      const response = await fetch(url, { signal: AbortSignal.timeout(15000) });
      if (!response.ok || !response.headers.get('content-type')?.startsWith('image/')) throw new Error('Product unavailable');
      const bytes = Buffer.from(await response.arrayBuffer());
      if (bytes.length > 10000000) throw new Error('Product too large');
      if (job !== current) return;
      if (current.key) {
        const mime = response.headers.get('content-type').split(';')[0];
        const render = current.provider === 'openai' ? renderFlare : renderFit;
        const image = await render(current, bytes, mime);
        return finish(current, image);
      }
      current.garment = bytes;
    } catch (error) {
      if (job !== current) return;
      session.fitMessage = error.userMessage;
      finish(current);
    }
  }

  function cancel(session) {
    if (job?.session === session) {
      clearTimeout(job.timeout);
      job.controller.abort();
      job = null;
    }
    session.fitImage = null;
    session.fitState = null;
  }

  async function route(req, res, url) {
    const reply = (status, data = {}) => sendJSON(res, status, data);
    if (url.pathname === '/api/fit-worker') {
      if (!isLocal(req)) return reply(403);
      if (req.method === 'GET') {
        heartbeat = Date.now();
        if (!job?.garment || job.claimed) return reply(200, {});
        job.claimed = true;
        const category = job.category;
        return reply(200, { id: job.id, category, person: job.person.toString('base64'), garment: job.garment.toString('base64') });
      }
      if (req.method !== 'POST') return reply(405);
      const body = await readBody(req, 5000000);
      if (!job || job.id !== body.id) return reply(410);
      const image = Buffer.from(body.image || '', 'base64');
      finish(job, image[0] === 255 && image[1] === 216 ? image : null);
      return reply(200);
    }
    const session = sessions.get(url.searchParams.get('sessionId'));
    if (!session) return reply(410);
    const owner = req.headers['x-passby-camera'] === session.cameraKey;
    if (req.method === 'GET') {
      if (!owner && !isTV(req)) return reply(403);
      if (!session.fitImage) return reply(200, { state: session.fitState, message: session.fitMessage });
      res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'no-store' });
      return res.end(session.fitImage);
    }
    if (!owner) return reply(403);
    if (req.method === 'DELETE') {
      cancel(session);
      update(session, null);
      return reply(200);
    }
    if (req.method !== 'POST') return reply(405);
    const { itemId, provider = 'local' } = await readBody(req, 512);
    if (!['local', 'fashn', 'openai'].includes(provider)) return reply(400);
    let key = '';
    if (provider === 'fashn') key = await apiKey();
    if (provider === 'openai') key = await flareKey();
    if (provider !== 'local' && !key) return reply(501);
    if (key && session.verified !== 'bluetooth') return reply(403);
    if (!sessions.has(session.id) || !session.mirror.on) return reply(410);
    if (job) return reply(409);
    if (!key && Date.now() - heartbeat > 10000) return reply(503);
    const piece = mirrorView(session).pieces.find(p => p.render && p.item.id === itemId);
    if (!piece?.item.image || !session.mirror.on || !session.mirror.phone || !session.frame) return reply(422);
    session.fitImage = null;
    touch(session);
    const category = full.has(piece.slot) ? 'one-pieces' : bottom.has(piece.slot) ? 'bottoms' : 'tops';
    const controller = new AbortController();
    session.fitMessage = null;
    const current = { session, provider, id: randomUUID(), item: piece.item, category, key, controller, signal: controller.signal };
    job = current;
    current.timeout = setTimeout(() => finish(current), 300000);
    update(session, 'countdown');
    setTimeout(() => capture(current), 3000);
    return reply(202);
  }
  return { route, cancel };
}
