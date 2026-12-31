/**
 * Fast In-Browser Kasa Twi TTS Engine using onnxruntime-web (WASM SIMD / WebGPU-ready).
 *
 * Optimizations:
 *  - Persistent Cache API storage with SHA-256 verification (download once, zero API).
 *  - graphOptimizationLevel: 'all', memory pattern + CPU arena enabled, SIMD enabled,
 *    multi-threaded WASM automatically when crossOriginIsolated (safe 1-thread fallback).
 *  - Background session warm-up (tiny token pass) so the first reply starts much faster.
 *  - Pipelined synthesis: computes chunk i+1 while chunk i is actively playing.
 *  - In-memory LRU waveform cache (max 24 MB) for instant replay of common phrases.
 */

import type { OfflineTtsStatus } from './kasaOfflineTts';

const MODEL_REVISION = 'a803a9cfcb4252e34c7e6fc692b4e46168c4a7c5';
const MODEL_URL = `https://huggingface.co/Johannes2020/kasaTTS-mobile/resolve/${MODEL_REVISION}/model_quantized.onnx?download=true`;
const MODEL_SHA256 = '682c0739c7704f83baa5571ee08c5c18d0b4cd0fd483c2a74b14a11756203ec6';
const EXPECTED_MODEL_BYTES = 112_161_740;
const CACHE_NAME = 'kasa-twi-tts-v1';
const CACHE_KEY = 'https://kasa-local.invalid/kasa-twi/model_quantized.onnx';
const SAMPLE_RATE = 16_000;
const ORT_WASM_CDN = 'https://cdn.jsdelivr.net/npm/onnxruntime-web@1.31.1/dist/';
const MAX_CACHE_BYTES = 24 * 1024 * 1024; // 24 MB LRU audio cache

type ProgressListener = (status: OfflineTtsStatus) => void;

const listeners = new Set<ProgressListener>();
let currentStatus: OfflineTtsStatus = {
  status: 'not_downloaded',
  ready: false,
  downloaded: false,
  hasBundledAsset: false,
  downloadedBytes: 0,
  totalBytes: EXPECTED_MODEL_BYTES,
  percent: 0,
  freeStorageBytes: -1,
  errorMessage: '',
};

let downloadAbortController: AbortController | null = null;
type OrtModule = typeof import('onnxruntime-web');

let ortWasmModulePromise: Promise<OrtModule> | null = null;
let ortWebGpuModulePromise: Promise<OrtModule> | null = null;
let ortSessionPromise: Promise<{
  ort: OrtModule;
  session: import('onnxruntime-web').InferenceSession;
}> | null = null;
let ortSession: import('onnxruntime-web').InferenceSession | null = null;
let ortSessionModule: OrtModule | null = null;
let sessionWarmedUp = false;
let audioCtx: AudioContext | null = null;
let activeSource: AudioBufferSourceNode | null = null;
let playbackGeneration = 0;

// Simple LRU cache: token-key -> synthesized Float32Array samples
const waveformCache = new Map<string, Float32Array>();
let cachedWaveformBytes = 0;

function getCachedWaveform(key: string): Float32Array | null {
  const hit = waveformCache.get(key);
  if (!hit) return null;
  // Refresh LRU position
  waveformCache.delete(key);
  waveformCache.set(key, hit);
  return hit;
}

function setCachedWaveform(key: string, samples: Float32Array): void {
  const bytes = samples.byteLength;
  if (bytes > 4 * 1024 * 1024) return; // skip overly huge clips
  while (cachedWaveformBytes + bytes > MAX_CACHE_BYTES && waveformCache.size > 0) {
    const oldestKey = waveformCache.keys().next().value;
    if (oldestKey === undefined) break;
    const oldest = waveformCache.get(oldestKey);
    waveformCache.delete(oldestKey);
    if (oldest) cachedWaveformBytes -= oldest.byteLength;
  }
  waveformCache.set(key, samples);
  cachedWaveformBytes += bytes;
}

function emitStatus(next: Partial<OfflineTtsStatus>): OfflineTtsStatus {
  currentStatus = { ...currentStatus, ...next };
  for (const listener of listeners) {
    listener(currentStatus);
  }
  return currentStatus;
}

