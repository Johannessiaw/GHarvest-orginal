import { Capacitor, registerPlugin, type PluginListenerHandle } from '@capacitor/core';

export type OfflineAsrState =
  | 'not_downloaded'
  | 'bundled'
  | 'downloading'
  | 'verifying'
  | 'ready'
  | 'runtime_missing'
  | 'error'
  | 'unsupported';

export interface OfflineAsrStatus {
  status: OfflineAsrState;
  runtimeAvailable: boolean;
  downloaded: boolean;
  hasBundledAsset: boolean;
  ready: boolean;
  downloadedBytes: number;
  totalBytes: number;
  percent: number;
  freeStorageBytes: number;
  errorMessage: string;
}

interface KasaOfflineAsrPlugin {
  getStatus(): Promise<OfflineAsrStatus>;
  downloadModel(options?: {
    baseUrl?: string;
    encoderUrl?: string;
    decoderUrl?: string;
    tokensUrl?: string;
    encoderSha256?: string;
    decoderSha256?: string;
    tokensSha256?: string;
  }): Promise<OfflineAsrStatus>;
  cancelDownload(): Promise<void>;
  deleteModel(): Promise<OfflineAsrStatus>;
  warmup(): Promise<void>;
  startRecording(): Promise<void>;
  stopAndTranscribe(options?: { language?: 'tw' | 'en-GH' }): Promise<{ transcript: string }>;
  abortRecording(): Promise<void>;
  addListener(
    eventName: 'downloadProgress',
    listenerFunc: (status: OfflineAsrStatus) => void
  ): Promise<PluginListenerHandle>;
  addListener(
    eventName: 'recordingLimitReached',
    listenerFunc: () => void
  ): Promise<PluginListenerHandle>;
}

const KasaOfflineAsr = registerPlugin<KasaOfflineAsrPlugin>('KasaOfflineAsr');

const DEFAULT_ASR_STATUS: OfflineAsrStatus = {
  status: 'unsupported',
  runtimeAvailable: false,
  downloaded: false,
  hasBundledAsset: false,
  ready: false,
  downloadedBytes: 0,
  totalBytes: 55 * 1024 * 1024,
  percent: 0,
  freeStorageBytes: -1,
  errorMessage: '',
};

export async function getKasaAsrStatus(): Promise<OfflineAsrStatus> {
  if (Capacitor.getPlatform() !== 'android') return DEFAULT_ASR_STATUS;
  try {
    return await KasaOfflineAsr.getStatus();
  } catch (error) {
    return {
      ...DEFAULT_ASR_STATUS,
      status: 'error',
      errorMessage: error instanceof Error ? error.message : 'Could not check Kasa ASR pack.',
    };
  }
}

export async function downloadKasaAsrModel(options?: {
  baseUrl?: string;
}): Promise<OfflineAsrStatus> {
  if (Capacitor.getPlatform() !== 'android') return DEFAULT_ASR_STATUS;
  return KasaOfflineAsr.downloadModel(options);
}

export async function cancelKasaAsrDownload(): Promise<void> {
  if (Capacitor.getPlatform() !== 'android') return;
  await KasaOfflineAsr.cancelDownload().catch(() => {});
}

export async function deleteKasaAsrModel(): Promise<OfflineAsrStatus> {
  if (Capacitor.getPlatform() !== 'android') return DEFAULT_ASR_STATUS;
  return KasaOfflineAsr.deleteModel();
}

export async function startKasaAsrRecording(): Promise<void> {
  if (Capacitor.getPlatform() !== 'android') {
    throw new Error('On-device Kasa ASR is available in the Android APK.');
  }
  await KasaOfflineAsr.startRecording();
}

export async function stopAndTranscribeKasaAsr(language: 'tw' | 'en-GH'): Promise<string> {
  if (Capacitor.getPlatform() !== 'android') return '';
  const result = await KasaOfflineAsr.stopAndTranscribe({ language });
  return result.transcript?.trim() || '';
}

export async function abortKasaAsrRecording(): Promise<void> {
  if (Capacitor.getPlatform() !== 'android') return;
  await KasaOfflineAsr.abortRecording().catch(() => {});
}

export async function warmupKasaAsr(): Promise<void> {
  if (Capacitor.getPlatform() !== 'android') return;
  await KasaOfflineAsr.warmup().catch(() => {});
}

export function onKasaAsrProgress(
  listener: (status: OfflineAsrStatus) => void
): Promise<PluginListenerHandle> | null {
  if (Capacitor.getPlatform() !== 'android') return null;
  return KasaOfflineAsr.addListener('downloadProgress', listener);
}

export function onKasaAsrLimitReached(
  listener: () => void
): Promise<PluginListenerHandle> | null {
  if (Capacitor.getPlatform() !== 'android') return null;
  return KasaOfflineAsr.addListener('recordingLimitReached', listener);
}
