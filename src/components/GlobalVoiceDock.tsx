import React, { useEffect, useRef, useState } from 'react';
import { AudioLines, MessageSquareText, Mic, MicOff, X } from 'lucide-react';
import { useVoiceAssistant } from '../context/VoiceAssistantContext';
import { readStorage, writeStorage } from '../lib/storage';

interface WaveStrand {
  colorStart: string;
  colorEnd: string;
  amplitude: number;
  frequency: number;
  phase: number;
  opacity: number;
  width: number;
}

const WAVE_STRANDS: WaveStrand[] = [
  { colorStart: '#E6B842', colorEnd: '#F2D179', amplitude: 25, frequency: 1.2, phase: 0, opacity: 0.95, width: 1.8 },
  { colorStart: '#C29B38', colorEnd: '#DFBA5D', amplitude: 18, frequency: 1.8, phase: 1.25, opacity: 0.78, width: 1.5 },
  { colorStart: '#92999A', colorEnd: '#D5D8D6', amplitude: 21, frequency: 1.5, phase: 2.1, opacity: 0.72, width: 1.5 },
  { colorStart: '#6E7776', colorEnd: '#B8C0BC', amplitude: 15, frequency: 2.2, phase: 3.9, opacity: 0.62, width: 1.2 },
  { colorStart: '#FFD700', colorEnd: '#B0BEC5', amplitude: 10, frequency: 2.7, phase: 1.05, opacity: 0.82, width: 1.2 },
];

interface FloatingPosition {
  right: number;
  bottom: number;
}

interface ControlSize {
  width: number;
  height: number;
}

const CHAT_POSITION_KEY = 'gharvest.chat-dock-position.v1';
const LIVE_AI_POSITION_KEY = 'gharvest.live-ai-dock-position.v1';
const CHAT_CONTROL_SIZE = { width: 48, height: 48 };
const LIVE_AI_CONTROL_SIZE = { width: 56, height: 56 };
const CHAT_INITIAL_POSITION = { right: 16, bottom: 186 };
const LIVE_AI_INITIAL_POSITION = { right: 16, bottom: 96 };
const CHAT_VERTICAL_RANGE = { minBottom: 176 };
const LIVE_AI_VERTICAL_RANGE = { minBottom: 80 };

function getWelcomeHeadingTop(): number {
  const heading = document.querySelector<HTMLElement>('[data-home-welcome-heading]');
  const headingTop = heading?.getBoundingClientRect().top;
  if (
    typeof headingTop === 'number' &&
    headingTop >= 80 &&
    headingTop < window.innerHeight * 0.6
  ) {
    return headingTop;
  }
  return Math.min(120, Math.max(80, window.innerHeight * 0.14));
}

function clampFloatingPosition(
  position: FloatingPosition,
  size: ControlSize,
  verticalRange: { minBottom: number }
): FloatingPosition {
  const maxRight = Math.max(8, window.innerWidth - size.width - 8);
  const screenMaxBottom = Math.max(8, window.innerHeight - size.height - 8);
  const headingMaxBottom = window.innerHeight - size.height - getWelcomeHeadingTop();
  const minBottom = Math.min(verticalRange.minBottom, screenMaxBottom);
  const maxBottom = Math.max(minBottom, Math.min(headingMaxBottom, screenMaxBottom));
  return {
    right: Math.min(maxRight, Math.max(8, position.right)),
    bottom: Math.min(maxBottom, Math.max(minBottom, position.bottom)),
  };
}

function snapFloatingPositionToEdge(
  position: FloatingPosition,
  size: ControlSize,
  verticalRange: { minBottom: number }
): FloatingPosition {
  const clamped = clampFloatingPosition(position, size, verticalRange);
  const leftEdgeRight = Math.max(8, window.innerWidth - size.width - 8);
  const midpoint = (8 + leftEdgeRight) / 2;
  return {
    ...clamped,
    right: clamped.right > midpoint ? leftEdgeRight : 8,
  };
}

