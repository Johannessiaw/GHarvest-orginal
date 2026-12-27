import type {
  GhanaDestination,
  GhanaTransportType,
  MainTab,
  MarketStep,
  MarketplaceItem,
  Order,
  OutbreakItem,
  TrendingItem,
} from '../types';
import { MARKET_CATEGORIES, MARKET_SERVICES } from '../data/catalog';

export interface LocalAIContextData {
  appRoute: 'splash' | 'signin' | 'main' | 'admin';
  activeTab: MainTab;
  marketStep: MarketStep;
  currentUserName: string;
  isDark: boolean;
  isStaff: boolean;
  listings: MarketplaceItem[];
  cartCount: number;
  cartTotal: number;
  cartSummary: string;
  orders: Order[];
  trending: TrendingItem[];
  outbreaks: OutbreakItem[];
  transportTypes: GhanaTransportType[];
  destinations: GhanaDestination[];
  lastProductId: string | null;
  unreadNotifications: number;
}

export type LocalAIAction =
  | { type: 'start_app' }
  | { type: 'sign_in_guest' }
  | { type: 'sign_out' }
  | { type: 'nav_tab'; tab: MainTab }
  | { type: 'nav_market_step'; step: MarketStep }
  | { type: 'open_category'; categoryId: string; label: string }
  | { type: 'search_market'; query: string }
  | { type: 'open_product'; item: MarketplaceItem }
  | { type: 'add_to_cart'; item: MarketplaceItem; quantity: number }
  | { type: 'clear_cart' }
  | { type: 'checkout'; paymentMethod?: string }
  | { type: 'find_transport'; destination?: GhanaDestination; transportType?: GhanaTransportType; item?: MarketplaceItem }
  | { type: 'open_notifications' }
  | { type: 'open_kofi' }
  | { type: 'close_kofi' }
  | { type: 'read_screen' }
  | { type: 'stop_speaking' }
  | { type: 'toggle_dark'; value: boolean }
  | { type: 'set_auto_read'; value: boolean }
  | { type: 'go_back' }
  | { type: 'nav_admin_section'; section: string };

export interface LocalAIResponse {
  reply: string;
  actions: LocalAIAction[];
  lastProductId?: string | null;
  suggestedFollowUps?: string[];
}

// Common Twi/Akan <-> English farm & navigation vocabulary normalization
const CODE_SWITCH_MAP: Array<[RegExp, string]> = [
  [/\b(kɔ fie|ko fie|fie)\b/gi, 'home'],
  [/\b(kɔ market|ko market|dwa|adwa)\b/gi, 'market'],
  [/\b(bue)\b/gi, 'open'],
  [/\b(kɔ|ko)\b/gi, 'go'],
  [/\b(ntɔ|tɔ)\b/gi, 'buy'],
  [/\b(tɔn|ton)\b/gi, 'sell'],
  [/\b(ntos|ntoosi|ntomatos|amanto)\b/gi, 'tomato'],
  [/\b(aburo|aburoo)\b/gi, 'maize'],
  [/\b(bayerɛ|bayere)\b/gi, 'yam'],
  [/\b(bankye|banchi)\b/gi, 'cassava'],
  [/\b(ɛmo|emo)\b/gi, 'rice'],
  [/\b(borɔdeɛ|borodee|brode)\b/gi, 'plantain'],
  [/\b(amango)\b/gi, 'mango'],
  [/\b(nyaadoa|nyaadewa)\b/gi, 'garden egg'],
  [/\b(lɔre|lorry|kar)\b/gi, 'transport'],
  [/\b(sɛn na|sen na|ɛyɛ sɛn|eye sen)\b/gi, 'price of'],
  [/\b(kenkan)\b/gi, 'read'],
  [/\b(gyae|gyina)\b/gi, 'stop'],
  [/\b(san kɔ|san ko)\b/gi, 'go back'],
  [/\b(akwaaba|maakye|maaha|maadwo|hello|hi|hey)\b/gi, 'hello'],
];

