import { Capacitor, registerPlugin, type PluginListenerHandle } from '@capacitor/core';
import {
  cancelWebKasaTtsDownload,
  deleteWebKasaTtsModel,
  downloadWebKasaTtsModel,
  getWebKasaTtsStatus,
  speakWebKasaTwi,
  stopWebKasaTwi,
  subscribeWebKasaTts,
  warmupWebKasaTts,
} from './kasaWebTts';

export type OfflinePackState =
  | 'not_downloaded'
  | 'bundled'
  | 'downloading'
  | 'verifying'
  | 'ready'
  | 'error'
  | 'unsupported';

export interface OfflineTtsStatus {
  status: OfflinePackState;
  ready: boolean;
  downloaded: boolean;
  hasBundledAsset: boolean;
  downloadedBytes: number;
  totalBytes: number;
  percent: number;
  freeStorageBytes: number;
  errorMessage: string;
}

interface KasaOfflineTtsPlugin {
  getStatus(): Promise<OfflineTtsStatus>;
  downloadModel(options?: { url?: string; sha256?: string }): Promise<OfflineTtsStatus>;
  cancelDownload(): Promise<void>;
  deleteModel(): Promise<OfflineTtsStatus>;
  warmup(): Promise<void>;
  speak(options: { inputIds: number[][]; rate: number }): Promise<void>;
  stop(): Promise<void>;
  addListener(
    eventName: 'downloadProgress',
    listenerFunc: (status: OfflineTtsStatus) => void
  ): Promise<PluginListenerHandle>;
}

interface OfflineTtsOptions {
  rate?: number;
  signal?: AbortSignal;
  onStart?: () => void;
  onEnd?: () => void;
  onError?: (message: string) => void;
}

const KasaOfflineTts = registerPlugin<KasaOfflineTtsPlugin>('KasaOfflineTts');

const DEFAULT_TTS_STATUS: OfflineTtsStatus = {
  status: 'unsupported',
  ready: false,
  downloaded: false,
  hasBundledAsset: false,
  downloadedBytes: 0,
  totalBytes: 112_161_740,
  percent: 0,
  freeStorageBytes: -1,
  errorMessage: '',
};

export async function getKasaTtsStatus(): Promise<OfflineTtsStatus> {
  if (Capacitor.getPlatform() === 'android') {
    try {
      return await KasaOfflineTts.getStatus();
    } catch (error) {
      return {
        ...DEFAULT_TTS_STATUS,
        status: 'error',
        errorMessage: error instanceof Error ? error.message : 'Could not check Kasa TTS pack.',
      };
    }
  }
  return getWebKasaTtsStatus();
}

export async function downloadKasaTtsModel(options?: {
  url?: string;
  sha256?: string;
}): Promise<OfflineTtsStatus> {
  if (Capacitor.getPlatform() === 'android') {
    return KasaOfflineTts.downloadModel(options);
  }
  return downloadWebKasaTtsModel(options);
}

export async function cancelKasaTtsDownload(): Promise<void> {
  if (Capacitor.getPlatform() === 'android') {
    await KasaOfflineTts.cancelDownload().catch(() => {});
    return;
  }
  cancelWebKasaTtsDownload();
}

export async function deleteKasaTtsModel(): Promise<OfflineTtsStatus> {
  if (Capacitor.getPlatform() === 'android') {
    return KasaOfflineTts.deleteModel();
  }
  return deleteWebKasaTtsModel();
}

export function onKasaTtsProgress(
  listener: (status: OfflineTtsStatus) => void
): Promise<PluginListenerHandle> | null {
  if (Capacitor.getPlatform() === 'android') {
    return KasaOfflineTts.addListener('downloadProgress', listener);
  }
  const unsubscribe = subscribeWebKasaTts(listener);
  return Promise.resolve({ remove: async () => unsubscribe() });
}

export function stopKasaTwiOffline(): void {
  if (Capacitor.getPlatform() === 'android') {
    void KasaOfflineTts.stop().catch((error: unknown) => {
      console.error('Could not stop Kasa Twi speech.', error);
    });
    return;
  }
  stopWebKasaTwi();
}

export async function warmupKasaTts(): Promise<void> {
  if (Capacitor.getPlatform() === 'android') {
    await KasaOfflineTts.warmup().catch(() => {});
    return;
  }
  await warmupWebKasaTts();
}

const TOKEN_IDS: Record<string, number> = {
  a: 0,
  'ʼ': 1,
  t: 2,
  '-': 3,
  n: 4,
  "'": 5,
  _: 6,
  '3': 7,
  ' ': 8,
  p: 9,
  m: 10,
  'á': 11,
  w: 12,
  y: 13,
  'ɛ': 14,
  f: 15,
  o: 16,
  g: 17,
  u: 18,
  k: 19,
  h: 20,
  l: 21,
  s: 22,
  '2': 23,
  e: 24,
  r: 25,
  i: 26,
  'ɔ': 27,
  d: 28,
  b: 29,
};

const TWI_ONES: Record<number, string> = {
  0: 'hwee',
  1: 'baako',
  2: 'mmienu',
  3: 'mmiɛnsa',
  4: 'nnan',
  5: 'nnum',
  6: 'nsia',
  7: 'nson',
  8: 'nwɔtwe',
  9: 'nkron',
};

const TWI_TENS: Record<number, string> = {
  10: 'edu',
  20: 'aduonu',
  30: 'aduasa',
  40: 'aduanan',
  50: 'aduonum',
  60: 'aduosia',
  70: 'aduɔson',
  80: 'aduɔwɔtwe',
  90: 'aduɔkron',
};

