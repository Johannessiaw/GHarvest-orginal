import React, { useState } from 'react';
import {
  ArrowLeft,
  BadgeCheck,
  Bell,
  Camera,
  CheckCircle2,
  ClipboardList,
  MapPin,
  Minus,
  Plus,
  Search,
  ShoppingBag,
  ShoppingCart,
  Star,
  Store,
  Trash2,
  Truck,
  Volume2,
  X,
} from 'lucide-react';
import {
  FOOD_CATEGORY_EXAMPLES,
  MARKET_CATEGORIES,
  MARKET_SERVICES,
} from '../../data/catalog';
import {
  ORDER_STATUS_LABELS,
  type LatLng,
  type MarketplaceItem,
} from '../../types';
import { useMarketplace, ESCROW_FEE_RATE } from '../../context/MarketplaceContext';
import { useAuth } from '../../context/AuthContext';
import { useStaff } from '../../context/StaffContext';
import { useToast } from '../../context/ToastContext';
import { useVoiceAssistant } from '../../context/VoiceAssistantContext';
import { fileToDataUrl, formatCurrencyGhc } from '../../lib/storage';
import { GHANA_CENTER, getLocationCoords } from '../../lib/geo';
import { MarketplaceImage } from '../../components/MarketplaceImage';
import { LeafletMap } from '../../components/LeafletMap';

interface MarketplaceScreenProps {
  onOpenNotifications: () => void;
  onFindTransport: (coords: LatLng, label: string) => void;
}

const PAYMENT_METHODS = [
  { id: 'MTN_MOMO', name: 'MTN Mobile Money', desc: 'Instant mobile money prompt (local record)' },
  { id: 'VODAFONE_CASH', name: 'Vodafone Cash', desc: 'Telecel/Vodafone wallet (local record)' },
  { id: 'COOP_ESCROW', name: 'Cooperative Escrow', desc: 'Hold payment until delivery confirmation' },
];