export function subscribeWebKasaTts(listener: ProgressListener): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function isCacheSupported(): boolean {
  return typeof window !== 'undefined' && 'caches' in window;
}

async function estimateFreeBytes(): Promise<number> {
  try {
    if (navigator.storage?.estimate) {
      const est = await navigator.storage.estimate();
      if (typeof est.quota === 'number' && typeof est.usage === 'number') {
        return Math.max(0, est.quota - est.usage);
      }
    }
  } catch {
    // ignore storage estimate failures
  }
  return -1;
}

async function sha256Hex(buffer: ArrayBuffer): Promise<string> {
  const hashBuffer = await crypto.subtle.digest('SHA-256', buffer);
  const bytes = new Uint8Array(hashBuffer);
  let out = '';
  for (let i = 0; i < bytes.length; i += 1) {
    out += bytes[i].toString(16).padStart(2, '0');
  }
  return out;
}

export async function getWebKasaTtsStatus(): Promise<OfflineTtsStatus> {
  if (!isCacheSupported()) {
    return emitStatus({
      status: 'unsupported',
      ready: false,
      downloaded: false,
      errorMessage: 'Browser Cache API is unavailable. Use HTTPS or localhost.',
    });
  }
  if (currentStatus.status === 'downloading' || currentStatus.status === 'verifying') {
    return currentStatus;
  }
  const freeStorageBytes = await estimateFreeBytes();
  try {
    const cache = await caches.open(CACHE_NAME);
    const match = await cache.match(CACHE_KEY);
    if (match) {
      const lenHeader = Number(match.headers.get('content-length') || '0');
      const totalBytes = lenHeader > 1_000_000 ? lenHeader : EXPECTED_MODEL_BYTES;
      return emitStatus({
        status: 'ready',
        ready: true,
        downloaded: true,
        downloadedBytes: totalBytes,
        totalBytes,
        percent: 100,
        freeStorageBytes,
        errorMessage: '',
      });
    }
  } catch {
    // fall through
  }
  return emitStatus({
    status: currentStatus.status === 'error' ? 'error' : 'not_downloaded',
    ready: false,
    downloaded: false,
    downloadedBytes: 0,
    totalBytes: EXPECTED_MODEL_BYTES,
    percent: 0,
    freeStorageBytes,
  });
}

