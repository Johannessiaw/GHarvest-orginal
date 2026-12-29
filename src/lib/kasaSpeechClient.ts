/**
 * Client connector for the local Python Kasa speech worker (ai,asr,tts/server.ts)
 * running JOHANNES02/kasaASR-mobile-tiny and Johannes2020/kasaTTS-mobile.
 *
 * Strictly honest:
 *  - Probes GET /health and checks actual reported `asr_status` / `tts_status`.
 *  - Never pretends Kasa Twi ASR/TTS is running when the worker is offline.
 */

import { Capacitor } from '@capacitor/core';

export type KasaBackendStatus = 'unconfigured' | 'offline' | 'available' | 'ready';

export interface KasaHealthState {
  url: string;
  connected: boolean;
  serverReachable?: boolean;
  asrStatus: KasaBackendStatus;
  ttsStatus: KasaBackendStatus;
  modelsWarmedUp: boolean;
  lastCheckedAt: string | null;
  detail: string;
}

export interface KasaVoiceTurnResult {
  transcript?: string;
  reply: string;
  language: string;
  intent: string;
  nav_target?: string | null;
  expects_followup?: boolean;
  slots?: Record<string, unknown>;
  audio_base64?: string;
  mime_type?: string;
}

export interface KasaRemoteContext {
  screen_context: {
    screen_name: string;
    title: string;
    raw_text: string;
    elements?: unknown[];
  };
  app_context: Record<string, unknown>;
}

export class KasaUnavailableError extends Error {}

const configuredWorkerUrl = (import.meta.env.VITE_KASA_SPEECH_URL as string | undefined)?.trim();
const DEFAULT_WORKER_URL =
  configuredWorkerUrl || (Capacitor.isNativePlatform() ? '' : '/kasa-api');
const STORAGE_KEY = 'gharvest_kasa_worker_url';