function useFloatingPosition(
  storageKey: string,
  initialPosition: FloatingPosition,
  size: ControlSize,
  verticalRange: { minBottom: number }
) {
  const [position, setPosition] = useState(() => {
    const saved = readStorage<Partial<FloatingPosition> | null>(storageKey, null);
    const candidate =
      saved &&
      typeof saved.right === 'number' &&
      Number.isFinite(saved.right) &&
      typeof saved.bottom === 'number' &&
      Number.isFinite(saved.bottom)
        ? { right: saved.right, bottom: saved.bottom }
        : initialPosition;
    return typeof window === 'undefined'
      ? candidate
      : snapFloatingPositionToEdge(candidate, size, verticalRange);
  });
  const positionRef = useRef(position);
  const dragRef = useRef<{
    pointerId: number;
    startX: number;
    startY: number;
    origin: FloatingPosition;
    moved: boolean;
    horizontalMoved: boolean;
  } | null>(null);
  const suppressClickRef = useRef(false);
  const [dragging, setDragging] = useState(false);

  useEffect(() => {
    positionRef.current = position;
  }, [position]);

  useEffect(() => {
    const keepOnScreen = () => {
      setPosition((current) => {
        const next = snapFloatingPositionToEdge(
          current,
          size,
          verticalRange
        );
        if (next.right === current.right && next.bottom === current.bottom) return current;
        positionRef.current = next;
        return next;
      });
    };
    window.addEventListener('resize', keepOnScreen);
    window.addEventListener('scroll', keepOnScreen, true);
    return () => {
      window.removeEventListener('resize', keepOnScreen);
      window.removeEventListener('scroll', keepOnScreen, true);
    };
  }, [size, verticalRange]);

  const onPointerDown = (event: React.PointerEvent<HTMLButtonElement>) => {
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    dragRef.current = {
      pointerId: event.pointerId,
      startX: event.clientX,
      startY: event.clientY,
      origin: positionRef.current,
      moved: false,
      horizontalMoved: false,
    };
    setDragging(true);
  };

  const onPointerMove = (event: React.PointerEvent<HTMLButtonElement>) => {
    const drag = dragRef.current;
    if (!drag || drag.pointerId !== event.pointerId) return;
    const deltaX = event.clientX - drag.startX;
    const deltaY = event.clientY - drag.startY;
    if (!drag.moved && Math.hypot(deltaX, deltaY) < 4) return;
    drag.moved = true;
    if (Math.abs(deltaX) >= 4) drag.horizontalMoved = true;
    const next = clampFloatingPosition(
      { right: drag.origin.right - deltaX, bottom: drag.origin.bottom - deltaY },
      size,
      verticalRange
    );
    positionRef.current = next;
    setPosition(next);
  };

  const finishDrag = (event: React.PointerEvent<HTMLButtonElement>) => {
    const drag = dragRef.current;
    if (!drag || drag.pointerId !== event.pointerId) return;
    if (drag.horizontalMoved) {
      const snapped = snapFloatingPositionToEdge(positionRef.current, size, verticalRange);
      positionRef.current = snapped;
      setPosition(snapped);
    }
    if (drag.moved) {
      writeStorage(storageKey, positionRef.current);
      suppressClickRef.current = true;
      window.setTimeout(() => {
        suppressClickRef.current = false;
      }, 300);
    }
    dragRef.current = null;
    setDragging(false);
  };

  const ignoreClickAfterDrag = () => {
    if (!suppressClickRef.current) return false;
    suppressClickRef.current = false;
    return true;
  };

  return {
    position,
    dragging,
    ignoreClickAfterDrag,
    pointerHandlers: {
      onPointerDown,
      onPointerMove,
      onPointerUp: finishDrag,
      onPointerCancel: finishDrag,
    },
  };
}

