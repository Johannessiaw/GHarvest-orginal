import React from 'react';
import { MessageSquareText, Mic, MicOff, Square, Volume2 } from 'lucide-react';
import { useVoiceAssistant } from '../context/VoiceAssistantContext';

interface GlobalVoiceDockProps {
  elevatedBottom?: boolean;
}

export const GlobalVoiceDock: React.FC<GlobalVoiceDockProps> = ({ elevatedBottom = false }) => {
  const {
    isListening,
    isSpeaking,
    startListening,
    stopListening,
    readCurrentScreen,
    stop,
    setKofiOpen,
  } = useVoiceAssistant();

  return (
    <div
      className={`fixed left-3 z-40 flex items-center gap-1.5 rounded-full border border-[#CDA54D]/60 bg-[#10221B]/95 p-1.5 text-white shadow-xl backdrop-blur-md ${
        elevatedBottom ? 'bottom-20 md:left-[max(1rem,calc(50%-15.5rem))]' : 'bottom-4'
      }`}
      role="region"
      aria-label="Kofi voice controls"
    >
      <button
        type="button"
        onClick={() => (isListening ? stopListening() : startListening(true))}
        className={`flex h-9 w-9 items-center justify-center rounded-full transition ${
          isListening
            ? 'animate-pulse bg-red-600 text-white'
            : 'bg-[#CDA54D] text-[#10221B] hover:bg-[#d9b462]'
        }`}
        aria-label={isListening ? 'Stop listening' : 'Speak command to Kofi'}
        title={isListening ? 'Stop listening' : 'Speak command'}
      >
        {isListening ? <MicOff className="h-4 w-4" /> : <Mic className="h-4 w-4" />}
      </button>

      <button
        type="button"
        onClick={() => (isSpeaking ? stop() : readCurrentScreen())}
        className={`flex h-9 w-9 items-center justify-center rounded-full transition ${
          isSpeaking
            ? 'bg-red-600 text-white'
            : 'bg-white/15 text-white hover:bg-white/25'
        }`}
        aria-label={isSpeaking ? 'Stop reading' : 'Read this screen aloud'}
        title={isSpeaking ? 'Stop reading' : 'Read this screen'}
      >
        {isSpeaking ? <Square className="h-3.5 w-3.5 fill-white" /> : <Volume2 className="h-4 w-4" />}
      </button>

      <button
        type="button"
        onClick={() => setKofiOpen(true)}
        className="inline-flex h-9 items-center gap-1.5 rounded-full bg-[#194D3D] px-3 text-xs font-extrabold text-white hover:bg-[#2A6A4F]"
        aria-label="Open Kofi voice assistant"
      >
        <MessageSquareText className="h-3.5 w-3.5 text-[#E2BE67]" />
        <span>Kofi</span>
      </button>
    </div>
  );
};
