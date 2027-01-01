/**
 * Bridge connecting the REAL KofiConversationEngine from `ai,asr,tts/src/ai/`
 * directly to the live GHarvest React application state.
 *
 * Strictly zero external AI APIs:
 *  - Runs the full local Kofi AI engine (NLP, fuzzy matching, code-switching,
 *    calculator, calendar, diagnostics, farm notebook, kid tutor, knowledge base,
 *    memory, notifications, price tracker, scam checker, screen reader, summarizer).
 *  - Connects live GHarvest Marketplace listings, Orders, Transport fleet, and
 *    DOM screen snapshots directly into Kofi's adapters.
 */

import {
  KofiConversationEngine,
  type AIActionResponse,
} from '../../ai,asr,tts/src/ai/conversationEngine.ts';
import type {
  MarketplaceAdapter,
  PublishListingArgs,
  PublishListingResult,
} from '../../ai,asr,tts/src/integrations/gharvest/marketplace.ts';
import type {
  BuyerRecord,
  GHarvestPlatformAdapter,
  OrderStatusRecord,
  PlatformQueryResult,
  ProduceListingRecord,
  TransporterRecord,
} from '../../ai,asr,tts/src/ai/gharvestFlows.ts';
import type { ScreenAnalysis, ScreenSnapshotInput } from '../../ai,asr,tts/src/ai/screenReader.ts';
import {
  GHANA_DESTINATIONS,
  GHANA_TRANSPORT_TYPES,
} from '../data/catalog';
import type {
  GhanaDestination,
  GhanaTransportType,
  MainTab,
  MarketplaceItem,
  MarketStep,
  Order,
  UserProfile,
} from '../types';
import { ORDER_STATUS_LABELS } from '../types';

export interface LiveGHarvestSnapshot {
  listings: MarketplaceItem[];
  orders: Order[];
  users: UserProfile[];
  currentUserName: string;
  currentUserPhone: string;
  currentUserLocation: string;
  onPublishListing: (
    item: Omit<MarketplaceItem, 'id' | 'distanceKm' | 'deliveryEta' | 'rating' | 'isAvailable'>
  ) => MarketplaceItem;
}

class LiveGHarvestPlatformAdapter implements GHarvestPlatformAdapter {
  private readonly getSnapshot: () => LiveGHarvestSnapshot;

  constructor(getSnapshot: () => LiveGHarvestSnapshot) {
    this.getSnapshot = getSnapshot;
  }

  searchBuyers(query: { crop?: string; location?: string }): PlatformQueryResult<BuyerRecord> {
    const { users } = this.getSnapshot();
    const loc = query.location?.toLowerCase().trim();
    const records: BuyerRecord[] = users
      .filter((u) => !loc || (u.location || '').toLowerCase().includes(loc))
      .slice(0, 5)
      .map((u) => ({
        name: u.name,
        location: u.location || 'Ghana',
        crops: query.crop ? [query.crop] : ['fresh produce'],
        contactHint: u.phone || u.email,
      }));
    return {
      status: 'ok',
      records,
      message: records.length > 0 ? undefined : 'No matching registered buyers in the local directory.',
    };
  }

  searchListings(query: {
    crop?: string;
    minQuantity?: number;
    location?: string;
  }): PlatformQueryResult<ProduceListingRecord> {
    const { listings } = this.getSnapshot();
    const crop = query.crop?.toLowerCase().trim();
    const loc = query.location?.toLowerCase().trim();
    const minQty = query.minQuantity ?? 0;

    const matched = listings
      .filter((item) => {
        if (crop && !`${item.title} ${item.category} ${item.tags.join(' ')}`.toLowerCase().includes(crop)) {
          return false;
        }
        if (loc && !item.location.toLowerCase().includes(loc)) {
          return false;
        }
        if (minQty > 0 && item.stockAvailable < minQty) {
          return false;
        }
        return true;
      })
      .slice(0, 8)
      .map(
        (item): ProduceListingRecord => ({
          id: item.id,
          farmerName: item.sellerName,
          crop: item.title,
          quantity: item.stockAvailable,
          unit: item.unit,
          pricePerUnit: item.priceGhc,
          location: item.location,
          status: item.stockAvailable > 0 ? 'listed' : 'reserved',
        })
      );

    return { status: 'ok', records: matched };
  }

