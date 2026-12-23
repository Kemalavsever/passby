// A TV pairs once per server run. Other browsers watching the same store receive no frames.
let tvKey = sessionStorage.getItem('passby.tv') || '';
export const tvHeaders = () => ({ 'X-Passby-TV': tvKey });

export function receiveCamera(sessionId, canvas, draw, status) {
  const controller = new AbortController();
  const signal = controller.signal;
  let stamp = '';
  let timer;
  let stale;
  const form = document.createElement('form');
  form.className = 'mirror-status';
  form.innerHTML = '<label>Pi’deki TV kodu <input inputmode="numeric" maxlength="6" required size="6" pattern="[0-9]{6}"></label> <button>Eşleştir</button><div role="status"></div>';
  const input = form.querySelector('input');
  const message = form.querySelector('[role=status]');
  form.onsubmit = async (event) => {
    event.preventDefault();
    try {
      const response = await fetch('/api/tv-pair', {
        method: 'POST', signal, headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ code: input.value }),
      });
      if (!response.ok) {
        message.textContent = response.status === 429 ? 'Bir dakika sonra tekrar deneyin.' : 'Kodu kontrol edin.';
        return;
      }
      tvKey = (await response.json()).key;
      sessionStorage.setItem('passby.tv', tvKey);
      form.remove();
      status('waitingPhone');
      poll();
    } catch { message.textContent = 'Pi bağlantısını kontrol edin.'; }
  };

  function clearFrame() {
    canvas.getContext('2d').clearRect(0, 0, canvas.width, canvas.height);
    status('waitingPhone');
  }

  async function poll() {
    if (signal.aborted) return;
    if (!tvKey) {
      canvas.parentElement.append(form);
      input.focus();
      return;
    }
    try {
      const response = await fetch(`/api/camera?sessionId=${encodeURIComponent(sessionId)}&after=${stamp}`,
        { headers: tvHeaders(), cache: 'no-store', signal });
      if (response.status === 403) {
        tvKey = '';
      } else if (response.status === 200) {
        const url = URL.createObjectURL(await response.blob());
        try {
          const image = new Image();
          await new Promise((resolve, reject) => {
            image.onload = resolve;
            image.onerror = reject;
            image.src = url;
          });
          if (signal.aborted) return;
          stamp = response.headers.get('X-Frame');
          clearTimeout(stale);
          stale = setTimeout(clearFrame, 2200);
          draw(image);
        } finally { URL.revokeObjectURL(url); }
      }
    } catch {
      if (signal.aborted) return;
    }
    if (!signal.aborted) timer = setTimeout(poll, 90);
  }
  status('waitingPhone');
  poll();
  return () => {
    controller.abort();
    clearTimeout(timer);
    clearTimeout(stale);
    form.remove();
    clearFrame();
  };
}
