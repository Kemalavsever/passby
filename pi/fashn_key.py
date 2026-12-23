"""Save a FASHN API key privately on the Pi."""
import getpass
import sys
import os
from pathlib import Path
import tempfile

folder = Path.home() / '.config' / 'passby'
folder.mkdir(mode=0o700, parents=True, exist_ok=True)
provider = 'OpenAI' if sys.argv[1:] == ['openai'] else 'FASHN'
key = getpass.getpass(f'{provider} API anahtarını yapıştırıp Enter’a basın (iptal için boş bırakın): ').strip()
if key:
    with tempfile.NamedTemporaryFile(mode='w', dir=folder, delete=False) as file:
        file.write(key)
    os.replace(file.name, folder / (provider.lower() + '.key'))
    print(f'{provider} anahtarı kaydedildi.')
