import React, { useMemo, useState } from 'react';
import {
  AlertTriangle,
  ArrowLeft,
  BadgeCheck,
  Bell,
  Camera,
  CheckCircle2,
  ClipboardList,
  ExternalLink,
  EyeOff,
  FileClock,
  Home,
  Info,
  KeyRound,
  Lock,
  LogOut,
  MapPin,
  Menu,
  Minus,
  Moon,
  Plus,
  RotateCcw,
  Search,
  Send,
  Settings,
  ShieldAlert,
  ShieldCheck,
  ShoppingBag,
  ShoppingCart,
  Store,
  Sun,
  Trash2,
  TrendingUp,
  Truck,
  UserCheck,
  Users,
  X,
  XCircle,
} from 'lucide-react';
import {
  MARKET_CATEGORIES,
  MARKET_SERVICES,
  SAMPLE_TRANSPORT_OPTIONS,
} from '../../data/catalog';
import {
  ORDER_STATUS_LABELS,
  OrderStatus,
  VerificationStatus,
  type CartItem,
} from '../../types';
import type { StaffPermission } from '../../lib/staffCrypto';
import { useAuth } from '../../context/AuthContext';
import { useMarketplace } from '../../context/MarketplaceContext';
import { useStaff } from '../../context/StaffContext';
import { useTheme } from '../../context/ThemeContext';
import { useToast } from '../../context/ToastContext';
import { GHANA_CENTER, getLocationCoords } from '../../lib/geo';
import { fileToDataUrl, formatCurrencyGhc } from '../../lib/storage';
import { LeafletMap } from '../../components/LeafletMap';
import { StaffAuthView } from './StaffAuthView';
import { StaffManagementView } from './StaffManagementView';

interface StaffPortalWebsiteProps {
  onBackToApp: () => void;
}

interface NavItem {
  id: StaffPermission;
  label: string;
  icon: React.FC<{ className?: string }>;
  group: string;
}

const NAV_ITEMS: NavItem[] = [
  { id: 'dashboard', label: 'Overview & KPIs', icon: Home, group: 'EXECUTIVE' },
  { id: 'verify_users', label: 'Verify Users', icon: UserCheck, group: 'OPERATIONS' },
  { id: 'verify_drivers', label: 'Verify Drivers', icon: Truck, group: 'OPERATIONS' },
  { id: 'notifications', label: 'Notifications', icon: Bell, group: 'OPERATIONS' },
  { id: 'buyer_assist', label: 'Assist Buyers', icon: ShoppingBag, group: 'ASSISTANCE' },
  { id: 'seller_assist', label: 'Assist Sellers', icon: Store, group: 'ASSISTANCE' },
  { id: 'order_tracking', label: 'Locate & Track Goods', icon: MapPin, group: 'ASSISTANCE' },
  { id: 'market_moderation', label: 'Market Moderation', icon: ShieldCheck, group: 'MANAGEMENT' },
  { id: 'content_manager', label: 'Home Content', icon: TrendingUp, group: 'MANAGEMENT' },
  { id: 'staff_management', label: 'Staff & Passwords', icon: KeyRound, group: 'ADMINISTRATION' },
  { id: 'audit_logs', label: 'Audit Logs', icon: FileClock, group: 'ADMINISTRATION' },
  { id: 'settings', label: 'Settings', icon: Settings, group: 'ADMINISTRATION' },
];

const SAMPLE_HUB_COORDS = [
  { lat: 5.6037, lng: -0.187 },
  { lat: 6.6885, lng: -1.6244 },
  { lat: 7.5844, lng: -1.9393 },
  { lat: 9.4034, lng: -0.8424 },
];

