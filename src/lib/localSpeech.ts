import { Capacitor } from '@capacitor/core';
import { SpeechRecognition } from '@capacitor-community/speech-recognition';
import { TextToSpeech } from '@capacitor-community/text-to-speech';
import { speakKasaTwiOffline, stopKasaTwiOffline } from './kasaOfflineTts';

export interface SpeechVoiceOption {
  name: string;
  lang: string;
  voiceURI: string;
  localService: boolean;
}

export interface AsrErrorInfo {
  code: string;
  message: string;
}

interface SpeechRecognitionAlternativeLike {
  transcript: string;
  confidence: number;
}

interface SpeechRecognitionResultLike {
  isFinal: boolean;
  length: number;
  [index: number]: SpeechRecognitionAlternativeLike;
}

interface SpeechRecognitionEventLike {
  resultIndex: number;
  results: {
    length: number;
    [index: number]: SpeechRecognitionResultLike;
  };
}

interface SpeechRecognitionErrorEventLike {
  error: string;
  message?: string;
}

interface SpeechRecognitionLike {
  lang: string;
  continuous: boolean;
  interimResults: boolean;
  maxAlternatives: number;
  onstart: (() => void) | null;
  onend: (() => void) | null;
  onresult: ((event: SpeechRecognitionEventLike) => void) | null;
  onerror: ((event: SpeechRecognitionErrorEventLike) => void) | null;
  start: () => void;
  stop: () => void;
  abort: () => void;
}

type SpeechRecognitionCtor = new () => SpeechRecognitionLike;

function getSpeechRecognitionCtor(): SpeechRecognitionCtor | null {
  if (typeof window === 'undefined') return null;
  const win = window as unknown as {
    SpeechRecognition?: SpeechRecognitionCtor;
    webkitSpeechRecognition?: SpeechRecognitionCtor;
  };
  return win.SpeechRecognition || win.webkitSpeechRecognition || null;
}

function isBrowserTtsSupported(): boolean {
  return typeof window !== 'undefined' && 'speechSynthesis' in window && typeof SpeechSynthesisUtterance !== 'undefined';
}

export function isTtsSupported(): boolean {
  return Capacitor.isNativePlatform() || isBrowserTtsSupported();
}

export function isAsrSupported(): boolean {
  return Capacitor.isNativePlatform() || getSpeechRecognitionCtor() !== null;
}

export function listLocalVoices(): SpeechVoiceOption[] {
  if (!isBrowserTtsSupported()) return [];
  return window.speechSynthesis.getVoices().map((v) => ({
    name: v.name,
    lang: v.lang,
    voiceURI: v.voiceURI,
    localService: v.localService,
  }));
}

export function stopSpeaking(): void {
  stopKasaTwiOffline();
  if (Capacitor.isNativePlatform()) {
    void TextToSpeech.stop().catch(() => {});
    return;
  }
  if (!isBrowserTtsSupported()) return;
  try {
    window.speechSynthesis.cancel();
  } catch {
    // ignore
  }
}

export interface SpeakOptions {
  lang?: 'en-GH' | 'tw';
  rate?: number;
  pitch?: number;
  voiceURI?: string;
  allowOfflineTwiFallback?: boolean;
  onStart?: () => void;
  onEnd?: () => void;
  onError?: (err: string) => void;
  signal?: AbortSignal;
}

function pickBestVoice(lang: 'en-GH' | 'tw', preferredURI?: string): SpeechSynthesisVoice | null {
  if (!isBrowserTtsSupported()) return null;
  const voices = window.speechSynthesis.getVoices();
  if (voices.length === 0) return null;

  if (preferredURI) {
    const exact = voices.find((v) => v.voiceURI === preferredURI);
    const isTwiVoice = exact && (/^tw(?:-|$)|^ak(?:-|$)/i.test(exact.lang) || /twi|akan/i.test(exact.name));
    const isEnglishVoice = exact && /^en(?:-|$)/i.test(exact.lang);
    if (exact && (lang === 'tw' ? isTwiVoice : isEnglishVoice)) {
      return exact;
    }
  }

  const candidates =
    lang === 'tw'
      ? ['ak-GH', 'tw-GH', 'ak', 'tw']
      : ['en-GH', 'en-NG', 'en-GB', 'en-US', 'en'];

  for (const tag of candidates) {
    const match = voices.find(
      (v) => v.lang.toLowerCase() === tag.toLowerCase() || v.lang.toLowerCase().startsWith(`${tag.toLowerCase()}-`)
    );
    if (match) return match;
  }

  if (lang === 'tw') {
    return voices.find((v) => /^tw(?:-|$)|^ak(?:-|$)/i.test(v.lang) || /twi|akan/i.test(v.name)) || null;
  }

  return voices.find((v) => /^en(?:-|$)/i.test(v.lang)) || null;
}

