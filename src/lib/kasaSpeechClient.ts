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
  streaming_audio?: boolean;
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
const DEFAULT_WORKER_URL = configuredWorkerUrl || (import.meta.env.DEV ? '/kasa-api' : '');
const STORAGE_KEY = 'gharvest_kasa_worker_url';

export function getStoredKasaUrl(): string {
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved !== null) {
      const cleaned = saved.trim();
      if (cleaned && (!Capacitor.isNativePlatform() || !cleaned.startsWith('/'))) return cleaned;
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
      detail: 'No optional Kasa speech worker URL configured.',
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
      detail: 'Could not reach the optional Kasa speech worker.',
    };
  } finally {
    window.clearTimeout(timeout);
  }
}

let activeAudio: HTMLAudioElement | null = null;
let activeObjectUrl: string | null = null;
interface QueuedAudio {
  base64: string;
  mimeType: string;
  rate: number;
  callbacks: {
    onStart?: () => void;
    onEnd?: () => void;
    onError?: (msg: string) => void;
  };
}
const queuedAudio: QueuedAudio[] = [];

export function stopKasaAudio(): void {
  queuedAudio.length = 0;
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

function playNextQueuedAudio(): void {
  if (activeAudio || queuedAudio.length === 0) return;
  const item = queuedAudio.shift();
  if (!item) return;
  try {
    const binary = window.atob(item.base64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) {
      bytes[i] = binary.charCodeAt(i);
    }
    const blob = new Blob([bytes], { type: item.mimeType });
    const url = URL.createObjectURL(blob);
    activeObjectUrl = url;
    const audio = new Audio(url);
    audio.playbackRate = Math.min(Math.max(item.rate, 0.7), 1.4);
    activeAudio = audio;
    audio.onplay = () => item.callbacks.onStart?.();
    audio.onended = () => {
      if (activeAudio !== audio) return;
      activeAudio = null;
      if (activeObjectUrl === url) {
        URL.revokeObjectURL(url);
        activeObjectUrl = null;
      }
      item.callbacks.onEnd?.();
      playNextQueuedAudio();
    };
    audio.onerror = () => {
      if (activeAudio !== audio) return;
      activeAudio = null;
      if (activeObjectUrl === url) {
        URL.revokeObjectURL(url);
        activeObjectUrl = null;
      }
      item.callbacks.onError?.('Could not play synthesized Kasa audio.');
      playNextQueuedAudio();
    };
    void audio.play().catch(() => {
      if (activeAudio !== audio) return;
      activeAudio = null;
      if (activeObjectUrl === url) {
        URL.revokeObjectURL(url);
        activeObjectUrl = null;
      }
      item.callbacks.onError?.('Audio playback was blocked by the browser. Tap again to hear.');
      playNextQueuedAudio();
    });
  } catch {
    item.callbacks.onError?.('Invalid audio received from Kasa TTS server.');
    playNextQueuedAudio();
  }
}

export function enqueueBase64Wav(
  base64: string,
  mimeType = 'audio/wav',
  rate = 1,
  callbacks: {
    onStart?: () => void;
    onEnd?: () => void;
    onError?: (msg: string) => void;
  } = {}
): void {
  queuedAudio.push({ base64, mimeType, rate, callbacks });
  playNextQueuedAudio();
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
  enqueueBase64Wav(base64, mimeType, rate, callbacks);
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
  context?: KasaRemoteContext;
  onStart?: () => void;
  onProcessing?: () => void;
  onNoSpeech?: () => void;
  onTranscript?: (transcript: string) => void;
  onResult: (result: KasaVoiceTurnResult) => void;
  onAudioChunk?: (
    base64: string,
    mimeType: string,
    isLast: boolean,
    isAlert: boolean
  ) => void;
  onError: (msg: string) => void;
  onEnd?: () => void;
  synthesize?: boolean;
}): KasaRecordingSession {
  const maxRecordingMs = 15_000;
  const endOfSpeechSilenceMs = 3_000;
  const noSpeechTimeoutMs = 10_000;
  const cleanUrl = options.url.trim().replace(/\/+$/, '');
  let recorder: MediaRecorder | null = null;
  let stream: MediaStream | null = null;
  let audioContext: AudioContext | null = null;
  let audioSource: MediaStreamAudioSourceNode | null = null;
  let analyser: AnalyserNode | null = null;
  let silenceMonitor: number | null = null;
  let recordingTimeout: number | null = null;
  let recordingStartedAt = 0;
  let lastSpeechAt = 0;
  let speechDetected = false;
  let noSpeechDetected = false;
  let aborted = false;
  let finished = false;
  let turnSubmitted = false;
  let turnResultReceived = false;
  let transcript = '';
  const chunks: BlobPart[] = [];
  let socket: WebSocket | null = null;

  const finish = () => {
    if (finished) return;
    finished = true;
    options.onEnd?.();
  };

  const cleanupStream = () => {
    if (silenceMonitor !== null) {
      window.clearInterval(silenceMonitor);
      silenceMonitor = null;
    }
    if (recordingTimeout !== null) {
      window.clearTimeout(recordingTimeout);
      recordingTimeout = null;
    }
    audioSource?.disconnect();
    audioSource = null;
    analyser?.disconnect();
    analyser = null;
    if (audioContext && audioContext.state !== 'closed') {
      void audioContext.close();
    }
    audioContext = null;
    if (stream) {
      stream.getTracks().forEach((t) => t.stop());
      stream = null;
    }
  };

  const monitorSpeech = () => {
    const AudioContextCtor =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!stream || !AudioContextCtor) return;

    audioContext = new AudioContextCtor();
    audioSource = audioContext.createMediaStreamSource(stream);
    analyser = audioContext.createAnalyser();
    analyser.fftSize = 1024;
    const silentGain = audioContext.createGain();
    silentGain.gain.value = 0;
    audioSource.connect(analyser);
    analyser.connect(silentGain);
    silentGain.connect(audioContext.destination);
    void audioContext.resume();

    const samples = new Float32Array(analyser.fftSize);
    recordingStartedAt = Date.now();
    lastSpeechAt = recordingStartedAt;
    silenceMonitor = window.setInterval(() => {
      if (!analyser || recorder?.state !== 'recording') return;
      analyser.getFloatTimeDomainData(samples);
      let sumSquares = 0;
      for (const sample of samples) sumSquares += sample * sample;
      const rms = Math.sqrt(sumSquares / samples.length);
      const now = Date.now();

      if (rms >= 0.02) {
        speechDetected = true;
        lastSpeechAt = now;
      } else if (speechDetected && now - lastSpeechAt >= endOfSpeechSilenceMs) {
        recorder.stop();
      } else if (!speechDetected && now - recordingStartedAt >= noSpeechTimeoutMs) {
        noSpeechDetected = true;
        recorder.stop();
      }
    }, 100);
  };

  const fail = (message: string) => {
    if (aborted || finished) return;
    options.onError(message);
    aborted = true;
    if (recorder && recorder.state !== 'inactive') recorder.stop();
    cleanupStream();
    socket?.close();
    finish();
  };

  const sendContext = () => {
    if (!options.context || socket?.readyState !== WebSocket.OPEN) return;
    socket.send(JSON.stringify({
      type: 'screen_context',
      screen_name: options.context.screen_context.screen_name,
      title: options.context.screen_context.title,
      raw_text: options.context.screen_context.raw_text,
      elements: options.context.screen_context.elements,
      app_context: options.context.app_context,
    }));
  };

  const sendAudioTurn = async (blob: Blob, format: string) => {
    if (aborted || !socket || socket.readyState !== WebSocket.OPEN) {
      fail('Kasa voice connection closed before audio could be sent.');
      return;
    }
    options.onProcessing?.();
    try {
      const dataUrl = await new Promise<string>((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => {
          if (typeof reader.result === 'string') resolve(reader.result);
          else reject(new Error('Could not read recorded audio.'));
        };
        reader.onerror = () => reject(new Error('Could not read recorded audio.'));
        reader.readAsDataURL(blob);
      });
      if (aborted || socket.readyState !== WebSocket.OPEN) return;
      const base64 = dataUrl.slice(dataUrl.indexOf(',') + 1);
      turnSubmitted = true;
      socket.send(JSON.stringify({
        type: 'audio_turn',
        format,
        audio_base64: base64,
        synthesize: options.synthesize ?? true,
      }));
    } catch (error) {
      fail(error instanceof Error ? error.message : 'Could not prepare recorded audio.');
    }
  };

  void (async () => {
    if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === 'undefined') {
      fail('Microphone recording is not supported in this browser.');
      return;
    }
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      if (aborted) {
        cleanupStream();
        finish();
        return;
      }
      const wsUrl = new URL(cleanUrl || window.location.href, window.location.href);
      wsUrl.protocol = wsUrl.protocol === 'https:' ? 'wss:' : 'ws:';
      wsUrl.pathname = `${wsUrl.pathname.replace(/\/+$/, '')}/ws/live-voice`;
      wsUrl.search = '';
      wsUrl.hash = '';
      socket = new WebSocket(wsUrl);

      socket.onmessage = (event) => {
        let message: Record<string, unknown>;
        try {
          message = JSON.parse(String(event.data)) as Record<string, unknown>;
        } catch {
          fail('Kasa voice server returned an invalid message.');
          return;
        }

        if (message.type === 'ready') {
          socket?.send(JSON.stringify({
            type: 'config',
            session_id: options.sessionId,
            language: options.language,
          }));
          return;
        }
        if (message.type === 'configured') {
          sendContext();
          return;
        }
        if (message.type === 'transcript') {
          transcript = typeof message.text === 'string' ? message.text : '';
          if (transcript) options.onTranscript?.(transcript);
          return;
        }
        if (message.type === 'ai_action') {
          turnResultReceived = true;
          options.onResult({
            transcript: transcript || undefined,
            reply: typeof message.reply === 'string' ? message.reply : '',
            language: typeof message.language === 'string' ? message.language : options.language,
            intent: typeof message.intent === 'string' ? message.intent : '',
            nav_target: typeof message.nav_target === 'string' ? message.nav_target : null,
            slots: message.slots && typeof message.slots === 'object'
              ? message.slots as Record<string, unknown>
              : undefined,
            expects_followup: typeof message.expects_followup === 'boolean'
              ? message.expects_followup
              : undefined,
            streaming_audio: options.synthesize ?? true,
          });
          return;
        }
        if (message.type === 'audio_chunk') {
          if (typeof message.audio_base64 === 'string') {
            options.onAudioChunk?.(
              message.audio_base64,
              typeof message.mime_type === 'string' ? message.mime_type : 'audio/wav',
              message.is_last === true,
              message.is_alert === true
            );
          }
          return;
        }
        if (message.type === 'turn_complete') {
          finish();
          socket?.close();
          return;
        }
        if (message.type === 'error') {
          fail(typeof message.detail === 'string' ? message.detail : 'Kasa voice turn failed.');
        }
      };
      socket.onerror = () => {
        fail('Could not connect to the Kasa live voice server.');
      };
      socket.onclose = () => {
        cleanupStream();
        if (!aborted && !finished && (turnSubmitted || turnResultReceived)) {
          if (!turnResultReceived) fail('Kasa voice connection closed before the reply arrived.');
          else finish();
        } else if (!aborted && !finished) {
          fail('Kasa live voice connection closed unexpectedly.');
        }
      };
      await new Promise<void>((resolve, reject) => {
        const connectedSocket = socket;
        if (!connectedSocket) {
          reject(new Error('Could not create the Kasa live voice connection.'));
          return;
        }
        let settled = false;
        const cleanupWait = () => {
          window.clearTimeout(timeout);
          connectedSocket.removeEventListener('message', onMessage);
          connectedSocket.removeEventListener('close', onClose);
        };
        const settle = (error?: Error) => {
          if (settled) return;
          settled = true;
          cleanupWait();
          if (error) reject(error);
          else resolve();
        };
        const timeout = window.setTimeout(
          () => settle(new Error('Kasa voice server connection timed out.')),
          10_000
        );
        const onMessage = (event: MessageEvent) => {
          try {
            const message = JSON.parse(String(event.data)) as Record<string, unknown>;
            if (message.type === 'configured') {
              settle();
            } else if (message.type === 'error') {
              settle(new Error(
                typeof message.detail === 'string'
                  ? message.detail
                  : 'Could not configure Kasa voice session.'
              ));
            }
          } catch {
            settle(new Error('Kasa voice server returned an invalid configuration message.'));
          }
        };
        const onClose = () => settle(new Error('Kasa live voice connection closed before setup.'));
        connectedSocket.addEventListener('message', onMessage);
        connectedSocket.addEventListener('close', onClose, { once: true });
      });
      if (aborted) {
        cleanupStream();
        finish();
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
          chunks.length = 0;
          finish();
          return;
        }
        if (noSpeechDetected) {
          chunks.length = 0;
          finish();
          socket?.close();
          options.onNoSpeech?.();
          return;
        }
        const blob = new Blob(chunks, { type: recorder?.mimeType || 'audio/webm' });
        chunks.length = 0;
        if (blob.size < 400) {
          fail('No speech captured. Please hold and speak clearly.');
          return;
        }
        const format = blob.type.includes('mp4') ? 'm4a' : blob.type.includes('ogg') ? 'ogg' : 'webm';
        void sendAudioTurn(blob, format);
      };

      recorder.start();
      monitorSpeech();
      recordingTimeout = window.setTimeout(() => {
        if (recorder?.state === 'recording') recorder.stop();
      }, maxRecordingMs);
      options.onStart?.();
    } catch (error) {
      cleanupStream();
      socket?.close();
      fail(error instanceof Error
        ? error.message
        : 'Microphone permission denied. Allow microphone access and try again.');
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
      chunks.length = 0;
      socket?.send(JSON.stringify({ type: 'interrupt' }));
      socket?.close();
      if (recorder && recorder.state !== 'inactive') {
        recorder.stop();
      }
      cleanupStream();
      finish();
    },
  };
}