  searchTransporters(query: {
    pickupLocation?: string;
    deliveryLocation?: string;
    quantity?: number;
    vehicleType?: string;
  }): PlatformQueryResult<TransporterRecord> {
    const vehicle = query.vehicleType?.toLowerCase().trim();
    const matched = GHANA_TRANSPORT_TYPES.filter((opt) => {
      if (!vehicle) return true;
      return `${opt.name} ${opt.description} ${opt.id}`.toLowerCase().includes(vehicle);
    })
      .slice(0, 5)
      .map(
        (opt): TransporterRecord => ({
          name: opt.name,
          vehicleType: opt.name,
          capacity: opt.capacity,
          location: query.pickupLocation || 'Techiman / Accra / Kumasi',
          availability: `From GH₵ ${opt.baseFareGhc} • ${opt.farePerKmGhc}/km`,
        })
      );
    return { status: 'ok', records: matched };
  }

  getOrderStatus(query: { orderId?: string }): PlatformQueryResult<OrderStatusRecord> {
    const { orders } = this.getSnapshot();
    const idNeedle = query.orderId?.toLowerCase().trim();
    const matched = orders
      .filter((o) => !idNeedle || o.id.toLowerCase().includes(idNeedle))
      .slice(0, 5)
      .map(
        (o): OrderStatusRecord => ({
          orderId: o.id,
          status: ORDER_STATUS_LABELS[o.status],
          farmerConfirmed: o.status !== 'awaitingPayment',
          paymentStatus: o.paymentMethod,
          deliveryNote: o.trackingNote || o.deliveryLocation,
          updatedAt: o.updatedAt || o.createdAt,
        })
      );
    return { status: 'ok', records: matched };
  }
}

class LiveMarketplaceAdapter implements MarketplaceAdapter {
  private readonly getSnapshot: () => LiveGHarvestSnapshot;

  constructor(getSnapshot: () => LiveGHarvestSnapshot) {
    this.getSnapshot = getSnapshot;
  }

  publishListing(args: PublishListingArgs): PublishListingResult {
    try {
      const snap = this.getSnapshot();
      const title = args.crop
        ? args.crop.charAt(0).toUpperCase() + args.crop.slice(1)
        : 'Farm Produce';
      const created = snap.onPublishListing({
        title,
        category: inferCategory(title),
        isVerified: false,
        priceGhc: args.price,
        unit: 'unit',
        location: snap.currentUserLocation || 'Techiman, Bono East',
        sellerName: snap.currentUserName || 'Farmer',
        farmerPhone: snap.currentUserPhone || '+233 24 000 0000',
        stockAvailable: Math.max(1, Math.floor(args.quantity)),
        description: `Published via Kofi local voice assistant by ${snap.currentUserName || 'Farmer'}.`,
        tags: ['Voice Listed', 'Local'],
      });
      return {
        status: 'published',
        listingId: created.id,
        message: `${created.title} published live in the GHarvest Marketplace.`,
      };
    } catch {
      return {
        status: 'unavailable',
        message: 'Could not publish listing right now.',
      };
    }
  }
}

function inferCategory(crop: string): string {
  const c = crop.toLowerCase();
  if (/yam|cassava|cocoyam|plantain/.test(c)) return 'tubers';
  if (/maize|corn|rice|millet|sorghum/.test(c)) return 'cereals';
  if (/bean|cowpea|groundnut|soya/.test(c)) return 'legumes';
  if (/tomato|onion|pepper|okro|okra|garden egg|cabbage|carrot/.test(c)) return 'vegetables';
  if (/mango|orange|pineapple|banana|pawpaw|watermelon/.test(c)) return 'fruits';
  return 'vegetables';
}

export interface KofiBridgeAction {
  type:
    | 'start_app'
    | 'sign_in_guest'
    | 'sign_out'
    | 'nav_tab'
    | 'nav_market_step'
    | 'open_category'
    | 'search_market'
    | 'open_product'
    | 'add_to_cart'
    | 'clear_cart'
    | 'checkout'
    | 'find_transport'
    | 'open_notifications'
    | 'open_staff'
    | 'read_screen'
    | 'stop_speaking'
    | 'toggle_dark'
    | 'set_auto_read'
    | 'go_back'
    | 'close_kofi';
  tab?: MainTab;
  step?: MarketStep;
  categoryId?: string;
  query?: string;
  item?: MarketplaceItem;
  quantity?: number;
  destination?: GhanaDestination;
  transportType?: GhanaTransportType;
  value?: boolean;
}

