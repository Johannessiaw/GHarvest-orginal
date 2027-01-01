import React, { useEffect, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import {
  Download,
  Mic,
  MicOff,
  Send,
  Settings2,
  Square,
  Trash2,
  Volume2,
  VolumeX,
  X,
} from 'lucide-react';
import { useVoiceAssistant } from '../context/VoiceAssistantContext';

export const KofiVoiceModal: React.FC = () => {
  const {
    kofiOpen,
    setKofiOpen,
    ttsSupported,
    voices,
    lang,
    rate,
    autoRead,
    voiceURI,
    isSpeaking,
    isListening,
    isConversationActive,
    isProcessingSpeech,
    interimTranscript,
    lastError,
    messages,
    offlineTtsStatus,
    offlineAsrStatus,
    speechBackendLabel,
    setLang,
    setRate,
    setAutoRead,
    setVoiceURI,
    downloadOfflineTts,
    cancelOfflineTtsDownload,
    deleteOfflineTts,
    speak,
    stop,
    startListening,
    stopListening,
    processCommand,
    readCurrentScreen,
    clearError,
  } = useVoiceAssistant();

  const [input, setInput] = useState('');
  const [showSettings, setShowSettings] = useState(false);
  const bottomRef = useRef<HTMLDivElement | null>(null);
  const voiceSessionActive = isConversationActive || isListening;
  const isAndroidPlatform = Capacitor.getPlatform() === 'android';
  const twiVoices = voices.filter(
    (voice) => /^tw(?:-|$)|^ak(?:-|$)/i.test(voice.lang) || /twi|akan/i.test(voice.name)
  );
  const deviceVoices = lang === 'tw'
    ? twiVoices
    : voices.filter((voice) => /^en(?:-|$)/i.test(voice.lang));

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [messages, interimTranscript, kofiOpen]);

  if (!kofiOpen) return null;

  const formatMb = (bytes: number) => `${(Math.max(0, bytes) / (1024 * 1024)).toFixed(1)} MB`;
  const needsVoicePackPrompt =
    isAndroidPlatform &&
    lang === 'tw' &&
    !offlineTtsStatus.ready &&
    offlineTtsStatus.status !== 'downloading' &&
    offlineTtsStatus.status !== 'verifying';

  const handleSend = (e: React.FormEvent) => {
    e.preventDefault();
    const text = input.trim();
    if (!text) return;
    processCommand(text);
    setInput('');
  };

  const quickCommands = [
    'Read this screen',
    'Open market',
    'Find tomatoes',
    'Check my cart',
    'I want to sell',
    'Find an aboboya',
    'Any outbreaks',
    'Help',
  ];

  return (
    <div
      data-kofi-modal="true"
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/55 p-3 sm:p-4"
    >
      <div className="flex h-[min(34rem,78vh)] max-h-[78dvh] w-full max-w-sm flex-col overflow-hidden rounded-3xl bg-white shadow-2xl dark:bg-[#171B19]">
        {/* Header */}
        <div className="flex items-center justify-between bg-gradient-to-r from-[#194D3D] to-[#2A6A4F] px-5 py-3.5 text-white">
          <div className="min-w-0 pr-2">
            <h2 className="text-base font-extrabold">Kofi Voice Assistant</h2>
            <p className="truncate text-[10px] text-white/85">
              ai,asr,tts Local AI • {speechBackendLabel}
            </p>
          </div>
          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={() => setShowSettings((s) => !s)}
              className="rounded-full bg-white/15 p-2 hover:bg-white/25"
              aria-label="Voice settings"
            >
              <Settings2 className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={() => setKofiOpen(false)}
              className="rounded-full bg-white/15 p-2 hover:bg-white/25"
              aria-label="Close Kofi dialog"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        {/* Controls Bar */}
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#DAE2DB] bg-[#F5F7F5] px-4 py-2 dark:border-[#303734] dark:bg-[#111A16]">
          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={readCurrentScreen}
              className="inline-flex items-center gap-1.5 rounded-lg bg-[#194D3D] px-2.5 py-1.5 text-[11px] font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              <Volume2 className="h-3.5 w-3.5" />
              Read screen
            </button>
            {isSpeaking && (
              <button
                type="button"
                onClick={stop}
                className="inline-flex items-center gap-1 rounded-lg bg-red-600 px-2.5 py-1.5 text-[11px] font-bold text-white"
              >
                <Square className="h-3 w-3 fill-white" />
                Stop
              </button>
            )}
          </div>

          <div className="flex rounded-lg bg-white p-0.5 text-[11px] font-bold shadow-sm dark:bg-[#171B19]">
            <button
              type="button"
              onClick={() => setLang('en-GH')}
              aria-pressed={lang === 'en-GH'}
              className={`rounded-md px-2 py-1 ${
                lang === 'en-GH'
                  ? 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                  : 'text-[#52665A] dark:text-[#AEB7B2]'
              }`}
            >
              English
            </button>
            <button
              type="button"
              onClick={() => setLang('tw')}
              aria-pressed={lang === 'tw'}
              className={`rounded-md px-2 py-1 ${
                lang === 'tw'
                  ? 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                  : 'text-[#52665A] dark:text-[#AEB7B2]'
              }`}
            >
              Twi
            </button>
          </div>
        </div>

        {/* First-launch inline prompt for the on-device Kasa voice */}
        {needsVoicePackPrompt && !showSettings && (
          <div className="flex items-center justify-between gap-2 border-b border-[#DAE2DB] bg-[#CDA54D]/15 px-4 py-2 text-[11px] text-[#10221B] dark:border-[#303734] dark:text-[#F3D892]">
            <span className="leading-snug">
              Download your Kasa Twi voice pack (~107 MB) once to hear Kofi speak in Twi with zero API.
            </span>
            <button
              type="button"
              onClick={() => void downloadOfflineTts()}
              className="shrink-0 rounded-lg bg-[#194D3D] px-2.5 py-1.5 text-[10px] font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Download
            </button>
          </div>
        )}

        {/* Live download progress bar visible even when settings panel is closed */}
        {isAndroidPlatform && !showSettings &&
          (offlineTtsStatus.status === 'downloading' || offlineTtsStatus.status === 'verifying') && (
            <div className="border-b border-[#DAE2DB] bg-[#F5F7F5] px-4 py-2 text-[11px] dark:border-[#303734] dark:bg-[#111A16]">
              <div className="flex items-center justify-between gap-2">
                <span className="font-semibold text-[#10221B] dark:text-[#F3F5F4]">
                  {offlineTtsStatus.status === 'verifying'
                    ? 'Verifying Kasa Twi voice pack...'
                    : `Downloading Kasa Twi voice pack ${offlineTtsStatus.percent}% (${formatMb(offlineTtsStatus.downloadedBytes)} / ${formatMb(offlineTtsStatus.totalBytes)})`}
                </span>
                <button
                  type="button"
                  onClick={() => void cancelOfflineTtsDownload()}
                  className="shrink-0 rounded-md border border-red-500 px-2 py-0.5 text-[10px] font-bold text-red-600 dark:text-red-400"
                >
                  Cancel
                </button>
              </div>
              <div className="mt-1.5 h-1.5 w-full overflow-hidden rounded-full bg-[#DAE2DB] dark:bg-[#303734]">
                <div
                  className="h-full rounded-full bg-[#194D3D] transition-all dark:bg-[#3AA775]"
                  style={{ width: `${Math.max(4, offlineTtsStatus.percent)}%` }}
                />
              </div>
            </div>
          )}

        {/* Settings panel */}
        {showSettings && (
          <div className="space-y-3 border-b border-[#DAE2DB] bg-[#F5F7F5]/70 px-4 py-3 text-xs dark:border-[#303734] dark:bg-[#111A16]/70">
            <label className="flex items-center justify-between font-semibold">
              <span>Auto-read each screen on open</span>
              <input
                type="checkbox"
                checked={autoRead}
                onChange={(e) => setAutoRead(e.target.checked)}
                className="h-4 w-4 accent-[#194D3D]"
              />
            </label>
            <div className="flex items-center justify-between gap-3">
              <span className="font-semibold">Speech speed ({rate.toFixed(2)}x)</span>
              <input
                type="range"
                min={0.7}
                max={1.35}
                step={0.05}
                value={rate}
                onChange={(e) => setRate(Number(e.target.value))}
                className="w-36 accent-[#194D3D]"
              />
            </div>
            {deviceVoices.length > 0 && (
              <div>
                <label className="mb-1 block font-semibold">
                  {lang === 'tw' && Capacitor.getPlatform() === 'android'
                    ? 'Twi offline voice (bundled Kasa model)'
                    : `${lang === 'tw' ? 'Twi' : 'English'} device voice (browser fallback)`}
                </label>
                <select
                  value={voiceURI || ''}
                  onChange={(e) => setVoiceURI(e.target.value || undefined)}
                  className="w-full rounded-lg border border-[#DAE2DB] bg-white px-2.5 py-1.5 text-xs dark:border-[#303734] dark:bg-[#171B19]"
                >
                  <option value="">Automatic best voice</option>
                  {deviceVoices.map((v) => (
                    <option key={v.voiceURI} value={v.voiceURI}>
                      {v.name} ({v.lang}){v.localService ? ' • local' : ''}
                    </option>
                  ))}
                </select>
              </div>
            )}
            <div className="space-y-2.5 border-t border-[#DAE2DB] pt-2.5 dark:border-[#303734]">
              <p className="font-bold text-[#10221B] dark:text-[#F3F5F4]">
                Kasa Twi speech
              </p>

              {!isAndroidPlatform && (
                <p className="text-[11px] leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
                  Chrome uses the connected Kasa service for Twi speech and does not load the large offline voice model into browser memory.
                </p>
              )}

              {isAndroidPlatform && (
                <div className="rounded-xl border border-[#DAE2DB] bg-white p-2.5 dark:border-[#303734] dark:bg-[#171B19]">
                  <div className="flex items-center justify-between gap-2">
                    <div className="min-w-0">
                      <p className="font-semibold">Kasa Twi Voice (TTS)</p>
                      <p className="text-[10px] text-[#52665A] dark:text-[#AEB7B2]">
                        {offlineTtsStatus.hasBundledAsset && offlineTtsStatus.status !== 'error'
                          ? 'Included in APK • ready offline'
                          : offlineTtsStatus.status === 'ready'
                            ? `Ready offline • ${formatMb(offlineTtsStatus.totalBytes)}`
                            : offlineTtsStatus.status === 'bundled'
                              ? 'Pre-bundled — unpacks on first speak'
                              : offlineTtsStatus.status === 'downloading'
                                ? `Downloading ${offlineTtsStatus.percent}% (${formatMb(offlineTtsStatus.downloadedBytes)} / ${formatMb(offlineTtsStatus.totalBytes)})`
                                : offlineTtsStatus.status === 'verifying'
                                  ? 'Verifying SHA-256 checksum...'
                                  : offlineTtsStatus.status === 'error'
                                    ? offlineTtsStatus.errorMessage || 'Download failed. Tap Download to retry.'
                                    : `Not downloaded • ${formatMb(offlineTtsStatus.totalBytes)} one-time`}
                      </p>
                    </div>
                    {offlineTtsStatus.status === 'downloading' || offlineTtsStatus.status === 'verifying' ? (
                      <button
                        type="button"
                        onClick={() => void cancelOfflineTtsDownload()}
                        className="shrink-0 rounded-lg border border-red-500 px-2 py-1 text-[10px] font-bold text-red-600 dark:text-red-400"
                      >
                        Cancel
                      </button>
                    ) : offlineTtsStatus.hasBundledAsset && offlineTtsStatus.status !== 'error' ? null : offlineTtsStatus.downloaded ? (
                      <button
                        type="button"
                        onClick={() => void deleteOfflineTts()}
                        className="inline-flex shrink-0 items-center gap-1 rounded-lg border border-[#DAE2DB] px-2 py-1 text-[10px] font-bold text-[#52665A] hover:text-red-600 dark:border-[#303734] dark:text-[#AEB7B2]"
                      >
                        <Trash2 className="h-3 w-3" />
                        Remove
                      </button>
                    ) : (
                      <button
                        type="button"
                        onClick={() => void downloadOfflineTts()}
                        className="inline-flex shrink-0 items-center gap-1 rounded-lg bg-[#194D3D] px-2.5 py-1 text-[10px] font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
                      >
                        <Download className="h-3 w-3" />
                        {offlineTtsStatus.status === 'error' ? 'Retry' : 'Download'}
                      </button>
                    )}
                  </div>
                  {(offlineTtsStatus.status === 'downloading' || offlineTtsStatus.status === 'verifying') && (
                    <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-[#DAE2DB] dark:bg-[#303734]">
                      <div
                        className="h-full rounded-full bg-[#194D3D] transition-all dark:bg-[#3AA775]"
                        style={{ width: `${Math.max(4, offlineTtsStatus.percent)}%` }}
                      />
                    </div>
                  )}
                </div>
              )}

              {/* Android uses its speech service unless the Kasa offline model is ready. */}
              {isAndroidPlatform && (
                <div className="rounded-xl border border-[#DAE2DB] bg-white p-2.5 dark:border-[#303734] dark:bg-[#171B19]">
                  <p className="font-semibold">Speech recognition</p>
                  <p className="text-[10px] text-[#52665A] dark:text-[#AEB7B2]">
                    {offlineAsrStatus.ready
                      ? 'Kasa offline recognition is ready on this device.'
                      : `Using Android speech recognition. An internet connection and Twi language support from your device’s speech service may be required.`}
                  </p>
                </div>
              )}
            </div>
          </div>
        )}

        {/* Error banner */}
        {lastError && (
          <div className="flex items-center justify-between gap-2 bg-amber-50 px-4 py-2 text-[11px] font-medium text-amber-900 dark:bg-amber-950/50 dark:text-amber-200">
            <span className="flex items-center gap-1.5">
              <VolumeX className="h-3.5 w-3.5 shrink-0" />
              {lastError}
            </span>
            <button type="button" onClick={clearError} aria-label="Dismiss error">
              <X className="h-3.5 w-3.5" />
            </button>
          </div>
        )}

        {/* Conversation */}
        <div className="min-h-0 flex-1 space-y-2.5 overflow-y-auto p-4">
          {messages.map((m) => (
            <div
              key={m.id}
              className={`flex flex-col ${m.sender === 'user' ? 'items-end' : 'items-start'}`}
            >
              <div
                className={`max-w-[88%] rounded-2xl px-3.5 py-2.5 text-sm leading-relaxed ${
                  m.sender === 'user'
                    ? 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                    : 'bg-[#F5F7F5] text-[#10221B] dark:bg-[#111A16] dark:text-[#F3F5F4]'
                }`}
              >
                {m.text}
              </div>
              {m.sender === 'kofi' && ttsSupported && (
                <button
                  type="button"
                  onClick={() => speak(m.text)}
                  className="mt-1 inline-flex items-center gap-1 px-1 text-[10px] font-semibold text-[#52665A] hover:text-[#194D3D] dark:text-[#AEB7B2] dark:hover:text-[#3AA775]"
                >
                  <Volume2 className="h-3 w-3" /> Hear again
                </button>
              )}
            </div>
          ))}

          {(isListening || isProcessingSpeech) && (
            <div className="rounded-2xl border border-[#CDA54D] bg-[#CDA54D]/15 px-3.5 py-2.5 text-xs font-semibold text-[#10221B] dark:text-[#F3D892]">
              {isProcessingSpeech
                ? interimTranscript || 'Transcribing speech...'
                : `Listening... ${interimTranscript || 'Speak now'}`}
            </div>
          )}
          <div ref={bottomRef} />
        </div>

        {/* Quick Voice Command Chips */}
        <div className="no-scrollbar flex gap-1.5 overflow-x-auto border-t border-[#DAE2DB] px-3 py-2 dark:border-[#303734]">
          {quickCommands.map((cmd) => (
            <button
              type="button"
              key={cmd}
              onClick={() => processCommand(cmd)}
              className="shrink-0 rounded-xl bg-[#F5F7F5] px-2.5 py-1.5 text-[11px] font-semibold text-[#10221B] hover:bg-[#DAE2DB] dark:bg-[#111A16] dark:text-[#F3F5F4] dark:hover:bg-[#303734]"
            >
              {cmd}
            </button>
          ))}
        </div>

        {/* Input Bar */}
        <form
          onSubmit={handleSend}
          className="flex items-center gap-2 border-t border-[#DAE2DB] p-3 dark:border-[#303734]"
        >
          <button
            type="button"
            onClick={() => (voiceSessionActive ? stopListening() : startListening(true))}
            className={`flex h-11 w-11 shrink-0 items-center justify-center rounded-full shadow transition ${
              voiceSessionActive
                ? 'animate-pulse bg-red-600 text-white'
                : 'bg-[#CDA54D] text-[#10221B] hover:bg-[#d9b462]'
            }`}
            aria-label={voiceSessionActive ? 'Stop conversation' : 'Start live conversation'}
          >
            {voiceSessionActive ? <MicOff className="h-5 w-5" /> : <Mic className="h-5 w-5" />}
          </button>
          <input
            type="text"
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder={
              lang === 'tw' ? 'Kasa anaa kyerɛw (e.g. bue market)...' : 'Speak or type a command...'
            }
            className="flex-1 rounded-full border border-[#DAE2DB] bg-[#F5F7F5] px-4 py-2.5 text-sm text-[#10221B] outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16] dark:text-[#F3F5F4]"
          />
          <button
            type="submit"
            className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-[#194D3D] text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
            aria-label="Send command"
          >
            <Send className="h-4 w-4" />
          </button>
        </form>
      </div>
    </div>
  );
};