function drawAudioWave(canvas: HTMLCanvasElement, phase: number, intensity: number): void {
  const bounds = canvas.getBoundingClientRect();
  if (!bounds.width || !bounds.height) return;

  const ratio = Math.min(window.devicePixelRatio || 1, 2);
  const pixelWidth = Math.round(bounds.width * ratio);
  const pixelHeight = Math.round(bounds.height * ratio);
  if (canvas.width !== pixelWidth || canvas.height !== pixelHeight) {
    canvas.width = pixelWidth;
    canvas.height = pixelHeight;
  }

  const context = canvas.getContext('2d');
  if (!context) return;
  context.setTransform(ratio, 0, 0, ratio, 0, 0);
  context.clearRect(0, 0, bounds.width, bounds.height);

  const middle = bounds.height / 2;
  if (intensity <= 0) {
    const gradient = context.createLinearGradient(0, 0, bounds.width, 0);
    gradient.addColorStop(0, 'rgba(230,184,66,0)');
    gradient.addColorStop(0.5, 'rgba(230,184,66,0.9)');
    gradient.addColorStop(1, 'rgba(230,184,66,0)');
    context.beginPath();
    context.moveTo(0, middle);
    context.lineTo(bounds.width, middle);
    context.strokeStyle = gradient;
    context.lineWidth = 1.5;
    context.stroke();
    return;
  }

  for (const strand of WAVE_STRANDS) {
    const gradient = context.createLinearGradient(0, middle, bounds.width, middle);
    gradient.addColorStop(0, strand.colorStart);
    gradient.addColorStop(0.5, strand.colorEnd);
    gradient.addColorStop(1, strand.colorStart);
    context.beginPath();
    for (let x = 0; x <= bounds.width; x += 2) {
      const normalizedX = x / bounds.width;
      const envelope = Math.sin(normalizedX * Math.PI);
      const wave =
        Math.sin(normalizedX * strand.frequency * Math.PI * 2 - phase + strand.phase) +
        0.2 * Math.sin(normalizedX * strand.frequency * Math.PI * 5 + phase * 0.7);
      const y = middle + wave * strand.amplitude * intensity * envelope;
      if (x === 0) context.moveTo(x, y);
      else context.lineTo(x, y);
    }
    context.globalAlpha = strand.opacity;
    context.strokeStyle = gradient;
    context.lineWidth = strand.width;
    context.lineCap = 'round';
    context.shadowColor = '#E6B842';
    context.shadowBlur = intensity > 0.5 ? 7 : 3;
    context.stroke();
    context.globalAlpha = 1;
    context.shadowBlur = 0;
  }
}

const GoldenAudioWave: React.FC<{ active: boolean; intensity: number }> = ({
  active,
  intensity,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;

    let frameId = 0;
    let phase = 0;
    const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const draw = () => {
      drawAudioWave(canvas, phase, intensity);
    };
    const animate = (time: number) => {
      phase = time * 0.0015;
      draw();
      frameId = window.requestAnimationFrame(animate);
    };

    draw();
    if (active && !reducedMotion) {
      frameId = window.requestAnimationFrame(animate);
    }
    window.addEventListener('resize', draw);
    return () => {
      window.cancelAnimationFrame(frameId);
      window.removeEventListener('resize', draw);
    };
  }, [active, intensity]);

  return <canvas ref={canvasRef} className="h-20 w-full" aria-hidden="true" />;
};