export interface KofiBridgeTurnResult {
  reply: string;
  language: 'en-GH' | 'tw';
  intent: string;
  navTarget: string | null;
  expectsFollowup: boolean;
  actions: KofiBridgeAction[];
  raw: AIActionResponse;
}

export class GHarvestKofiBridge {
  readonly engine: KofiConversationEngine;
  private snapshotGetter: () => LiveGHarvestSnapshot;

  constructor(getSnapshot: () => LiveGHarvestSnapshot) {
    this.snapshotGetter = getSnapshot;
    this.engine = new KofiConversationEngine({
      marketplaceAdapter: new LiveMarketplaceAdapter(() => this.snapshotGetter()),
      platformAdapter: new LiveGHarvestPlatformAdapter(() => this.snapshotGetter()),
    });
  }

  updateSnapshotGetter(getter: () => LiveGHarvestSnapshot): void {
    this.snapshotGetter = getter;
  }

  readScreen(
    sessionId: string,
    snapshot: ScreenSnapshotInput,
    language: 'en-GH' | 'tw'
  ): ScreenAnalysis {
    return this.engine.readScreen(sessionId, snapshot, language);
  }

  respond(
    text: string,
    sessionId: string,
    language: 'en-GH' | 'tw',
    context: {
      appRoute: 'splash' | 'signin' | 'main' | 'admin';
      listings: MarketplaceItem[];
      lastProductId: string | null;
    }
  ): KofiBridgeTurnResult {
    const clean = text.trim();

    // 1. Direct app-shell accessibility commands (instant navigation / control)
    const direct = this.respondDirect(clean, language, context);
    if (direct) {
      return direct;
    }

    // 2. Run the REAL ai,asr,tts KofiConversationEngine
    const raw = this.engine.respond(clean, sessionId, language);
    const actions = this.translateEngineAction(raw, clean, context);

    return {
      reply: raw.spokenReply,
      language: raw.language === 'tw' ? 'tw' : 'en-GH',
      intent: raw.intent,
      navTarget: raw.navTarget,
      expectsFollowup: raw.expectsFollowup,
      actions,
      raw,
    };
  }

  respondDirect(
    text: string,
    language: 'en-GH' | 'tw',
    context: {
      appRoute: 'splash' | 'signin' | 'main' | 'admin';
      listings: MarketplaceItem[];
      lastProductId: string | null;
    }
  ): KofiBridgeTurnResult | null {
    return this.matchDirectAppCommand(text.trim().toLowerCase(), language, context);
  }

  fromRemoteResponse(
    response: {
      reply?: string;
      language?: string;
      intent?: string;
      nav_target?: string | null;
      slots?: Record<string, unknown>;
      expects_followup?: boolean;
    },
    text: string,
    language: 'en-GH' | 'tw',
    context: {
      appRoute: 'splash' | 'signin' | 'main' | 'admin';
      listings: MarketplaceItem[];
      lastProductId: string | null;
    }
  ): KofiBridgeTurnResult {
    const raw: AIActionResponse = {
      spokenReply: response.reply || '',
      language: response.language === 'tw' ? 'tw' : 'en-GH',
      intent: response.intent || 'fallback',
      navTarget: response.nav_target || null,
      slots: response.slots || {},
      expectsFollowup: Boolean(response.expects_followup),
    };
    const directAction = this.respondDirect(text, language, context);
    const actions = directAction
      ? directAction.actions
      : this.translateEngineAction(raw, text, context);
    return {
      reply: raw.spokenReply,
      language: raw.language === 'tw' ? 'tw' : 'en-GH',
      intent: raw.intent,
      navTarget: raw.navTarget,
      expectsFollowup: raw.expectsFollowup,
      actions,
      raw,
    };
  }

