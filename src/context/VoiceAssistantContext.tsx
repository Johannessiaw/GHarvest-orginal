import React, { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { Capacitor } from '@capacitor/core';
import type { GhanaTransportType, LatLng, MainTab } from '../types';
import {
  GHarvestKofiBridge,
  type KofiBridgeAction,
  type KofiBridgeTurnResult,
} from '../lib/kofiBridge';
import { captureActiveScreenSnapshot } from '../lib/kofiScreenCapture';
import {
  getStoredKasaUrl,
  playBase64Wav,
  probeKasaWorker,
  readKasaScreen,
  saveKasaUrl,
  sendKasaChat,
  startKasaVoiceTurn,
  stopKasaAudio,
  synthesizeWithKasa,
  KasaUnavailableError,
  type KasaRemoteContext,
  type KasaHealthState,
  type KasaRecordingSession,
} from '../lib/kasaSpeechClient';
import {
  isAsrSupported,
  isTtsSupported,
  listLocalVoices,
  speakText,
  startAsrSession,
  stopSpeaking,
  type AsrSession,
  type SpeechVoiceOption,
} from '../lib/localSpeech';
import { readStorage, writeStorage } from '../lib/storage';
import { getLocationCoords } from '../lib/geo';
import { useAuth } from './AuthContext';
import { useMarketplace } from './MarketplaceContext';
import { useStaff } from './StaffContext';
import { useTheme } from './ThemeContext';
import { useToast } from './ToastContext';

export interface VoiceMessage {
  id: string;
  sender: 'user' | 'kofi';
  text: string;
  intent?: string;
}

export interface VoiceNavHandlers {
  appRoute: 'splash' | 'signin' | 'main' | 'admin';
  activeTab: MainTab;
  adminSection: string;
  onStartFromSplash: () => void;
  onSignInGuest: () => void;
  onSignOut: () => void;
  onNavigateTab: (tab: MainTab) => void;
  onOpenNotifications: () => void;
  onFindTransport: (coords: LatLng, label: string, transportType?: GhanaTransportType) => void;
  onNavigateAdminSection: (section: string) => void;
}

interface VoicePrefs {
  lang: 'en-GH' | 'tw';
  rate: number;
  autoRead: boolean;
  voiceURI?: string;
}

const PREFS_KEY = 'gharvest_voice_prefs_v2';
const VOICE_TWI_DEFAULT_MIGRATION_KEY = 'gharvest_voice_twi_default_v1';
const SESSION_KEY = 'gharvest_kofi_session';
const DEFAULT_PREFS: VoicePrefs = {
  lang: 'tw',
  rate: 0.95,
  autoRead: false,
};

interface VoiceAssistantContextValue {
  ttsSupported: boolean;
  asrSupported: boolean;
  voices: SpeechVoiceOption[];
  lang: 'en-GH' | 'tw';
  rate: number;
  autoRead: boolean;
  voiceURI?: string;
  isSpeaking: boolean;
  isListening: boolean;
  isProcessingSpeech: boolean;
  interimTranscript: string;
  lastError: string | null;
  kofiOpen: boolean;
  messages: VoiceMessage[];
  kasaUrl: string;
  kasaStatus: KasaHealthState;
  speechBackendLabel: string;
  setKofiOpen: (open: boolean) => void;
  setLang: (lang: 'en-GH' | 'tw') => void;
  setRate: (rate: number) => void;
  setAutoRead: (enabled: boolean) => void;
  setVoiceURI: (uri: string | undefined) => void;
  setKasaUrl: (url: string) => void;
  refreshKasaStatus: (overrideUrl?: string) => Promise<void>;
  reloadKasaModels: () => Promise<void>;
  speak: (text: string) => void;
  stop: () => void;
  startListening: (autoSubmit?: boolean) => void;
  stopListening: () => void;
  processCommand: (text: string) => void;
  readCurrentScreen: () => void;
  registerHandlers: (handlers: VoiceNavHandlers) => void;
  clearError: () => void;
}

const VoiceAssistantContext = createContext<VoiceAssistantContextValue | null>(null);

export const VoiceAssistantProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const { currentUser, userDirectory } = useAuth();
  const {
    step: marketStep,
    allListings,
    selectedProduct,
    orders,
    navigateTo,
    goBack,
    openCategory,
    openProduct,
    setSearchQuery,
    addToCart,
    clearCart,
    addUserListing,
  } = useMarketplace();
  const { showToast } = useToast();
  const { setDark } = useTheme();
  useStaff(); // ensures provider ordering

  const [prefs, setPrefs] = useState<VoicePrefs>(() => {
    const saved = readStorage<Partial<VoicePrefs>>(PREFS_KEY, {});
    const hasAppliedTwiDefault = readStorage<boolean>(VOICE_TWI_DEFAULT_MIGRATION_KEY, false);
    return {
      ...DEFAULT_PREFS,
      ...saved,
      lang: hasAppliedTwiDefault && saved.lang === 'en-GH' ? 'en-GH' : 'tw',
    };
  });
  const [voices, setVoices] = useState<SpeechVoiceOption[]>([]);
  const [isSpeaking, setIsSpeaking] = useState(false);
  const [isListening, setIsListening] = useState(false);
  const [isProcessingSpeech, setIsProcessingSpeech] = useState(false);
  const [interimTranscript, setInterimTranscript] = useState('');
  const [lastError, setLastError] = useState<string | null>(null);
  const [kofiOpen, setKofiOpen] = useState(false);
  const [lastProductId, setLastProductId] = useState<string | null>(null);
  const [kasaUrl, setKasaUrlState] = useState<string>(() => getStoredKasaUrl());
  const [kasaStatus, setKasaStatus] = useState<KasaHealthState>({
    url: getStoredKasaUrl(),
    connected: false,
    asrStatus: getStoredKasaUrl() ? 'offline' : 'unconfigured',
    ttsStatus: getStoredKasaUrl() ? 'offline' : 'unconfigured',
    modelsWarmedUp: false,
    lastCheckedAt: null,
    detail: 'Checking local Kasa speech server...',
  });
  const [messages, setMessages] = useState<VoiceMessage[]>([
    {
      id: 'kofi-welcome',
      sender: 'kofi',
      text: 'Akwaaba! I am Kofi, powered by your local ai,asr,tts engine. Tap the microphone to speak, or tap Read screen so I can read everything aloud and help you navigate.',
    },
  ]);

  const sessionIdRef = useRef<string>(
    (() => {
      const saved = readStorage<string>(SESSION_KEY, '');
      if (saved) return saved;
      const fresh = `gharvest_${Date.now()}`;
      writeStorage(SESSION_KEY, fresh);
      return fresh;
    })()
  );

  const asrRef = useRef<AsrSession | null>(null);
  const kasaRecRef = useRef<KasaRecordingSession | null>(null);
  const handlersRef = useRef<VoiceNavHandlers>({
    appRoute: 'splash',
    activeTab: 'home',
    adminSection: 'dashboard',
    onStartFromSplash: () => {},
    onSignInGuest: () => {},
    onSignOut: () => {},
    onNavigateTab: () => {},
    onOpenNotifications: () => {},
    onFindTransport: () => {},
    onNavigateAdminSection: () => {},
  });
  const lastAutoReadKeyRef = useRef<string>('');
  const autoReadTimerRef = useRef<number | null>(null);
  const speechRequestIdRef = useRef(0);
  const speechAbortRef = useRef<AbortController | null>(null);
  const voiceRequestIdRef = useRef(0);

  const bridgeRef = useRef<GHarvestKofiBridge | null>(null);
  if (!bridgeRef.current) {
    bridgeRef.current = new GHarvestKofiBridge(() => ({
      listings: allListings,
      orders,
      users: userDirectory,
      currentUserName: currentUser?.name || 'Farmer',
      currentUserPhone: currentUser?.phone || '+233 24 000 0000',
      currentUserLocation: currentUser?.location || 'Techiman, Bono East',
      onPublishListing: addUserListing,
    }));
  }

  useEffect(() => {
    bridgeRef.current?.updateSnapshotGetter(() => ({
      listings: allListings,
      orders,
      users: userDirectory,
      currentUserName: currentUser?.name || 'Farmer',
      currentUserPhone: currentUser?.phone || '+233 24 000 0000',
      currentUserLocation: currentUser?.location || 'Techiman, Bono East',
      onPublishListing: addUserListing,
    }));
  }, [addUserListing, allListings, currentUser, orders, userDirectory]);

  const kasaReadyForAsr = kasaStatus.connected && kasaStatus.asrStatus !== 'offline';
  const kasaReadyForTts = kasaStatus.connected && kasaStatus.ttsStatus !== 'offline';
  const hasTwiVoice = voices.some(
    (voice) => /^tw(?:-|$)|^ak(?:-|$)/i.test(voice.lang) || /twi|akan/i.test(voice.name)
  );
  const ttsSupported =
    prefs.lang === 'tw'
      ? kasaReadyForTts || (isTtsSupported() && (hasTwiVoice || Capacitor.isNativePlatform()))
      : isTtsSupported();
  const asrSupported =
    isAsrSupported() ||
    (kasaReadyForAsr &&
      typeof navigator !== 'undefined' &&
      Boolean(navigator.mediaDevices?.getUserMedia));

  const speechBackendLabel = Capacitor.getPlatform() === 'android' && prefs.lang === 'tw'
    ? 'Offline Kasa Twi TTS • Android speech service ASR'
    : kasaReadyForAsr || kasaReadyForTts
      ? `Kasa Worker (ASR: ${kasaStatus.asrStatus}, TTS: ${kasaStatus.ttsStatus})`
      : Capacitor.isNativePlatform()
        ? 'Android device speech — Kasa worker offline'
        : prefs.lang === 'tw'
          ? 'Kasa Twi worker offline — Twi-capable device speech only'
          : 'Browser English speech — Kasa worker offline';

  const refreshKasaStatus = useCallback(async (overrideUrl?: string) => {
    const target = overrideUrl !== undefined ? overrideUrl : kasaUrl;
    const status = await probeKasaWorker(target);
    setKasaStatus(status);
  }, [kasaUrl]);

  useEffect(() => {
    let retryTimer: number | undefined;
    let cancelled = false;

    const checkKasaStatus = async () => {
      const status = await probeKasaWorker(kasaUrl);
      if (cancelled) return;
      setKasaStatus(status);
      if (status.asrStatus !== 'ready' || status.ttsStatus !== 'ready') {
        retryTimer = window.setTimeout(() => void checkKasaStatus(), 10_000);
      }
    };

    void checkKasaStatus();
    return () => {
      cancelled = true;
      if (retryTimer !== undefined) window.clearTimeout(retryTimer);
    };
  }, [kasaUrl]);

  useEffect(() => {
    writeStorage(PREFS_KEY, prefs);
    writeStorage(VOICE_TWI_DEFAULT_MIGRATION_KEY, true);
  }, [prefs]);

  useEffect(() => {
    if (Capacitor.isNativePlatform() || !isTtsSupported()) return;
    const loadVoices = () => setVoices(listLocalVoices());
    loadVoices();
    window.speechSynthesis.addEventListener('voiceschanged', loadVoices);
    return () => {
      window.speechSynthesis.removeEventListener('voiceschanged', loadVoices);
    };
  }, []);

  const cancelSpeech = useCallback(() => {
    speechRequestIdRef.current += 1;
    speechAbortRef.current?.abort();
    speechAbortRef.current = null;
    stopKasaAudio();
    stopSpeaking();
    setIsSpeaking(false);
  }, []);

  const stop = useCallback(() => cancelSpeech(), [cancelSpeech]);

  const speak = useCallback(
    (text: string) => {
      if (!text.trim()) return;
      setLastError(null);
      cancelSpeech();
      const requestId = ++speechRequestIdRef.current;
      const controller = new AbortController();
      speechAbortRef.current = controller;
      stopKasaAudio();
      stopSpeaking();

      const useKasaTts =
        !Capacitor.isNativePlatform() && prefs.lang === 'tw' && kasaReadyForTts && Boolean(kasaStatus.url);
      if (useKasaTts) {
        void synthesizeWithKasa(kasaStatus.url, text, prefs.rate, {
          onStart: () => {
            if (requestId === speechRequestIdRef.current) setIsSpeaking(true);
          },
          onEnd: () => {
            if (requestId === speechRequestIdRef.current) {
              speechAbortRef.current = null;
              setIsSpeaking(false);
            }
          },
          onError: (msg) => {
            if (requestId !== speechRequestIdRef.current) return;
            speechAbortRef.current = null;
            setIsSpeaking(false);
            setLastError(
              `${msg} Falling back to ${prefs.lang === 'tw' ? 'a Twi-capable browser voice' : 'browser speech'}.`
            );
            speakText(text, {
              lang: prefs.lang,
              rate: prefs.rate,
              voiceURI: prefs.voiceURI,
              signal: controller.signal,
              onStart: () => {
                if (requestId === speechRequestIdRef.current) setIsSpeaking(true);
              },
              onEnd: () => {
                if (requestId === speechRequestIdRef.current) setIsSpeaking(false);
              },
              onError: (fallbackErr) => {
                if (requestId !== speechRequestIdRef.current) return;
                setIsSpeaking(false);
                setLastError(fallbackErr);
              },
            });
          },
        }, controller.signal);
        return;
      }

      const started = speakText(text, {
        lang: prefs.lang,
        rate: prefs.rate,
        voiceURI: prefs.voiceURI,
        signal: controller.signal,
        onStart: () => {
          if (requestId === speechRequestIdRef.current) setIsSpeaking(true);
        },
        onEnd: () => {
          if (requestId === speechRequestIdRef.current) {
            speechAbortRef.current = null;
            setIsSpeaking(false);
          }
        },
        onError: (msg) => {
          if (requestId !== speechRequestIdRef.current) return;
          speechAbortRef.current = null;
          setIsSpeaking(false);
          setLastError(msg);
        },
      });
      if (!started) setIsSpeaking(false);
    },
    [cancelSpeech, kasaReadyForTts, kasaStatus.url, prefs.lang, prefs.rate, prefs.voiceURI]
  );

  const getCurrentScreenMeta = useCallback((): { screenName: string; title: string } => {
    const h = handlersRef.current;
    if (h.appRoute === 'splash') return { screenName: 'home', title: 'GHarvest Welcome' };
    if (h.appRoute === 'signin') return { screenName: 'profile', title: 'Sign In' };
    if (h.appRoute === 'admin') return { screenName: 'settings', title: `Staff Operations (${h.adminSection})` };
    if (h.activeTab === 'market') {
      if (marketStep === 'sell') return { screenName: 'sell', title: 'Sell Produce' };
      if (marketStep === 'cart') return { screenName: 'market', title: 'Your Cart' };
      if (marketStep === 'checkout') return { screenName: 'market', title: 'Checkout' };
      if (marketStep === 'orders') return { screenName: 'market', title: 'Your Orders' };
      if (marketStep === 'productDetail' && selectedProduct) {
        return { screenName: 'market', title: selectedProduct.title };
      }
      return { screenName: 'market', title: 'GHarvest Marketplace' };
    }
    if (h.activeTab === 'map') return { screenName: 'transport', title: 'Map & Transport' };
    if (h.activeTab === 'profile') return { screenName: 'profile', title: 'Your Profile' };
    if (h.activeTab === 'activity') return { screenName: 'settings', title: 'Activity & Settings' };
    return { screenName: 'home', title: 'GHarvest Home' };
  }, [marketStep, selectedProduct]);

  const syncScreenToEngine = useCallback(() => {
    const meta = getCurrentScreenMeta();
    const snapshot = captureActiveScreenSnapshot(meta.screenName, meta.title);
    return bridgeRef.current!.readScreen(sessionIdRef.current, snapshot, prefs.lang);
  }, [getCurrentScreenMeta, prefs.lang]);

  const buildRemoteContext = useCallback((): KasaRemoteContext => {
    const meta = getCurrentScreenMeta();
    const screen = captureActiveScreenSnapshot(meta.screenName, meta.title);
    const handlers = handlersRef.current;
    return {
      screen_context: {
        screen_name: screen.screenName,
        title: screen.title,
        raw_text: screen.rawText,
        elements: screen.elements,
      },
      app_context: {
        active_screen: `${handlers.appRoute}:${handlers.activeTab}:${marketStep}`,
        active_tab: handlers.activeTab,
        market_step: marketStep,
        selected_product_id: selectedProduct?.id ?? null,
        listings: allListings.slice(0, 60).map((item) => ({
          id: item.id,
          title: item.title,
          category: item.category,
          priceGhc: item.priceGhc,
          unit: item.unit,
          location: item.location,
          sellerName: item.sellerName,
          stockAvailable: item.stockAvailable,
          tags: item.tags.slice(0, 12),
        })),
        orders: orders.slice(0, 30).map((order) => ({
          id: order.id,
          status: order.status,
          deliveryLocation: order.deliveryLocation,
          items: order.items.slice(0, 10).map(({ item, quantity }) => ({
            title: item.title,
            quantity,
          })),
        })),
        user_profile: currentUser
          ? {
              name: currentUser.name,
              location: currentUser.location,
              role: currentUser.role,
            }
          : null,
      },
    };
  }, [
    allListings,
    currentUser,
    getCurrentScreenMeta,
    marketStep,
    orders,
    selectedProduct?.id,
  ]);

  const beginSpeechRequest = useCallback(() => {
    cancelSpeech();
    const id = ++speechRequestIdRef.current;
    const controller = new AbortController();
    speechAbortRef.current = controller;
    return { id, controller };
  }, [cancelSpeech]);

  const playBackendAudio = useCallback(
    (audioBase64: string | undefined, mimeType: string | undefined, requestId: number) => {
      if (
        Capacitor.getPlatform() === 'android' ||
        requestId !== speechRequestIdRef.current ||
        !audioBase64
      ) {
        return false;
      }
      stopKasaAudio();
      stopSpeaking();
      speechAbortRef.current = null;
      playBase64Wav(audioBase64, mimeType || 'audio/wav', prefs.rate, {
        onStart: () => {
          if (requestId === speechRequestIdRef.current) setIsSpeaking(true);
        },
        onEnd: () => {
          if (requestId === speechRequestIdRef.current) setIsSpeaking(false);
        },
        onError: (message) => {
          if (requestId !== speechRequestIdRef.current) return;
          setIsSpeaking(false);
          setLastError(message);
        },
      });
      return true;
    },
    [prefs.rate]
  );

  const readCurrentScreen = useCallback(() => {
    const useBackend = Boolean(kasaStatus.url && (kasaStatus.serverReachable ?? kasaStatus.connected));
    if (!useBackend) {
      const analysis = syncScreenToEngine();
      setMessages((prev) => [
        ...prev.slice(-24),
        { id: `read-${Date.now()}`, sender: 'kofi', text: analysis.spokenSummary, intent: 'screen_read' },
      ]);
      speak(analysis.spokenSummary);
      return;
    }

    const { id, controller } = beginSpeechRequest();
    void readKasaScreen({
      url: kasaStatus.url,
      sessionId: sessionIdRef.current,
      language: prefs.lang,
      context: buildRemoteContext(),
      synthesize: !Capacitor.isNativePlatform() && prefs.lang === 'tw' && kasaReadyForTts,
      signal: controller.signal,
    }).then((result) => {
      if (id !== speechRequestIdRef.current) return;
      const summary = result.spokenSummary || '';
      setMessages((prev) => [
        ...prev.slice(-24),
        { id: `read-${Date.now()}`, sender: 'kofi', text: summary, intent: 'screen_read' },
      ]);
      if (!playBackendAudio(result.audio_base64, result.mime_type, id)) speak(summary);
    }).catch((error: unknown) => {
      if (id !== speechRequestIdRef.current) return;
      speechAbortRef.current = null;
      if (error instanceof KasaUnavailableError) {
        const analysis = syncScreenToEngine();
        setMessages((prev) => [
          ...prev.slice(-24),
          { id: `read-${Date.now()}`, sender: 'kofi', text: analysis.spokenSummary, intent: 'screen_read' },
        ]);
        speak(analysis.spokenSummary);
        return;
      }
      setLastError(error instanceof Error ? error.message : 'Kasa screen reader request failed.');
    });
  }, [
    beginSpeechRequest,
    buildRemoteContext,
    kasaStatus.connected,
    kasaStatus.serverReachable,
    kasaStatus.url,
    kasaReadyForTts,
    playBackendAudio,
    prefs.lang,
    speak,
    syncScreenToEngine,
  ]);

  const scheduleAutoRead = useCallback(
    (key: string) => {
      if (!prefs.autoRead) {
        lastAutoReadKeyRef.current = key;
        return;
      }
      if (key === lastAutoReadKeyRef.current) return;
      lastAutoReadKeyRef.current = key;
      if (autoReadTimerRef.current !== null) {
        window.clearTimeout(autoReadTimerRef.current);
      }
      autoReadTimerRef.current = window.setTimeout(() => {
        autoReadTimerRef.current = null;
        const analysis = syncScreenToEngine();
        speak(analysis.spokenSummary);
      }, 420);
    },
    [prefs.autoRead, speak, syncScreenToEngine]
  );

  const registerHandlers = useCallback(
    (handlers: VoiceNavHandlers) => {
      handlersRef.current = handlers;
      const key = `${handlers.appRoute}:${handlers.activeTab}:${marketStep}:${selectedProduct?.id || ''}:${handlers.adminSection}`;
      scheduleAutoRead(key);
    },
    [marketStep, scheduleAutoRead, selectedProduct?.id]
  );

  useEffect(() => {
    return () => {
      if (autoReadTimerRef.current !== null) {
        window.clearTimeout(autoReadTimerRef.current);
      }
    };
  }, []);

  const executeActions = useCallback(
    (actions: KofiBridgeAction[]) => {
      const h = handlersRef.current;
      for (const action of actions) {
        switch (action.type) {
          case 'start_app':
            h.onStartFromSplash();
            break;
          case 'sign_in_guest':
            h.onSignInGuest();
            break;
          case 'sign_out':
            h.onSignOut();
            break;
          case 'nav_tab':
            if (action.tab) h.onNavigateTab(action.tab);
            break;
          case 'nav_market_step':
            if (action.step) navigateTo(action.step);
            break;
          case 'open_category':
            if (action.categoryId) openCategory(action.categoryId);
            break;
          case 'search_market':
            openCategory('all');
            setSearchQuery(action.query || '');
            break;
          case 'open_product':
            if (action.item) {
              setLastProductId(action.item.id);
              openProduct(action.item);
            }
            break;
          case 'add_to_cart':
            if (action.item) {
              addToCart(action.item, action.quantity || 1);
              showToast(`Added ${action.quantity || 1} × ${action.item.title} to cart.`, 'success');
            }
            break;
          case 'clear_cart':
            clearCart();
            showToast('Cart cleared.', 'info');
            break;
          case 'checkout':
            navigateTo('checkout');
            break;
          case 'find_transport': {
            const coords = action.destination
              ? action.destination.location
              : getLocationCoords('Accra');
            const label = action.destination ? action.destination.name : 'Accra';
            h.onFindTransport(coords, label, action.transportType);
            break;
          }
          case 'open_notifications':
            h.onOpenNotifications();
            break;
          case 'open_staff':
            h.onNavigateAdminSection('dashboard');
            break;
          case 'close_kofi':
            setKofiOpen(false);
            break;
          case 'stop_speaking':
            stop();
            break;
          case 'toggle_dark':
            if (typeof action.value === 'boolean') setDark(action.value);
            break;
          case 'set_auto_read':
            if (typeof action.value === 'boolean') {
              setPrefs((p) => ({ ...p, autoRead: action.value! }));
            }
            break;
          case 'go_back':
            goBack();
            break;
          case 'read_screen':
            // Already analyzed & spoken via bridge.readScreen() before respond()
            break;
          default:
            break;
        }
      }
    },
    [
      addToCart,
      clearCart,
      goBack,
      navigateTo,
      openCategory,
      openProduct,
      setDark,
      setSearchQuery,
      showToast,
      stop,
    ]
  );

  const processCommand = useCallback(
    async (rawText: string) => {
      const cleaned = rawText.trim();
      if (!cleaned) return;
      const h = handlersRef.current;
      const bridgeContext = {
          appRoute: h.appRoute,
          listings: allListings,
          lastProductId: selectedProduct?.id || lastProductId,
        };
      let response: KofiBridgeTurnResult;
      let backendAudio: { audio_base64?: string; mime_type?: string } | undefined;
      const useBackend = Boolean(
        kasaStatus.url && (kasaStatus.serverReachable ?? kasaStatus.connected)
      );

      if (useBackend) {
        const { id, controller } = beginSpeechRequest();
        try {
          const remote = await sendKasaChat({
            url: kasaStatus.url,
            sessionId: sessionIdRef.current,
            language: prefs.lang,
            message: cleaned,
            context: buildRemoteContext(),
            synthesize: !Capacitor.isNativePlatform() && prefs.lang === 'tw' && kasaReadyForTts,
            signal: controller.signal,
          });
          if (id !== speechRequestIdRef.current) return;
          response = bridgeRef.current!.fromRemoteResponse(
            remote,
            cleaned,
            prefs.lang,
            bridgeContext
          );
          backendAudio = remote;
        } catch (error) {
          if (id !== speechRequestIdRef.current) return;
          speechAbortRef.current = null;
          if (error instanceof KasaUnavailableError) {
            syncScreenToEngine();
            response = bridgeRef.current!.respond(
              cleaned,
              sessionIdRef.current,
              prefs.lang,
              bridgeContext
            );
          } else {
            setLastError(error instanceof Error ? error.message : 'Kasa chat request failed.');
            return;
          }
        }
      } else {
        syncScreenToEngine();
        response = bridgeRef.current!.respond(
          cleaned,
          sessionIdRef.current,
          prefs.lang,
          bridgeContext
        );
      }

      setMessages((prev) => [
        ...prev.slice(-24),
        { id: `u-${Date.now()}`, sender: 'user', text: cleaned },
        ...(response.reply
          ? [
              {
                id: `k-${Date.now() + 1}`,
                sender: 'kofi' as const,
                text: response.reply,
                intent: response.intent,
              },
            ]
          : []),
      ]);

      executeActions(response.actions);
      if (response.reply && response.intent !== 'stop_speaking') {
        const requestId = speechRequestIdRef.current;
        if (!playBackendAudio(backendAudio?.audio_base64, backendAudio?.mime_type, requestId)) {
          speak(response.reply);
        }
      }
    },
    [
      allListings,
      beginSpeechRequest,
      buildRemoteContext,
      executeActions,
      kasaReadyForTts,
      kasaStatus.connected,
      kasaStatus.serverReachable,
      kasaStatus.url,
      lastProductId,
      playBackendAudio,
      prefs.lang,
      selectedProduct?.id,
      speak,
      syncScreenToEngine,
    ]
  );

  const stopListening = useCallback(() => {
    if (kasaRecRef.current) {
      kasaRecRef.current.stop();
      kasaRecRef.current = null;
    }
    if (asrRef.current) {
      asrRef.current.stop();
      asrRef.current = null;
    }
    setIsListening(false);
    setInterimTranscript('');
  }, []);

  const setLanguage = useCallback((lang: 'en-GH' | 'tw') => {
    cancelSpeech();
    voiceRequestIdRef.current += 1;
    kasaRecRef.current?.abort();
    kasaRecRef.current = null;
    asrRef.current?.abort();
    asrRef.current = null;
    setIsListening(false);
    setIsProcessingSpeech(false);
    setInterimTranscript('');
    setPrefs((current) => ({ ...current, lang }));
  }, [cancelSpeech]);

  const startListening = useCallback(
    (autoSubmit = true) => {
      stop();
      setLastError(null);
      if (isListening) {
        stopListening();
        return;
      }
      if (isProcessingSpeech) {
        voiceRequestIdRef.current += 1;
        kasaRecRef.current?.abort();
        kasaRecRef.current = null;
        setIsProcessingSpeech(false);
      }

      // Android uses the device speech service; browser voice can use the optional Kasa worker.
      if (!Capacitor.isNativePlatform() && kasaReadyForAsr && kasaStatus.url) {
        const voiceRequestId = ++voiceRequestIdRef.current;
        const rec = startKasaVoiceTurn({
          url: kasaStatus.url,
          sessionId: sessionIdRef.current,
          language: prefs.lang,
          onStart: () => {
            setIsListening(true);
            setInterimTranscript('Recording for Kasa ASR... tap mic again when done.');
          },
          onProcessing: () => {
            setIsListening(false);
            setIsProcessingSpeech(true);
            setInterimTranscript('Transcribing locally with Kasa ASR...');
          },
          context: buildRemoteContext(),
          synthesize: !Capacitor.isNativePlatform() && prefs.lang === 'tw' && kasaReadyForTts,
          onResult: (result) => {
            if (voiceRequestId !== voiceRequestIdRef.current) return;
            setIsProcessingSpeech(false);
            setInterimTranscript('');
            const spoken = result.transcript?.trim();
            if (!spoken) {
              setLastError('Kasa ASR heard silence. Please try speaking closer to the mic.');
              return;
            }
            if (autoSubmit) {
              const bridgeResp = bridgeRef.current!.fromRemoteResponse(
                result,
                spoken,
                prefs.lang,
                {
                  appRoute: handlersRef.current.appRoute,
                  listings: allListings,
                  lastProductId: selectedProduct?.id || lastProductId,
                }
              );
              setMessages((prev) => [
                ...prev.slice(-24),
                { id: `u-${Date.now()}`, sender: 'user', text: spoken },
                {
                  id: `k-${Date.now() + 1}`,
                  sender: 'kofi',
                  text: bridgeResp.reply || result.reply,
                  intent: bridgeResp.intent,
                },
              ]);
              executeActions(bridgeResp.actions);
              if (bridgeResp.reply) {
                cancelSpeech();
                const requestId = ++speechRequestIdRef.current;
                if (!playBackendAudio(result.audio_base64, result.mime_type, requestId)) {
                  speak(bridgeResp.reply);
                }
              }
            }
          },
          onError: (msg) => {
            if (voiceRequestId !== voiceRequestIdRef.current) return;
            setIsProcessingSpeech(false);
            setIsListening(false);
            setInterimTranscript('');
            setLastError(msg);
            showToast(msg, 'warning');
          },
          onEnd: () => {
            if (voiceRequestId === voiceRequestIdRef.current) kasaRecRef.current = null;
          },
        });
        kasaRecRef.current = rec;
        return;
      }

      // 2. Use browser recognition only with the Twi locale; never switch to English.
      const session = startAsrSession({
        lang: prefs.lang,
        continuous: false,
        onStart: () => {
          setIsListening(true);
          setInterimTranscript('');
        },
        onInterim: (text) => setInterimTranscript(text),
        onFinal: (text) => {
          setInterimTranscript('');
          if (autoSubmit) {
            processCommand(text);
          }
        },
        onEnd: () => {
          setIsListening(false);
          setInterimTranscript('');
          asrRef.current = null;
        },
        onError: (err) => {
          setIsListening(false);
          setInterimTranscript('');
          asrRef.current = null;
          setLastError(err.message);
          showToast(err.message, 'warning');
        },
      });
      asrRef.current = session;
    },
    [
      allListings,
      buildRemoteContext,
      cancelSpeech,
      executeActions,
      isListening,
      isProcessingSpeech,
      kasaReadyForAsr,
      kasaStatus.url,
      lastProductId,
      playBackendAudio,
      prefs.lang,
      prefs.rate,
      processCommand,
      selectedProduct?.id,
      showToast,
      speak,
      stop,
      stopListening,
    ]
  );

  useEffect(() => {
    return () => {
      kasaRecRef.current?.abort();
      asrRef.current?.abort();
      stopKasaAudio();
      stopSpeaking();
    };
  }, []);

  const handleSetKasaUrl = useCallback((url: string) => {
    const cleaned = saveKasaUrl(url);
    setKasaUrlState(cleaned);
  }, []);

  const reloadKasaModels = useCallback(async () => {
    if (!kasaUrl) {
      throw new Error('Configure the Kasa backend URL before reloading models.');
    }
    const response = await fetch(`${kasaUrl.replace(/\/+$/, '')}/api/v1/system/reload`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    if (!response.ok) {
      const errorBody = (await response.json().catch(() => null)) as { detail?: string } | null;
      throw new Error(errorBody?.detail || `AI & speech reload failed (HTTP ${response.status}).`);
    }
    await refreshKasaStatus(kasaUrl);
  }, [kasaUrl, refreshKasaStatus]);

  return (
    <VoiceAssistantContext.Provider
      value={{
        ttsSupported,
        asrSupported,
        voices,
        lang: prefs.lang,
        rate: prefs.rate,
        autoRead: prefs.autoRead,
        voiceURI: prefs.voiceURI,
        isSpeaking,
        isListening,
        isProcessingSpeech,
        interimTranscript,
        lastError,
        kofiOpen,
        messages,
        kasaUrl,
        kasaStatus,
        speechBackendLabel,
        setKofiOpen,
        setLang: setLanguage,
        setRate: (rate) => setPrefs((p) => ({ ...p, rate })),
        setAutoRead: (autoRead) => setPrefs((p) => ({ ...p, autoRead })),
        setVoiceURI: (voiceURI) => setPrefs((p) => ({ ...p, voiceURI })),
        setKasaUrl: handleSetKasaUrl,
        refreshKasaStatus,
        reloadKasaModels,
        speak,
        stop,
        startListening,
        stopListening,
        processCommand,
        readCurrentScreen,
        registerHandlers,
        clearError: () => setLastError(null),
      }}
    >
      {children}
    </VoiceAssistantContext.Provider>
  );
};

export function useVoiceAssistant() {
  const ctx = useContext(VoiceAssistantContext);
  if (!ctx) throw new Error('useVoiceAssistant must be used within VoiceAssistantProvider');
  return ctx;
}
