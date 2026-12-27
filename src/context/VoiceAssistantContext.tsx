import React, { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import {
  GHANA_DESTINATIONS,
  GHANA_TRANSPORT_TYPES,
} from '../data/catalog';
import type { GhanaTransportType, LatLng, MainTab, MarketStep } from '../types';
import { runLocalAI, type LocalAIAction } from '../lib/localAI';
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

const PREFS_KEY = 'gharvest_voice_prefs';
const DEFAULT_PREFS: VoicePrefs = {
  lang: 'en-GH',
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
  interimTranscript: string;
  lastError: string | null;
  kofiOpen: boolean;
  messages: VoiceMessage[];
  setKofiOpen: (open: boolean) => void;
  setLang: (lang: 'en-GH' | 'tw') => void;
  setRate: (rate: number) => void;
  setAutoRead: (enabled: boolean) => void;
  setVoiceURI: (uri: string | undefined) => void;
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
  const { currentUser, isStaff } = useAuth();
  const {
    step: marketStep,
    allListings,
    selectedProduct,
    cart,
    cartItemCount,
    cartTotal,
    orders,
    navigateTo,
    goBack,
    openCategory,
    openProduct,
    setSearchQuery,
    addToCart,
    clearCart,
  } = useMarketplace();
  const { trendingItems, outbreaks, unreadNotifCount, posts, notifications } = useStaff();
  const { isDark, setDark } = useTheme();
  const { showToast } = useToast();

  const [prefs, setPrefs] = useState<VoicePrefs>(() =>
    readStorage<VoicePrefs>(PREFS_KEY, DEFAULT_PREFS)
  );
  const [voices, setVoices] = useState<SpeechVoiceOption[]>([]);
  const [isSpeaking, setIsSpeaking] = useState(false);
  const [isListening, setIsListening] = useState(false);
  const [interimTranscript, setInterimTranscript] = useState('');
  const [lastError, setLastError] = useState<string | null>(null);
  const [kofiOpen, setKofiOpen] = useState(false);
  const [lastProductId, setLastProductId] = useState<string | null>(null);
  const [messages, setMessages] = useState<VoiceMessage[]>([
    {
      id: 'kofi-welcome',
      sender: 'kofi',
      text: 'Akwaaba! I am Kofi, running locally on your device. Tap the microphone to speak, or tap Read Screen to hear everything on this page.',
    },
  ]);

  const asrRef = useRef<AsrSession | null>(null);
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

  const ttsSupported = isTtsSupported();
  const asrSupported = isAsrSupported();

  useEffect(() => {
    writeStorage(PREFS_KEY, prefs);
  }, [prefs]);

  useEffect(() => {
    if (!ttsSupported) return;
    const loadVoices = () => setVoices(listLocalVoices());
    loadVoices();
    window.speechSynthesis.addEventListener('voiceschanged', loadVoices);
    return () => {
      window.speechSynthesis.removeEventListener('voiceschanged', loadVoices);
    };
  }, [ttsSupported]);

  const stop = useCallback(() => {
    stopSpeaking();
    setIsSpeaking(false);
  }, []);

  const speak = useCallback(
    (text: string) => {
      if (!text.trim()) return;
      setLastError(null);
      const started = speakText(text, {
        lang: prefs.lang,
        rate: prefs.rate,
        voiceURI: prefs.voiceURI,
        onStart: () => setIsSpeaking(true),
        onEnd: () => setIsSpeaking(false),
        onError: (msg) => {
          setIsSpeaking(false);
          setLastError(msg);
        },
      });
      if (!started) {
        setIsSpeaking(false);
      }
    },
    [prefs.lang, prefs.rate, prefs.voiceURI]
  );

  const buildScreenSummary = useCallback((): string => {
    const h = handlersRef.current;

    if (h.appRoute === 'splash') {
      return 'GHarvest welcome screen. Fresh from Ghana farms to your table. Say Get started, or tap the gold button at the bottom.';
    }
    if (h.appRoute === 'signin') {
      return 'Sign in screen. You can sign in with mobile phone, Google email, create an account, enter staff access, or say Skip to enter as guest.';
    }
    if (h.appRoute === 'admin') {
      return `Staff Workspace, ${h.adminSection} section. ${allListings.length} active listings, ${orders.length} orders recorded, and ${unreadNotifCount} unread notifications.`;
    }

    if (h.activeTab === 'home') {
      const topTrend = trendingItems
        .slice(0, 3)
        .map((t) => `${t.name} at ${t.price}`)
        .join(', ');
      const topAlert = outbreaks[0]
        ? `Alert: ${outbreaks[0].title} in ${outbreaks[0].region}, ${outbreaks[0].severity} severity.`
        : '';
      return `Home screen. Welcome ${currentUser?.name || 'Johannes'}. Quick actions are Sell, Market, Transport, and Weather. Trending produce: ${topTrend}. ${topAlert} Community feed has ${posts.length} posts.`;
    }
    if (h.activeTab === 'profile') {
      return `Profile screen for ${currentUser?.name || 'Johannes'}. ${orders.length} orders recorded. You can upload a photo, submit Ghana ID verification, edit account details, view conversations, or sign out.`;
    }
    if (h.activeTab === 'activity') {
      return 'Activity and Settings screen. You can view recent activity, toggle dark mode, manage notifications, or request location access.';
    }
    if (h.activeTab === 'map') {
      return 'Map and Transport screen. You can choose Seek means of transport to compare 9 Ghana vehicle types, Let us Drive to go online, or Register means of transport.';
    }

    // Market tab steps
    const stepSummaries: Record<MarketStep, string> = {
      home: `Marketplace home. Say I want to Buy to browse ${allListings.length} listings, or I want to Sell to post produce. Your cart has ${cartItemCount} items.`,
      buyCategories: 'Buy categories screen. Choose Tubers, Cereals, Legumes, Vegetables, Fruits, Staples, Inputs, Equipment, Rent Land, Extension Officers, or Labourers.',
      list: `Marketplace listings screen. Say the name of any crop to open it, or say Add to cart. Your cart has ${cartItemCount} items.`,
      productDetail: selectedProduct
        ? `${selectedProduct.title}. Price Ghana cedis ${selectedProduct.priceGhc.toFixed(2)} per ${selectedProduct.unit}. Seller ${selectedProduct.sellerName} in ${selectedProduct.location}. ${selectedProduct.stockAvailable} available. ${selectedProduct.description}. Say Add to cart or Find transport.`
        : 'Product detail screen.',
      cart:
        cartItemCount === 0
          ? 'Your cart is empty.'
          : `Cart screen. ${cartItemCount} items. Total with 4.5 percent fee is Ghana cedis ${cartTotal.toFixed(2)}. Say Checkout or Clear cart.`,
      checkout: `Checkout screen. Total due Ghana cedis ${cartTotal.toFixed(2)}. Choose MTN Mobile Money, Vodafone Cash, or Cooperative Escrow. Orders are saved as Payment pending.`,
      orders:
        orders.length === 0
          ? 'Orders screen. You have no orders recorded yet.'
          : `Orders screen. You have ${orders.length} orders. Latest order ${orders[0].id} for Ghana cedis ${orders[0].total.toFixed(2)}.`,
      sell: 'Sell produce screen. Upload a photo, enter title, category, price, quantity, location, and description, then press Publish listing.',
    };
    return stepSummaries[marketStep];
  }, [
    allListings.length,
    cartItemCount,
    cartTotal,
    currentUser?.name,
    marketStep,
    orders,
    outbreaks,
    posts.length,
    selectedProduct,
    trendingItems,
    unreadNotifCount,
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
        speak(buildScreenSummary());
      }, 350);
    },
    [buildScreenSummary, prefs.autoRead, speak]
  );

  const registerHandlers = useCallback(
    (handlers: VoiceNavHandlers) => {
      handlersRef.current = handlers;
      const key = `${handlers.appRoute}:${handlers.activeTab}:${marketStep}:${selectedProduct?.id || ''}:${handlers.adminSection}`;
      scheduleAutoRead(key);
    },
    [marketStep, scheduleAutoRead, selectedProduct?.id]
  );

  const readCurrentScreen = useCallback(() => {
    const summary = buildScreenSummary();
    setMessages((prev) => [
      ...prev.slice(-24),
      { id: `read-${Date.now()}`, sender: 'kofi', text: summary },
    ]);
    speak(summary);
  }, [buildScreenSummary, speak]);

  useEffect(() => {
    return () => {
      if (autoReadTimerRef.current !== null) {
        window.clearTimeout(autoReadTimerRef.current);
      }
    };
  }, []);

  const executeActions = useCallback(
    (actions: LocalAIAction[]) => {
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
            h.onNavigateTab(action.tab);
            break;
          case 'nav_market_step':
            navigateTo(action.step);
            break;
          case 'open_category':
            openCategory(action.categoryId);
            break;
          case 'search_market':
            openCategory('all');
            setSearchQuery(action.query);
            break;
          case 'open_product':
            openProduct(action.item);
            break;
          case 'add_to_cart':
            addToCart(action.item, action.quantity);
            showToast(`Added ${action.quantity} × ${action.item.title} to cart.`, 'success');
            break;
          case 'clear_cart':
            clearCart();
            showToast('Cart cleared.', 'info');
            break;
          case 'checkout':
            navigateTo('checkout');
            if (action.paymentMethod) {
              showToast(`Ready for checkout with ${action.paymentMethod}.`, 'info');
            }
            break;
          case 'find_transport': {
            const coords = action.destination
              ? action.destination.location
              : action.item
                ? action.item.latitude != null && action.item.longitude != null
                  ? { lat: action.item.latitude, lng: action.item.longitude }
                  : getLocationCoords(action.item.location)
                : getLocationCoords('Accra');
            const label = action.destination
              ? action.destination.name
              : action.item
                ? action.item.location
                : 'Accra';
            h.onFindTransport(coords, label, action.transportType);
            break;
          }
          case 'open_notifications':
            h.onOpenNotifications();
            break;
          case 'open_kofi':
            setKofiOpen(true);
            break;
          case 'close_kofi':
            setKofiOpen(false);
            break;
          case 'read_screen':
            readCurrentScreen();
            break;
          case 'stop_speaking':
            stop();
            break;
          case 'toggle_dark':
            setDark(action.value);
            break;
          case 'set_auto_read':
            setPrefs((p) => ({ ...p, autoRead: action.value }));
            break;
          case 'go_back':
            goBack();
            break;
          case 'nav_admin_section':
            h.onNavigateAdminSection(action.section);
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
      readCurrentScreen,
      setDark,
      setSearchQuery,
      showToast,
      stop,
    ]
  );

  const processCommand = useCallback(
    (rawText: string) => {
      const cleaned = rawText.trim();
      if (!cleaned) return;
      const h = handlersRef.current;

      const cartSummary = cart
        .map((line) => `${line.quantity} ${line.item.title}`)
        .join(', ');

      const response = runLocalAI(cleaned, {
        appRoute: h.appRoute,
        activeTab: h.activeTab,
        marketStep,
        currentUserName: currentUser?.name?.split(' ')[0] || 'Friend',
        isDark,
        isStaff,
        listings: allListings,
        cartCount: cartItemCount,
        cartTotal,
        cartSummary,
        orders,
        trending: trendingItems,
        outbreaks,
        transportTypes: GHANA_TRANSPORT_TYPES,
        destinations: GHANA_DESTINATIONS,
        lastProductId,
        unreadNotifications: unreadNotifCount || notifications.filter((n) => !n.read).length,
      });

      if (response.lastProductId !== undefined) {
        setLastProductId(response.lastProductId);
      }

      setMessages((prev) => [
        ...prev.slice(-24),
        { id: `u-${Date.now()}`, sender: 'user', text: cleaned },
        { id: `k-${Date.now() + 1}`, sender: 'kofi', text: response.reply },
      ]);

      const shouldReadAloud = !response.actions.some(
        (a) => a.type === 'read_screen' || a.type === 'stop_speaking'
      );
      executeActions(response.actions);
      if (shouldReadAloud) {
        speak(response.reply);
      }
    },
    [
      allListings,
      cart,
      cartItemCount,
      cartTotal,
      currentUser?.name,
      executeActions,
      isDark,
      isStaff,
      lastProductId,
      marketStep,
      notifications,
      orders,
      outbreaks,
      speak,
      trendingItems,
      unreadNotifCount,
    ]
  );

  const stopListening = useCallback(() => {
    asrRef.current?.stop();
    asrRef.current = null;
    setIsListening(false);
    setInterimTranscript('');
  }, []);

  const startListening = useCallback(
    (autoSubmit = true) => {
      stop();
      setLastError(null);
      if (isListening) {
        stopListening();
        return;
      }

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
    [isListening, prefs.lang, processCommand, showToast, stop, stopListening]
  );

  useEffect(() => {
    return () => {
      asrRef.current?.abort();
      stopSpeaking();
    };
  }, []);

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
        interimTranscript,
        lastError,
        kofiOpen,
        messages,
        setKofiOpen,
        setLang: (lang) => setPrefs((p) => ({ ...p, lang })),
        setRate: (rate) => setPrefs((p) => ({ ...p, rate })),
        setAutoRead: (autoRead) => setPrefs((p) => ({ ...p, autoRead })),
        setVoiceURI: (voiceURI) => setPrefs((p) => ({ ...p, voiceURI })),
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
