import { registerPlugin } from '@capacitor/core';
import { playBase64Wav } from './kasaSpeechClient';

interface KasaOfflineTtsPlugin {
  synthesize(options: { inputIds: number[][] }): Promise<{ audioBase64: string }>;
}

interface OfflineTtsOptions {
  rate?: number;
  signal?: AbortSignal;
  onStart?: () => void;
  onEnd?: () => void;
  onError?: (message: string) => void;
}

const KasaOfflineTts = registerPlugin<KasaOfflineTtsPlugin>('KasaOfflineTts');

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

function splitIntoChunks(text: string): string[] {
  const sentences = text.match(/[^.!?]*[.!?]+|[^.!?]+/g) || [];
  const chunks: string[] = [];
  for (const sentence of sentences) {
    let remaining = sentence.trim();
    while (remaining.length > 180) {
      let splitAt = remaining.lastIndexOf(' ', 180);
      if (splitAt < 1) splitAt = 180;
      chunks.push(remaining.slice(0, splitAt).trim());
      remaining = remaining.slice(splitAt).trim();
    }
    if (remaining) chunks.push(remaining);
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
    options.onError?.('The text contains no characters supported by the offline Twi voice.');
    return;
  }

  options.onStart?.();
  try {
    const result = await KasaOfflineTts.synthesize({ inputIds });
    if (options.signal?.aborted) return;
    if (!result.audioBase64) {
      options.onError?.('The offline Kasa Twi voice returned no audio.');
      return;
    }
    playBase64Wav(result.audioBase64, 'audio/wav', options.rate ?? 0.95, {
      onEnd: options.onEnd,
      onError: options.onError,
    });
  } catch (error) {
    if (options.signal?.aborted) return;
    options.onError?.(error instanceof Error ? error.message : 'Offline Kasa Twi speech failed.');
  }
}