export function getStoredKasaUrl(): string {
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved !== null) {
      const cleaned = saved.trim();
      if (!Capacitor.isNativePlatform() || !cleaned.startsWith('/')) return cleaned;
      window.localStorage.removeItem(STORAGE_KEY);
    }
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
  if (raw.startsWith('/')) return true;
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
      serverReachable: false,
      asrStatus: 'unconfigured',
      ttsStatus: 'unconfigured',
      modelsWarmedUp: false,
      lastCheckedAt: new Date().toISOString(),
      detail: 'No local Kasa speech server URL configured. Twi requires the Kasa worker or a Twi-capable device.',
    };
  }
  if (!isValidHttpUrl(url)) {
    return {
      url,
      connected: false,
      serverReachable: false,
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
        serverReachable: false,
        asrStatus: 'offline',
        ttsStatus: 'offline',
        modelsWarmedUp: false,
        lastCheckedAt: new Date().toISOString(),
        detail: `Kasa server responded HTTP ${res.status}. Using a Twi-capable device voice if available.`,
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
        serverReachable: false,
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
      serverReachable: true,
      asrStatus,
      ttsStatus,
      modelsWarmedUp: Boolean(data.models_warmed_up),
      lastCheckedAt: new Date().toISOString(),
      detail:
        asrStatus === 'ready' && ttsStatus === 'ready'
          ? 'Kasa Twi ASR & TTS models are loaded and ready.'
          : connected
            ? `Kasa worker reachable (ASR: ${asrStatus}, TTS: ${ttsStatus}).`
            : 'Kasa server reached, but Python speech worker is unavailable.',
    };
  } catch {
    return {
      url,
      connected: false,
      serverReachable: false,
      asrStatus: 'offline',
      ttsStatus: 'offline',
      modelsWarmedUp: false,
      lastCheckedAt: new Date().toISOString(),
      detail: 'Could not reach local Kasa speech server. Twi requires the Kasa worker or a Twi-capable device.',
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

async function postJson<T>(
  url: string,
  endpoint: string,
  payload: Record<string, unknown>,
  signal?: AbortSignal
): Promise<T> {
  let response: Response;
  try {
    response = await fetch(`${url}${endpoint}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
      signal,
    });
  } catch (error) {
    if (error instanceof DOMException && error.name === 'AbortError') throw error;
    throw new KasaUnavailableError('Could not connect to the Kasa backend.');
  }
  if (!response.ok) {
    const errorBody = (await response.json().catch(() => null)) as { detail?: string } | null;
    throw new Error(errorBody?.detail || `Kasa request failed (HTTP ${response.status}).`);
  }
  return (await response.json()) as T;
}

export function sendKasaChat(options: {
  url: string;
  sessionId: string;
  language: 'tw' | 'en-GH';
  message: string;
  context: KasaRemoteContext;
  synthesize?: boolean;
  signal?: AbortSignal;
}): Promise<KasaVoiceTurnResult> {
  const url = options.url.trim().replace(/\/+$/, '');
  return postJson<KasaVoiceTurnResult>(url, '/api/v1/chat', {
    session_id: options.sessionId,
    language: options.language,
    message: options.message,
    ...options.context,
    synthesize: options.synthesize ?? true,
  }, options.signal);
}

export function readKasaScreen(options: {
  url: string;
  sessionId: string;
  language: 'tw' | 'en-GH';
  context: KasaRemoteContext;
  synthesize?: boolean;
  signal?: AbortSignal;
}): Promise<{
  spokenSummary?: string;
  audio_base64?: string;
  mime_type?: string;
}> {
  const url = options.url.trim().replace(/\/+$/, '');
  return postJson<{
    spokenSummary?: string;
    audio_base64?: string;
    mime_type?: string;
  }>(
    url,
    '/api/v1/screen/read',
    {
      session_id: options.sessionId,
      language: options.language,
      screen_name: options.context.screen_context.screen_name,
      title: options.context.screen_context.title,
      raw_text: options.context.screen_context.raw_text,
      elements: options.context.screen_context.elements,
      app_context: options.context.app_context,
      synthesize: options.synthesize ?? true,
    },
    options.signal
  );
}

export async function synthesizeWithKasa(
  url: string,
  text: string,
  rate = 1,
  callbacks: {
    onStart?: () => void;
    onEnd?: () => void;
    onError?: (msg: string) => void;
  } = {},
  signal?: AbortSignal
): Promise<boolean> {
  const cleanUrl = url.trim().replace(/\/+$/, '');
  if (!cleanUrl || !text.trim()) return false;
  try {
    const res = await fetch(`${cleanUrl}/api/v1/tts`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ text: text.trim().slice(0, 2000) }),
      signal,
    });
    if (!res.ok) {
      const errBody = (await res.json().catch(() => null)) as { detail?: string } | null;
      callbacks.onError?.(errBody?.detail || `Kasa TTS failed (HTTP ${res.status}).`);
      return false;
    }
    const data = (await res.json()) as { audio_base64?: string; mime_type?: string };
    if (signal?.aborted) return false;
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
  context?: KasaRemoteContext;
  synthesize?: boolean;
}): KasaRecordingSession {
  const cleanUrl = options.url.trim().replace(/\/+$/, '');
  let recorder: MediaRecorder | null = null;
  let stream: MediaStream | null = null;
  let aborted = false;
  const chunks: BlobPart[] = [];
  let requestController: AbortController | null = null;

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
        form.append('synthesize', String(options.synthesize ?? true));
        if (options.context) {
          form.append('screen_context', JSON.stringify(options.context.screen_context));
          form.append('app_context', JSON.stringify(options.context.app_context));
        }

        requestController = new AbortController();
        void fetch(`${cleanUrl}/api/v1/voice`, {
          method: 'POST',
          body: form,
          signal: requestController.signal,
        })
          .then(async (res) => {
            if (!res.ok) {
              const errBody = (await res.json().catch(() => null)) as { detail?: string } | null;
              throw new Error(errBody?.detail || `Kasa ASR failed (HTTP ${res.status}).`);
            }
            const data = (await res.json()) as KasaVoiceTurnResult;
            if (aborted) return;
            options.onResult(data);
          })
          .catch((err: unknown) => {
            if (aborted) return;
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
      requestController?.abort();
      if (recorder && recorder.state !== 'inactive') {
        recorder.stop();
      }
      cleanupStream();
    },
  };
}
