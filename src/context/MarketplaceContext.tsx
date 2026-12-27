import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import {
  OrderStatus,
  type CartItem,
  type MarketStep,
  type MarketplaceItem,
  type Order,
} from '../types';
import { INITIAL_MARKETPLACE_ITEMS } from '../data/catalog';
import { readStorage, writeStorage } from '../lib/storage';

export const ESCROW_FEE_RATE = 0.045; // 4.5% consistent with checkout calculation

const USER_LISTINGS_KEY = 'gharvest_user_listings';
const CART_KEY = 'gharvest_cart';
const ORDERS_KEY = 'gharvest_orders';
const HIDDEN_IDS_KEY = 'gharvest_hidden_listing_ids';
const RECLASSIFIED_KEY = 'gharvest_reclassified_categories';
const VERIFIED_IDS_KEY = 'gharvest_verified_listing_ids';

interface MarketplaceContextValue {
  step: MarketStep;
  selectedCategory: string;
  selectedProduct: MarketplaceItem | null;
  searchQuery: string;
  allListings: MarketplaceItem[];
  visibleListings: MarketplaceItem[];
  userListings: MarketplaceItem[];
  cart: CartItem[];
  cartItemCount: number;
  cartSubtotal: number;
  cartFee: number;
  cartTotal: number;
  orders: Order[];
  navigateTo: (step: MarketStep) => void;
  goBack: () => void;
  openCategory: (categoryId: string) => void;
  openProduct: (item: MarketplaceItem) => void;
  setSearchQuery: (q: string) => void;
  addToCart: (item: MarketplaceItem, qty?: number) => void;
  updateCartQty: (itemId: string, qty: number) => void;
  removeFromCart: (itemId: string) => void;
  clearCart: () => void;
  placeOrder: (paymentMethod: string, buyer?: { name?: string; email?: string; phone?: string }) => Order;
  placeDirectOrder: (item: MarketplaceItem, qty: number, paymentMethod: string, buyer?: { name?: string; email?: string; phone?: string }) => Order;
  createAssistedOrder: (params: {
    buyerName: string;
    buyerEmail: string;
    buyerPhone?: string;
    deliveryLocation?: string;
    items: CartItem[];
    paymentMethod: string;
    assistedBy: string;
  }) => Order;
  updateOrderStatus: (orderId: string, status: OrderStatus, trackingNote?: string) => void;
  addUserListing: (item: Omit<MarketplaceItem, 'id' | 'distanceKm' | 'deliveryEta' | 'rating' | 'isAvailable'>) => MarketplaceItem;
  reclassifyListing: (listingId: string, newCategory: string) => void;
  toggleVerifyListing: (listingId: string) => void;
  hideListing: (listingId: string) => void;
  restoreListing: (listingId: string) => void;
  hiddenIds: string[];
}

const MarketplaceContext = createContext<MarketplaceContextValue | null>(null);

