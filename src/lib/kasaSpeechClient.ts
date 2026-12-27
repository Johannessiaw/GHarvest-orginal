/**
 * Client connector for the local Python Kasa speech worker (ai,asr,tts/server.ts)
 * running JOHANNES02/kasaASR-mobile-tiny and Johannes2020/kasaTTS-mobile.
 *
 * Strictly honest:
 *  - Probes GET /health and checks actual reported `asr_status` / `tts_status`.
 *  - Never pretends Kasa Twi ASR/TTS is running when the worker is offline.
 */

export type KasaBackendStatus = 'unconfigured' | 'offline' | 'available' | 'ready';

export interface KasaHealthState {
  url: string;
  connected: boolean;
  asrStatus: KasaBackendStatus;
  ttsStatus: KasaBackendStatus;
  modelsWarmedUp: boolean;
  lastCheckedAt: string | null;
  detail: string;
}

export interface KasaVoiceTurnResult {
  transcript: string;
  reply: string;
  language: string;
  intent: string;
  nav_target?: string | null;
  slots?: Record<string, unknown>;
  audio_base64?: string;
  mime_type?: string;
}

const DEFAULT_WORKER_URL = (import.meta.env.VITE_KASA_SPEECH_URL as string | undefined)?.trim() || '';
const STORAGE_KEY = 'gharvest_kasa_worker_url';

export function getStoredKasaUrl(): string {
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved !== null) return saved.trim();
  } catch {
    // ignore storage errors
  }
  return DEFAULT_WORKER_URL;
}

export function saveKasaUrl(url: string): string {
  const cleaned = url.trim().replace(/\/+$/, '');
  try {
    if (cleaned) {
      window.localStorage.setItem(STORAGE_KEY, cleaned);
    } else {
      window.localStorage.removeItem(STORAGE_KEY);
    }
  } catch {
    // ignore storage errors
  }
  return cleaned;
}

function isValidHttpUrl(raw: string): boolean {
  try {
    const u = new URL(raw);
    return u.protocol === 'http:' || u.protocol === 'https:';
  } catch {
    return false;
  }
}

export async function probeKasaWorker(rawUrl: string): Promise<KasaHealthState> {
  const url = rawUrl.trim().replace(/\/+$/, '');
  if (!url) {
    return {
      url: '',
      connected: false,
      asrStatus: 'unconfigured',
      ttsStatus: 'unconfigured',
      modelsWarmedUp: false,
      lastCheckedAt: new Date().toISOString(),
      detail: 'No local Kasa speech server URL configured. Using browser speech (English).',
    };
  }
  if (!isValidHttpUrl(url)) {
    return {
      url,
      connected: false,
      asrStatus: 'offline',
      ttsStatus: 'offline',
      modelsWarmedUp: false,
      lastCheckedAt: new Date().toISOString(),
      detail: 'Invalid URL. Enter an http:// or https:// address (e.g. http://localhost:3001).',
    };
  }

  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 3000);
  try {
    const res = await fetch(`${url}/health`, { signal: controller.signal });
    if (!res.ok) {
      return {
        url,
        connected: false,
        asrStatus: 'offline',
        ttsStatus: 'offline',
        modelsWarmedUp: false,
        lastCheckedAt: new Date().toISOString(),
        detail: `Kasa server responded HTTP ${res.status}. Using browser speech instead.`,
      };
    }
    const data = (await res.json()) as {
      speech_worker?: string;
      asr_status?: string;
      tts_status?: string;
      models_warmed_up?: boolean;
      modules?: string[];
    };
    const isKasaServer = Array.isArray(data.modules) && data.modules.includes('speech.asr');
    if (!isKasaServer) {
      return {
        url,
        connected: false,
        asrStatus: 'offline',
        ttsStatus: 'offline',
        modelsWarmedUp: false,
        lastCheckedAt: new Date().toISOString(),
        detail: 'Endpoint did not identify as the Kasa speech server.',
      };
    }

    const asrStatus: KasaBackendStatus =
      data.asr_status === 'ready'
        ? 'ready'
        : data.asr_status === 'available'
          ? 'available'
          : 'offline';
    const ttsStatus: KasaBackendStatus =
      data.tts_status === 'ready'
        ? 'ready'
        : data.tts_status === 'available'
          ? 'available'
          : 'offline';
    const connected = data.speech_worker === 'available';

    return {
      url,
      connected,
      asrStatus,
      ttsStatus,
      modelsWarmedUp: Boolean(data.models_warmed_up),
      lastCheckedAt: new Date().toISOString(),
      detail:
        asrStatus === 'ready' && ttsStatus === 'ready'
          ? 'Kasa Twi/English ASR & TTS models are loaded and ready.'
          : connected
            ? `Kasa worker reachable (ASR: ${asrStatus}, TTS: ${ttsStatus}).`
            : 'Kasa server reached, but Python speech worker is unavailable.',
    };
  } catch {
    return {
      url,
      connected: false,
      asrStatus: 'offline',
      ttsStatus: 'offline',
      modelsWarmedUp: false,
      lastCheckedAt: new Date().toISOString(),
      detail: 'Could not reach local Kasa speech server. Using browser speech (English).',
    };
  } finally {
    window.clearTimeout(timeout);
  }
}

let activeAudio: HTMLAudioElement | null = null;
let activeObjectUrl: string | null = null;

export function stopKasaAudio(): void {
  if (activeAudio) {
    activeAudio.pause();
    activeAudio.src = '';
    activeAudio = null;
  }
  if (activeObjectUrl) {
    URL.revokeObjectURL(activeObjectUrl);
    activeObjectUrl = null;
  }
}