export async function downloadWebKasaTtsModel(options?: {
  url?: string;
  sha256?: string;
}): Promise<OfflineTtsStatus> {
  if (!isCacheSupported()) {
    throw new Error('This browser cannot cache offline voice models (requires HTTPS or localhost).');
  }
  const existing = await getWebKasaTtsStatus();
  if (existing.ready) {
    void warmupWebKasaTts();
    return existing;
  }
  if (downloadAbortController) return currentStatus;

  const url = options?.url?.startsWith('https://') ? options.url : MODEL_URL;
  const expectedSha = (options?.sha256 ?? MODEL_SHA256).trim().toLowerCase();
  const controller = new AbortController();
  downloadAbortController = controller;

  emitStatus({
    status: 'downloading',
    ready: false,
    downloaded: false,
    downloadedBytes: 0,
    totalBytes: EXPECTED_MODEL_BYTES,
    percent: 0,
    errorMessage: '',
  });

  try {
    const res = await fetch(url, { signal: controller.signal });
    if (!res.ok || !res.body) {
      throw new Error(`Could not download Kasa Twi voice pack (HTTP ${res.status}).`);
    }

    const contentLength = Number(res.headers.get('content-length') || '0');
    const totalBytes = contentLength > 0 ? contentLength : EXPECTED_MODEL_BYTES;
    const reader = res.body.getReader();
    const chunks: Uint8Array[] = [];
    let received = 0;
    let lastEmit = 0;

    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (value && value.byteLength > 0) {
        chunks.push(value);
        received += value.byteLength;
        const now = performance.now();
        if (now - lastEmit >= 200) {
          emitStatus({
            status: 'downloading',
            downloadedBytes: received,
            totalBytes,
            percent: Math.min(99, Math.floor((received * 100) / totalBytes)),
          });
          lastEmit = now;
        }
      }
    }

    if (received < 1_000_000) {
      throw new Error('Downloaded voice pack appears incomplete. Please retry.');
    }

    emitStatus({
      status: 'verifying',
      downloadedBytes: received,
      totalBytes: received,
      percent: 99,
    });

    const combined = new Uint8Array(received);
    let offset = 0;
    for (const chunk of chunks) {
      combined.set(chunk, offset);
      offset += chunk.byteLength;
    }

    if (expectedSha) {
      const actualSha = await sha256Hex(combined.buffer);
      if (actualSha !== expectedSha) {
        throw new Error('Voice pack verification failed (checksum mismatch). Please retry.');
      }
    }

    const cache = await caches.open(CACHE_NAME);
    await cache.put(
      CACHE_KEY,
      new Response(combined.buffer, {
        headers: {
          'Content-Type': 'application/octet-stream',
          'Content-Length': String(combined.byteLength),
        },
      })
    );

    const readyStatus = emitStatus({
      status: 'ready',
      ready: true,
      downloaded: true,
      downloadedBytes: combined.byteLength,
      totalBytes: combined.byteLength,
      percent: 100,
      freeStorageBytes: await estimateFreeBytes(),
      errorMessage: '',
    });

    // Immediately warm up the WASM session in the background so the first reply is fast.
    void warmupWebKasaTts(combined);
    return readyStatus;
  } catch (error) {
    if (error instanceof DOMException && error.name === 'AbortError') {
      emitStatus({
        status: 'not_downloaded',
        ready: false,
        downloaded: false,
        downloadedBytes: 0,
        totalBytes: EXPECTED_MODEL_BYTES,
        percent: 0,
        errorMessage: 'Download cancelled.',
      });
      throw new Error('Download cancelled.');
    }
    const msg = error instanceof Error ? error.message : 'Could not download Kasa Twi voice pack.';
    emitStatus({
      status: 'error',
      ready: false,
      downloaded: false,
      percent: 0,
      errorMessage: msg,
    });
    throw new Error(msg);
  } finally {
    downloadAbortController = null;
  }
}

export function cancelWebKasaTtsDownload(): void {
  downloadAbortController?.abort();
}

export async function deleteWebKasaTtsModel(): Promise<OfflineTtsStatus> {
  downloadAbortController?.abort();
  stopWebKasaTwi();
  waveformCache.clear();
  cachedWaveformBytes = 0;
  sessionWarmedUp = false;
  ortSessionPromise = null;
  if (ortSession) {
    try {
      await ortSession.release();
    } catch {
      // ignore
    }
    ortSession = null;
  }
  ortSessionModule = null;
  if (isCacheSupported()) {
    try {
      const cache = await caches.open(CACHE_NAME);
      await cache.delete(CACHE_KEY);
    } catch {
      // ignore
    }
  }
  return emitStatus({
    status: 'not_downloaded',
    ready: false,
    downloaded: false,
    downloadedBytes: 0,
    totalBytes: EXPECTED_MODEL_BYTES,
    percent: 0,
    freeStorageBytes: await estimateFreeBytes(),
    errorMessage: '',
  });
}

function configureOrt<T extends OrtModule>(ort: T): T {
  ort.env.wasm.wasmPaths = ORT_WASM_CDN;
  ort.env.wasm.simd = true;
  ort.env.logLevel = 'error';
  // Multi-threaded WASM requires SharedArrayBuffer (crossOriginIsolated).
  const hw = typeof navigator !== 'undefined' ? navigator.hardwareConcurrency || 2 : 2;
  ort.env.wasm.numThreads =
    typeof self !== 'undefined' && self.crossOriginIsolated ? Math.min(4, Math.max(2, hw - 1)) : 1;
  return ort;
}

async function loadOrt(useWebGpu: boolean): Promise<OrtModule> {
  if (useWebGpu) {
    ortWebGpuModulePromise ??= import('onnxruntime-web/webgpu').then(configureOrt);
    return ortWebGpuModulePromise;
  }
  ortWasmModulePromise ??= import('onnxruntime-web').then(configureOrt);
  return ortWasmModulePromise;
}