export const StaffPortalWebsite: React.FC<StaffPortalWebsiteProps> = ({ onBackToApp }) => {
  const { userDirectory } = useAuth();
  const {
    allListings,
    orders,
    hiddenIds,
    createAssistedOrder,
    updateOrderStatus,
    addUserListing,
    reclassifyListing,
    toggleVerifyListing,
    hideListing,
    restoreListing,
  } = useMarketplace();
  const {
    activeStaffSession,
    hasPermission,
    signOutStaff,
    enterPreviewSession,
    changeOwnPassword,
    logAudit,
    verificationRequests,
    approveVerification,
    rejectVerification,
    transportRequests,
    verifyTransportRequest,
    rejectTransportRequest,
    notifications,
    addNotification,
    staffContent,
    addStaffContent,
    deleteStaffContent,
    sellerDrafts,
    posts,
    deletePost,
    auditLogs,
  } = useStaff();
  const { isDark, toggleTheme } = useTheme();
  const { showToast } = useToast();

  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [activePage, setActivePage] = useState<StaffPermission>(() =>
    activeStaffSession?.role === 'ceo' ? 'dashboard' : 'verify_users'
  );

  // Notification Composer State
  const [notifTarget, setNotifTarget] = useState('ALL');
  const [notifCategory, setNotifCategory] = useState<'staff' | 'market' | 'transport' | 'system'>('staff');
  const [notifTitle, setNotifTitle] = useState('');
  const [notifBody, setNotifBody] = useState('');

  // Buyer Assist State
  const [buyerEmail, setBuyerEmail] = useState('');
  const [buyerQuery, setBuyerQuery] = useState('');
  const [assistedCart, setAssistedCart] = useState<CartItem[]>([]);
  const [deliveryLocation, setDeliveryLocation] = useState('Techiman Market');
  const [paymentMethod, setPaymentMethod] = useState('MTN Mobile Money');

  // Seller Assist State
  const [sellerName, setSellerName] = useState('');
  const [sellTitle, setSellTitle] = useState('');
  const [sellCat, setSellCat] = useState('vegetables');
  const [sellPrice, setSellPrice] = useState('');
  const [sellUnit, setSellUnit] = useState('bag');
  const [sellQty, setSellQty] = useState('20');
  const [sellLoc, setSellLoc] = useState('Techiman, Bono East');
  const [sellDesc, setSellDesc] = useState('');
  const [sellImage, setSellImage] = useState<string | undefined>(undefined);

  // Content Manager State
  const [contentType, setContentType] = useState<'trending' | 'outbreak' | 'community'>('trending');
  const [contentTitle, setContentTitle] = useState('');
  const [contentDesc, setContentDesc] = useState('');
  const [contentPrice, setContentPrice] = useState('');
  const [contentRegion, setContentRegion] = useState('Bono East');
  const [contentSeverity, setContentSeverity] = useState<'High' | 'Medium' | 'Low'>('High');

  // Verification note
  const [reviewNotes, setReviewNotes] = useState<Record<string, string>>({});

  // Market moderation search
  const [modQuery, setModQuery] = useState('');

  // Order tracking filter
  const [orderSearch, setOrderSearch] = useState('');

  // Audit filter
  const [auditSearch, setAuditSearch] = useState('');

  // Change password form
  const [currPass, setCurrPass] = useState('');
  const [newPass, setNewPass] = useState('');
  const [confirmPass, setConfirmPass] = useState('');

  const allowedNavItems = useMemo(
    () =>
      NAV_ITEMS.filter(
        (item) => item.id === 'settings' || hasPermission(item.id)
      ),
    [hasPermission]
  );

  // Ensure active page is allowed when switching sessions
  const effectivePage: StaffPermission =
    activePage === 'settings' || hasPermission(activePage)
      ? activePage
      : allowedNavItems[0]?.id || 'settings';

  const revenueTotal = useMemo(() => orders.reduce((s, o) => s + o.total, 0), [orders]);
  const pendingUserVerifs = verificationRequests.filter(
    (r) => r.status === VerificationStatus.pending
  ).length;
  const pendingDriverVerifs = transportRequests.filter((r) => !r.verified && !r.rejected).length;

  const produceDistribution = useMemo(() => {
    const counts: Record<string, number> = {};
    allListings.forEach((item) => {
      counts[item.category] = (counts[item.category] || 0) + 1;
    });
    return Object.entries(counts)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 6);
  }, [allListings]);

  const maxDist = Math.max(1, ...produceDistribution.map(([, c]) => c));

  if (!activeStaffSession) {
    return (
      <StaffAuthView
        onBackToApp={onBackToApp}
        onEnterPreview={() => {
          setActivePage('dashboard');
          enterPreviewSession();
        }}
      />
    );
  }

  const allCategoryOptions = [
    ...MARKET_CATEGORIES.filter((c) => c.id !== 'all'),
    ...MARKET_SERVICES,
  ];

  const handleSendNotification = (e: React.FormEvent) => {
    e.preventDefault();
    if (!hasPermission('notifications')) return;
    if (!notifTitle.trim() || !notifBody.trim()) {
      showToast('Enter both notification title and message.', 'warning');
      return;
    }
    const targetEmail = notifTarget === 'ALL' ? undefined : notifTarget;
    addNotification(
      notifTitle.trim(),
      notifBody.trim(),
      notifCategory,
      `${activeStaffSession.name} (${activeStaffSession.role.toUpperCase()})`,
      targetEmail
    );
    logAudit(
      'Sent Notification',
      targetEmail || 'All App Users',
      notifTitle.trim()
    );
    setNotifTitle('');
    setNotifBody('');
    showToast(
      targetEmail
        ? `Sent notification to ${targetEmail}.`
        : 'Broadcast notification delivered to app.',
      'success'
    );
  };

  const handlePlaceAssistedOrder = () => {
    if (!hasPermission('buyer_assist')) return;
    const buyer = userDirectory.find((u) => u.email === buyerEmail);
    if (!buyer) {
      showToast('Select a buyer account first.', 'warning');
      return;
    }
    if (assistedCart.length === 0) {
      showToast('Add at least one produce item to the assisted basket.', 'warning');
      return;
    }
    const order = createAssistedOrder({
      buyerName: buyer.name,
      buyerEmail: buyer.email,
      buyerPhone: buyer.phone,
      deliveryLocation: deliveryLocation.trim() || buyer.location || 'Ghana',
      items: assistedCart,
      paymentMethod,
      assistedBy: `${activeStaffSession.name} (${activeStaffSession.staffCode})`,
    });
    addNotification(
      `Assisted order ${order.id} created`,
      `Staff created an order for ${formatCurrencyGhc(order.total)} to ${order.deliveryLocation}.`,
      'market',
      activeStaffSession.name,
      buyer.email
    );
    logAudit(
      'Created Assisted Order',
      order.id,
      `For ${buyer.name} (${formatCurrencyGhc(order.total)}).`
    );
    setAssistedCart([]);
    showToast(`Order ${order.id} created for ${buyer.name}.`, 'success');
  };

  const handleSellerPhoto = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      setSellImage(await fileToDataUrl(file, 720, 0.72));
    } catch {
      showToast('Could not read photo.', 'warning');
    }
  };

  const handleSellerAction = (mode: 'draft' | 'publish') => {
    if (!hasPermission('seller_assist')) return;
    if (!sellTitle.trim()) {
      showToast('Enter a produce title.', 'warning');
      return;
    }
    const sellerObj = userDirectory.find((u) => u.name === sellerName) || {
      name: sellerName || 'Assisted Farmer',
      phone: '+233 24 000 0000',
    };
    if (mode === 'draft') {
      addStaffContent({
        type: 'sellerDraft',
        title: sellTitle.trim(),
        description: sellDesc.trim() || `Price target: GH₵ ${sellPrice || 'TBD'} / ${sellUnit}`,
        author: sellerObj.name,
        imageDataUrl: sellImage,
      });
      logAudit('Saved Seller Draft', sellTitle.trim(), `Prepared draft for ${sellerObj.name}.`);
      showToast('Seller draft saved (not published yet).', 'success');
    } else {
      const priceNum = Number(sellPrice);
      if (Number.isNaN(priceNum) || priceNum <= 0) {
        showToast('Enter a valid price to publish live.', 'warning');
        return;
      }
      const coords = getLocationCoords(sellLoc);
      const created = addUserListing({
        title: sellTitle.trim(),
        category: sellCat,
        imageUrl: sellImage,
        imageDataUrl: sellImage,
        isVerified: true,
        priceGhc: priceNum,
        unit: sellUnit.trim() || 'bag',
        location: sellLoc.trim() || 'Techiman',
        latitude: coords.lat,
        longitude: coords.lng,
        sellerName: sellerObj.name,
        farmerPhone: sellerObj.phone || '+233 24 000 0000',
        stockAvailable: Math.max(1, Number(sellQty) || 10),
        description: sellDesc.trim() || `Listed by staff on behalf of ${sellerObj.name}.`,
        tags: ['Staff Listed', 'Fresh'],
      });
      addNotification(
        'Listing published for you',
        `${created.title} is now live in the GHarvest Marketplace.`,
        'market',
        activeStaffSession.name
      );
      logAudit('Published Assisted Listing', created.id, `${created.title} for ${sellerObj.name}.`);
      showToast(`${created.title} is now LIVE on the Marketplace!`, 'success');
    }
    setSellTitle('');
    setSellPrice('');
    setSellDesc('');
    setSellImage(undefined);
  };

  const handlePublishContent = (e: React.FormEvent) => {
    e.preventDefault();
    if (!hasPermission('content_manager')) return;
    if (!contentTitle.trim() || !contentDesc.trim()) {
      showToast('Enter title and details.', 'warning');
      return;
    }
    addStaffContent({
      type: contentType,
      title: contentTitle.trim(),
      description: contentDesc.trim(),
      author: activeStaffSession.name,
      price: contentType === 'trending' ? contentPrice.trim() || undefined : undefined,
      region: contentType === 'outbreak' ? contentRegion : undefined,
      severity: contentType === 'outbreak' ? contentSeverity : undefined,
    });
    logAudit(`Published ${contentType}`, contentTitle.trim(), contentDesc.trim().slice(0, 80));
    setContentTitle('');
    setContentDesc('');
    setContentPrice('');
    showToast(`Published ${contentType} update live to the Home feed.`, 'success');
  };

  const handleChangePassword = async (e: React.FormEvent) => {
    e.preventDefault();
    if (newPass !== confirmPass) {
      showToast('New passwords do not match.', 'warning');
      return;
    }
    const res = await changeOwnPassword(currPass, newPass);
    if (!res.ok) {
      showToast(res.error || 'Could not update password.', 'warning');
      return;
    }
    setCurrPass('');
    setNewPass('');
    setConfirmPass('');
    showToast('Password updated successfully.', 'success');
  };

  return (
    <div className="flex min-h-screen bg-[#0D1218] text-[#F3F5F4]">
      {sidebarOpen && (
        <div
          className="fixed inset-0 z-40 bg-black/60 lg:hidden"
          onClick={() => setSidebarOpen(false)}
        />
      )}

      {/* Standalone Website Sidebar */}
      <aside
        className={`fixed inset-y-0 left-0 z-50 flex w-64 flex-col border-r border-[#222C3A] bg-[#131A23] transition-transform lg:static lg:translate-x-0 ${
          sidebarOpen ? 'translate-x-0' : '-translate-x-full'
        }`}
      >
        <div className="flex items-center justify-between border-b border-[#222C3A] px-5 py-4">
          <div className="flex items-center gap-2.5">
            <img
              src="/assets/images/gharvestLogo.jpg"
              alt="GHarvest"
              className="h-9 w-9 rounded-xl border border-[#CDA54D]/40 object-cover"
            />
            <div>
              <p className="text-sm font-extrabold text-white">GHarvest Staff</p>
              <p className="text-[10px] font-bold uppercase tracking-wider text-[#E2BE67]">
                {activeStaffSession.role === 'ceo' ? 'CEO • Full Access' : 'Worker • Restricted'}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={() => setSidebarOpen(false)}
            className="rounded-lg p-1 text-[#98A6B8] lg:hidden"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <nav className="flex-1 space-y-0.5 overflow-y-auto px-3 py-4">
          {allowedNavItems.map((item, idx) => {
            const Icon = item.icon;
            const prevGroup = allowedNavItems[idx - 1]?.group;
            const active = effectivePage === item.id;
            const badge =
              item.id === 'verify_users'
                ? pendingUserVerifs
                : item.id === 'verify_drivers'
                  ? pendingDriverVerifs
                  : 0;
            return (
              <React.Fragment key={item.id}>
                {item.group !== prevGroup && (
                  <p className="px-3 pb-1 pt-4 text-[10px] font-extrabold uppercase tracking-wider text-[#64748B]">
                    {item.group}
                  </p>
                )}
                <button
                  type="button"
                  onClick={() => {
                    setActivePage(item.id);
                    setSidebarOpen(false);
                  }}
                  className={`flex w-full items-center justify-between rounded-xl px-3 py-2.5 text-xs font-bold transition ${
                    active
                      ? 'bg-[#194D3D] text-white'
                      : 'text-[#B5C1D0] hover:bg-[#1A222D] hover:text-white'
                  }`}
                >
                  <span className="flex items-center gap-2.5">
                    <Icon className="h-4 w-4" />
                    <span>{item.label}</span>
                  </span>
                  {badge > 0 && (
                    <span className="rounded-full bg-[#CDA54D] px-1.5 py-0.5 text-[10px] font-extrabold text-[#10221B]">
                      {badge}
                    </span>
                  )}
                </button>
              </React.Fragment>
            );
          })}
        </nav>

        <div className="space-y-2 border-t border-[#222C3A] p-3">
          <div className="rounded-xl bg-[#0D1218] px-3 py-2.5 text-xs">
            <p className="truncate font-bold text-white">{activeStaffSession.name}</p>
            <p className="truncate font-mono text-[10px] text-[#E2BE67]">
              {activeStaffSession.staffCode}
            </p>
          </div>
          <div className="flex gap-2">
            <button
              type="button"
              onClick={onBackToApp}
              className="flex flex-1 items-center justify-center gap-1 rounded-xl border border-[#27313F] py-2 text-[11px] font-bold text-[#D3DCE8] hover:bg-[#1A222D]"
            >
              <ExternalLink className="h-3.5 w-3.5" />
              User App
            </button>
            <button
              type="button"
              onClick={signOutStaff}
              className="flex flex-1 items-center justify-center gap-1 rounded-xl border border-red-900/60 bg-red-950/30 py-2 text-[11px] font-bold text-red-300 hover:bg-red-950/60"
            >
              <LogOut className="h-3.5 w-3.5" />
              Sign Out
            </button>
          </div>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="sticky top-0 z-20 flex items-center justify-between border-b border-[#222C3A] bg-[#0D1218]/95 px-4 py-3 backdrop-blur-md lg:px-6">
          <div className="flex items-center gap-3">
            <button
              type="button"
              onClick={() => setSidebarOpen(true)}
              className="rounded-xl border border-[#27313F] bg-[#1A222D] p-2 lg:hidden"
              aria-label="Open menu"
            >
              <Menu className="h-4 w-4" />
            </button>
            <div>
              <h1 className="text-base font-extrabold text-white">
                {NAV_ITEMS.find((n) => n.id === effectivePage)?.label}
              </h1>
              <p className="text-[11px] text-[#98A6B8]">
                Connected live to GHarvest User App • Open <span className="font-mono text-[#E2BE67]">/</span> in another tab to watch real-time sync
              </p>
            </div>
          </div>

          <button
            type="button"
            onClick={onBackToApp}
            className="hidden items-center gap-1.5 rounded-xl border border-[#27313F] bg-[#1A222D] px-3 py-2 text-xs font-bold text-[#D3DCE8] hover:border-[#3AA775] sm:inline-flex"
          >
            <ArrowLeft className="h-3.5 w-3.5" />
            Open User App
          </button>
        </header>

        <main className="mx-auto w-full max-w-6xl space-y-6 p-4 lg:p-6">
          {activeStaffSession.isPreview && (
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-2xl border border-[#CDA54D]/60 bg-[#CDA54D]/15 px-4 py-3 text-xs text-[#F3D892]">
              <span className="flex items-center gap-2 font-semibold">
                <AlertTriangle className="h-4 w-4 shrink-0" />
                Temporary inspection preview (all pages unlocked). Remove the Skip button after development before launch.
              </span>
              <button
                type="button"
                onClick={signOutStaff}
                className="rounded-lg bg-[#CDA54D] px-3 py-1 text-[11px] font-extrabold text-[#10221B] hover:bg-[#e0bb65]"
              >
                Exit preview
              </button>
            </div>
          )}

          {activeStaffSession.mustChangePassword && effectivePage !== 'settings' && (
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-2xl border border-[#CDA54D]/50 bg-[#CDA54D]/15 px-4 py-3 text-xs text-[#F3D892]">
              <span className="flex items-center gap-2 font-semibold">
                <Lock className="h-4 w-4 shrink-0" />
                You are using a temporary generated password. Change it in Settings.
              </span>
              <button
                type="button"
                onClick={() => setActivePage('settings')}
                className="rounded-lg bg-[#CDA54D] px-3 py-1 text-[11px] font-extrabold text-[#10221B]"
              >
                Change Password
              </button>
            </div>
          )}

          {/* RBAC GUARD */}
          {effectivePage !== 'settings' && !hasPermission(effectivePage) && (
            <div className="rounded-3xl border border-red-900/60 bg-red-950/20 p-10 text-center">
              <ShieldAlert className="mx-auto h-12 w-12 text-red-400" />
              <h2 className="mt-3 text-lg font-extrabold text-white">Access Restricted</h2>
              <p className="mt-1 text-xs text-[#98A6B8]">
                Your account ({activeStaffSession.staffCode}) does not have permission to view this page. Contact the CEO to request access.
              </p>
            </div>
          )}

          {/* OVERVIEW & FINANCIALS (CEO / Permitted) */}
          {effectivePage === 'dashboard' && hasPermission('dashboard') && (
            <div className="space-y-6">
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <p className="text-xs font-semibold text-[#98A6B8]">Registered Users</p>
                  <p className="mt-2 text-3xl font-extrabold text-white">{userDirectory.length}</p>
                  <p className="mt-1 text-[11px] text-[#3AA775]">Synced live with app</p>
                </div>
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <p className="text-xs font-semibold text-[#98A6B8]">Order Volume</p>
                  <p className="mt-2 text-2xl font-extrabold text-white">
                    {formatCurrencyGhc(revenueTotal)}
                  </p>
                  <svg viewBox="0 0 120 26" className="mt-2 h-6 w-full">
                    <polyline
                      fill="none"
                      stroke="#3AA775"
                      strokeWidth="2.5"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      points="4,22 22,17 40,19 58,11 76,13 94,7 116,4"
                    />
                  </svg>
                </div>
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <p className="text-xs font-semibold text-[#98A6B8]">Pending Verifications</p>
                  <p className="mt-2 text-3xl font-extrabold text-[#E2BE67]">
                    {pendingUserVerifs + pendingDriverVerifs}
                  </p>
                  <p className="mt-1 text-[11px] text-[#98A6B8]">
                    {pendingUserVerifs} users • {pendingDriverVerifs} drivers
                  </p>
                </div>
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <p className="text-xs font-semibold text-[#98A6B8]">Active Listings</p>
                  <p className="mt-2 text-3xl font-extrabold text-white">{allListings.length}</p>
                  <p className="mt-1 text-[11px] text-[#3AA775]">
                    {orders.length} orders • {hiddenIds.length} hidden
                  </p>
                </div>
              </div>

              <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <h2 className="mb-3 text-sm font-extrabold text-white">
                    Live Ghana Produce Map
                  </h2>
                  <LeafletMap
                    center={GHANA_CENTER}
                    zoom={6}
                    darkTiles
                    markers={allListings.map((item) => ({
                      id: item.id,
                      position:
                        item.latitude != null && item.longitude != null
                          ? { lat: item.latitude, lng: item.longitude }
                          : getLocationCoords(item.location),
                      color: item.isVerified ? '#3AA775' : '#CDA54D',
                      popupHtml: `<strong>${item.title}</strong><br/>${item.location} • ${formatCurrencyGhc(item.priceGhc)}`,
                    }))}
                    className="h-72 w-full"
                  />
                </div>
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <h2 className="mb-4 text-sm font-extrabold text-white">
                    Top Produce Distribution
                  </h2>
                  <div className="space-y-3.5">
                    {produceDistribution.map(([cat, count]) => (
                      <div key={cat}>
                        <div className="mb-1 flex justify-between text-xs">
                          <span className="font-semibold capitalize text-[#D3DCE8]">
                            {cat.replace('_', ' ')}
                          </span>
                          <span className="font-bold text-[#3AA775]">{count}</span>
                        </div>
                        <div className="h-2.5 overflow-hidden rounded-full bg-[#0D1218]">
                          <div
                            className="h-full rounded-full bg-gradient-to-r from-[#194D3D] to-[#3AA775]"
                            style={{ width: `${(count / maxDist) * 100}%` }}
                          />
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* VERIFY USERS */}
          {effectivePage === 'verify_users' && hasPermission('verify_users') && (
            <div className="space-y-4">
              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
                <h2 className="mb-1 text-base font-extrabold text-white">
                  User Identity Verifications ({verificationRequests.length})
                </h2>
                <p className="mb-4 text-xs text-[#98A6B8]">
                  Approving immediately activates the verified badge and notifies the user inside the app.
                </p>
                {verificationRequests.length === 0 ? (
                  <p className="rounded-xl bg-[#11161D] py-8 text-center text-xs text-[#98A6B8]">
                    No user ID submissions waiting. Submit one from the User App Profile tab to test live sync.
                  </p>
                ) : (
                  <div className="space-y-4">
                    {verificationRequests.map((req) => (
                      <div
                        key={req.id}
                        className="rounded-2xl border border-[#27313F] bg-[#11161D] p-4"
                      >
                        <div className="flex flex-wrap items-center justify-between gap-2">
                          <div>
                            <p className="text-sm font-extrabold text-white">{req.userName}</p>
                            <p className="text-xs text-[#98A6B8]">
                              {req.userEmail} • {req.idCardType} •{' '}
                              {new Date(req.submittedAt).toLocaleString()}
                            </p>
                          </div>
                          <span
                            className={`rounded-md px-2.5 py-1 text-[10px] font-extrabold uppercase ${
                              req.status === VerificationStatus.verified
                                ? 'bg-emerald-950/70 text-emerald-300'
                                : 'bg-amber-950/70 text-amber-300'
                            }`}
                          >
                            {req.status === VerificationStatus.verified ? 'Verified' : 'Pending Review'}
                          </span>
                        </div>
                        {(req.selfieDataUrl || req.idFrontDataUrl || req.idBackDataUrl) && (
                          <div className="mt-3 grid grid-cols-1 gap-2 sm:grid-cols-3">
                            {req.selfieDataUrl && (
                              <img src={req.selfieDataUrl} alt="Selfie" className="h-32 w-full rounded-xl object-cover" />
                            )}
                            {req.idFrontDataUrl && (
                              <img src={req.idFrontDataUrl} alt="ID front" className="h-32 w-full rounded-xl object-cover" />
                            )}
                            {req.idBackDataUrl && (
                              <img src={req.idBackDataUrl} alt="ID back" className="h-32 w-full rounded-xl object-cover" />
                            )}
                          </div>
                        )}
                        {req.status !== VerificationStatus.verified && (
                          <div className="mt-3 flex flex-wrap items-center gap-2">
                            <input
                              type="text"
                              value={reviewNotes[req.id] || ''}
                              onChange={(e) =>
                                setReviewNotes((prev) => ({ ...prev, [req.id]: e.target.value }))
                              }
                              placeholder="Optional reviewer note..."
                              className="min-w-[200px] flex-1 rounded-xl border border-[#27313F] bg-[#1A222D] px-3 py-2 text-xs text-white outline-none"
                            />
                            <button
                              type="button"
                              onClick={() => {
                                approveVerification(req.id, reviewNotes[req.id]);
                                showToast(`Verified ${req.userName}.`, 'success');
                              }}
                              className="inline-flex items-center gap-1.5 rounded-xl bg-[#3AA775] px-4 py-2 text-xs font-extrabold text-[#090B0A]"
                            >
                              <CheckCircle2 className="h-4 w-4" />
                              Approve
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                rejectVerification(req.id, reviewNotes[req.id]);
                                showToast(`Declined ${req.userName} verification.`, 'info');
                              }}
                              className="inline-flex items-center gap-1.5 rounded-xl border border-red-900/60 px-4 py-2 text-xs font-bold text-red-300"
                            >
                              <XCircle className="h-4 w-4" />
                              Decline
                            </button>
                          </div>
                        )}
                      </div>
                    ))}
                  </div>
                )}
              </div>

              {/* User Directory */}
              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
                <h3 className="mb-3 flex items-center gap-2 text-sm font-extrabold text-white">
                  <Users className="h-4 w-4 text-[#3AA775]" />
                  Registered Users ({userDirectory.length})
                </h3>
                <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
                  {userDirectory.map((u) => (
                    <div key={u.email} className="rounded-xl bg-[#11161D] p-3 text-xs">
                      <p className="font-bold text-white">{u.name}</p>
                      <p className="text-[#98A6B8]">
                        {u.email} • {u.phone || 'No phone'} • {u.location || 'Ghana'}
                      </p>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          )}

          {/* VERIFY DRIVERS */}
          {effectivePage === 'verify_drivers' && hasPermission('verify_drivers') && (
            <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
              <h2 className="mb-1 text-base font-extrabold text-white">
                Driver &amp; Vehicle Verification ({transportRequests.length})
              </h2>
              <p className="mb-4 text-xs text-[#98A6B8]">
                Review driver license plates and vehicle photos submitted from the Map &amp; Transport screen.
              </p>
              {transportRequests.length === 0 ? (
                <p className="rounded-xl bg-[#11161D] py-8 text-center text-xs text-[#98A6B8]">
                  No driver applications yet. Submit one from the User App Map tab.
                </p>
              ) : (
                <div className="space-y-4">
                  {transportRequests.map((req) => (
                    <div key={req.id} className="rounded-2xl border border-[#27313F] bg-[#11161D] p-4">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <div>
                          <p className="text-sm font-extrabold text-white">{req.driverName}</p>
                          <p className="text-xs text-[#98A6B8]">
                            {req.vehicleName} ({req.vehicleType}) • Plate: {req.plateNumber} • {req.phone}
                          </p>
                        </div>
                        <span
                          className={`rounded-md px-2.5 py-1 text-[10px] font-extrabold uppercase ${
                            req.verified
                              ? 'bg-emerald-950/70 text-emerald-300'
                              : req.rejected
                                ? 'bg-red-950/70 text-red-300'
                                : 'bg-amber-950/70 text-amber-300'
                          }`}
                        >
                          {req.verified ? 'Verified' : req.rejected ? 'Declined' : 'Pending Review'}
                        </span>
                      </div>
                      {(req.plateImageDataUrl || req.vehicleImageDataUrl) && (
                        <div className="mt-3 grid grid-cols-2 gap-2">
                          {req.plateImageDataUrl && (
                            <img src={req.plateImageDataUrl} alt="Plate" className="h-32 w-full rounded-xl object-cover" />
                          )}
                          {req.vehicleImageDataUrl && (
                            <img src={req.vehicleImageDataUrl} alt="Vehicle" className="h-32 w-full rounded-xl object-cover" />
                          )}
                        </div>
                      )}
                      {!req.verified && (
                        <div className="mt-3 flex gap-2">
                          <button
                            type="button"
                            onClick={() => {
                              verifyTransportRequest(req.id);
                              showToast(`Verified driver ${req.driverName}.`, 'success');
                            }}
                            className="inline-flex items-center gap-1.5 rounded-xl bg-[#3AA775] px-4 py-2 text-xs font-extrabold text-[#090B0A]"
                          >
                            <CheckCircle2 className="h-4 w-4" />
                            Verify Driver
                          </button>
                          {!req.rejected && (
                            <button
                              type="button"
                              onClick={() => {
                                rejectTransportRequest(req.id);
                                showToast(`Declined driver ${req.driverName}.`, 'info');
                              }}
                              className="inline-flex items-center gap-1.5 rounded-xl border border-red-900/60 px-4 py-2 text-xs font-bold text-red-300"
                            >
                              <XCircle className="h-4 w-4" />
                              Decline
                            </button>
                          )}
                        </div>
                      )}
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}

          {/* SEND NOTIFICATIONS */}
          {effectivePage === 'notifications' && hasPermission('notifications') && (
            <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
              <form
                onSubmit={handleSendNotification}
                className="space-y-3.5 rounded-2xl border border-[#27313F] bg-[#1A222D] p-6"
              >
                <h2 className="flex items-center gap-2 text-base font-extrabold text-white">
                  <Send className="h-4 w-4 text-[#E2BE67]" />
                  Send Notification to App Users
                </h2>
                <div>
                  <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Recipient</label>
                  <select
                    value={notifTarget}
                    onChange={(e) => setNotifTarget(e.target.value)}
                    className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                  >
                    <option value="ALL">All App Users (Broadcast)</option>
                    {userDirectory.map((u) => (
                      <option key={u.email} value={u.email}>
                        {u.name} ({u.email})
                      </option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="mb-1 block text-xs font-semibold text-[#98A6B8]">Category</label>
                  <select
                    value={notifCategory}
                    onChange={(e) =>
                      setNotifCategory(e.target.value as 'staff' | 'market' | 'transport' | 'system')
                    }
                    className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                  >
                    <option value="staff">Staff Advisory</option>
                    <option value="market">Market Update</option>
                    <option value="transport">Transport Dispatch</option>
                    <option value="system">System Alert</option>
                  </select>
                </div>
                <input
                  type="text"
                  required
                  value={notifTitle}
                  onChange={(e) => setNotifTitle(e.target.value)}
                  placeholder="Notification title"
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white outline-none focus:border-[#3AA775]"
                />
                <textarea
                  rows={4}
                  required
                  value={notifBody}
                  onChange={(e) => setNotifBody(e.target.value)}
                  placeholder="Write the message farmers, buyers, or drivers will see..."
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] p-3 text-sm text-white outline-none focus:border-[#3AA775]"
                />
                <button
                  type="submit"
                  className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-[#3AA775] py-3 text-sm font-extrabold text-[#090B0A]"
                >
                  <Send className="h-4 w-4" />
                  Send Notification Live
                </button>
              </form>

              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
                <h3 className="mb-3 text-sm font-extrabold text-white">
                  Recent Notifications ({notifications.length})
                </h3>
                <div className="max-h-[420px] space-y-2.5 overflow-y-auto pr-1">
                  {notifications.map((n) => (
                    <div key={n.id} className="rounded-xl bg-[#11161D] p-3 text-xs">
                      <div className="flex items-center justify-between gap-2">
                        <span className="font-bold text-white">{n.title}</span>
                        <span className="text-[10px] text-[#E2BE67]">
                          {n.targetUserEmail ? `To: ${n.targetUserEmail}` : 'Broadcast'}
                        </span>
                      </div>
                      <p className="mt-1 text-[#98A6B8]">{n.body}</p>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          )}

          {/* ASSIST BUYERS */}
          {effectivePage === 'buyer_assist' && hasPermission('buyer_assist') && (
            <div className="grid grid-cols-1 gap-5 lg:grid-cols-3">
              <div className="space-y-4 lg:col-span-2">
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <h2 className="mb-3 text-sm font-extrabold text-white">
                    Find Produce &amp; Build Assisted Order
                  </h2>
                  <div className="mb-3 grid grid-cols-1 gap-3 sm:grid-cols-2">
                    <select
                      value={buyerEmail}
                      onChange={(e) => setBuyerEmail(e.target.value)}
                      className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-xs text-white"
                    >
                      <option value="">Select Buyer Account...</option>
                      {userDirectory.map((u) => (
                        <option key={u.email} value={u.email}>
                          {u.name} ({u.email})
                        </option>
                      ))}
                    </select>
                    <div className="relative">
                      <Search className="absolute left-3 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-[#98A6B8]" />
                      <input
                        type="text"
                        value={buyerQuery}
                        onChange={(e) => setBuyerQuery(e.target.value)}
                        placeholder="Search produce, seller, or town..."
                        className="w-full rounded-xl border border-[#27313F] bg-[#11161D] py-2.5 pl-9 pr-3 text-xs text-white outline-none"
                      />
                    </div>
                  </div>
                  <div className="max-h-[420px] space-y-2 overflow-y-auto pr-1">
                    {allListings
                      .filter((item) => {
                        const q = buyerQuery.toLowerCase();
                        return (
                          !q ||
                          item.title.toLowerCase().includes(q) ||
                          item.location.toLowerCase().includes(q) ||
                          item.sellerName.toLowerCase().includes(q)
                        );
                      })
                      .map((item) => (
                        <div
                          key={item.id}
                          className="flex items-center justify-between gap-3 rounded-xl bg-[#11161D] p-3 text-xs"
                        >
                          <div>
                            <p className="font-bold text-white">{item.title}</p>
                            <p className="text-[#98A6B8]">
                              {item.sellerName} • {item.location} • {formatCurrencyGhc(item.priceGhc)} / {item.unit}
                            </p>
                          </div>
                          <button
                            type="button"
                            onClick={() =>
                              setAssistedCart((prev) => {
                                const idx = prev.findIndex((l) => l.item.id === item.id);
                                if (idx >= 0) {
                                  const next = [...prev];
                                  next[idx] = { ...next[idx], quantity: next[idx].quantity + 1 };
                                  return next;
                                }
                                return [...prev, { item, quantity: 1 }];
                              })
                            }
                            className="inline-flex shrink-0 items-center gap-1 rounded-lg bg-[#194D3D] px-3 py-1.5 font-bold text-white hover:bg-[#2A6A4F]"
                          >
                            <Plus className="h-3.5 w-3.5" /> Add
                          </button>
                        </div>
                      ))}
                  </div>
                </div>
              </div>

              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                <h3 className="mb-3 flex items-center gap-2 text-sm font-extrabold text-white">
                  <ShoppingCart className="h-4 w-4 text-[#E2BE67]" />
                  Assisted Basket ({assistedCart.reduce((s, l) => s + l.quantity, 0)})
                </h3>
                {assistedCart.length === 0 ? (
                  <p className="py-6 text-center text-xs text-[#98A6B8]">
                    Select items from the left to place an order on behalf of the buyer.
                  </p>
                ) : (
                  <div className="space-y-2.5">
                    {assistedCart.map((line) => (
                      <div key={line.item.id} className="flex items-center justify-between rounded-xl bg-[#11161D] p-2.5 text-xs">
                        <div className="min-w-0 flex-1 pr-2">
                          <p className="truncate font-bold text-white">{line.item.title}</p>
                          <p className="text-[#3AA775]">
                            {formatCurrencyGhc(line.item.priceGhc * line.quantity)}
                          </p>
                        </div>
                        <div className="flex items-center gap-1">
                          <button
                            type="button"
                            onClick={() =>
                              setAssistedCart((prev) =>
                                prev
                                  .map((l) =>
                                    l.item.id === line.item.id
                                      ? { ...l, quantity: l.quantity - 1 }
                                      : l
                                  )
                                  .filter((l) => l.quantity > 0)
                              )
                            }
                            className="rounded bg-[#1A222D] p-1"
                          >
                            <Minus className="h-3 w-3" />
                          </button>
                          <span className="w-5 text-center font-bold">{line.quantity}</span>
                          <button
                            type="button"
                            onClick={() =>
                              setAssistedCart((prev) =>
                                prev.map((l) =>
                                  l.item.id === line.item.id
                                    ? { ...l, quantity: l.quantity + 1 }
                                    : l
                                )
                              )
                            }
                            className="rounded bg-[#1A222D] p-1"
                          >
                            <Plus className="h-3 w-3" />
                          </button>
                        </div>
                      </div>
                    ))}
                    <input
                      type="text"
                      value={deliveryLocation}
                      onChange={(e) => setDeliveryLocation(e.target.value)}
                      placeholder="Delivery location"
                      className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2 text-xs text-white"
                    />
                    <select
                      value={paymentMethod}
                      onChange={(e) => setPaymentMethod(e.target.value)}
                      className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2 text-xs text-white"
                    >
                      <option>MTN Mobile Money</option>
                      <option>Vodafone Cash</option>
                      <option>Cooperative Escrow</option>
                    </select>
                    <div className="border-t border-[#27313F] pt-2 text-xs font-bold">
                      Total (incl. 4.5% fee):{' '}
                      <span className="text-[#3AA775]">
                        {formatCurrencyGhc(
                          assistedCart.reduce((s, l) => s + l.item.priceGhc * l.quantity, 0) * 1.045
                        )}
                      </span>
                    </div>
                    <button
                      type="button"
                      onClick={handlePlaceAssistedOrder}
                      className="w-full rounded-xl bg-[#3AA775] py-2.5 text-xs font-extrabold text-[#090B0A]"
                    >
                      Create Assisted Order
                    </button>
                  </div>
                )}
              </div>
            </div>
          )}

          {/* ASSIST SELLERS */}
          {effectivePage === 'seller_assist' && hasPermission('seller_assist') && (
            <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
              <div className="space-y-3 rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
                <h2 className="text-base font-extrabold text-white">
                  Assist a Seller (Draft or Publish Live)
                </h2>
                <select
                  value={sellerName}
                  onChange={(e) => setSellerName(e.target.value)}
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                >
                  <option value="">Select Seller Account...</option>
                  {userDirectory.map((u) => (
                    <option key={u.email} value={u.name}>
                      {u.name} ({u.email})
                    </option>
                  ))}
                </select>
                <input
                  type="text"
                  value={sellTitle}
                  onChange={(e) => setSellTitle(e.target.value)}
                  placeholder="Produce title"
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                />
                <div className="grid grid-cols-2 gap-2.5">
                  <select
                    value={sellCat}
                    onChange={(e) => setSellCat(e.target.value)}
                    className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-xs text-white"
                  >
                    {allCategoryOptions.map((c) => (
                      <option key={c.id} value={c.id}>
                        {c.label}
                      </option>
                    ))}
                  </select>
                  <input
                    type="text"
                    value={sellLoc}
                    onChange={(e) => setSellLoc(e.target.value)}
                    placeholder="Location / Town"
                    className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-xs text-white"
                  />
                </div>
                <div className="grid grid-cols-3 gap-2">
                  <input
                    type="number"
                    step="0.01"
                    value={sellPrice}
                    onChange={(e) => setSellPrice(e.target.value)}
                    placeholder="GH₵ Price"
                    className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-xs text-white"
                  />
                  <input
                    type="text"
                    value={sellUnit}
                    onChange={(e) => setSellUnit(e.target.value)}
                    placeholder="Unit"
                    className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-xs text-white"
                  />
                  <input
                    type="number"
                    value={sellQty}
                    onChange={(e) => setSellQty(e.target.value)}
                    placeholder="Qty"
                    className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-xs text-white"
                  />
                </div>
                <textarea
                  rows={2}
                  value={sellDesc}
                  onChange={(e) => setSellDesc(e.target.value)}
                  placeholder="Quality notes & pickup details..."
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] p-3 text-xs text-white"
                />
                <label className="inline-flex cursor-pointer items-center gap-2 rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2 text-xs font-bold text-[#D3DCE8]">
                  <Camera className="h-4 w-4 text-[#3AA775]" />
                  {sellImage ? 'Photo attached' : 'Upload produce photo'}
                  <input type="file" accept="image/*" onChange={handleSellerPhoto} className="hidden" />
                </label>
                <div className="grid grid-cols-2 gap-2.5 pt-2">
                  <button
                    type="button"
                    onClick={() => handleSellerAction('draft')}
                    className="rounded-xl border border-[#27313F] bg-[#11161D] py-2.5 text-xs font-bold text-white hover:bg-[#27313F]"
                  >
                    Save as Draft
                  </button>
                  <button
                    type="button"
                    onClick={() => handleSellerAction('publish')}
                    className="rounded-xl bg-[#3AA775] py-2.5 text-xs font-extrabold text-[#090B0A]"
                  >
                    Publish Live to Market
                  </button>
                </div>
              </div>

              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
                <h3 className="mb-3 text-sm font-extrabold text-white">
                  Saved Seller Drafts ({sellerDrafts.length})
                </h3>
                {sellerDrafts.length === 0 ? (
                  <p className="py-8 text-center text-xs text-[#98A6B8]">
                    No unpublished seller drafts yet.
                  </p>
                ) : (
                  <div className="space-y-2.5">
                    {sellerDrafts.map((d) => (
                      <div key={d.id} className="flex items-start justify-between rounded-xl bg-[#11161D] p-3 text-xs">
                        <div>
                          <p className="font-bold text-white">{d.title}</p>
                          <p className="text-[#98A6B8]">
                            {d.author} • {d.description}
                          </p>
                        </div>
                        <button
                          type="button"
                          onClick={() => deleteStaffContent(d.id)}
                          className="rounded p-1 text-red-400"
                        >
                          <Trash2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </div>
          )}

          {/* LOCATE & TRACK GOODS */}
          {effectivePage === 'order_tracking' && hasPermission('order_tracking') && (
            <div className="space-y-5">
              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                <h2 className="mb-2 text-sm font-extrabold text-white">
                  Ghana Goods &amp; Delivery Locator Map
                </h2>
                <p className="mb-3 text-xs text-[#98A6B8]">
                  Displays active produce pickup pins and order delivery points (transport hubs are illustrative sample points).
                </p>
                <LeafletMap
                  center={GHANA_CENTER}
                  zoom={6}
                  darkTiles
                  markers={[
                    ...allListings.map((item) => ({
                      id: `l-${item.id}`,
                      position:
                        item.latitude != null && item.longitude != null
                          ? { lat: item.latitude, lng: item.longitude }
                          : getLocationCoords(item.location),
                      color: '#3AA775',
                      popupHtml: `<strong>${item.title}</strong><br/>${item.location} • ${item.sellerName}`,
                    })),
                    ...orders.map((ord) => ({
                      id: `o-${ord.id}`,
                      position: getLocationCoords(ord.deliveryLocation || ord.items[0]?.item.location || 'Accra'),
                      color: '#CDA54D',
                      label: ord.id,
                      popupHtml: `<strong>Order ${ord.id}</strong><br/>${ORDER_STATUS_LABELS[ord.status]} • ${ord.deliveryLocation || 'Ghana'}`,
                    })),
                    ...SAMPLE_TRANSPORT_OPTIONS.map((opt, idx) => ({
                      id: `hub-${opt.title}`,
                      position: SAMPLE_HUB_COORDS[idx % SAMPLE_HUB_COORDS.length],
                      color: '#60A5FA',
                      popupHtml: `<strong>${opt.title} (sample)</strong>`,
                    })),
                  ]}
                  className="h-80 w-full"
                />
              </div>

              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
                  <h3 className="flex items-center gap-2 text-sm font-extrabold text-white">
                    <ClipboardList className="h-4 w-4 text-[#E2BE67]" />
                    Order Status Tracker ({orders.length})
                  </h3>
                  <input
                    type="text"
                    value={orderSearch}
                    onChange={(e) => setOrderSearch(e.target.value)}
                    placeholder="Filter order ID or buyer..."
                    className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-1.5 text-xs text-white"
                  />
                </div>
                {orders.length === 0 ? (
                  <p className="py-8 text-center text-xs text-[#98A6B8]">
                    No orders yet. Create an assisted order in Assist Buyers or place one from the User App.
                  </p>
                ) : (
                  <div className="overflow-x-auto">
                    <table className="w-full text-left text-xs">
                      <thead className="border-b border-[#27313F] text-[#98A6B8]">
                        <tr>
                          <th className="py-2 pr-3">Order</th>
                          <th className="py-2 pr-3">Buyer</th>
                          <th className="py-2 pr-3">Location</th>
                          <th className="py-2 pr-3">Total</th>
                          <th className="py-2">Status Control</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-[#27313F]/70">
                        {orders
                          .filter((o) => {
                            const q = orderSearch.toLowerCase();
                            return (
                              !q ||
                              o.id.toLowerCase().includes(q) ||
                              (o.buyerName || '').toLowerCase().includes(q)
                            );
                          })
                          .map((o) => (
                            <tr key={o.id}>
                              <td className="py-3 pr-3">
                                <p className="font-bold text-white">{o.id}</p>
                                <p className="text-[10px] text-[#98A6B8]">{o.paymentMethod}</p>
                              </td>
                              <td className="py-3 pr-3 text-[#D3DCE8]">
                                {o.buyerName || 'App Buyer'}
                              </td>
                              <td className="py-3 pr-3 text-[#98A6B8]">
                                {o.deliveryLocation || o.items[0]?.item.location || 'Ghana'}
                              </td>
                              <td className="py-3 pr-3 font-bold text-[#3AA775]">
                                {formatCurrencyGhc(o.total)}
                              </td>
                              <td className="py-3">
                                <select
                                  value={o.status}
                                  onChange={(e) => {
                                    const nextStatus = e.target.value as OrderStatus;
                                    updateOrderStatus(
                                      o.id,
                                      nextStatus,
                                      `Updated by ${activeStaffSession.name}`
                                    );
                                    addNotification(
                                      `Order ${o.id} updated`,
                                      `Status is now ${ORDER_STATUS_LABELS[nextStatus]}.`,
                                      'market',
                                      activeStaffSession.name,
                                      o.buyerEmail
                                    );
                                    logAudit(
                                      'Updated Order Status',
                                      o.id,
                                      `Set status to ${ORDER_STATUS_LABELS[nextStatus]}.`
                                    );
                                    showToast(`Order ${o.id} set to ${ORDER_STATUS_LABELS[nextStatus]}.`, 'success');
                                  }}
                                  className="rounded-lg border border-[#27313F] bg-[#11161D] px-2.5 py-1.5 text-[11px] font-bold text-[#E2BE67]"
                                >
                                  {Object.values(OrderStatus).map((st) => (
                                    <option key={st} value={st}>
                                      {ORDER_STATUS_LABELS[st]}
                                    </option>
                                  ))}
                                </select>
                              </td>
                            </tr>
                          ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>
            </div>
          )}

          {/* MARKET MODERATION */}
          {effectivePage === 'market_moderation' && hasPermission('market_moderation') && (
            <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
              <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
                <h2 className="text-base font-extrabold text-white">Marketplace Moderation</h2>
                <input
                  type="text"
                  value={modQuery}
                  onChange={(e) => setModQuery(e.target.value)}
                  placeholder="Search listings..."
                  className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2 text-xs text-white"
                />
              </div>

              {hiddenIds.length > 0 && (
                <div className="mb-4 flex flex-wrap items-center gap-2 rounded-xl bg-[#11161D] p-3 text-xs">
                  <span className="text-[#98A6B8]">{hiddenIds.length} hidden:</span>
                  {hiddenIds.map((id) => (
                    <button
                      type="button"
                      key={id}
                      onClick={() => {
                        restoreListing(id);
                        logAudit('Restored Listing', id, 'Made listing visible again.');
                      }}
                      className="inline-flex items-center gap-1 rounded-lg bg-[#194D3D] px-2.5 py-1 text-[11px] font-bold text-white"
                    >
                      <RotateCcw className="h-3 w-3" /> {id}
                    </button>
                  ))}
                </div>
              )}

              <div className="space-y-2">
                {allListings
                  .filter((item) => {
                    const q = modQuery.toLowerCase();
                    return (
                      !q ||
                      item.title.toLowerCase().includes(q) ||
                      item.sellerName.toLowerCase().includes(q)
                    );
                  })
                  .map((item) => (
                    <div
                      key={item.id}
                      className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-[#11161D] p-3 text-xs"
                    >
                      <div className="min-w-0 flex-1">
                        <p className="flex items-center gap-1.5 font-bold text-white">
                          {item.title}
                          {item.isVerified && <BadgeCheck className="h-3.5 w-3.5 text-[#3AA775]" />}
                        </p>
                        <p className="text-[#98A6B8]">
                          {item.sellerName} • {item.location} • {formatCurrencyGhc(item.priceGhc)}
                        </p>
                      </div>
                      <div className="flex flex-wrap items-center gap-2">
                        <select
                          value={item.category}
                          onChange={(e) => {
                            reclassifyListing(item.id, e.target.value);
                            logAudit('Reclassified Listing', item.id, `Moved to ${e.target.value}.`);
                          }}
                          className="rounded-lg border border-[#27313F] bg-[#1A222D] px-2 py-1 text-[11px] text-white"
                        >
                          {allCategoryOptions.map((c) => (
                            <option key={c.id} value={c.id}>
                              {c.label}
                            </option>
                          ))}
                        </select>
                        <button
                          type="button"
                          onClick={() => {
                            toggleVerifyListing(item.id);
                            logAudit(
                              item.isVerified ? 'Unverified Listing' : 'Verified Listing',
                              item.id,
                              item.title
                            );
                          }}
                          className="rounded-lg border border-[#27313F] bg-[#1A222D] px-2.5 py-1 text-[11px] font-bold text-[#3AA775]"
                        >
                          {item.isVerified ? 'Unverify' : 'Verify'}
                        </button>
                        <button
                          type="button"
                          onClick={() => {
                            hideListing(item.id);
                            logAudit('Hid Listing', item.id, item.title);
                          }}
                          className="inline-flex items-center gap-1 rounded-lg border border-red-900/60 px-2.5 py-1 text-[11px] font-bold text-red-300"
                        >
                          <EyeOff className="h-3 w-3" /> Hide
                        </button>
                      </div>
                    </div>
                  ))}
              </div>
            </div>
          )}

          {/* HOME CONTENT MANAGER */}
          {effectivePage === 'content_manager' && hasPermission('content_manager') && (
            <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
              <form
                onSubmit={handlePublishContent}
                className="space-y-3 rounded-2xl border border-[#27313F] bg-[#1A222D] p-6"
              >
                <h2 className="text-base font-extrabold text-white">Publish Home Content</h2>
                <div className="flex gap-2">
                  {(['trending', 'outbreak', 'community'] as const).map((t) => (
                    <button
                      type="button"
                      key={t}
                      onClick={() => setContentType(t)}
                      className={`flex-1 rounded-xl py-2 text-xs font-bold capitalize ${
                        contentType === t
                          ? 'bg-[#194D3D] text-white'
                          : 'border border-[#27313F] bg-[#11161D] text-[#98A6B8]'
                      }`}
                    >
                      {t}
                    </button>
                  ))}
                </div>
                <input
                  type="text"
                  value={contentTitle}
                  onChange={(e) => setContentTitle(e.target.value)}
                  placeholder="Title"
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                />
                {contentType === 'trending' && (
                  <input
                    type="text"
                    value={contentPrice}
                    onChange={(e) => setContentPrice(e.target.value)}
                    placeholder="Price (e.g. GH₵ 50 / crate)"
                    className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                  />
                )}
                {contentType === 'outbreak' && (
                  <div className="grid grid-cols-2 gap-2">
                    <input
                      type="text"
                      value={contentRegion}
                      onChange={(e) => setContentRegion(e.target.value)}
                      placeholder="Region"
                      className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-sm text-white"
                    />
                    <select
                      value={contentSeverity}
                      onChange={(e) => setContentSeverity(e.target.value as 'High' | 'Medium' | 'Low')}
                      className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2.5 text-sm text-white"
                    >
                      <option value="High">High</option>
                      <option value="Medium">Medium</option>
                      <option value="Low">Low</option>
                    </select>
                  </div>
                )}
                <textarea
                  rows={3}
                  value={contentDesc}
                  onChange={(e) => setContentDesc(e.target.value)}
                  placeholder="Details..."
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] p-3 text-sm text-white"
                />
                <button
                  type="submit"
                  className="w-full rounded-xl bg-[#3AA775] py-2.5 text-xs font-extrabold text-[#090B0A]"
                >
                  Publish Live
                </button>
              </form>

              <div className="space-y-4">
                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <h3 className="mb-3 flex items-center gap-1.5 text-sm font-extrabold text-white">
                    <AlertTriangle className="h-4 w-4 text-[#E2BE67]" />
                    Published Updates ({staffContent.filter((c) => c.type !== 'sellerDraft').length})
                  </h3>
                  <div className="max-h-56 space-y-2 overflow-y-auto">
                    {staffContent
                      .filter((c) => c.type !== 'sellerDraft')
                      .map((entry) => (
                        <div key={entry.id} className="flex items-start justify-between rounded-xl bg-[#11161D] p-3 text-xs">
                          <div>
                            <p className="font-bold text-white">{entry.title}</p>
                            <p className="text-[#98A6B8]">{entry.type} • {entry.description}</p>
                          </div>
                          <button
                            type="button"
                            onClick={() => deleteStaffContent(entry.id)}
                            className="p-1 text-red-400"
                          >
                            <Trash2 className="h-3.5 w-3.5" />
                          </button>
                        </div>
                      ))}
                  </div>
                </div>

                <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                  <h3 className="mb-3 text-sm font-extrabold text-white">
                    Community Feed Posts ({posts.length})
                  </h3>
                  <div className="max-h-56 space-y-2 overflow-y-auto">
                    {posts.map((p) => (
                      <div key={p.id} className="flex items-start justify-between gap-2 rounded-xl bg-[#11161D] p-3 text-xs">
                        <div className="min-w-0 flex-1">
                          <p className="font-bold text-white">{p.author}</p>
                          <p className="truncate text-[#98A6B8]">{p.body}</p>
                        </div>
                        <button
                          type="button"
                          onClick={() => deletePost(p.id)}
                          className="rounded border border-red-900/60 px-2 py-1 text-[10px] font-bold text-red-300"
                        >
                          Remove
                        </button>
                      </div>
                    ))}
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* CEO STAFF MANAGEMENT & PASSWORD GENERATOR */}
          {effectivePage === 'staff_management' && hasPermission('staff_management') && (
            <StaffManagementView />
          )}

          {/* AUDIT LOGS */}
          {effectivePage === 'audit_logs' && hasPermission('audit_logs') && (
            <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-6">
              <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
                <h2 className="text-base font-extrabold text-white">
                  Staff Audit Log ({auditLogs.length})
                </h2>
                <input
                  type="text"
                  value={auditSearch}
                  onChange={(e) => setAuditSearch(e.target.value)}
                  placeholder="Filter action or staff..."
                  className="rounded-xl border border-[#27313F] bg-[#11161D] px-3 py-2 text-xs text-white"
                />
              </div>
              <div className="max-h-[520px] space-y-2 overflow-y-auto pr-1">
                {auditLogs
                  .filter((l) => {
                    const q = auditSearch.toLowerCase();
                    return (
                      !q ||
                      l.actorName.toLowerCase().includes(q) ||
                      l.action.toLowerCase().includes(q) ||
                      l.detail.toLowerCase().includes(q)
                    );
                  })
                  .map((log) => (
                    <div key={log.id} className="rounded-xl bg-[#11161D] p-3 text-xs">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <span className="font-bold text-white">
                          {log.action} <span className="text-[#E2BE67]">• {log.target}</span>
                        </span>
                        <span className="text-[10px] text-[#98A6B8]">
                          {new Date(log.timestamp).toLocaleString()}
                        </span>
                      </div>
                      <p className="mt-1 text-[#98A6B8]">
                        {log.actorName} ({log.actorCode}, {log.actorRole.toUpperCase()}) — {log.detail}
                      </p>
                    </div>
                  ))}
              </div>
            </div>
          )}

          {/* SETTINGS */}
          {effectivePage === 'settings' && (
            <div className="space-y-4">
              <div className="rounded-2xl border border-[#27313F] bg-[#1A222D] p-5">
                <div className="flex items-center justify-between">
                  <div className="flex items-center gap-3">
                    {isDark ? <Moon className="h-5 w-5 text-[#E2BE67]" /> : <Sun className="h-5 w-5 text-[#E2BE67]" />}
                    <div>
                      <p className="text-sm font-bold text-white">App Theme Preference</p>
                      <p className="text-xs text-[#98A6B8]">Synced across user app &amp; portal</p>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={toggleTheme}
                    className={`relative h-7 w-12 rounded-full transition ${
                      isDark ? 'bg-[#3AA775]' : 'bg-[#374151]'
                    }`}
                  >
                    <span
                      className={`absolute top-1 h-5 w-5 rounded-full bg-white transition ${
                        isDark ? 'left-6' : 'left-1'
                      }`}
                    />
                  </button>
                </div>
              </div>

              <form
                onSubmit={handleChangePassword}
                className="space-y-3 rounded-2xl border border-[#27313F] bg-[#1A222D] p-5"
              >
                <h2 className="text-sm font-extrabold text-white">Change Your Password</h2>
                <input
                  type="password"
                  required
                  value={currPass}
                  onChange={(e) => setCurrPass(e.target.value)}
                  placeholder="Current password"
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                />
                <input
                  type="password"
                  required
                  minLength={8}
                  value={newPass}
                  onChange={(e) => setNewPass(e.target.value)}
                  placeholder="New password (min 8 chars)"
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                />
                <input
                  type="password"
                  required
                  minLength={8}
                  value={confirmPass}
                  onChange={(e) => setConfirmPass(e.target.value)}
                  placeholder="Confirm new password"
                  className="w-full rounded-xl border border-[#27313F] bg-[#11161D] px-3.5 py-2.5 text-sm text-white"
                />
                <button
                  type="submit"
                  className="rounded-xl bg-[#3AA775] px-5 py-2.5 text-xs font-extrabold text-[#090B0A]"
                >
                  Update Password
                </button>
              </form>

              <div className="flex items-start gap-2.5 rounded-2xl border border-[#CDA54D]/40 bg-[#CDA54D]/10 p-4 text-xs text-[#E2BE67]">
                <Info className="mt-0.5 h-4 w-4 shrink-0" />
                <p className="leading-relaxed">
                  Local-browser architecture note: data syncs live across tabs on this device via browser storage (`/` and `/staff`). For multi-device / multi-city staff teams across separate computers and phones, connect a shared server database and authentication backend (such as Firebase or PostgreSQL).
                </p>
              </div>
            </div>
          )}
        </main>
      </div>
    </div>
  );
};