export const GlobalVoiceDock: React.FC = () => {
  const {
    isListening,
    isConversationActive,
    isSpeaking,
    isProcessingSpeech,
    startListening,
    stopListening,
    stop,
    setKofiOpen,
  } = useVoiceAssistant();
  const [panelOpen, setPanelOpen] = useState(false);
  const chatPosition = useFloatingPosition(
    CHAT_POSITION_KEY,
    CHAT_INITIAL_POSITION,
    CHAT_CONTROL_SIZE,
    CHAT_VERTICAL_RANGE
  );
  const liveAiPosition = useFloatingPosition(
    LIVE_AI_POSITION_KEY,
    LIVE_AI_INITIAL_POSITION,
    LIVE_AI_CONTROL_SIZE,
    LIVE_AI_VERTICAL_RANGE
  );
  const voiceSessionActive = isConversationActive || isListening;
  const waveActive = voiceSessionActive || isSpeaking || isProcessingSpeech;
  const waveIntensity = isSpeaking ? 0.8 : isListening ? 0.65 : isProcessingSpeech ? 0.38 : 0.26;
  const showWavePanel = panelOpen || waveActive;

  const stopConversation = () => {
    stopListening();
    stop();
    setPanelOpen(false);
  };

  const toggleConversation = () => {
    if (voiceSessionActive || isSpeaking || isProcessingSpeech) {
      stopConversation();
      return;
    }
    setPanelOpen(true);
    startListening(true);
  };

  return (
    <>
      {showWavePanel && (
        <section
          className="pointer-events-none fixed inset-x-0 bottom-[4.25rem] z-40"
          aria-label="Live AI sound waves"
        >
          <div className="relative w-full">
            <button
              type="button"
              onClick={stopConversation}
              className="pointer-events-auto absolute left-3 top-1/2 z-10 flex h-8 w-8 -translate-y-1/2 items-center justify-center rounded-full border border-white/75 bg-red-600 text-white shadow-lg hover:bg-red-700"
              aria-label="Close Live AI waves"
            >
              <X className="h-4 w-4" />
            </button>
            <div className="pl-12">
              <GoldenAudioWave active={waveActive} intensity={waveActive ? waveIntensity : 0} />
            </div>
          </div>
        </section>
      )}

      <button
        type="button"
        onClick={(event) => {
          if (chatPosition.ignoreClickAfterDrag()) {
            event.preventDefault();
            return;
          }
          setKofiOpen(true);
        }}
        {...chatPosition.pointerHandlers}
        style={{ right: chatPosition.position.right, bottom: chatPosition.position.bottom }}
        className={`fixed z-50 flex h-12 w-12 items-center justify-center rounded-full border border-white/25 bg-[#194D3D] text-[#F2D179] shadow-xl transition-transform hover:scale-105 hover:bg-[#2A6A4F] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[#E6B842] touch-none ${
          chatPosition.dragging ? 'cursor-grabbing' : 'cursor-grab'
        }`}
        aria-label="Open Kofi chat; drag to move"
        title="Open Kofi chat — drag to move"
      >
        <MessageSquareText className="h-5 w-5" />
      </button>

      <button
        type="button"
        onClick={(event) => {
          if (liveAiPosition.ignoreClickAfterDrag()) {
            event.preventDefault();
            return;
          }
          toggleConversation();
        }}
        {...liveAiPosition.pointerHandlers}
        style={{ right: liveAiPosition.position.right, bottom: liveAiPosition.position.bottom }}
        className={`fixed z-50 flex h-14 w-14 items-center justify-center rounded-full border-2 shadow-xl transition-transform hover:scale-105 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[#E6B842] touch-none ${
          liveAiPosition.dragging ? 'cursor-grabbing' : 'cursor-grab'
        } ${
          voiceSessionActive
            ? 'border-[#F2D179] bg-[#CDA54D] text-[#10221B]'
            : isSpeaking
              ? 'border-[#E6B842] bg-[#194D3D] text-[#F2D179]'
              : 'border-[#CDA54D]/80 bg-[#10221B] text-[#F2D179] hover:bg-[#194D3D]'
        }`}
        aria-label={voiceSessionActive ? 'Stop live AI conversation; drag to move' : 'Start live AI conversation; drag to move'}
        aria-pressed={voiceSessionActive}
        title={voiceSessionActive ? 'Stop live conversation — drag to move' : 'Talk to Kofi — drag to move'}
      >
        {voiceSessionActive ? (
          <MicOff className="h-6 w-6" />
        ) : isSpeaking ? (
          <Mic className="h-6 w-6" />
        ) : (
          <AudioLines className="h-6 w-6" />
        )}
        {waveActive && (
          <span className="absolute -right-0.5 -top-0.5 h-3 w-3 rounded-full border-2 border-[#10221B] bg-[#E6B842]" />
        )}
      </button>
    </>
  );
};