const GHANA_ACCENT_LEXICON: Record<string, string> = {
  market: 'maakɛt',
  transport: 'transpot',
  tomato: 'tomato',
  tomatoes: 'tomatos',
  camera: 'kamera',
  settings: 'setings',
  profile: 'profael',
  welcome: 'akwaaba',
  hello: 'akwaaba',
  price: 'praes',
  prices: 'praes',
  cedis: 'sidis',
  ghana: 'gaana',
  computer: 'komputa',
  location: 'lokeshon',
  screen: 'skreen',
  account: 'akaunt',
  opening: 'ɔpening',
  selling: 'sɛling',
  home: 'fie',
  back: 'bak',
};

function intToTwi(number: number): string {
  if (number < 0) return `minus ${intToTwi(-number)}`;
  if (number < 10) return TWI_ONES[number];
  if (number < 100) {
    const tens = Math.floor(number / 10) * 10;
    const remainder = number % 10;
    return remainder === 0 ? TWI_TENS[tens] : `${TWI_TENS[tens]} ${TWI_ONES[remainder]}`;
  }
  if (number < 1000) {
    const hundreds = Math.floor(number / 100);
    const remainder = number % 100;
    const base = hundreds === 1 ? 'ɔha' : `aha${TWI_ONES[hundreds]}`;
    return remainder === 0 ? base : `${base} ne ${intToTwi(remainder)}`;
  }
  return String(number);
}

function normalizeText(text: string): string {
  let cleaned = text.trim().toLowerCase().replace(/gh₵/g, 'cedis ').replace(/₵/g, 'cedis ');
  cleaned = cleaned.replace(/\bgharvest\b/g, 'ji harvest');
  for (const [english, twiBent] of Object.entries(GHANA_ACCENT_LEXICON)) {
    cleaned = cleaned.replace(new RegExp(`\\b${english}\\b`, 'g'), twiBent);
  }
  cleaned = cleaned.replace(/\b(\d+)\b/g, (match) => intToTwi(Number(match)));
  return cleaned.replace(/[^a-zɛɔ0-9\s.,!?'-]/g, ' ').split(/\s+/).filter(Boolean).join(' ');
}

function tokenize(text: string): number[] {
  const supportedText = [...text].filter((character) => character in TOKEN_IDS).join('').trim();
  const ids: number[] = [];
  const segments = supportedText.split(/(a)/);
  for (const segment of segments) {
    if (!segment) continue;
    if (segment === 'a') {
      ids.push(0);
      continue;
    }
    ids.push(0);
    for (const character of segment) {
      ids.push(TOKEN_IDS[character], 0);
    }
  }
  return ids;
}

/**
 * Split text into short natural clauses so the first chunk plays rapidly
 * (VITS runtime scales super-linearly with token length) while later chunks
 * synthesize seamlessly during playback.
 */
function splitIntoChunks(text: string): string[] {
  const sentences = text.match(/[^.!?;:]*[.!?;:]+|[^.!?;:]+/g) || [];
  const rawClauses: string[] = [];

  for (const sentence of sentences) {
    const trimmed = sentence.trim();
    if (!trimmed) continue;
    // Also split long sentences on commas for fast first-audio latency.
    if (trimmed.length > 70 && trimmed.includes(',')) {
      const parts = trimmed.split(/(?<=,)\s+/);
      for (const part of parts) {
        const cleaned = part.trim();
        if (cleaned) rawClauses.push(cleaned);
      }
    } else {
      rawClauses.push(trimmed);
    }
  }

  const chunks: string[] = [];
  for (const clause of rawClauses) {
    // Keep the very first chunk extra short (~60 chars) so speech starts fast.
    const maxLen = chunks.length === 0 ? 60 : 90;
    let remaining = clause.trim();
    while (remaining.length > maxLen) {
      let splitAt = remaining.lastIndexOf(' ', maxLen);
      if (splitAt < 20) splitAt = maxLen;
      chunks.push(remaining.slice(0, splitAt).trim());
      remaining = remaining.slice(splitAt).trim();
    }
    if (remaining) {
      // Merge tiny trailing words (<= 14 chars) with previous chunk if still compact.
      const prev = chunks[chunks.length - 1];
      if (prev && remaining.length <= 14 && prev.length + remaining.length + 1 <= maxLen) {
        chunks[chunks.length - 1] = `${prev} ${remaining}`;
      } else {
        chunks.push(remaining);
      }
    }
  }
  return chunks;
}

export async function speakKasaTwiOffline(text: string, options: OfflineTtsOptions = {}): Promise<void> {
  if (options.signal?.aborted) return;
  if (text.length > 2000) {
    options.onError?.('Offline Twi speech is limited to 2,000 characters per request.');
    return;
  }

  const normalized = normalizeText(text);
  const inputIds = splitIntoChunks(normalized)
    .map((chunk) => tokenize(`${chunk} `))
    .filter((chunk) => chunk.length > 0);
  if (inputIds.length === 0) {
    options.onError?.('The text contains no characters supported by the Kasa Twi voice.');
    return;
  }

  if (Capacitor.getPlatform() !== 'android') {
    await speakWebKasaTwi(inputIds, options);
    return;
  }

  options.onStart?.();
  try {
    await KasaOfflineTts.speak({ inputIds, rate: options.rate ?? 0.95 });
    if (options.signal?.aborted) return;
    options.onEnd?.();
  } catch (error) {
    if (options.signal?.aborted) return;
    options.onError?.(error instanceof Error ? error.message : 'Kasa Twi offline speech failed.');
  }
}
