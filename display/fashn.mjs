import { readFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { setTimeout as pause } from 'node:timers/promises';

export async function apiKey() {
  const key = process.env.FASHN_API_KEY || await readFile(
    homedir() + '/.config/passby/fashn.key', 'utf8'
  ).catch(() => '');
  return key.trim();
}

export async function renderFit({ key, person, category, signal }, garment, mime) {
  async function request(path, body) {
    const response = await fetch('https://api.fashn.ai/v1/' + path, {
      method: body ? 'POST' : 'GET',
      headers: { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' },
      body: body ? JSON.stringify(body) : undefined,
      signal,
      redirect: 'error',
    });
    if (!response.ok) throw new Error('FASHN HTTP ' + response.status);
    return response.json();
  }

  const { id } = await request('run', {
    model_name: 'tryon-v1.6',
    inputs: {
      model_image: 'data:image/jpeg;base64,' + person.toString('base64'),
      garment_image: 'data:' + mime + ';base64,' + garment.toString('base64'),
      category, mode: 'quality', output_format: 'jpeg', return_base64: true, num_samples: 1,
    },
  });
  if (!id) throw new Error('FASHN request rejected');
  while (true) {
    await pause(2000, undefined, { signal });
    const result = await request('status/' + encodeURIComponent(id));
    if (result.status === 'completed') {
      const encoded = result.output?.[0];
      if (!encoded?.startsWith('data:image/jpeg;base64,')) throw new Error('Unexpected image type');
      const image = Buffer.from(encoded.slice(encoded.indexOf(',') + 1), 'base64');
      if (image[0] !== 255 || image[1] !== 216) throw new Error('Invalid JPEG');
      return image;
    }
    if (result.error || ['failed', 'canceled', 'cancelled'].includes(result.status)) {
      throw new Error('FASHN generation failed');
    }
  }
}