const FARM_KNOWLEDGE: Array<{ keywords: string[]; answer: string }> = [
  {
    keywords: ['blight', 'tomato disease', 'brown leaf'],
    answer:
      'For tomato blight, remove infected lower leaves immediately, avoid overhead watering in the evening, space plants for airflow, and consult a local extension officer for approved fungicide guidance.',
  },
  {
    keywords: ['leaf curl', 'okra'],
    answer:
      'For okra leaf curl, check the underside of leaves for whiteflies, remove badly curled shoots early, and keep weeds cleared around the plot.',
  },
  {
    keywords: ['sigatoka', 'plantain disease'],
    answer:
      'For plantain sigatoka, prune dry streaked leaves promptly, improve drainage between suckers, and dispose of trimmed leaves away from healthy mats.',
  },
  {
    keywords: ['store maize', 'maize storage', 'post harvest', 'weevil'],
    answer:
      'Dry maize grains thoroughly before bagging, use clean sealed sacks raised off the floor on pallets, and keep storage rooms cool and dry to stop mould and weevils.',
  },
  {
    keywords: ['escrow', 'fee', 'payment safe'],
    answer:
      'GHarvest applies a 4.5 percent fee on orders. In standalone mode, orders are recorded locally as Payment pending and no real payment is charged.',
  },
  {
    keywords: ['verify', 'verification', 'ghana card', 'id card'],
    answer:
      'You can verify your account from the Profile tab using Ghana Card, Passport, Voter ID, Driver License, NHIS Card, or SSNIT Card. It takes 5 quick steps.',
  },
];

function normalizeInput(raw: string): string {
  let text = raw.toLowerCase().trim();
  for (const [pattern, replacement] of CODE_SWITCH_MAP) {
    text = text.replace(pattern, replacement);
  }
  return text.replace(/[^\w\s.+-]/g, ' ').replace(/\s+/g, ' ').trim();
}

function levenshtein(a: string, b: string): number {
  const m = a.length;
  const n = b.length;
  if (m === 0) return n;
  if (n === 0) return m;
  const dp: number[] = Array.from({ length: n + 1 }, (_, j) => j);
  for (let i = 1; i <= m; i += 1) {
    let prev = dp[0];
    dp[0] = i;
    for (let j = 1; j <= n; j += 1) {
      const temp = dp[j];
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      dp[j] = Math.min(dp[j] + 1, dp[j - 1] + 1, prev + cost);
      prev = temp;
    }
  }
  return dp[n];
}

function fuzzyHasWord(text: string, target: string): boolean {
  if (text.includes(target)) return true;
  const words = text.split(' ');
  const targetClean = target.replace(/s$/, '');
  return words.some((w) => {
    const wc = w.replace(/s$/, '');
    if (wc === targetClean) return true;
    if (wc.length < 4 || targetClean.length < 4) return false;
    return levenshtein(wc, targetClean) <= (targetClean.length >= 7 ? 2 : 1);
  });
}

function extractQuantity(text: string): number {
  const wordNums: Record<string, number> = {
    one: 1,
    two: 2,
    three: 3,
    four: 4,
    five: 5,
    six: 6,
    seven: 7,
    eight: 8,
    nine: 9,
    ten: 10,
    baako: 1,
    mmienu: 2,
    mmiɛnsa: 3,
    nan: 4,
    num: 5,
  };
  const digitMatch = text.match(/\b(\d{1,3})\b/);
  if (digitMatch) return Math.max(1, Math.min(100, Number(digitMatch[1])));
  for (const [word, value] of Object.entries(wordNums)) {
    if (new RegExp(`\\b${word}\\b`, 'i').test(text)) return value;
  }
  return 1;
}

function matchProduct(text: string, listings: MarketplaceItem[]): MarketplaceItem | null {
  let best: { item: MarketplaceItem; score: number } | null = null;
  for (const item of listings) {
    const title = item.title.toLowerCase();
    const words = title.split(/\s+/).filter((w) => w.length >= 4 && !['fresh', 'premium', 'organic', 'local', 'sweet', 'hour', 'pack'].includes(w));
    let score = 0;
    if (text.includes(title)) score += 10;
    for (const w of words) {
      if (fuzzyHasWord(text, w)) score += 3;
    }
    for (const tag of item.tags) {
      if (tag.length >= 4 && fuzzyHasWord(text, tag.toLowerCase())) score += 1;
    }
    if (score > 0 && (!best || score > best.score)) {
      best = { item, score };
    }
  }
  return best?.item || null;
}