  private matchDirectAppCommand(
    low: string,
    language: 'en-GH' | 'tw',
    context: {
      appRoute: 'splash' | 'signin' | 'main' | 'admin';
      listings: MarketplaceItem[];
      lastProductId: string | null;
    }
  ): KofiBridgeTurnResult | null {
    const isTwi = language === 'tw';
    const makeResult = (
      reply: string,
      intent: string,
      actions: KofiBridgeAction[],
      navTarget: string | null = null
    ): KofiBridgeTurnResult => ({
      reply,
      language,
      intent,
      navTarget,
      expectsFollowup: false,
      actions,
      raw: {
        spokenReply: reply,
        language,
        intent,
        navTarget,
        slots: {},
        expectsFollowup: false,
      },
    });

    if (/\b(?:go|take|bring|return)\s+(?:me\s+)?(?:(?:back|to)\s+)*(?:the\s+)?home\b|\bhome screen\b/.test(low)) {
      if (context.appRoute === 'splash') {
        return makeResult(
          isTwi ? 'Merebue GHarvest.' : 'Opening GHarvest.',
          'start_app',
          [{ type: 'start_app' }],
          'home'
        );
      }
      return makeResult(
        isTwi ? 'Merebue fie (Home).' : 'Going home.',
        'go_home',
        [{ type: 'nav_tab', tab: 'home' }],
        'home'
      );
    }

    if (/^(get started|start app|enter app|hyɛ ase)$/.test(low) && context.appRoute === 'splash') {
      return makeResult(
        isTwi ? 'Merebue GHarvest.' : 'Opening GHarvest.',
        'start_app',
        [{ type: 'start_app' }]
      );
    }
    if (/\b(skip sign ?in|continue as guest|enter as guest)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Woaba mu sɛ ahɔho.' : 'Entering GHarvest as a guest.',
        'sign_in_guest',
        [{ type: 'sign_in_guest' }]
      );
    }
    if (/\b(staff website|staff portal|open staff|admin portal|open admin)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Merebue Staff Website no.' : 'Opening the standalone Staff Operations Website.',
        'open_staff',
        [{ type: 'open_staff' }],
        'staff'
      );
    }
    if (/\b(dark mode|night mode)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Masesa no kɔ sum mu (dark mode).' : 'Switched to dark mode.',
        'toggle_dark',
        [{ type: 'toggle_dark', value: true }]
      );
    }
    if (/\b(light mode|day mode)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Masesa no kɔ hann mu (light mode).' : 'Switched to light mode.',
        'toggle_dark',
        [{ type: 'toggle_dark', value: false }]
      );
    }
    if (/\bauto ?read on|read automatically\b/.test(low)) {
      return makeResult(
        isTwi ? 'Auto-read abue. Mɛkenkan screen biara.' : 'Auto-read enabled. I will read each screen aloud when it opens.',
        'set_auto_read',
        [{ type: 'set_auto_read', value: true }]
      );
    }
    if (/\bauto ?read off|stop auto ?read\b/.test(low)) {
      return makeResult(
        isTwi ? 'Auto-read adum.' : 'Auto-read turned off.',
        'set_auto_read',
        [{ type: 'set_auto_read', value: false }]
      );
    }
    if (/^(stop speaking|be quiet|silence|shut up|mute)$/.test(low)) {
      return makeResult('', 'stop_speaking', [{ type: 'stop_speaking' }]);
    }
    if (/\b(open|check|show|view)\s+(my\s+)?cart\b|\bmy basket\b/.test(low)) {
      return makeResult(
        isTwi ? 'Merebue wo cart.' : 'Opening your cart.',
        'open_cart',
        [{ type: 'nav_tab', tab: 'market' }, { type: 'nav_market_step', step: 'cart' }],
        'cart'
      );
    }
    if (/\bclear (my )?cart\b|\bempty (my )?cart\b/.test(low)) {
      return makeResult(
        isTwi ? 'Mayi nneɛma nyinaa afiri wo cart mu.' : 'Your cart has been cleared.',
        'clear_cart',
        [{ type: 'clear_cart' }]
      );
    }
    if (/\b(checkout|check out|pay now|complete order)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Merebue checkout screen no.' : 'Opening checkout. Choose your payment method to confirm.',
        'checkout',
        [{ type: 'nav_tab', tab: 'market' }, { type: 'checkout' }],
        'checkout'
      );
    }
    if (/\b(my orders|show orders|open orders|order history|track order)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Merebue wo orders.' : 'Opening your orders list.',
        'open_orders',
        [{ type: 'nav_tab', tab: 'market' }, { type: 'nav_market_step', step: 'orders' }],
        'orders'
      );
    }
    if (/\b(notifications|show alerts|open alerts|my messages)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Merebue wo notifications.' : 'Opening your notifications.',
        'open_notifications',
        [{ type: 'open_notifications' }],
        'notifications'
      );
    }
    if (/\b(add to cart|put in cart|add it|buy this)\b/.test(low)) {
      const target =
        context.listings.find((item) => low.includes(item.title.toLowerCase())) ||
        context.listings.find((item) => item.id === context.lastProductId);
      if (target) {
        const qtyMatch = low.match(/\b(\d+)\b/);
        const quantity = qtyMatch ? Math.max(1, Number(qtyMatch[1])) : 1;
        return makeResult(
          isTwi
            ? `Mede ${quantity} ${target.title} aka wo cart ho.`
            : `Added ${quantity} of ${target.title} to your cart.`,
          'add_to_cart',
          [{ type: 'add_to_cart', item: target, quantity }]
        );
      }
    }
    if (/^(go back|back|previous)$/.test(low)) {
      return makeResult(
        isTwi ? 'Meresan akɔ akyi.' : 'Going back.',
        'go_back',
        [{ type: 'go_back' }]
      );
    }
    if (/\b(sign out|log out|logout)\b/.test(low)) {
      return makeResult(
        isTwi ? 'Woafi mu.' : 'Signing you out.',
        'sign_out',
        [{ type: 'sign_out' }]
      );
    }
    if (/^(close kofi|close assistant|close)$/.test(low)) {
      return makeResult('', 'close_kofi', [{ type: 'close_kofi' }]);
    }
    return null;
  }

  private translateEngineAction(
    raw: AIActionResponse,
    userText: string,
    context: {
      listings: MarketplaceItem[];
      lastProductId: string | null;
    }
  ): KofiBridgeAction[] {
    const actions: KofiBridgeAction[] = [];
    const target = (raw.navTarget || '').toLowerCase();
    const low = userText.toLowerCase();

    if (raw.intent === 'screen_read') {
      actions.push({ type: 'read_screen' });
      return actions;
    }

    if (target === 'home' || target === 'dashboard') {
      actions.push({ type: 'nav_tab', tab: 'home' });
    } else if (target === 'market' || target === 'buy') {
      actions.push({ type: 'nav_tab', tab: 'market' });
      const cropSlot = typeof raw.slots?.crop === 'string' ? raw.slots.crop.toLowerCase() : '';
      const matchedItem =
        (cropSlot &&
          context.listings.find((l) =>
            `${l.title} ${l.category} ${l.tags.join(' ')}`.toLowerCase().includes(cropSlot)
          )) ||
        context.listings.find((l) => low.includes(l.title.toLowerCase()));
      if (matchedItem && /\b(open|show|buy|find)\b/.test(low)) {
        actions.push({ type: 'open_product', item: matchedItem });
      } else if (cropSlot) {
        actions.push({ type: 'search_market', query: cropSlot });
      } else {
        actions.push({ type: 'nav_market_step', step: 'buyCategories' });
      }
    } else if (target === 'sell') {
      actions.push({ type: 'nav_tab', tab: 'market' });
      actions.push({ type: 'nav_market_step', step: 'sell' });
    } else if (target === 'transport' || target === 'map') {
      const destSlot =
        typeof raw.slots?.destination === 'string'
          ? raw.slots.destination
          : typeof raw.slots?.location === 'string'
            ? raw.slots.location
            : '';
      const destNeedle = destSlot.toLowerCase();
      const destination =
        GHANA_DESTINATIONS.find((d) => destNeedle && d.name.toLowerCase().includes(destNeedle)) ||
        GHANA_DESTINATIONS.find((d) => low.includes(d.name.toLowerCase().split(' ')[0]));
      const transportMatch = GHANA_TRANSPORT_TYPES.find(
        (t) => low.includes(t.name.toLowerCase()) || low.includes(t.id.toLowerCase())
      );
      if (destination || transportMatch || target === 'transport') {
        actions.push({
          type: 'find_transport',
          destination,
          transportType: transportMatch,
        });
      } else {
        actions.push({ type: 'nav_tab', tab: 'map' });
      }
    } else if (target === 'profile') {
      actions.push({ type: 'nav_tab', tab: 'profile' });
    } else if (target === 'settings') {
      actions.push({ type: 'nav_tab', tab: 'activity' });
    } else if (target === 'notifications') {
      actions.push({ type: 'open_notifications' });
    }

    return actions;
  }
}