export const MarketplaceScreen: React.FC<MarketplaceScreenProps> = ({
  onOpenNotifications,
  onFindTransport,
}) => {
  const {
    step,
    selectedCategory,
    selectedProduct,
    searchQuery,
    allListings,
    visibleListings,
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
    addUserListing,
  } = useMarketplace();
  const { currentUser } = useAuth();
  const { unreadNotifCount, addNotification } = useStaff();
  const { showToast } = useToast();
  const { speak } = useVoiceAssistant();

  const [detailQty, setDetailQty] = useState(1);
  const [traceMapItem, setTraceMapItem] = useState<MarketplaceItem | null>(null);
  const [buyNowItem, setBuyNowItem] = useState<MarketplaceItem | null>(null);
  const [paymentMethod, setPaymentMethod] = useState('MTN_MOMO');

  // Sell form state
  const [sellTitle, setSellTitle] = useState('');
  const [sellCategory, setSellCategory] = useState('vegetables');
  const [sellPrice, setSellPrice] = useState('');
  const [sellUnit, setSellUnit] = useState('bag');
  const [sellQty, setSellQty] = useState('10');
  const [sellLocation, setSellLocation] = useState(currentUser?.location || 'Techiman, Bono East');
  const [sellCoords, setSellCoords] = useState<LatLng | null>({ lat: 7.5844, lng: -1.9393 });
  const [sellDesc, setSellDesc] = useState('');
  const [sellImage, setSellImage] = useState<string | undefined>(undefined);
  const [pinPickerOpen, setPinPickerOpen] = useState(false);

  const pageTitle: Record<string, string> = {
    home: '',
    buyCategories: 'Buy categories',
    list: 'Marketplace',
    productDetail: 'Produce detail',
    cart: 'Your cart',
    checkout: 'Checkout',
    orders: 'Your orders',
    sell: 'List produce',
  };

  const handleSellPhoto = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const dataUrl = await fileToDataUrl(file);
      setSellImage(dataUrl);
    } catch {
      showToast('Could not read photo.', 'warning');
    }
  };

  const handleSellSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const priceNum = Number(sellPrice);
    const qtyNum = Number(sellQty);
    if (!sellTitle.trim() || Number.isNaN(priceNum) || priceNum <= 0) {
      showToast('Enter a valid produce title and price.', 'warning');
      return;
    }
    const created = addUserListing({
      title: sellTitle.trim(),
      category: sellCategory,
      imageDataUrl: sellImage,
      imageUrl: sellImage,
      isVerified: false,
      priceGhc: priceNum,
      unit: sellUnit.trim() || 'unit',
      location: sellLocation.trim() || 'Techiman',
      latitude: sellCoords?.lat,
      longitude: sellCoords?.lng,
      sellerName: currentUser?.name || 'Johannes',
      farmerPhone: currentUser?.phone || '+233 24 000 0000',
      stockAvailable: Math.max(1, Number.isNaN(qtyNum) ? 1 : Math.floor(qtyNum)),
      description: sellDesc.trim() || 'Freshly harvested Ghanaian produce listed locally.',
      tags: ['Local', 'Fresh'],
    });
    setSellTitle('');
    setSellPrice('');
    setSellDesc('');
    setSellImage(undefined);
    addNotification('Listing published locally', `${created.title} is now visible in your Market.`, 'market');
    showToast('Listing saved on this device.', 'success');
    openProduct(created);
  };

  const handleConfirmCheckout = () => {
    const methodLabel = PAYMENT_METHODS.find((m) => m.id === paymentMethod)?.name || paymentMethod;
    const buyer = {
      name: currentUser?.name,
      email: currentUser?.email,
      phone: currentUser?.phone,
    };
    if (buyNowItem) {
      const order = placeDirectOrder(buyNowItem, detailQty, methodLabel, buyer);
      setBuyNowItem(null);
      addNotification(
        `Order ${order.id} recorded`,
        `${formatCurrencyGhc(order.total)} • Payment pending (${methodLabel}).`,
        'market'
      );
      showToast('Order recorded (Payment pending). No payment charged.', 'success');
      navigateTo('orders');
      return;
    }
    const order = placeOrder(methodLabel, buyer);
    addNotification(
      `Order ${order.id} recorded`,
      `${formatCurrencyGhc(order.total)} • Payment pending (${methodLabel}).`,
      'market'
    );
    showToast('Order recorded (Payment pending). No payment charged.', 'success');
    navigateTo('orders');
  };

  return (
    <div className="min-h-screen pb-28">
      {/* Sticky Top Bar */}
      <header className="sticky top-0 z-20 flex items-center justify-between border-b border-[#DAE2DB]/80 bg-[#F5F7F5]/95 px-4 py-3 backdrop-blur-md dark:border-[#303734] dark:bg-[#090B0A]/95">
        <div className="flex items-center gap-2">
          {step !== 'home' ? (
            <button
              type="button"
              onClick={goBack}
              className="flex h-9 w-9 items-center justify-center rounded-xl border border-[#DAE2DB] bg-white text-[#10221B] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#F3F5F4]"
              aria-label="Back"
            >
              <ArrowLeft className="h-4 w-4" />
            </button>
          ) : (
            <img
              src="/assets/images/gharvestLogo.jpg"
              alt="GHarvest"
              className="h-9 w-9 rounded-xl object-cover"
            />
          )}
          <span className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
            {pageTitle[step] || 'GHarvest Market'}
          </span>
        </div>

        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={onOpenNotifications}
            className="relative flex h-9 w-9 items-center justify-center rounded-full border border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]"
            aria-label="Notifications"
          >
            <Bell className="h-4 w-4" />
            {unreadNotifCount > 0 && (
              <span className="absolute -right-0.5 -top-0.5 h-3.5 min-w-3.5 rounded-full bg-[#CDA54D] px-0.5 text-[9px] font-extrabold text-[#10221B]">
                {unreadNotifCount}
              </span>
            )}
          </button>
          <button
            type="button"
            onClick={() => navigateTo('orders')}
            className="flex h-9 w-9 items-center justify-center rounded-full border border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]"
            aria-label="Orders"
          >
            <ClipboardList className="h-4 w-4" />
          </button>
          <button
            type="button"
            onClick={() => navigateTo('cart')}
            className="relative flex h-9 w-9 items-center justify-center rounded-full bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            aria-label="Cart"
          >
            <ShoppingCart className="h-4 w-4" />
            {cartItemCount > 0 && (
              <span className="absolute -right-1 -top-1 flex h-4 min-w-4 items-center justify-center rounded-full bg-[#CDA54D] px-1 text-[10px] font-extrabold text-[#10221B]">
                {cartItemCount}
              </span>
            )}
          </button>
        </div>
      </header>

      <div className="px-4 pt-5">
        {/* LANDING */}
        {step === 'home' && (
          <div className="space-y-5">
            <div className="rounded-3xl bg-gradient-to-br from-[#194D3D] via-[#194D3D] to-[#0E3A2C] p-6 text-white shadow-lg">
              <p className="text-xs font-bold uppercase tracking-widest text-[#E2BE67]">
                Ghana Farm Marketplace
              </p>
              <h1 className="mt-1.5 text-2xl font-extrabold leading-tight">
                What can we get for you today?
              </h1>
              <p className="mt-1.5 text-xs text-white/85">
                Buy fresh crops, farm inputs, equipment rentals, or list your own harvest.
              </p>
            </div>

            <div className="grid grid-cols-1 gap-3.5 sm:grid-cols-2">
              <button
                type="button"
                onClick={() => navigateTo('buyCategories')}
                className="flex items-start gap-4 rounded-3xl border border-[#DAE2DB] bg-white p-5 text-left shadow-sm transition hover:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19]"
              >
                <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]">
                  <ShoppingBag className="h-6 w-6" />
                </div>
                <div>
                  <h2 className="text-lg font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                    I want to Buy
                  </h2>
                  <p className="mt-1 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    Browse tubers, cereals, vegetables, fruits, inputs & services.
                  </p>
                </div>
              </button>

              <button
                type="button"
                onClick={() => navigateTo('sell')}
                className="flex items-start gap-4 rounded-3xl border border-[#DAE2DB] bg-white p-5 text-left shadow-sm transition hover:border-[#CDA54D] dark:border-[#303734] dark:bg-[#171B19]"
              >
                <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-[#CDA54D] text-[#10221B]">
                  <Store className="h-6 w-6" />
                </div>
                <div>
                  <h2 className="text-lg font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                    I want to Sell
                  </h2>
                  <p className="mt-1 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    Post your harvest with photos, pricing, and map pin location.
                  </p>
                </div>
              </button>
            </div>

            <div className="grid grid-cols-3 gap-2.5">
              {[
                { label: 'Active listings', value: String(allListings.length) },
                { label: 'Categories', value: String(MARKET_CATEGORIES.length - 1) },
                { label: 'Your orders', value: String(orders.length) },
              ].map((stat) => (
                <div
                  key={stat.label}
                  className="rounded-2xl border border-[#DAE2DB] bg-white p-3.5 text-center dark:border-[#303734] dark:bg-[#171B19]"
                >
                  <p className="text-xl font-extrabold text-[#194D3D] dark:text-[#3AA775]">
                    {stat.value}
                  </p>
                  <p className="mt-0.5 text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">
                    {stat.label}
                  </p>
                </div>
              ))}
            </div>

            <div>
              <div className="mb-3 flex items-center justify-between">
                <h2 className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                  Featured listings
                </h2>
                <button
                  type="button"
                  onClick={() => openCategory('all')}
                  className="text-xs font-bold text-[#194D3D] hover:underline dark:text-[#3AA775]"
                >
                  See all
                </button>
              </div>
              <div className="grid grid-cols-2 gap-3">
                {allListings.slice(0, 4).map((item) => (
                  <button
                    type="button"
                    key={item.id}
                    onClick={() => {
                      setDetailQty(1);
                      openProduct(item);
                    }}
                    className="overflow-hidden rounded-2xl border border-[#DAE2DB] bg-white text-left shadow-sm transition hover:border-[#194D3D]/60 dark:border-[#303734] dark:bg-[#171B19]"
                  >
                    <div className="relative h-28 w-full overflow-hidden">
                      <MarketplaceImage
                        src={item.imageDataUrl || item.imageUrl}
                        alt={item.title}
                        category={item.category}
                      />
                      {item.isVerified && !item.isDemoListing && (
                        <span className="absolute left-2 top-2 inline-flex items-center gap-0.5 rounded-md bg-[#194D3D] px-1.5 py-0.5 text-[10px] font-bold text-white shadow">
                          <BadgeCheck className="h-3 w-3 text-[#E2BE67]" />
                          Verified
                        </span>
                      )}
                      {item.isDemoListing && (
                        <span className="absolute right-2 top-2 rounded-md bg-[#CDA54D] px-1.5 py-0.5 text-[10px] font-extrabold text-[#10221B] shadow">
                          Demo price
                        </span>
                      )}
                    </div>
                    <div className="p-2.5">
                      <p className="truncate text-xs font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                        {item.title}
                      </p>
                      <p className="mt-0.5 text-xs font-bold text-[#194D3D] dark:text-[#3AA775]">
                        {formatCurrencyGhc(item.priceGhc)}{' '}
                        <span className="font-normal text-[#52665A] dark:text-[#AEB7B2]">
                          / {item.unit}
                        </span>
                      </p>
                      <p className="mt-0.5 truncate text-[10px] text-[#52665A] dark:text-[#AEB7B2]">
                        {item.location}
                      </p>
                    </div>
                  </button>
                ))}
              </div>
            </div>
          </div>
        )}

        {/* BUY CATEGORIES */}
        {step === 'buyCategories' && (
          <div className="space-y-6">
            <div>
              <h2 className="mb-3 text-base font-extrabold">Produce & goods</h2>
              <div className="grid grid-cols-2 gap-3">
                {MARKET_CATEGORIES.filter((c) => c.id !== 'all').map((cat) => (
                  <button
                    type="button"
                    key={cat.id}
                    onClick={() => openCategory(cat.id)}
                    className="rounded-2xl border border-[#DAE2DB] bg-white p-4 text-left shadow-sm transition hover:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19]"
                  >
                    <span className="text-2xl">{cat.icon}</span>
                    <h3 className="mt-2 text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                      {cat.label}
                    </h3>
                    <p className="mt-0.5 text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                      {cat.subtitle}
                    </p>
                    {FOOD_CATEGORY_EXAMPLES[cat.id] && (
                      <p className="mt-2 text-[10px] font-medium text-[#194D3D] dark:text-[#3AA775]">
                        {FOOD_CATEGORY_EXAMPLES[cat.id].map((ex) => ex.name).join(' • ')}
                      </p>
                    )}
                  </button>
                ))}
              </div>
            </div>

            <div>
              <h2 className="mb-3 text-base font-extrabold">Farm services</h2>
              <div className="space-y-2.5">
                {MARKET_SERVICES.map((svc) => (
                  <button
                    type="button"
                    key={svc.id}
                    onClick={() => openCategory(svc.id)}
                    className="flex w-full items-center gap-3.5 rounded-2xl border border-[#DAE2DB] bg-white p-4 text-left shadow-sm transition hover:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19]"
                  >
                    <span className="text-2xl">{svc.icon}</span>
                    <div className="flex-1">
                      <p className="text-sm font-extrabold">{svc.label}</p>
                      <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">{svc.subtitle}</p>
                    </div>
                  </button>
                ))}
              </div>
            </div>
          </div>
        )}

        {/* LIST */}
        {step === 'list' && (
          <div className="space-y-4">
            <div className="relative">
              <Search className="absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-[#52665A]" />
              <input
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Search produce, seller, or town..."
                className="w-full rounded-2xl border border-[#DAE2DB] bg-white py-3 pl-10 pr-4 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19]"
              />
            </div>

            <div className="no-scrollbar flex gap-2 overflow-x-auto pb-1">
              {[...MARKET_CATEGORIES, ...MARKET_SERVICES].map((cat) => (
                <button
                  type="button"
                  key={cat.id}
                  onClick={() => openCategory(cat.id)}
                  className={`inline-flex shrink-0 items-center gap-1.5 rounded-xl px-3.5 py-2 text-xs font-bold transition ${
                    selectedCategory === cat.id
                      ? 'bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                      : 'border border-[#DAE2DB] bg-white text-[#10221B] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#F3F5F4]'
                  }`}
                >
                  <span>{cat.icon}</span>
                  <span>{cat.label}</span>
                </button>
              ))}
            </div>

            {visibleListings.length === 0 ? (
              <div className="rounded-3xl border border-[#DAE2DB] bg-white p-8 text-center dark:border-[#303734] dark:bg-[#171B19]">
                <p className="text-sm font-bold">No matching listings found</p>
                <p className="mt-1 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                  Try clearing your search or picking another category.
                </p>
              </div>
            ) : (
              <div className="grid grid-cols-2 gap-3">
                {visibleListings.map((item) => (
                  <button
                    type="button"
                    key={item.id}
                    onClick={() => {
                      setDetailQty(1);
                      openProduct(item);
                    }}
                    className="overflow-hidden rounded-2xl border border-[#DAE2DB] bg-white text-left shadow-sm transition hover:border-[#194D3D]/60 dark:border-[#303734] dark:bg-[#171B19]"
                  >
                    <div className="relative h-32 w-full overflow-hidden">
                      <MarketplaceImage
                        src={item.imageDataUrl || item.imageUrl}
                        alt={item.title}
                        category={item.category}
                      />
                      {item.isVerified && !item.isDemoListing && (
                        <span className="absolute left-2 top-2 inline-flex items-center gap-0.5 rounded-md bg-[#194D3D] px-1.5 py-0.5 text-[10px] font-bold text-white">
                          <BadgeCheck className="h-3 w-3 text-[#E2BE67]" />
                          Verified
                        </span>
                      )}
                      {item.isDemoListing && (
                        <span className="absolute right-2 top-2 rounded-md bg-[#CDA54D] px-1.5 py-0.5 text-[10px] font-extrabold text-[#10221B]">
                          Demo price
                        </span>
                      )}
                    </div>
                    <div className="p-3">
                      {!item.isDemoListing && (
                        <div className="flex items-center gap-1 text-[11px] font-semibold text-[#CDA54D]">
                          <Star className="h-3 w-3 fill-[#CDA54D]" />
                          <span>{item.rating.toFixed(1)}</span>
                        </div>
                      )}
                      <h3 className="mt-1 truncate text-xs font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                        {item.title}
                      </h3>
                      <p className="mt-0.5 text-sm font-extrabold text-[#194D3D] dark:text-[#3AA775]">
                        {formatCurrencyGhc(item.priceGhc)}
                        <span className="text-[11px] font-normal text-[#52665A] dark:text-[#AEB7B2]">
                          {' '}/ {item.unit}
                        </span>
                      </p>
                      <p className="mt-1 flex items-center gap-1 truncate text-[10px] text-[#52665A] dark:text-[#AEB7B2]">
                        <MapPin className="h-3 w-3 shrink-0" />
                        {item.location}
                      </p>
                    </div>
                  </button>
                ))}
              </div>
            )}
          </div>
        )}

        {/* PRODUCT DETAIL */}
        {step === 'productDetail' && selectedProduct && (
          <div className="space-y-4">
            <div className="overflow-hidden rounded-3xl border border-[#DAE2DB] bg-white shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
              <div className="h-60 w-full overflow-hidden">
                <MarketplaceImage
                  src={selectedProduct.imageDataUrl || selectedProduct.imageUrl}
                  alt={selectedProduct.title}
                  category={selectedProduct.category}
                />
              </div>
              <div className="p-5">
                <div className="flex flex-wrap items-center gap-2">
                  {selectedProduct.isVerified && !selectedProduct.isDemoListing && (
                    <span className="inline-flex items-center gap-1 rounded-md bg-[#194D3D]/10 px-2 py-0.5 text-[11px] font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
                      <BadgeCheck className="h-3.5 w-3.5" /> Verified
                    </span>
                  )}
                  {selectedProduct.isDemoListing ? (
                    <span className="rounded-md bg-[#CDA54D]/20 px-2 py-0.5 text-[11px] font-bold text-[#8A6516] dark:text-[#E2BE67]">
                      Demo listing
                    </span>
                  ) : (
                    <span className="inline-flex items-center gap-1 rounded-md bg-[#CDA54D]/15 px-2 py-0.5 text-[11px] font-bold text-[#8A6516] dark:text-[#E2BE67]">
                      <Star className="h-3 w-3 fill-current" /> {selectedProduct.rating.toFixed(1)}
                    </span>
                  )}
                  <span className="rounded-md bg-[#F5F7F5] px-2 py-0.5 text-[11px] font-semibold text-[#52665A] dark:bg-[#111A16] dark:text-[#AEB7B2]">
                    {selectedProduct.stockAvailable} available
                  </span>
                </div>

                <div className="mt-3 flex items-start justify-between gap-2">
                  <h1 className="text-xl font-extrabold">{selectedProduct.title}</h1>
                  <button
                    type="button"
                    onClick={() =>
                      speak(
                        `${selectedProduct.title}. Ghana cedis ${selectedProduct.priceGhc.toFixed(
                          2
                        )} per ${selectedProduct.unit}. Seller ${
                          selectedProduct.sellerName
                        } in ${selectedProduct.location}. ${
                          selectedProduct.stockAvailable
                        } available. ${selectedProduct.description}`
                      )
                    }
                    className="inline-flex shrink-0 items-center gap-1 rounded-xl bg-[#194D3D]/10 px-2.5 py-1.5 text-[11px] font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]"
                    aria-label="Read product details aloud"
                  >
                    <Volume2 className="h-3.5 w-3.5" />
                    Listen
                  </button>
                </div>
                <p className="mt-1 text-2xl font-extrabold text-[#194D3D] dark:text-[#3AA775]">
                  {formatCurrencyGhc(selectedProduct.priceGhc)}{' '}
                  <span className="text-sm font-medium text-[#52665A] dark:text-[#AEB7B2]">
                    / {selectedProduct.unit}
                  </span>
                </p>

                {selectedProduct.isDemoListing && (
                  <p className="mt-2 rounded-xl bg-[#CDA54D]/15 p-3 text-xs leading-relaxed text-[#6D5114] dark:text-[#E2BE67]">
                    Demo listing: price, stock, seller, and location are sample values for testing, not a live offer.
                  </p>
                )}

                <p className="mt-3 text-sm leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
                  {selectedProduct.description}
                </p>

                <div className="mt-4 flex items-center justify-between rounded-2xl bg-[#F5F7F5] p-3.5 dark:bg-[#111A16]">
                  <div>
                    <p className="text-sm font-extrabold">{selectedProduct.sellerName}</p>
                    <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                      {selectedProduct.location}
                      {selectedProduct.farmerPhone &&
                        !selectedProduct.isDemoListing &&
                        ` • ${selectedProduct.farmerPhone}`}
                    </p>
                  </div>
                  <span className="text-xs font-bold text-[#194D3D] dark:text-[#3AA775]">
                    {selectedProduct.deliveryEta}
                  </span>
                </div>

                {/* Quantity stepper */}
                <div className="mt-4 flex items-center justify-between rounded-2xl border border-[#DAE2DB] p-3 dark:border-[#303734]">
                  <span className="text-sm font-bold">Quantity ({selectedProduct.unit})</span>
                  <div className="flex items-center gap-3">
                    <button
                      type="button"
                      onClick={() => setDetailQty((q) => Math.max(1, q - 1))}
                      className="flex h-8 w-8 items-center justify-center rounded-lg bg-[#F5F7F5] dark:bg-[#111A16]"
                    >
                      <Minus className="h-4 w-4" />
                    </button>
                    <span className="w-6 text-center text-sm font-extrabold">{detailQty}</span>
                    <button
                      type="button"
                      onClick={() =>
                        setDetailQty((q) =>
                          Math.min(Math.max(1, selectedProduct.stockAvailable), q + 1)
                        )
                      }
                      className="flex h-8 w-8 items-center justify-center rounded-lg bg-[#F5F7F5] dark:bg-[#111A16]"
                    >
                      <Plus className="h-4 w-4" />
                    </button>
                  </div>
                </div>

                <div className="mt-3 flex items-center justify-between text-sm font-extrabold">
                  <span>Estimated total</span>
                  <span className="text-[#194D3D] dark:text-[#3AA775]">
                    {formatCurrencyGhc(selectedProduct.priceGhc * detailQty)}
                  </span>
                </div>

                <div className="mt-4 grid grid-cols-2 gap-2.5">
                  <button
                    type="button"
                    onClick={() => {
                      addToCart(selectedProduct, detailQty);
                      showToast(`Added ${detailQty} × ${selectedProduct.title} to cart.`, 'success');
                    }}
                    className="rounded-2xl border-2 border-[#194D3D] py-3 text-xs font-extrabold text-[#194D3D] hover:bg-[#194D3D]/5 dark:border-[#3AA775] dark:text-[#3AA775]"
                  >
                    Add to cart
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setBuyNowItem(selectedProduct);
                      navigateTo('checkout');
                    }}
                    className="rounded-2xl bg-[#194D3D] py-3 text-xs font-extrabold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
                  >
                    Buy now
                  </button>
                </div>

                <div className="mt-3 grid grid-cols-2 gap-2.5">
                  <button
                    type="button"
                    onClick={() => setTraceMapItem(selectedProduct)}
                    className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-[#F5F7F5] py-2.5 text-xs font-bold text-[#10221B] dark:bg-[#111A16] dark:text-[#F3F5F4]"
                  >
                    <MapPin className="h-3.5 w-3.5 text-[#194D3D] dark:text-[#3AA775]" />
                    Farm trace map
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      const coords =
                        selectedProduct.latitude != null && selectedProduct.longitude != null
                          ? { lat: selectedProduct.latitude, lng: selectedProduct.longitude }
                          : getLocationCoords(selectedProduct.location);
                      onFindTransport(coords, selectedProduct.location);
                    }}
                    className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-[#F5F7F5] py-2.5 text-xs font-bold text-[#10221B] dark:bg-[#111A16] dark:text-[#F3F5F4]"
                  >
                    <Truck className="h-3.5 w-3.5 text-[#CDA54D]" />
                    Find transport
                  </button>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* CART */}
        {step === 'cart' && (
          <div className="space-y-4">
            {cart.length === 0 ? (
              <div className="rounded-3xl border border-[#DAE2DB] bg-white p-10 text-center dark:border-[#303734] dark:bg-[#171B19]">
                <ShoppingCart className="mx-auto h-10 w-10 text-[#52665A]" />
                <p className="mt-3 text-base font-extrabold">Your cart is empty</p>
                <p className="mt-1 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                  Add fresh produce or farm services to begin checkout.
                </p>
                <button
                  type="button"
                  onClick={() => navigateTo('buyCategories')}
                  className="mt-4 rounded-2xl bg-[#194D3D] px-5 py-2.5 text-xs font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
                >
                  Browse market
                </button>
              </div>
            ) : (
              <>
                <div className="flex items-center justify-between px-1">
                  <p className="text-xs font-semibold text-[#52665A] dark:text-[#AEB7B2]">
                    {cartItemCount} item(s)
                  </p>
                  <button
                    type="button"
                    onClick={clearCart}
                    className="text-xs font-bold text-red-600 hover:underline"
                  >
                    Clear all
                  </button>
                </div>

                {cart.map((line) => (
                  <div
                    key={line.item.id}
                    className="flex items-center gap-3 rounded-2xl border border-[#DAE2DB] bg-white p-3 dark:border-[#303734] dark:bg-[#171B19]"
                  >
                    <div className="h-16 w-16 shrink-0 overflow-hidden rounded-xl">
                      <MarketplaceImage
                        src={line.item.imageDataUrl || line.item.imageUrl}
                        alt={line.item.title}
                        category={line.item.category}
                      />
                    </div>
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-sm font-bold">{line.item.title}</p>
                      <p className="text-xs text-[#194D3D] dark:text-[#3AA775]">
                        {formatCurrencyGhc(line.item.priceGhc)} / {line.item.unit}
                      </p>
                      {line.item.isDemoListing && (
                        <p className="mt-0.5 text-[10px] font-semibold text-[#8A6516] dark:text-[#E2BE67]">
                          Demo price and stock
                        </p>
                      )}
                      <div className="mt-2 flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => updateCartQty(line.item.id, line.quantity - 1)}
                          className="flex h-7 w-7 items-center justify-center rounded-lg bg-[#F5F7F5] dark:bg-[#111A16]"
                        >
                          <Minus className="h-3.5 w-3.5" />
                        </button>
                        <span className="w-6 text-center text-xs font-bold">{line.quantity}</span>
                        <button
                          type="button"
                          onClick={() => updateCartQty(line.item.id, line.quantity + 1)}
                          className="flex h-7 w-7 items-center justify-center rounded-lg bg-[#F5F7F5] dark:bg-[#111A16]"
                        >
                          <Plus className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    </div>
                    <div className="text-right">
                      <p className="text-sm font-extrabold">
                        {formatCurrencyGhc(line.item.priceGhc * line.quantity)}
                      </p>
                      <button
                        type="button"
                        onClick={() => removeFromCart(line.item.id)}
                        className="mt-2 rounded-lg p-1 text-red-500 hover:bg-red-50 dark:hover:bg-red-950/30"
                        aria-label="Remove item"
                      >
                        <Trash2 className="h-4 w-4" />
                      </button>
                    </div>
                  </div>
                ))}

                <div className="rounded-3xl border border-[#DAE2DB] bg-white p-4 space-y-2 dark:border-[#303734] dark:bg-[#171B19]">
                  <div className="flex justify-between text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    <span>Subtotal</span>
                    <span>{formatCurrencyGhc(cartSubtotal)}</span>
                  </div>
                  <div className="flex justify-between text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    <span>GHarvest fee ({(ESCROW_FEE_RATE * 100).toFixed(1)}%)</span>
                    <span>{formatCurrencyGhc(cartFee)}</span>
                  </div>
                  <div className="flex justify-between border-t border-[#DAE2DB] pt-2 text-base font-extrabold dark:border-[#303734]">
                    <span>Total</span>
                    <span className="text-[#194D3D] dark:text-[#3AA775]">
                      {formatCurrencyGhc(cartTotal)}
                    </span>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      setBuyNowItem(null);
                      navigateTo('checkout');
                    }}
                    className="mt-2 w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-extrabold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
                  >
                    Proceed to checkout
                  </button>
                </div>
              </>
            )}
          </div>
        )}

        {/* CHECKOUT */}
        {step === 'checkout' && (
          <div className="space-y-4">
            <div className="rounded-2xl border border-[#CDA54D]/50 bg-[#CDA54D]/12 p-3.5 text-xs text-[#52665A] dark:text-[#E2BE67]">
              Standalone mode: placing an order records it locally with status{' '}
              <span className="font-bold">Payment pending</span>. No real payment is charged.
            </div>
            {(buyNowItem?.isDemoListing || cart.some((line) => line.item.isDemoListing)) && (
              <div className="rounded-2xl border border-[#CDA54D]/50 bg-[#CDA54D]/12 p-3.5 text-xs text-[#6D5114] dark:text-[#E2BE67]">
                This checkout contains demo produce. Prices, stock, and seller details are sample values; no real seller order will be placed.
              </div>
            )}

            <div className="rounded-3xl border border-[#DAE2DB] bg-white p-4 space-y-2.5 dark:border-[#303734] dark:bg-[#171B19]">
              <h2 className="text-sm font-extrabold">Payment method</h2>
              {PAYMENT_METHODS.map((pm) => (
                <button
                  type="button"
                  key={pm.id}
                  onClick={() => setPaymentMethod(pm.id)}
                  className={`flex w-full items-center justify-between rounded-2xl border p-3.5 text-left transition ${
                    paymentMethod === pm.id
                      ? 'border-[#194D3D] bg-[#194D3D]/5 dark:border-[#3AA775] dark:bg-[#3AA775]/10'
                      : 'border-[#DAE2DB] dark:border-[#303734]'
                  }`}
                >
                  <div>
                    <p className="text-sm font-bold">{pm.name}</p>
                    <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">{pm.desc}</p>
                  </div>
                  {paymentMethod === pm.id && (
                    <CheckCircle2 className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
                  )}
                </button>
              ))}
            </div>

            {(() => {
              const subtotal = buyNowItem ? buyNowItem.priceGhc * detailQty : cartSubtotal;
              const fee = subtotal * ESCROW_FEE_RATE;
              const total = subtotal + fee;
              return (
                <div className="rounded-3xl border border-[#DAE2DB] bg-white p-4 space-y-2 dark:border-[#303734] dark:bg-[#171B19]">
                  <div className="flex justify-between text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    <span>Subtotal</span>
                    <span>{formatCurrencyGhc(subtotal)}</span>
                  </div>
                  <div className="flex justify-between text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    <span>GHarvest fee (4.5%)</span>
                    <span>{formatCurrencyGhc(fee)}</span>
                  </div>
                  <div className="flex justify-between border-t border-[#DAE2DB] pt-2 text-base font-extrabold dark:border-[#303734]">
                    <span>Total due</span>
                    <span className="text-[#194D3D] dark:text-[#3AA775]">
                      {formatCurrencyGhc(total)}
                    </span>
                  </div>
                  <button
                    type="button"
                    onClick={handleConfirmCheckout}
                    className="mt-2 w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-extrabold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
                  >
                    Record order
                  </button>
                </div>
              );
            })()}
          </div>
        )}

        {/* ORDERS */}
        {step === 'orders' && (
          <div className="space-y-3">
            {orders.length === 0 ? (
              <div className="rounded-3xl border border-[#DAE2DB] bg-white p-10 text-center dark:border-[#303734] dark:bg-[#171B19]">
                <ClipboardList className="mx-auto h-10 w-10 text-[#52665A]" />
                <p className="mt-3 text-base font-extrabold">No orders yet</p>
                <p className="mt-1 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                  Orders placed from the Market will appear here.
                </p>
              </div>
            ) : (
              orders.map((order) => (
                <div
                  key={order.id}
                  className="rounded-2xl border border-[#DAE2DB] bg-white p-4 shadow-sm dark:border-[#303734] dark:bg-[#171B19]"
                >
                  <div className="flex items-center justify-between">
                    <span className="text-sm font-extrabold">{order.id}</span>
                    <span className="rounded-md bg-amber-100 px-2 py-0.5 text-[10px] font-bold text-amber-800 dark:bg-amber-950/60 dark:text-amber-300">
                      {ORDER_STATUS_LABELS[order.status]}
                    </span>
                  </div>
                  <p className="mt-1 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                    {order.items.reduce((s, l) => s + l.quantity, 0)} unit(s) • {order.paymentMethod}
                  </p>
                  <div className="mt-2 flex items-center justify-between border-t border-[#DAE2DB]/70 pt-2 dark:border-[#303734]">
                    <span className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                      {new Date(order.createdAt).toLocaleString()}
                    </span>
                    <span className="text-sm font-extrabold text-[#194D3D] dark:text-[#3AA775]">
                      {formatCurrencyGhc(order.total)}
                    </span>
                  </div>
                </div>
              ))
            )}
          </div>
        )}

        {/* SELL */}
        {step === 'sell' && (
          <form
            onSubmit={handleSellSubmit}
            className="space-y-4 rounded-3xl border border-[#DAE2DB] bg-white p-5 shadow-sm dark:border-[#303734] dark:bg-[#171B19]"
          >
            <div>
              <h2 className="text-lg font-extrabold">List your produce</h2>
              <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                Saved locally to the marketplace on this device.
              </p>
            </div>

            <label className="flex h-36 cursor-pointer flex-col items-center justify-center overflow-hidden rounded-2xl border-2 border-dashed border-[#DAE2DB] bg-[#F5F7F5] dark:border-[#303734] dark:bg-[#111A16]">
              {sellImage ? (
                <img src={sellImage} alt="Produce preview" className="h-full w-full object-cover" />
              ) : (
                <>
                  <Camera className="h-7 w-7 text-[#194D3D] dark:text-[#3AA775]" />
                  <span className="mt-1.5 text-xs font-bold text-[#52665A]">
                    Tap to upload produce photo
                  </span>
                </>
              )}
              <input type="file" accept="image/*" onChange={handleSellPhoto} className="hidden" />
            </label>

            <input
              type="text"
              required
              value={sellTitle}
              onChange={(e) => setSellTitle(e.target.value)}
              placeholder="Produce title (e.g. Fresh Pona Yam)"
              className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
            />

            <select
              value={sellCategory}
              onChange={(e) => setSellCategory(e.target.value)}
              className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
            >
              {[...MARKET_CATEGORIES.filter((c) => c.id !== 'all'), ...MARKET_SERVICES].map((c) => (
                <option key={c.id} value={c.id}>
                  {c.label}
                </option>
              ))}
            </select>

            <div className="grid grid-cols-3 gap-2">
              <input
                type="number"
                step="0.01"
                required
                value={sellPrice}
                onChange={(e) => setSellPrice(e.target.value)}
                placeholder="GH₵ Price"
                className="rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
              />
              <input
                type="text"
                value={sellUnit}
                onChange={(e) => setSellUnit(e.target.value)}
                placeholder="Unit"
                className="rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
              />
              <input
                type="number"
                value={sellQty}
                onChange={(e) => setSellQty(e.target.value)}
                placeholder="Qty"
                className="rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
              />
            </div>

            <div className="flex gap-2">
              <input
                type="text"
                value={sellLocation}
                onChange={(e) => setSellLocation(e.target.value)}
                placeholder="Town / Region"
                className="flex-1 rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3.5 py-2.5 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
              />
              <button
                type="button"
                onClick={() => setPinPickerOpen(true)}
                className="inline-flex items-center gap-1 rounded-xl bg-[#194D3D]/10 px-3 text-xs font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]"
              >
                <MapPin className="h-4 w-4" /> Pin
              </button>
            </div>
            {sellCoords && (
              <p className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                Map pin: {sellCoords.lat.toFixed(4)}, {sellCoords.lng.toFixed(4)}
              </p>
            )}

            <textarea
              value={sellDesc}
              onChange={(e) => setSellDesc(e.target.value)}
              rows={3}
              placeholder="Describe quality, harvest date, pickup instructions..."
              className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] p-3 text-sm outline-none dark:border-[#303734] dark:bg-[#111A16]"
            />

            <button
              type="submit"
              className="w-full rounded-2xl bg-[#194D3D] py-3.5 text-sm font-extrabold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Publish listing
            </button>
          </form>
        )}
      </div>

      {/* Farm Trace Map Modal */}
      {traceMapItem && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/55 p-4">
          <div className="w-full max-w-md rounded-3xl bg-white p-4 shadow-2xl dark:bg-[#171B19]">
            <div className="mb-3 flex items-center justify-between">
              <div>
                <h3 className="text-sm font-extrabold">{traceMapItem.title}</h3>
                <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                  {traceMapItem.location} • {traceMapItem.sellerName}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setTraceMapItem(null)}
                className="rounded-xl p-1.5 text-[#52665A]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            <LeafletMap
              center={
                traceMapItem.latitude != null && traceMapItem.longitude != null
                  ? { lat: traceMapItem.latitude, lng: traceMapItem.longitude }
                  : getLocationCoords(traceMapItem.location)
              }
              zoom={9}
              markers={[
                {
                  id: traceMapItem.id,
                  position:
                    traceMapItem.latitude != null && traceMapItem.longitude != null
                      ? { lat: traceMapItem.latitude, lng: traceMapItem.longitude }
                      : getLocationCoords(traceMapItem.location),
                  label: traceMapItem.location,
                  color: '#194D3D',
                },
              ]}
              className="h-72 w-full"
            />
          </div>
        </div>
      )}

      {/* Produce Location Pin Picker Modal */}
      {pinPickerOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/55 p-4">
          <div className="w-full max-w-md rounded-3xl bg-white p-4 shadow-2xl dark:bg-[#171B19]">
            <div className="mb-2 flex items-center justify-between">
              <h3 className="text-sm font-extrabold">Tap map to set produce location</h3>
              <button
                type="button"
                onClick={() => setPinPickerOpen(false)}
                className="rounded-xl p-1.5 text-[#52665A]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            <LeafletMap
              center={sellCoords || GHANA_CENTER}
              zoom={7}
              onMapClick={(pos) => setSellCoords(pos)}
              markers={
                sellCoords
                  ? [{ id: 'pin', position: sellCoords, label: 'Pickup pin', color: '#CDA54D' }]
                  : []
              }
              className="h-72 w-full"
            />
            <button
              type="button"
              onClick={() => setPinPickerOpen(false)}
              className="mt-3 w-full rounded-2xl bg-[#194D3D] py-2.5 text-xs font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Confirm location
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