function matchCategory(text: string): { id: string; label: string } | null {
  const allCats = [...MARKET_CATEGORIES.filter((c) => c.id !== 'all'), ...MARKET_SERVICES];
  const synonyms: Record<string, string[]> = {
    tubers: ['tuber', 'yam', 'cassava', 'cocoyam'],
    cereals: ['cereal', 'grain', 'maize', 'corn', 'rice', 'millet'],
    legumes: ['legume', 'bean', 'cowpea', 'groundnut', 'peanut'],
    vegetables: ['vegetable', 'veggie', 'tomato', 'garden egg', 'pepper', 'okra'],
    fruits: ['fruit', 'mango', 'orange', 'pineapple'],
    staples: ['staple', 'plantain'],
    inputs: ['input', 'fertilizer', 'seed', 'compost'],
    equipment: ['equipment', 'tractor', 'pump', 'machine', 'harvest'],
    rent_land: ['land', 'lease', 'farmland', 'acre'],
    extension_officers: ['extension', 'agronomist', 'vet', 'soil'],
    labourers: ['labour', 'labor', 'worker', 'farm hand'],
  };
  for (const cat of allCats) {
    if (fuzzyHasWord(text, cat.label.toLowerCase())) return { id: cat.id, label: cat.label };
    const syns = synonyms[cat.id] || [];
    if (syns.some((s) => fuzzyHasWord(text, s))) return { id: cat.id, label: cat.label };
  }
  return null;
}

function tryCalculator(raw: string): string | null {
  const cleaned = raw
    .toLowerCase()
    .replace(/times|multiplied by|x/g, '*')
    .replace(/divided by|over/g, '/')
    .replace(/plus|add/g, '+')
    .replace(/minus|subtract/g, '-')
    .replace(/cedis|ghc|ghs|gh₵|bags?|crates?|baskets?|of|what is|calculate|how much is/g, ' ')
    .trim();
  const exprMatch = cleaned.match(/^(\d+(?:\.\d+)?)\s*([+\-*/])\s*(\d+(?:\.\d+)?)$/);
  if (!exprMatch) return null;
  const a = Number(exprMatch[1]);
  const op = exprMatch[2];
  const b = Number(exprMatch[3]);
  let result = 0;
  if (op === '+') result = a + b;
  if (op === '-') result = a - b;
  if (op === '*') result = a * b;
  if (op === '/') {
    if (b === 0) return 'You cannot divide by zero.';
    result = a / b;
  }
  return `${a} ${op} ${b} equals ${Number.isInteger(result) ? result : result.toFixed(2)}.`;
}