async function ensureSession(preloadedBytes?: Uint8Array): Promise<{
  ort: OrtModule;
  session: import('onnxruntime-web').InferenceSession;
}> {
  if (ortSession) {
    if (!ortSessionModule) {
      throw new Error('ONNX TTS runtime is missing for the active session.');
    }
    return { ort: ortSessionModule, session: ortSession };
  }
  if (ortSessionPromise) {
    return ortSessionPromise;
  }

  ortSessionPromise = (async () => {
    let modelBytes = preloadedBytes;
    if (!modelBytes) {
      if (!isCacheSupported()) {
        throw new Error('Browser Cache API unavailable.');
      }
      const cache = await caches.open(CACHE_NAME);
      const match = await cache.match(CACHE_KEY);
      if (!match) {
        throw new Error('Download the Kasa Twi voice pack once to hear Kofi speak in Twi.');
      }
      modelBytes = new Uint8Array(await match.arrayBuffer());
    }

    const sessionOptions = {
      graphOptimizationLevel: 'all',
      enableCpuMemArena: true,
      enableMemPattern: true,
      logSeverityLevel: 3,
    } as const;
    let ort: OrtModule;
    let session: import('onnxruntime-web').InferenceSession;

    if (typeof navigator !== 'undefined' && 'gpu' in navigator) {
      try {
        ort = await loadOrt(true);
        session = await ort.InferenceSession.create(modelBytes, {
          ...sessionOptions,
          executionProviders: ['webgpu', 'wasm'],
        });
      } catch (error) {
        console.warn('WebGPU TTS initialization failed; falling back to WASM.', error);
        ort = await loadOrt(false);
        session = await ort.InferenceSession.create(modelBytes, {
          ...sessionOptions,
          executionProviders: ['wasm'],
        });
      }
    } else {
      ort = await loadOrt(false);
      session = await ort.InferenceSession.create(modelBytes, {
        ...sessionOptions,
        executionProviders: ['wasm'],
      });
    }

    ortSession = session;
    ortSessionModule = ort;
    return { ort, session };
  })().catch((err) => {
    ortSessionPromise = null;
    throw err;
  });

  return ortSessionPromise;
}

/**
 * Quietly compiles the ONNX graph and runs a tiny dummy pass in the background
 * so the user's first Twi response doesn't stall on model initialization.
 */
export async function warmupWebKasaTts(preloadedBytes?: Uint8Array): Promise<void> {
  if (sessionWarmedUp) return;
  try {
    if (!preloadedBytes) {
      const status = await getWebKasaTtsStatus();
      if (!status.ready) return;
    }
    const { ort, session } = await ensureSession(preloadedBytes);
    if (sessionWarmedUp) return;
    // Tiny warm-up input: "a " -> [0, 8, 0]
    const ids = new ort.Tensor('int64', BigInt64Array.from([0n, 8n, 0n]), [1, 3]);
    const mask = new ort.Tensor('int64', BigInt64Array.from([1n, 1n, 1n]), [1, 3]);
    try {
      const outputs = await session.run({ input_ids: ids, attention_mask: mask });
      for (const output of Object.values(outputs)) output.dispose();
    } finally {
      ids.dispose();
      mask.dispose();
    }
    sessionWarmedUp = true;
  } catch {
    // Non-fatal: normal speak() will report any real error cleanly.
  }
}

async function synthesizeChunk(
  ort: OrtModule,
  session: import('onnxruntime-web').InferenceSession,
  ids: number[]
): Promise<Float32Array> {
  const cacheKey = ids.join(',');
  const cached = getCachedWaveform(cacheKey);
  if (cached) return cached;

  const idTensor = new ort.Tensor(
    'int64',
    BigInt64Array.from(ids.map((n) => BigInt(n))),
    [1, ids.length]
  );
  const maskTensor = new ort.Tensor('int64', new BigInt64Array(ids.length).fill(1n), [1, ids.length]);

  try {
    const result = await session.run({
      input_ids: idTensor,
      attention_mask: maskTensor,
    });
    try {
      const firstOutput = result[session.outputNames[0]];
      // Copy out of WASM heap so it remains valid after tensor disposal and across LRU cache.
      const raw = firstOutput.data as Float32Array;
      const copy = new Float32Array(raw.length);
      copy.set(raw);
      setCachedWaveform(cacheKey, copy);
      return copy;
    } finally {
      for (const output of Object.values(result)) output.dispose();
    }
  } finally {
    idTensor.dispose();
    maskTensor.dispose();
  }
}

