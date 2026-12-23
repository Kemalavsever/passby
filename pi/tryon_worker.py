"""Pull one photo at a time through the local SSH forward."""
import base64
import io
import json
import time
from urllib.request import Request, urlopen

from PIL import Image, ImageOps
from run_tryon import LocalPipeline, ROOT

URL = 'http://127.0.0.1:18787/api/fit-worker'


def decode(encoded):
    with Image.open(io.BytesIO(base64.b64decode(encoded))) as image:
        return ImageOps.exif_transpose(image).convert('RGB')


def generate(job):
    result = pipeline(person_image=decode(job['person']), garment_image=decode(job['garment']),
                      category=job['category'], garment_photo_type='model', num_timesteps=30, seed=42)
    output = io.BytesIO()
    result.images[0].save(output, 'JPEG', quality=94)
    return base64.b64encode(output.getvalue()).decode()


pipeline = LocalPipeline(weights_dir=str(ROOT / 'weights'), device='mps')
print('PassBy hazır. Fotoğraf bekleniyor.', flush=True)
while True:
    try:
        with urlopen(URL, timeout=15) as response:
            job = json.load(response)
        if job:
            try:
                image = generate(job)
            except Exception as error:
                print('Üretim hatası:', type(error).__name__, flush=True)
                image = None
            payload = json.dumps(dict(id=job['id'], image=image)).encode()
            with urlopen(Request(URL, data=payload, headers={'Content-Type': 'application/json'}), timeout=20):
                print('Sonuç Pi’ye iletildi.', flush=True)
    except OSError as error:
        print('Pi bağlantısı:', type(error).__name__, flush=True)
        time.sleep(3)
    time.sleep(1)