export const MarketplaceProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [step, setStep] = useState<MarketStep>('home');
  const [, setHistory] = useState<MarketStep[]>([]);
  const [selectedCategory, setSelectedCategory] = useState<string>('all');
  const [selectedProduct, setSelectedProduct] = useState<MarketplaceItem | null>(null);
  const [searchQuery, setSearchQuery] = useState<string>('');

  const [userListings, setUserListings] = useState<MarketplaceItem[]>(() =>
    readStorage<MarketplaceItem[]>(USER_LISTINGS_KEY, [])
  );
  const [cart, setCart] = useState<CartItem[]>(() => readStorage<CartItem[]>(CART_KEY, []));
  const [orders, setOrders] = useState<Order[]>(() => readStorage<Order[]>(ORDERS_KEY, []));
  const [hiddenIds, setHiddenIds] = useState<string[]>(() =>
    readStorage<string[]>(HIDDEN_IDS_KEY, [])
  );
  const [reclassified, setReclassified] = useState<Record<string, string>>(() =>
    readStorage<Record<string, string>>(RECLASSIFIED_KEY, {})
  );
  const [verifiedOverrides, setVerifiedOverrides] = useState<Record<string, boolean>>(() =>
    readStorage<Record<string, boolean>>(VERIFIED_IDS_KEY, {})
  );

  useEffect(() => {
    const next = JSON.stringify(userListings);
    if (window.localStorage.getItem(USER_LISTINGS_KEY) !== next) writeStorage(USER_LISTINGS_KEY, userListings);
  }, [userListings]);

  useEffect(() => {
    const next = JSON.stringify(cart);
    if (window.localStorage.getItem(CART_KEY) !== next) writeStorage(CART_KEY, cart);
  }, [cart]);

  useEffect(() => {
    const next = JSON.stringify(orders);
    if (window.localStorage.getItem(ORDERS_KEY) !== next) writeStorage(ORDERS_KEY, orders);
  }, [orders]);

  useEffect(() => {
    const next = JSON.stringify(hiddenIds);
    if (window.localStorage.getItem(HIDDEN_IDS_KEY) !== next) writeStorage(HIDDEN_IDS_KEY, hiddenIds);
  }, [hiddenIds]);

  useEffect(() => {
    const next = JSON.stringify(reclassified);
    if (window.localStorage.getItem(RECLASSIFIED_KEY) !== next) writeStorage(RECLASSIFIED_KEY, reclassified);
  }, [reclassified]);

  useEffect(() => {
    const next = JSON.stringify(verifiedOverrides);
    if (window.localStorage.getItem(VERIFIED_IDS_KEY) !== next) writeStorage(VERIFIED_IDS_KEY, verifiedOverrides);
  }, [verifiedOverrides]);

  // Live cross-tab sync between User App (/) and Staff Website (/staff)
  useEffect(() => {
    const onStorage = (ev: StorageEvent) => {
      if (!ev.newValue) return;
      try {
        if (ev.key === USER_LISTINGS_KEY) setUserListings(JSON.parse(ev.newValue) as MarketplaceItem[]);
        if (ev.key === ORDERS_KEY) setOrders(JSON.parse(ev.newValue) as Order[]);
        if (ev.key === HIDDEN_IDS_KEY) setHiddenIds(JSON.parse(ev.newValue) as string[]);
        if (ev.key === RECLASSIFIED_KEY) setReclassified(JSON.parse(ev.newValue) as Record<string, string>);
        if (ev.key === VERIFIED_IDS_KEY) setVerifiedOverrides(JSON.parse(ev.newValue) as Record<string, boolean>);
        if (ev.key === CART_KEY) setCart(JSON.parse(ev.newValue) as CartItem[]);
      } catch {
        // ignore malformed storage event
      }
    };
    window.addEventListener('storage', onStorage);
    return () => window.removeEventListener('storage', onStorage);
  }, []);

  const allListings = useMemo(() => {
    const merged = [...userListings, ...INITIAL_MARKETPLACE_ITEMS];
    return merged
      .filter((item) => !hiddenIds.includes(item.id))
      .map((item) => ({
        ...item,
        category: reclassified[item.id] ?? item.category,
        isVerified:
          verifiedOverrides[item.id] !== undefined
            ? verifiedOverrides[item.id]
            : Boolean(item.isVerified),
      }));
  }, [userListings, hiddenIds, reclassified, verifiedOverrides]);

  const visibleListings = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return allListings.filter((item) => {
      const catMatch = selectedCategory === 'all' || item.category === selectedCategory;
      const queryMatch =
        !q ||
        item.title.toLowerCase().includes(q) ||
        item.category.toLowerCase().includes(q) ||
        item.location.toLowerCase().includes(q) ||
        item.sellerName.toLowerCase().includes(q) ||
        item.tags.some((t) => t.toLowerCase().includes(q));
      return catMatch && queryMatch;
    });
  }, [allListings, selectedCategory, searchQuery]);

  const cartItemCount = useMemo(
    () => cart.reduce((sum, line) => sum + line.quantity, 0),
    [cart]
  );

  const cartSubtotal = useMemo(
    () => cart.reduce((sum, line) => sum + line.item.priceGhc * line.quantity, 0),
    [cart]
  );

  const cartFee = useMemo(() => cartSubtotal * ESCROW_FEE_RATE, [cartSubtotal]);
  const cartTotal = useMemo(() => cartSubtotal + cartFee, [cartSubtotal, cartFee]);

  const navigateTo = useCallback((next: MarketStep) => {
    setStep((current) => {
      if (current === next) return current;
      setHistory((h) => [...h, current]);
      return next;
    });
  }, []);

  const goBack = useCallback(() => {
    setHistory((prev) => {
      if (prev.length === 0) {
        setStep('home');
        return [];
      }
      const nextStep = prev[prev.length - 1];
      setStep(nextStep);
      return prev.slice(0, -1);
    });
  }, []);

  const openCategory = useCallback(
    (categoryId: string) => {
      setSelectedCategory(categoryId);
      setSearchQuery('');
      navigateTo('list');
    },
    [navigateTo]
  );

  const openProduct = useCallback(
    (item: MarketplaceItem) => {
      setSelectedProduct(item);
      navigateTo('productDetail');
    },
    [navigateTo]
  );

  const addToCart = useCallback((item: MarketplaceItem, qty = 1) => {
    setCart((prev) => {
      const idx = prev.findIndex((line) => line.item.id === item.id);
      if (idx >= 0) {
        const next = [...prev];
        next[idx] = {
          ...next[idx],
          quantity: Math.min(Math.max(1, item.stockAvailable || 999), next[idx].quantity + qty),
        };
        return next;
      }
      return [...prev, { item, quantity: qty }];
    });
  }, []);

  const updateCartQty = useCallback((itemId: string, qty: number) => {
    setCart((prev) => {
      if (qty <= 0) return prev.filter((line) => line.item.id !== itemId);
      return prev.map((line) => (line.item.id === itemId ? { ...line, quantity: qty } : line));
    });
  }, []);

  const removeFromCart = useCallback((itemId: string) => {
    setCart((prev) => prev.filter((line) => line.item.id !== itemId));
  }, []);

  const clearCart = useCallback(() => setCart([]), []);

  const placeOrder = useCallback(
    (paymentMethod: string, buyer?: { name?: string; email?: string; phone?: string }): Order => {
      const subtotal = cart.reduce((s, line) => s + line.item.priceGhc * line.quantity, 0);
      const escrowFee = subtotal * ESCROW_FEE_RATE;
      const order: Order = {
        id: `GH${Date.now().toString().slice(-8)}`,
        items: cart,
        subtotal,
        escrowFee,
        total: subtotal + escrowFee,
        paymentMethod,
        status: OrderStatus.awaitingPayment,
        createdAt: new Date().toISOString(),
        buyerName: buyer?.name,
        buyerEmail: buyer?.email,
        buyerPhone: buyer?.phone,
      };
      setOrders((prev) => [order, ...prev]);
      setCart([]);
      return order;
    },
    [cart]
  );

  const placeDirectOrder = useCallback(
    (
      item: MarketplaceItem,
      qty: number,
      paymentMethod: string,
      buyer?: { name?: string; email?: string; phone?: string }
    ): Order => {
      const subtotal = item.priceGhc * qty;
      const escrowFee = subtotal * ESCROW_FEE_RATE;
      const order: Order = {
        id: `GH${Date.now().toString().slice(-8)}`,
        items: [{ item, quantity: qty }],
        subtotal,
        escrowFee,
        total: subtotal + escrowFee,
        paymentMethod,
        status: OrderStatus.awaitingPayment,
        createdAt: new Date().toISOString(),
        buyerName: buyer?.name,
        buyerEmail: buyer?.email,
        buyerPhone: buyer?.phone,
      };
      setOrders((prev) => [order, ...prev]);
      return order;
    },
    []
  );

  const createAssistedOrder = useCallback(
    (params: {
      buyerName: string;
      buyerEmail: string;
      buyerPhone?: string;
      deliveryLocation?: string;
      items: CartItem[];
      paymentMethod: string;
      assistedBy: string;
    }): Order => {
      const subtotal = params.items.reduce((s, line) => s + line.item.priceGhc * line.quantity, 0);
      const escrowFee = subtotal * ESCROW_FEE_RATE;
      const order: Order = {
        id: `GH${Date.now().toString().slice(-8)}`,
        items: params.items,
        subtotal,
        escrowFee,
        total: subtotal + escrowFee,
        paymentMethod: params.paymentMethod,
        status: OrderStatus.confirmed,
        createdAt: new Date().toISOString(),
        buyerName: params.buyerName,
        buyerEmail: params.buyerEmail,
        buyerPhone: params.buyerPhone,
        deliveryLocation: params.deliveryLocation,
        assistedBy: params.assistedBy,
        trackingNote: `Assisted order created by ${params.assistedBy}`,
        updatedAt: new Date().toISOString(),
      };
      setOrders((prev) => [order, ...prev]);
      return order;
    },
    []
  );

  const updateOrderStatus = useCallback(
    (orderId: string, status: OrderStatus, trackingNote?: string) => {
      setOrders((prev) =>
        prev.map((order) =>
          order.id === orderId
            ? {
                ...order,
                status,
                trackingNote: trackingNote !== undefined ? trackingNote : order.trackingNote,
                updatedAt: new Date().toISOString(),
              }
            : order
        )
      );
    },
    []
  );

  const addUserListing = useCallback(
    (
      draft: Omit<MarketplaceItem, 'id' | 'distanceKm' | 'deliveryEta' | 'rating' | 'isAvailable'>
    ): MarketplaceItem => {
      const created: MarketplaceItem = {
        ...draft,
        id: `user-${Date.now()}`,
        distanceKm: 2.5,
        deliveryEta: 'Same day',
        rating: 5.0,
        isAvailable: true,
        isUserListing: true,
      };
      setUserListings((prev) => [created, ...prev]);
      return created;
    },
    []
  );

  const reclassifyListing = useCallback((listingId: string, newCategory: string) => {
    setReclassified((prev) => ({ ...prev, [listingId]: newCategory }));
  }, []);

  const toggleVerifyListing = useCallback(
    (listingId: string) => {
      const current = allListings.find((l) => l.id === listingId);
      const nextVal = !(current?.isVerified ?? false);
      setVerifiedOverrides((prev) => ({ ...prev, [listingId]: nextVal }));
    },
    [allListings]
  );

  const hideListing = useCallback((listingId: string) => {
    setHiddenIds((prev) => (prev.includes(listingId) ? prev : [...prev, listingId]));
  }, []);

  const restoreListing = useCallback((listingId: string) => {
    setHiddenIds((prev) => prev.filter((id) => id !== listingId));
  }, []);

  return (
    <MarketplaceContext.Provider
      value={{
        step,
        selectedCategory,
        selectedProduct,
        searchQuery,
        allListings,
        visibleListings,
        userListings,
        cart,
        cartItemCount,
        cartSubtotal,
        cartFee,
        cartTotal,
        orders,
        navigateTo,
        goBack,
        openCategory,
        openProduct,
        setSearchQuery,
        addToCart,
        updateCartQty,
        removeFromCart,
        clearCart,
        placeOrder,
        placeDirectOrder,
        createAssistedOrder,
        updateOrderStatus,
        addUserListing,
        reclassifyListing,
        toggleVerifyListing,
        hideListing,
        restoreListing,
        hiddenIds,
      }}
    >
      {children}
    </MarketplaceContext.Provider>
  );
};

export function useMarketplace() {
  const ctx = useContext(MarketplaceContext);
  if (!ctx) throw new Error('useMarketplace must be used within MarketplaceProvider');
  return ctx;
}