function getAudioContext(): AudioContext {
  if (!audioCtx || audioCtx.state === 'closed') {
    const AudioCtx =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    audioCtx = new AudioCtx();
  }
  return audioCtx;
}

export function stopWebKasaTwi(): void {
  playbackGeneration += 1;
  if (activeSource) {
    try {
      activeSource.stop();
      activeSource.disconnect();
    } catch {
      // already stopped
    }
    activeSource = null;
  }
}

export async function speakWebKasaTwi(
  inputIds: number[][],
  options: {
    rate?: number;
    signal?: AbortSignal;
    onStart?: () => void;
    onEnd?: () => void;
    onError?: (message: string) => void;
  } = {}
): Promise<void> {
  if (options.signal?.aborted) return;

  const status = await getWebKasaTtsStatus();
  if (!status.ready) {
    options.onError?.('Download the Kasa Twi voice pack (~107 MB) once to hear Kofi speak in Twi.');
    return;
  }

  stopWebKasaTwi();
  const generation = ++playbackGeneration;
  const rate = Math.min(1.4, Math.max(0.7, options.rate ?? 0.95));

  const onAbort = () => {
    if (generation === playbackGeneration) stopWebKasaTwi();
  };
  options.signal?.addEventListener('abort', onAbort, { once: true });

  try {
    options.onStart?.();
    const { ort, session } = await ensureSession();
    if (generation !== playbackGeneration || options.signal?.aborted) return;
    sessionWarmedUp = true;

    const ctx = getAudioContext();
    if (ctx.state === 'suspended') {
      await ctx.resume().catch(() => {});
    }

    // Pipeline: start synthesizing chunk 0 immediately; prefetch chunk i+1 while chunk i plays.
    let pendingSamples: Promise<Float32Array> | null =
      inputIds.length > 0 ? synthesizeChunk(ort, session, inputIds[0]) : null;

    for (let i = 0; i < inputIds.length; i += 1) {
      if (generation !== playbackGeneration || options.signal?.aborted || !pendingSamples) return;

      const samples = await pendingSamples;
      if (generation !== playbackGeneration || options.signal?.aborted) return;

      // Kick off synthesis of the NEXT chunk right before playing the current chunk.
      pendingSamples =
        i + 1 < inputIds.length ? synthesizeChunk(ort, session, inputIds[i + 1]) : null;

      if (!samples || samples.length === 0) continue;

      const audioBuffer = ctx.createBuffer(1, samples.length, SAMPLE_RATE);
      audioBuffer.getChannelData(0).set(samples);

      await new Promise<void>((resolve) => {
        if (generation !== playbackGeneration || options.signal?.aborted) {
          resolve();
          return;
        }
        const source = ctx.createBufferSource();
        source.buffer = audioBuffer;
        source.playbackRate.value = rate;
        source.connect(ctx.destination);
        activeSource = source;
        source.onended = () => {
          if (activeSource === source) activeSource = null;
          resolve();
        };
        source.start();
      });

      if (i + 1 < inputIds.length && generation === playbackGeneration && !options.signal?.aborted) {
        await new Promise((r) => window.setTimeout(r, 40));
      }
    }

    if (generation === playbackGeneration && !options.signal?.aborted) {
      options.onEnd?.();
    }
  } catch (error) {
    if (generation !== playbackGeneration || options.signal?.aborted) return;
    options.onError?.(
      error instanceof Error ? error.message : 'Could not synthesize Twi speech in the browser.'
    );
  } finally {
    options.signal?.removeEventListener('abort', onAbort);
  }
}