export function runLocalAI(rawInput: string, ctx: LocalAIContextData): LocalAIResponse {
  const text = normalizeInput(rawInput);

  if (!text) {
    return {
      reply: 'I did not hear anything. Tap the microphone or type a command like "Open market", "Read this screen", or "Find tomatoes".',
      actions: [],
    };
  }

  // Stop / Quiet
  if (/\b(stop talking|be quiet|silence|stop speaking|cancel speech|mute)\b/.test(text) || text === 'stop') {
    return { reply: 'Stopped speaking.', actions: [{ type: 'stop_speaking' }] };
  }

  // Read current screen
  if (
    /\b(read (this |the )?(screen|page|aloud|everything)|what is on (this |the )?screen|describe (this |the )?(screen|page)|help me read)\b/.test(
      text
    )
  ) {
    return {
      reply: 'Reading this screen aloud now.',
      actions: [{ type: 'read_screen' }],
    };
  }

  // Auto-read toggle
  if (/\b(turn on|enable|start) auto ?read\b/.test(text)) {
    return {
      reply: 'Auto-read is now on. I will read each screen aloud when you open it.',
      actions: [{ type: 'set_auto_read', value: true }],
    };
  }
  if (/\b(turn off|disable|stop) auto ?read\b/.test(text)) {
    return {
      reply: 'Auto-read is now off.',
      actions: [{ type: 'set_auto_read', value: false }],
    };
  }

  // Dark / Light mode
  if (/\b(dark mode|night mode|turn on dark|enable dark)\b/.test(text)) {
    return { reply: 'Dark mode turned on.', actions: [{ type: 'toggle_dark', value: true }] };
  }
  if (/\b(light mode|day mode|turn off dark|disable dark)\b/.test(text)) {
    return { reply: 'Light mode turned on.', actions: [{ type: 'toggle_dark', value: false }] };
  }

  // Close assistant
  if (/\b(close kofi|close assistant|hide assistant|dismiss)\b/.test(text)) {
    return { reply: 'Closing Kofi. Tap the Kofi button whenever you need help.', actions: [{ type: 'close_kofi' }] };
  }

  // Onboarding shortcuts
  if (ctx.appRoute === 'splash' && /\b(get started|start|enter|continue|begin)\b/.test(text)) {
    return { reply: 'Opening sign-in.', actions: [{ type: 'start_app' }] };
  }
  if (ctx.appRoute === 'signin' && /\b(skip|guest|enter app|continue without|browse)\b/.test(text)) {
    return { reply: 'Entering GHarvest as guest.', actions: [{ type: 'sign_in_guest' }] };
  }

  // Sign out
  if (/\b(sign out|log out|logout|switch account|exit)\b/.test(text)) {
    return { reply: 'Signing out now.', actions: [{ type: 'sign_out' }] };
  }

  // Calculator
  const calcAnswer = tryCalculator(rawInput);
  if (calcAnswer) {
    return { reply: calcAnswer, actions: [] };
  }

  // Knowledge base / farm advice
  for (const entry of FARM_KNOWLEDGE) {
    if (entry.keywords.some((kw) => text.includes(kw))) {
      return { reply: entry.answer, actions: [] };
    }
  }

  // Outbreaks
  if (/\b(outbreak|disease|alert|pest)\b/.test(text)) {
    const summary = ctx.outbreaks
      .slice(0, 3)
      .map((o) => `${o.title} in ${o.region}, ${o.severity} severity`)
      .join('. ');
    return {
      reply: `Current crop alerts: ${summary}.`,
      actions: ctx.appRoute === 'main' ? [{ type: 'nav_tab', tab: 'home' }] : [],
    };
  }

  // Trending prices
  if (/\b(trending|market price|prices today|what is trending)\b/.test(text)) {
    const summary = ctx.trending
      .slice(0, 3)
      .map((t) => `${t.name} at ${t.price}`)
      .join(', ');
    return {
      reply: `Trending produce prices: ${summary}.`,
      actions: [],
    };
  }

  // Cart & Orders
  if (/\b(clear cart|empty cart|remove all)\b/.test(text)) {
    return {
      reply: 'Your cart has been cleared.',
      actions: [{ type: 'clear_cart' }],
    };
  }
  if (/\b(check ?out|place order|pay now|complete order)\b/.test(text)) {
    if (ctx.cartCount === 0) {
      return {
        reply: 'Your cart is empty. Say "Add tomatoes to cart" first.',
        actions: [{ type: 'nav_tab', tab: 'market' }, { type: 'nav_market_step', step: 'buyCategories' }],
      };
    }
    let paymentMethod: string | undefined;
    if (text.includes('mtn') || text.includes('momo')) paymentMethod = 'MTN Mobile Money';
    else if (text.includes('vodafone') || text.includes('telecel')) paymentMethod = 'Vodafone Cash';
    else if (text.includes('escrow') || text.includes('coop')) paymentMethod = 'Cooperative Escrow';
    return {
      reply: `Opening checkout for ${ctx.cartCount} item${ctx.cartCount === 1 ? '' : 's'}, total Ghana cedis ${ctx.cartTotal.toFixed(2)}.`,
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'checkout', paymentMethod },
      ],
    };
  }
  if (/\b(cart|basket|my bag)\b/.test(text) && !/\badd\b/.test(text)) {
    return {
      reply:
        ctx.cartCount === 0
          ? 'Your cart is currently empty.'
          : `You have ${ctx.cartCount} item${ctx.cartCount === 1 ? '' : 's'} in your cart: ${ctx.cartSummary}. Total with 4.5 percent fee is Ghana cedis ${ctx.cartTotal.toFixed(2)}.`,
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'nav_market_step', step: 'cart' },
      ],
    };
  }
  if (/\b(my orders|orders|order history|order status)\b/.test(text)) {
    return {
      reply:
        ctx.orders.length === 0
          ? 'You have no orders recorded yet.'
          : `You have ${ctx.orders.length} order${ctx.orders.length === 1 ? '' : 's'}. Your latest order is ${ctx.orders[0].id} for Ghana cedis ${ctx.orders[0].total.toFixed(2)}, status Payment pending.`,
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'nav_market_step', step: 'orders' },
      ],
    };
  }

  // Notifications
  if (/\b(notification|notifications|messages|inbox|updates)\b/.test(text)) {
    return {
      reply: `Opening notifications. You have ${ctx.unreadNotifications} unread update${ctx.unreadNotifications === 1 ? '' : 's'}.`,
      actions: [{ type: 'open_notifications' }],
    };
  }

  // Transport routing
  const matchedDest = ctx.destinations.find((d) => {
    const cleanName = d.name.toLowerCase().replace('market', '').trim();
    const firstWord = cleanName.split(' ')[0];
    return fuzzyHasWord(text, cleanName) || (firstWord.length >= 4 && fuzzyHasWord(text, firstWord));
  });
  const matchedTransport = ctx.transportTypes.find((t) =>
    fuzzyHasWord(text, t.id) || fuzzyHasWord(text, t.name.toLowerCase().split(' ')[0])
  );
  if (
    matchedDest ||
    matchedTransport ||
    /\b(transport|ride|driver|truck|delivery|carry|pickup|aboboya|okada|trotro|taxi)\b/.test(text)
  ) {
    const remembered = ctx.lastProductId
      ? ctx.listings.find((l) => l.id === ctx.lastProductId)
      : undefined;
    if (matchedDest && matchedTransport) {
      return {
        reply: `Opening ${matchedTransport.name} route to ${matchedDest.name}. Base fare is Ghana cedis ${matchedTransport.baseFareGhc.toFixed(2)} plus Ghana cedis ${matchedTransport.farePerKmGhc.toFixed(2)} per kilometer.`,
        actions: [{ type: 'find_transport', destination: matchedDest, transportType: matchedTransport }],
      };
    }
    if (matchedDest) {
      return {
        reply: `Opening transport options heading to ${matchedDest.name} in ${matchedDest.region}.`,
        actions: [{ type: 'find_transport', destination: matchedDest }],
      };
    }
    if (matchedTransport) {
      return {
        reply: `${matchedTransport.name}: ${matchedTransport.description} Base fare is Ghana cedis ${matchedTransport.baseFareGhc.toFixed(2)}, capacity ${matchedTransport.capacity}. Opening the map now.`,
        actions: [{ type: 'find_transport', transportType: matchedTransport, item: remembered }],
      };
    }
    return {
      reply: 'Opening the transport map. You can choose Aboboya, Okada, Tro-tro, Taxi, Pickup Truck, Cargo Truck, and more.',
      actions: [{ type: 'nav_tab', tab: 'map' }],
    };
  }

  // Add to cart (supports product name OR contextual last product)
  if (/\b(add|put|buy)\b/.test(text)) {
    const qty = extractQuantity(text);
    const product =
      matchProduct(text, ctx.listings) ||
      (ctx.lastProductId ? ctx.listings.find((l) => l.id === ctx.lastProductId) || null : null);
    if (!product && /\b(buy|i want to buy)\b/.test(text)) {
      return {
        reply: 'Opening market categories so you can buy.',
        actions: [
          { type: 'nav_tab', tab: 'market' },
          { type: 'nav_market_step', step: 'buyCategories' },
        ],
      };
    }
    if (product && (text.includes('cart') || text.includes('add') || text.includes('buy'))) {
      return {
        reply: `Added ${qty} ${product.unit}${qty > 1 ? 's' : ''} of ${product.title} at Ghana cedis ${product.priceGhc.toFixed(2)} each to your cart.`,
        actions: [{ type: 'add_to_cart', item: product, quantity: qty }],
        lastProductId: product.id,
      };
    }
  }

  // Sell flow
  if (/\b(sell|list my|post produce|sell produce|i want to sell)\b/.test(text)) {
    return {
      reply: 'Opening the Sell form. Add a photo, price, quantity, and location to list your produce.',
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'nav_market_step', step: 'sell' },
      ],
    };
  }

  // Direct price check or product open
  const matchedProduct = matchProduct(text, ctx.listings);
  if (matchedProduct) {
    if (/\b(price|how much|cost)\b/.test(text)) {
      return {
        reply: `${matchedProduct.title} from ${matchedProduct.sellerName} in ${matchedProduct.location} costs Ghana cedis ${matchedProduct.priceGhc.toFixed(2)} per ${matchedProduct.unit}. ${matchedProduct.stockAvailable} available. Say "Add to cart" if you want it.`,
        actions: [
          { type: 'nav_tab', tab: 'market' },
          { type: 'open_product', item: matchedProduct },
        ],
        lastProductId: matchedProduct.id,
      };
    }
    return {
      reply: `Opening ${matchedProduct.title}. Ghana cedis ${matchedProduct.priceGhc.toFixed(2)} per ${matchedProduct.unit} from ${matchedProduct.location}.`,
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'open_product', item: matchedProduct },
      ],
      lastProductId: matchedProduct.id,
    };
  }

  // Category filter
  const matchedCat = matchCategory(text);
  if (matchedCat) {
    return {
      reply: `Showing ${matchedCat.label} in the marketplace.`,
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'open_category', categoryId: matchedCat.id, label: matchedCat.label },
      ],
    };
  }

  // Search query
  const searchMatch = text.match(/\b(?:search|find|look for|show me)\s+(?:for\s+)?(.+)$/);
  if (searchMatch && searchMatch[1]) {
    const query = searchMatch[1].replace(/\b(in market|on market|please)\b/g, '').trim();
    if (query) {
      return {
        reply: `Searching the market for ${query}.`,
        actions: [
          { type: 'nav_tab', tab: 'market' },
          { type: 'search_market', query },
        ],
      };
    }
  }

  // Back
  if (/\b(go back|back|previous)\b/.test(text)) {
    return { reply: 'Going back.', actions: [{ type: 'go_back' }] };
  }

  // Core navigation
  if (/\b(home|dashboard|feed)\b/.test(text)) {
    return {
      reply: 'Opening Home.',
      actions: [ctx.isStaff ? { type: 'nav_admin_section', section: 'dashboard' } : { type: 'nav_tab', tab: 'home' }],
    };
  }
  if (/\b(profile|account|verify|verification|my name|my photo)\b/.test(text)) {
    return {
      reply: 'Opening your Profile.',
      actions: [ctx.isStaff ? { type: 'nav_admin_section', section: 'profile' } : { type: 'nav_tab', tab: 'profile' }],
    };
  }
  if (/\b(categories|i want to buy|browse market)\b/.test(text)) {
    return {
      reply: 'Opening market categories.',
      actions: [
        { type: 'nav_tab', tab: 'market' },
        { type: 'nav_market_step', step: 'buyCategories' },
      ],
    };
  }
  if (/\b(market|shop|store|marketplace)\b/.test(text)) {
    return {
      reply: 'Opening the GHarvest Marketplace.',
      actions: [ctx.isStaff ? { type: 'nav_admin_section', section: 'market' } : { type: 'nav_tab', tab: 'market' }],
    };
  }
  if (/\b(map|location)\b/.test(text)) {
    return {
      reply: 'Opening the Map and Transport screen.',
      actions: [ctx.isStaff ? { type: 'nav_admin_section', section: 'transport' } : { type: 'nav_tab', tab: 'map' }],
    };
  }
  if (/\b(activity|settings|setting|preferences)\b/.test(text)) {
    return {
      reply: 'Opening Activity and Settings.',
      actions: [ctx.isStaff ? { type: 'nav_admin_section', section: 'settings' } : { type: 'nav_tab', tab: 'activity' }],
    };
  }

  // Staff sections
  if (ctx.isStaff) {
    if (/\bmoderat\w*\b/.test(text)) {
      return { reply: 'Opening moderation.', actions: [{ type: 'nav_admin_section', section: 'moderation' }] };
    }
    if (/\bcommunity|lesson\b/.test(text)) {
      return { reply: 'Opening community lessons.', actions: [{ type: 'nav_admin_section', section: 'community' }] };
    }
  }

  // Greeting / Help
  if (/\b(hello|help|what can you do|guide me|commands)\b/.test(text)) {
    return {
      reply: `Hello ${ctx.currentUserName}! I am Kofi, your local voice guide. You can say: "Read this screen", "Open market", "Find tomatoes", "Add 2 to cart", "Check my cart", "I want to sell", "Find an aboboya", "Open profile", or "Turn on dark mode".`,
      actions: [],
      suggestedFollowUps: ['Read this screen', 'Open market', 'Find tomatoes', 'Open map'],
    };
  }

  return {
    reply: `I heard "${rawInput.trim()}". Try saying "Read this screen", "Open market", "Find tomatoes", "Check my cart", "I want to sell", "Find transport", or "Help".`,
    actions: [],
    suggestedFollowUps: ['Read this screen', 'Open market', 'Help'],
  };
}