export function speakText(rawText: string, options: SpeakOptions = {}): boolean {
  const text = rawText.replace(/\s+/g, ' ').replace(/GH₵/g, 'Ghana cedis ').trim();
  if (!text) return false;

  if (Capacitor.isNativePlatform()) {
    if (Capacitor.getPlatform() === 'android' && options.lang === 'tw') {
      void speakKasaTwiOffline(text, options);
      return true;
    }
    void speakWithNativeTts(text, options);
    return true;
  }

  if (!isBrowserTtsSupported()) {
    options.onError?.('Text-to-speech is not supported by this browser.');
    return false;
  }

  try {
    window.speechSynthesis.cancel();
    const utterance = new SpeechSynthesisUtterance(text);
    const lang = options.lang || 'en-GH';
    const voice = pickBestVoice(lang, options.voiceURI);

    if (lang === 'tw' && !voice && options.allowOfflineTwiFallback !== false) {
      void speakKasaTwiOffline(text, options);
      return true;
    }
    if (lang === 'tw' && !voice) {
      options.onError?.('No Twi voice is available. Connect the Kasa TTS service or enable the offline Twi voice pack.');
      return false;
    }

    if (voice) {
      utterance.voice = voice;
      utterance.lang = voice.lang;
    } else {
      utterance.lang = 'en-GH';
    }

    utterance.rate = Math.min(1.5, Math.max(0.65, options.rate ?? 0.95));
    utterance.pitch = options.pitch ?? 1.0;

    utterance.onstart = () => options.onStart?.();
    utterance.onend = () => options.onEnd?.();
    utterance.onerror = (ev) => {
      if (ev.error === 'interrupted' || ev.error === 'canceled') return;
      options.onError?.(`Speech output error: ${ev.error}`);
    };

    window.speechSynthesis.speak(utterance);
    return true;
  } catch (err) {
    options.onError?.(err instanceof Error ? err.message : 'Unable to speak text.');
    return false;
  }
}

async function speakWithNativeTts(text: string, options: SpeakOptions): Promise<void> {
  const languages = options.lang === 'tw' ? ['ak-GH', 'tw-GH', 'ak', 'tw'] : ['en-GH', 'en-GB', 'en-US', 'en'];
  let started = false;
  let lastError: unknown;

  for (const lang of languages) {
    for (let attempt = 0; attempt < 5; attempt += 1) {
      try {
        if (!started) {
          options.onStart?.();
          started = true;
        }
        await TextToSpeech.speak({
          text,
          lang,
          rate: Math.min(1.5, Math.max(0.65, options.rate ?? 0.95)),
          pitch: options.pitch ?? 1,
          volume: 1,
          queueStrategy: 0,
        });
        options.onEnd?.();
        return;
      } catch (error) {
        lastError = error;
        const message = error instanceof Error ? error.message : String(error);
        if (/language is not supported/i.test(message)) break;
        if (!/not yet initialized/i.test(message) || attempt === 4) {
          options.onError?.(message || 'Android text-to-speech failed.');
          return;
        }
        await new Promise((resolve) => window.setTimeout(resolve, 250));
      }
    }
  }

  const message =
    options.lang === 'tw'
      ? 'This device has no Twi text-to-speech voice. Configure the Kasa Twi TTS worker.'
      : lastError instanceof Error
        ? lastError.message
        : 'No compatible English text-to-speech voice is installed.';
  options.onError?.(message);
}

export interface AsrSession {
  stop: () => void;
  abort: () => void;
}

export interface StartAsrOptions {
  lang?: 'en-GH' | 'tw';
  continuous?: boolean;
  onStart?: () => void;
  onInterim?: (text: string) => void;
  onFinal?: (text: string) => void;
  onEnd?: () => void;
  onError?: (error: AsrErrorInfo) => void;
}

