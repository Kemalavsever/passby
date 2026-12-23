import { readFile } from 'node:fs/promises';
import { homedir } from 'node:os';

export async function flareKey() {
  const value = process.env.OPENAI_API_KEY || await readFile(
    homedir() + '/.config/passby/openai.key', 'utf8'
  ).catch(() => '');
  return value.trim();
}

export async function renderFlare({ key, person, signal, category, item }, garment, mime) {
  const prompt = [
    'Edit the first photo as a photorealistic clothing try-on. Use the second photo only as a garment reference.',
    'Replace the corresponding clothing with the referenced ' + category + ' garment: ' + item.title + '.',
    'Keep the original person, face, hair, skin, body proportions, pose, hands, background, lighting and framing.',
    'Match the exact garment color, print, fabric, cut, neckline, seams and logos. Fit it naturally with realistic folds, shadows and occlusion.',
    'Keep all other clothing unchanged. Return one photograph without added text or borders.',
  ].join(' ');
  const response = await fetch('https://api.openai.com/v1/images/edits', {
    method: 'POST', signal, redirect: 'error',
    headers: { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      model: 'gpt-image-2.6-flare', prompt, n: 1, quality: 'medium',
      size: '1024x1536', output_format: 'jpeg', store: false,
      images: [
        { image_url: 'data:image/jpeg;base64,' + person.toString('base64') },
        { image_url: 'data:' + mime + ';base64,' + garment.toString('base64') },
      ],
    }),
  });
  const result = await response.json();
  if (!response.ok) {
    const reasons = {
      401: 'OpenAI API anahtarı geçersiz. Pi’deki anahtarı kontrol et.',
      403: 'OpenAI projesinin Flare modeline erişimini kontrol et.',
      404: 'Bu API projesinde Flare modeli bulunamadı.',
      429: 'OpenAI kullanım sınırını ve API bakiyesini kontrol et.',
    };
    const error = new Error('OpenAI HTTP ' + response.status);
    error.userMessage = reasons[response.status] || 'OpenAI görseli oluşturamadı. Farklı bir fotoğraf veya ürün dene.';
    throw error;
  }
  const jpeg = Buffer.from(result.data?.[0]?.b64_json || '', 'base64');
  if (jpeg[0] !== 255 || jpeg[1] !== 216) throw new Error('Invalid JPEG');
  console.log('Flare token usage', JSON.stringify(result.usage ?? {}));
  return jpeg;
}