export function playBase64Wav(
  base64: string,
  mimeType = 'audio/wav',
  rate = 1,
  callbacks: {
    onStart?: () => void;
    onEnd?: () => void;
    onError?: (msg: string) => void;
  } = {}
): void {
  stopKasaAudio();
  try {
    const binary = window.atob(base64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) {
      bytes[i] = binary.charCodeAt(i);
    }
    const blob = new Blob([bytes], { type: mimeType });
    const url = URL.createObjectURL(blob);
    activeObjectUrl = url;
    const audio = new Audio(url);
    audio.playbackRate = Math.min(Math.max(rate, 0.7), 1.4);
    activeAudio = audio;
    audio.onplay = () => callbacks.onStart?.();
    audio.onended = () => {
      stopKasaAudio();
      callbacks.onEnd?.();
    };
    audio.onerror = () => {
      stopKasaAudio();
      callbacks.onError?.('Could not play synthesized Kasa audio.');
    };
    void audio.play().catch(() => {
      stopKasaAudio();
      callbacks.onError?.('Audio playback was blocked by the browser. Tap again to hear.');
    });
  } catch {
    callbacks.onError?.('Invalid audio received from Kasa TTS server.');
  }
}

export async function synthesizeWithKasa(
  url: string,
  text: string,
  rate = 1,
  callbacks: {
    onStart?: () => void;
    onEnd?: () => void;
    onError?: (msg: string) => void;
  } = {}
): Promise<boolean> {
  const cleanUrl = url.trim().replace(/\/+$/, '');
  if (!cleanUrl || !text.trim()) return false;
  try {
    const res = await fetch(`${cleanUrl}/api/v1/tts`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ text: text.trim().slice(0, 2000) }),
    });
    if (!res.ok) {
      const errBody = (await res.json().catch(() => null)) as { detail?: string } | null;
      callbacks.onError?.(errBody?.detail || `Kasa TTS failed (HTTP ${res.status}).`);
      return false;
    }
    const data = (await res.json()) as { audio_base64?: string; mime_type?: string };
    if (!data.audio_base64) {
      callbacks.onError?.('Kasa TTS returned no audio.');
      return false;
    }
    playBase64Wav(data.audio_base64, data.mime_type || 'audio/wav', rate, callbacks);
    return true;
  } catch {
    callbacks.onError?.('Could not connect to Kasa TTS worker.');
    return false;
  }
}

export interface KasaRecordingSession {
  stop: () => void;
  abort: () => void;
}

export function startKasaVoiceTurn(options: {
  url: string;
  sessionId: string;
  language: 'tw' | 'en-GH';
  onStart?: () => void;
  onProcessing?: () => void;
  onResult: (result: KasaVoiceTurnResult) => void;
  onError: (msg: string) => void;
  onEnd?: () => void;
}): KasaRecordingSession {
  const cleanUrl = options.url.trim().replace(/\/+$/, '');
  let recorder: MediaRecorder | null = null;
  let stream: MediaStream | null = null;
  let aborted = false;
  const chunks: BlobPart[] = [];

  const cleanupStream = () => {
    if (stream) {
      stream.getTracks().forEach((t) => t.stop());
      stream = null;
    }
  };

  void (async () => {
    if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === 'undefined') {
      options.onError('Microphone recording is not supported in this browser.');
      options.onEnd?.();
      return;
    }
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      if (aborted) {
        cleanupStream();
        options.onEnd?.();
        return;
      }
      const mimeType = MediaRecorder.isTypeSupported('audio/webm;codecs=opus')
        ? 'audio/webm;codecs=opus'
        : MediaRecorder.isTypeSupported('audio/webm')
          ? 'audio/webm'
          : MediaRecorder.isTypeSupported('audio/mp4')
            ? 'audio/mp4'
            : '';
      recorder = mimeType ? new MediaRecorder(stream, { mimeType }) : new MediaRecorder(stream);

      recorder.ondataavailable = (ev) => {
        if (ev.data && ev.data.size > 0) chunks.push(ev.data);
      };

      recorder.onstop = () => {
        cleanupStream();
        if (aborted) {
          options.onEnd?.();
          return;
        }
        const blob = new Blob(chunks, { type: recorder?.mimeType || 'audio/webm' });
        if (blob.size < 400) {
          options.onError('No speech captured. Please hold and speak clearly.');
          options.onEnd?.();
          return;
        }
        options.onProcessing?.();
        const ext = blob.type.includes('mp4') ? 'm4a' : blob.type.includes('ogg') ? 'ogg' : 'webm';
        const form = new FormData();
        form.append('audio', blob, `turn.${ext}`);
        form.append('session_id', options.sessionId);
        form.append('language', options.language);

        void fetch(`${cleanUrl}/api/v1/voice`, { method: 'POST', body: form })
          .then(async (res) => {
            if (!res.ok) {
              const errBody = (await res.json().catch(() => null)) as { detail?: string } | null;
              throw new Error(errBody?.detail || `Kasa ASR failed (HTTP ${res.status}).`);
            }
            const data = (await res.json()) as KasaVoiceTurnResult;
            options.onResult(data);
          })
          .catch((err: unknown) => {
            options.onError(
              err instanceof Error ? err.message : 'Failed to send audio to Kasa ASR server.'
            );
          })
          .finally(() => {
            options.onEnd?.();
          });
      };

      recorder.start();
      options.onStart?.();
    } catch {
      cleanupStream();
      options.onError('Microphone permission denied. Allow microphone access and try again.');
      options.onEnd?.();
    }
  })();

  return {
    stop: () => {
      if (recorder && recorder.state !== 'inactive') {
        recorder.stop();
      } else {
        cleanupStream();
      }
    },
    abort: () => {
      aborted = true;
      if (recorder && recorder.state !== 'inactive') {
        recorder.stop();
      }
      cleanupStream();
    },
  };
}