function mapAsrError(code: string): string {
  switch (code) {
    case 'not-allowed':
    case 'service-not-allowed':
      return 'Microphone permission was denied. Allow microphone access in your browser settings.';
    case 'no-speech':
      return 'No speech was detected. Tap the microphone and speak clearly.';
    case 'audio-capture':
      return 'No microphone was found on this device.';
    case 'network':
      return 'Browser speech recognition service could not be reached. Check connectivity or type your request.';
    case 'aborted':
      return 'Listening stopped.';
    case 'language-not-supported':
      return 'Twi (Akan) speech recognition is not supported by this browser. Connect the Kasa Twi ASR worker.';
    default:
      return `Speech recognition error (${code}).`;
  }
}

export function startAsrSession(options: StartAsrOptions): AsrSession | null {
  if (Capacitor.isNativePlatform()) {
    let cancelled = false;
    let recognitionStarted = false;
    let finished = false;

    const finish = () => {
      if (finished) return;
      finished = true;
      options.onEnd?.();
    };

    const startNativeRecognition = async () => {
      try {
        const { available } = await SpeechRecognition.available();
        if (!available) {
          throw new Error('Android speech recognition is unavailable. Install or enable a speech recognition service.');
        }

        let permission = await SpeechRecognition.checkPermissions();
        if (permission.speechRecognition !== 'granted') {
          permission = await SpeechRecognition.requestPermissions();
        }
        if (permission.speechRecognition !== 'granted') {
          throw new Error('Microphone permission was denied. Allow microphone access in Android settings.');
        }
        if (cancelled) return;

        recognitionStarted = true;
        options.onStart?.();
        const result = await SpeechRecognition.start({
          language: options.lang === 'tw' ? 'ak-GH' : 'en-GH',
          maxResults: 1,
          partialResults: false,
          popup: false,
          prompt: options.lang === 'tw' ? 'Speak in Twi' : 'Speak in English',
        });
        if (cancelled) return;

        const transcript = result.matches?.[0]?.trim();
        if (transcript) {
          options.onFinal?.(transcript);
        } else {
          options.onError?.({ code: 'no-speech', message: mapAsrError('no-speech') });
        }
      } catch (error) {
        if (cancelled) return;
        const message = error instanceof Error ? error.message : 'Could not start Android speech recognition.';
        options.onError?.({
          code: 'native-recognition-failed',
          message,
        });
      } finally {
        finish();
      }
    };

    void startNativeRecognition();
    return {
      stop: () => {
        if (!recognitionStarted) {
          cancelled = true;
          finish();
          return;
        }
        void SpeechRecognition.stop().catch((error: unknown) => {
          if (!cancelled) {
            options.onError?.({
              code: 'native-stop-failed',
              message: error instanceof Error ? error.message : 'Could not stop Android speech recognition.',
            });
          }
        });
      },
      abort: () => {
        cancelled = true;
        void SpeechRecognition.stop().catch(() => {});
        finish();
      },
    };
  }

  const Ctor = getSpeechRecognitionCtor();
  if (!Ctor) {
    options.onError?.({
      code: 'unsupported',
      message: 'Voice recognition is not supported in this browser. Try Chrome, Edge, or Safari, or type below.',
    });
    return null;
  }

  try {
    const recognition = new Ctor();
    recognition.lang = options.lang === 'tw' ? 'ak-GH' : 'en-GH';
    recognition.continuous = Boolean(options.continuous);
    recognition.interimResults = true;
    recognition.maxAlternatives = 1;

    recognition.onstart = () => options.onStart?.();
    recognition.onend = () => options.onEnd?.();

    recognition.onresult = (event) => {
      let interim = '';
      let finalText = '';
      for (let i = event.resultIndex; i < event.results.length; i += 1) {
        const result = event.results[i];
        const transcript = result[0]?.transcript || '';
        if (result.isFinal) {
          finalText += transcript;
        } else {
          interim += transcript;
        }
      }
      if (interim.trim()) options.onInterim?.(interim.trim());
      if (finalText.trim()) options.onFinal?.(finalText.trim());
    };

    recognition.onerror = (event) => {
      if (event.error === 'aborted') return;
      options.onError?.({
        code: event.error,
        message: mapAsrError(event.error),
      });
    };

    recognition.start();
    return {
      stop: () => {
        try {
          recognition.stop();
        } catch {
          // ignore
        }
      },
      abort: () => {
        try {
          recognition.abort();
        } catch {
          // ignore
        }
      },
    };
  } catch (err) {
    options.onError?.({
      code: 'start-failed',
      message: err instanceof Error ? err.message : 'Could not start microphone listening.',
    });
    return null;
  }
}
