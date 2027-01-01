import React, { useEffect, useState } from 'react';
import {
  AlertTriangle,
  Bell,
  Camera,
  CloudSun,
  MapPin,
  MessageCircle,
  Plus,
  ShoppingBag,
  Store,
  TrendingUp,
  Truck,
  Volume2,
  X,
} from 'lucide-react';
import type {
  CommunityPost,
  MainTab,
  OutbreakItem,
  TrendingItem,
  UserStatusUpdate,
} from '../types';
import { REACTION_EMOJIS } from '../data/catalog';
import { useAuth } from '../context/AuthContext';
import { useStaff } from '../context/StaffContext';
import { useMarketplace } from '../context/MarketplaceContext';
import { useToast } from '../context/ToastContext';
import { useVoiceAssistant } from '../context/VoiceAssistantContext';
import {
  fileToDataUrl,
  formatRelativeTime,
  readStorage,
  writeStorage,
} from '../lib/storage';
import { getProduceImageUrl } from '../data/produceImages';
import { MarketplaceImage } from '../components/MarketplaceImage';
import { CommentModal } from '../components/CommentModal';

const STATUS_UPDATES_KEY = 'gharvest_member_status_updates_v1';
const STATUS_LIFETIME_MS = 24 * 60 * 60 * 1000;

const TRENDING_PREVIEW_ITEMS: TrendingItem[] = [
  {
    id: 'preview-tomatoes',
    name: 'Tomatoes',
    price: 'Live price unavailable',
    change: 'Preview only',
    positive: true,
    imageUrl: '/assets/images/marketplace/produce/Tomatoes.jpg',
  },
  {
    id: 'preview-mango',
    name: 'Mango',
    price: 'Live price unavailable',
    change: 'Preview only',
    positive: true,
    imageUrl: '/assets/images/marketplace/produce/Mango.jpg',
  },
  {
    id: 'preview-yam',
    name: 'Yam',
    price: 'Live price unavailable',
    change: 'Preview only',
    positive: true,
    imageUrl: '/assets/images/marketplace/produce/Yam.jpg',
  },
];

const OUTBREAK_PREVIEW_ITEMS: OutbreakItem[] = [
  {
    id: 'preview-agronomy',
    title: 'Crop health preview',
    region: 'Design preview',
    severity: 'Low',
    description: 'Sample image only. There are no current disease advisories.',
    date: 'Design preview',
    imageUrl: '/assets/images/marketplace/agronomy.jpg',
  },
  {
    id: 'preview-farmland',
    title: 'Field advisory preview',
    region: 'Design preview',
    severity: 'Low',
    description: 'Sample image only. There are no current disease advisories.',
    date: 'Design preview',
    imageUrl: '/assets/images/marketplace/farmland.jpg',
  },
  {
    id: 'preview-tomato-field',
    title: 'Plant health preview',
    region: 'Design preview',
    severity: 'Low',
    description: 'Sample image only. There are no current disease advisories.',
    date: 'Design preview',
    imageUrl: '/assets/images/marketplace/produce/Tomatoes.jpg',
  },
];

interface HomeScreenProps {
  onNavigateTab: (tab: MainTab) => void;
  onOpenNotifications: () => void;
}

export const HomeScreen: React.FC<HomeScreenProps> = ({
  onNavigateTab,
  onOpenNotifications,
}) => {
  const { currentUser, profileImageUrl } = useAuth();
  const { posts, trendingItems, outbreaks, unreadNotifCount, toggleReaction } = useStaff();
  const { navigateTo, setSearchQuery } = useMarketplace();
  const { showToast } = useToast();
  const { speak } = useVoiceAssistant();

  const [commentPost, setCommentPost] = useState<CommunityPost | null>(null);
  const [composerOpen, setComposerOpen] = useState(false);
  const [postBody, setPostBody] = useState('');
  const [postImage, setPostImage] = useState<string | undefined>(undefined);
  const [reactionPickerPostId, setReactionPickerPostId] = useState<string | null>(null);
  const [showWeatherModal, setShowWeatherModal] = useState(false);
  const [userUpdates, setUserUpdates] = useState<UserStatusUpdate[]>(() =>
    readStorage<UserStatusUpdate[]>(STATUS_UPDATES_KEY, []).filter(
      (update) => Date.parse(update.expiresAt) > Date.now()
    )
  );
  const [activeUpdate, setActiveUpdate] = useState<UserStatusUpdate | null>(null);
  const [currentTime, setCurrentTime] = useState(Date.now());
  const [trendingIndex, setTrendingIndex] = useState(0);
  const [outbreakIndex, setOutbreakIndex] = useState(0);

  const userName = currentUser?.name?.split(' ')[0] || 'Farmer';
  const staffPosts = posts.filter((post) => post.isStaffPost);
  const isTrendingPreview = trendingItems.length === 0;
  const trendingSlides = isTrendingPreview ? TRENDING_PREVIEW_ITEMS : trendingItems;
  const isOutbreakPreview = outbreaks.length === 0;
  const outbreakSlides = isOutbreakPreview ? OUTBREAK_PREVIEW_ITEMS : outbreaks;

  useEffect(() => {
    const pruneExpiredUpdates = () => {
      const now = Date.now();
      setCurrentTime(now);
      setActiveUpdate((update) =>
        update && Date.parse(update.expiresAt) <= now ? null : update
      );
      const active = userUpdates.filter((update) => Date.parse(update.expiresAt) > now);
      if (active.length === userUpdates.length) return;
      if (!writeStorage(STATUS_UPDATES_KEY, active)) {
        showToast('Expired updates could not be removed from this device.', 'warning');
      }
      setUserUpdates(active);
    };
    const timer = window.setInterval(pruneExpiredUpdates, 60_000);
    return () => window.clearInterval(timer);
  }, [showToast, userUpdates]);

  useEffect(() => {
    setTrendingIndex((index) =>
      trendingSlides.length === 0 ? 0 : Math.min(index, trendingSlides.length - 1)
    );
    if (trendingSlides.length < 2) return;
    const timer = window.setInterval(() => {
      setTrendingIndex((index) => (index + 1) % trendingSlides.length);
    }, 3_000);
    return () => window.clearInterval(timer);
  }, [trendingSlides.length]);

  useEffect(() => {
    setOutbreakIndex((index) =>
      outbreakSlides.length === 0 ? 0 : Math.min(index, outbreakSlides.length - 1)
    );
    if (outbreakSlides.length < 2) return;
    const timer = window.setInterval(() => {
      setOutbreakIndex((index) => (index + 1) % outbreakSlides.length);
    }, 3_000);
    return () => window.clearInterval(timer);
  }, [outbreakSlides.length]);

  const handleImageUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const dataUrl = await fileToDataUrl(file, 640, 0.65);
      setPostImage(dataUrl);
    } catch {
      showToast('Could not load image.', 'warning');
    }
  };

  const handleCreateUpdate = (e: React.FormEvent) => {
    e.preventDefault();
    if (!postBody.trim() && !postImage) return;
    const createdAt = new Date();
    const update: UserStatusUpdate = {
      id: `status-${createdAt.getTime()}`,
      authorId: currentUser?.email || 'guest',
      author: currentUser?.name || 'Farmer',
      body: postBody.trim(),
      imageUrl: postImage,
      createdAt: createdAt.toISOString(),
      expiresAt: new Date(createdAt.getTime() + STATUS_LIFETIME_MS).toISOString(),
    };
    const activeUpdates = userUpdates.filter(
      (existing) => Date.parse(existing.expiresAt) > createdAt.getTime()
    );
    const nextUpdates = [update, ...activeUpdates].slice(0, 20);
    if (!writeStorage(STATUS_UPDATES_KEY, nextUpdates)) {
      showToast('Could not save your update on this device. Try removing older updates first.', 'warning');
      return;
    }
    setUserUpdates(nextUpdates);
    setPostBody('');
    setPostImage(undefined);
    setComposerOpen(false);
    showToast(
      'Update saved on this device. Shared updates will be available when the production API is connected.',
      'info'
    );
  };

  return (
    <div className="pb-28">
      {/* Header */}
      <header className="sticky top-0 z-20 flex items-center justify-between border-b border-[#DAE2DB]/80 bg-[#F5F7F5]/95 px-4 py-3 backdrop-blur-md dark:border-[#303734] dark:bg-[#090B0A]/95">
        <div className="flex items-center gap-2.5">
          <img
            src="/assets/images/gharvestLogo.jpg"
            alt="GHarvest"
            className="h-9 w-9 rounded-xl object-cover shadow-sm"
          />
          <div>
            <p className="text-base font-extrabold leading-tight text-[#10221B] dark:text-[#F3F5F4]">
              GHarvest
            </p>
            <p className="flex items-center gap-1 text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">
              <MapPin className="h-3 w-3 text-[#194D3D] dark:text-[#3AA775]" />
              {currentUser?.location || 'Ghana'}
            </p>
          </div>
        </div>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={onOpenNotifications}
            className="relative flex h-10 w-10 items-center justify-center rounded-full border border-[#DAE2DB] bg-white text-[#10221B] hover:bg-[#F5F7F5] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#F3F5F4]"
            aria-label="Notifications"
          >
            <Bell className="h-4 w-4" />
            {unreadNotifCount > 0 && (
              <span className="absolute -right-0.5 -top-0.5 flex h-4 min-w-4 items-center justify-center rounded-full bg-[#CDA54D] px-1 text-[10px] font-extrabold text-[#10221B]">
                {unreadNotifCount}
              </span>
            )}
          </button>

          <button
            type="button"
            onClick={() => onNavigateTab('profile')}
            className="h-10 w-10 overflow-hidden rounded-full border-2 border-[#194D3D] bg-[#194D3D] text-sm font-bold text-white dark:border-[#3AA775]"
            aria-label="Open profile"
          >
            {profileImageUrl ? (
              <img src={profileImageUrl} alt={userName} className="h-full w-full object-cover" />
            ) : (
              <span>{userName[0]?.toUpperCase()}</span>
            )}
          </button>
        </div>
      </header>

      <div className="space-y-6 px-4 pt-5">
        {/* Welcome banner */}
        <section className="overflow-hidden rounded-3xl bg-gradient-to-br from-[#194D3D] via-[#194D3D] to-[#0E3A2C] p-5 text-white shadow-lg">
          <p
            data-home-welcome-heading
            className="text-xs font-semibold uppercase tracking-widest text-[#E2BE67]"
          >
            Ghana's Harvest Hub
          </p>
          <h1 className="mt-1 text-2xl font-extrabold tracking-tight">Welcome, {userName}</h1>
          <p className="mt-1 text-xs leading-relaxed text-white/85">
            Find produce, follow trusted field updates, and coordinate transport across Ghana.
          </p>

          <div className="mt-5 grid grid-cols-4 gap-2.5">
            {[
              {
                label: 'Sell',
                icon: Store,
                onClick: () => {
                  onNavigateTab('market');
                  navigateTo('sell');
                },
              },
              {
                label: 'Market',
                icon: ShoppingBag,
                onClick: () => {
                  onNavigateTab('market');
                  navigateTo('home');
                },
              },
              {
                label: 'Transport',
                icon: Truck,
                onClick: () => onNavigateTab('map'),
              },
              {
                label: 'Weather',
                icon: CloudSun,
                onClick: () => setShowWeatherModal(true),
              },
            ].map((action) => (
              <button
                type="button"
                key={action.label}
                onClick={action.onClick}
                className="flex flex-col items-center gap-1.5 rounded-2xl bg-white/12 px-2 py-3 text-center backdrop-blur-sm transition hover:bg-white/20"
              >
                <action.icon className="h-5 w-5 text-[#E2BE67]" />
                <span className="text-[11px] font-bold">{action.label}</span>
              </button>
            ))}
          </div>
        </section>

        {/* Trending produce */}
        <section>
          <div className="mb-3 flex items-center justify-between">
            <h2 className="flex items-center gap-1.5 text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              <TrendingUp className="h-4 w-4 text-[#194D3D] dark:text-[#3AA775]" />
              Trending produce
            </h2>
            <button
              type="button"
              onClick={() => {
                onNavigateTab('market');
                navigateTo('buyCategories');
              }}
              className="text-xs font-bold text-[#194D3D] hover:underline dark:text-[#3AA775]"
            >
              View market
            </button>
          </div>
          {trendingSlides.length > 0 ? (
            <>
              <div className="overflow-hidden rounded-2xl">
                <div
                  className="flex transition-transform duration-700 ease-in-out"
                  style={{ transform: `translateX(-${trendingIndex * 100}%)` }}
                >
                  {trendingSlides.map((item) => (
                    <button
                      type="button"
                      key={item.id}
                      onClick={() => {
                        onNavigateTab('market');
                        setSearchQuery(item.name);
                        navigateTo('list');
                      }}
                      className="flex min-h-44 w-full shrink-0 overflow-hidden rounded-2xl border border-white/10 bg-[#18261E] text-left text-white shadow-md"
                    >
                      <div className="w-[42%] shrink-0 overflow-hidden">
                        <MarketplaceImage
                          src={item.imageUrl || getProduceImageUrl(item.name)}
                          alt={item.name}
                          category="vegetables"
                          className="h-full min-h-44 w-full object-cover"
                        />
                      </div>
                      <div className="flex min-w-0 flex-1 flex-col justify-center p-4 sm:p-6">
                        <span className="text-[10px] font-bold uppercase tracking-[0.18em] text-[#22C55E]">
                          {isTrendingPreview ? 'Design preview' : 'Market update'}
                        </span>
                        <span className="mt-1 truncate text-xl font-extrabold sm:text-2xl">
                          {item.name}
                        </span>
                        <span className="mt-1 text-sm font-semibold text-white/80">
                          {isTrendingPreview ? 'Live price unavailable' : item.price}
                        </span>
                        <span className="mt-3 inline-flex w-fit rounded-full bg-white/10 px-2.5 py-1 text-[11px] font-bold text-[#22C55E]">
                          {isTrendingPreview ? 'Preview only' : item.change}
                        </span>
                      </div>
                    </button>
                  ))}
                </div>
              </div>
              {trendingItems.length > 1 && (
                <div className="mt-2 flex justify-center gap-1.5" aria-label="Trending produce slides">
                  {trendingSlides.map((item, index) => (
                    <button
                      type="button"
                      key={item.id}
                      onClick={() => setTrendingIndex(index)}
                      className={`h-1.5 rounded-full transition-all ${
                        trendingIndex === index
                          ? 'w-5 bg-[#22C55E]'
                          : 'w-1.5 bg-[#9CA3AF]'
                      }`}
                      aria-label={`Show ${item.name}`}
                      aria-current={trendingIndex === index}
                    />
                  ))}
                </div>
              )}
            </>
          ) : (
            <div className="rounded-2xl border border-white/10 bg-[#18261E] px-5 py-6 text-sm text-[#9CA3AF]">
              No current produce price updates are available.
            </div>
          )}
        </section>

        {/* Disease outbreaks */}
        <section>
          <div className="mb-3 flex items-center justify-between">
            <h2 className="flex items-center gap-1.5 text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              <AlertTriangle className="h-4 w-4 text-[#CDA54D]" />
              Disease outbreaks
            </h2>
            <span className="text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">
              Field advisories
            </span>
          </div>
          {outbreakSlides.length > 0 ? (
            <>
              <div className="overflow-hidden rounded-2xl">
                <div
                  className="flex transition-transform duration-700 ease-in-out"
                  style={{ transform: `translateX(-${outbreakIndex * 100}%)` }}
                >
                  {outbreakSlides.map((alert) => {
                    const severityStyle =
                      alert.severity === 'High'
                        ? 'bg-red-100 text-red-700 dark:bg-red-950/60 dark:text-red-300'
                        : alert.severity === 'Medium'
                          ? 'bg-amber-100 text-amber-800 dark:bg-amber-950/60 dark:text-amber-300'
                          : 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-300';
                    return (
                      <article
                        key={alert.id}
                        className="flex min-h-36 w-full shrink-0 overflow-hidden rounded-2xl border border-white/10 bg-[#18261E] shadow-sm"
                      >
                        <div className="relative w-[30%] min-w-24 overflow-hidden">
                          <MarketplaceImage
                            src={
                              alert.imageUrl ||
                              getProduceImageUrl(alert.title) ||
                              '/assets/images/marketplace/agronomy.jpg'
                            }
                            alt={alert.title}
                            category="vegetables"
                            className="h-full min-h-36 w-full object-cover"
                          />
                          <div className="absolute inset-0 bg-gradient-to-t from-black/75 via-black/10 to-transparent" />
                          <div className="absolute bottom-3 left-2 right-2 text-center">
                            <span className="block text-[10px] font-bold uppercase tracking-wider text-white">
                              {isOutbreakPreview ? 'Design preview' : 'Field alert'}
                            </span>
                            {!isOutbreakPreview && (
                              <span className={`mt-1 inline-block rounded-md px-2 py-0.5 text-[10px] font-bold ${severityStyle}`}>
                                {alert.severity}
                              </span>
                            )}
                          </div>
                        </div>
                        <div className="flex min-w-0 flex-1 flex-col justify-center p-4">
                          <div className="flex items-center justify-between gap-2">
                            <span className="truncate text-[11px] font-semibold text-[#9CA3AF]">
                              {alert.region}
                            </span>
                            <button
                              type="button"
                              onClick={() =>
                                speak(
                                  `${alert.title} in ${alert.region}. Severity ${alert.severity}. ${alert.description}`
                                )
                              }
                              className="shrink-0 rounded-lg p-1 text-[#22C55E] hover:bg-[#22C55E]/10"
                              aria-label={`Read ${alert.title} aloud`}
                            >
                              <Volume2 className="h-3.5 w-3.5" />
                            </button>
                          </div>
                          <h3 className="mt-1 text-sm font-extrabold text-white">
                            {alert.title}
                          </h3>
                          <p className="mt-1 line-clamp-2 text-xs leading-relaxed text-[#9CA3AF]">
                            {alert.description}
                          </p>
                        </div>
                      </article>
                    );
                  })}
                </div>
              </div>
              {outbreaks.length > 1 && (
                <div className="mt-2 flex justify-center gap-1.5" aria-label="Disease advisory slides">
                  {outbreakSlides.map((alert, index) => (
                    <button
                      type="button"
                      key={alert.id}
                      onClick={() => setOutbreakIndex(index)}
                      className={`h-1.5 rounded-full transition-all ${
                        outbreakIndex === index
                          ? 'w-5 bg-[#22C55E]'
                          : 'w-1.5 bg-[#9CA3AF]'
                      }`}
                      aria-label={`Show ${alert.title}`}
                      aria-current={outbreakIndex === index}
                    />
                  ))}
                </div>
              )}
            </>
          ) : (
            <div className="rounded-2xl border border-white/10 bg-[#18261E] px-5 py-6 text-sm text-[#9CA3AF]">
              There are no current disease advisories.
            </div>
          )}
        </section>

        {/* Member status updates */}
        <section>
          <div className="mb-3 flex items-center justify-between">
            <div>
              <h2 className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                Updates
              </h2>
              <p className="mt-0.5 text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                Member updates expire after 24 hours
              </p>
            </div>
          </div>
          <div className="no-scrollbar flex gap-4 overflow-x-auto pb-1">
            <button
              type="button"
              onClick={() => setComposerOpen(true)}
              className="flex w-[76px] shrink-0 flex-col items-center gap-1.5 text-center"
            >
              <span className="relative flex h-[68px] w-[68px] items-center justify-center rounded-full border-2 border-dashed border-[#194D3D] bg-white dark:border-[#3AA775] dark:bg-[#171B19]">
                {profileImageUrl ? (
                  <img
                    src={profileImageUrl}
                    alt=""
                    className="h-[58px] w-[58px] rounded-full object-cover"
                  />
                ) : (
                  <span className="text-lg font-extrabold text-[#194D3D] dark:text-[#3AA775]">
                    {userName[0]?.toUpperCase()}
                  </span>
                )}
                <span className="absolute -bottom-0.5 -right-0.5 flex h-6 w-6 items-center justify-center rounded-full border-2 border-[#F5F7F5] bg-[#CDA54D] text-[#10221B] dark:border-[#090B0A]">
                  <Plus className="h-3.5 w-3.5" />
                </span>
              </span>
              <span className="w-full truncate text-[11px] font-semibold text-[#10221B] dark:text-[#F3F5F4]">
                Your update
              </span>
            </button>
            {userUpdates.map((update) => (
              <button
                type="button"
                key={update.id}
                onClick={() => setActiveUpdate(update)}
                className="flex w-[76px] shrink-0 flex-col items-center gap-1.5 text-center"
                aria-label={`View ${update.author}'s update`}
              >
                <span className="flex h-[68px] w-[68px] items-center justify-center rounded-full border-2 border-[#CDA54D] p-1">
                  {update.imageUrl ? (
                    <img
                      src={update.imageUrl}
                      alt=""
                      className="h-full w-full rounded-full object-cover"
                    />
                  ) : (
                    <span className="flex h-full w-full items-center justify-center rounded-full bg-[#194D3D] text-lg font-extrabold text-white dark:bg-[#3AA775] dark:text-[#090B0A]">
                      {update.author[0]?.toUpperCase()}
                    </span>
                  )}
                </span>
                <span className="w-full truncate text-[11px] font-semibold text-[#10221B] dark:text-[#F3F5F4]">
                  {update.author}
                </span>
              </button>
            ))}
          </div>
          {userUpdates.length === 0 && (
            <p className="mt-2 text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
              Updates are currently saved on this device. Shared updates require the production API.
            </p>
          )}
        </section>

        {/* Staff Community */}
        <section className="space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              Community
            </h2>
          </div>
          {staffPosts.length === 0 && (
            <div className="rounded-3xl border border-dashed border-[#BFCAC2] bg-white px-5 py-6 text-sm text-[#52665A] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#AEB7B2]">
              Official updates from the GHarvest team will appear here.
            </div>
          )}
          {staffPosts.map((post) => {
            const totalComments =
              post.comments.length +
              post.comments.reduce((sum, c) => sum + c.replies.length, 0);
            return (
              <article
                key={post.id}
                className="overflow-hidden rounded-3xl border border-[#DAE2DB] bg-white shadow-sm dark:border-[#303734] dark:bg-[#171B19]"
              >
                <div className="flex items-center justify-between px-4 pt-4">
                  <div className="flex items-center gap-2.5">
                    <div className="flex h-10 w-10 items-center justify-center rounded-full bg-[#194D3D] text-sm font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]">
                      {post.author[0]?.toUpperCase()}
                    </div>
                    <div>
                      <p className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                        {post.author}
                      </p>
                      <p className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                        {post.role} • {post.time}
                      </p>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => speak(`${post.author} says: ${post.body}`)}
                    className="rounded-xl p-2 text-[#194D3D] hover:bg-[#194D3D]/10 dark:text-[#3AA775]"
                    aria-label="Read post aloud"
                  >
                    <Volume2 className="h-4 w-4" />
                  </button>
                </div>

                <p className="whitespace-pre-line px-4 py-3 text-sm leading-relaxed text-[#10221B] dark:text-[#F3F5F4]">
                  {post.body}
                </p>

                {post.imageUrl && (
                  <div className="max-h-64 w-full overflow-hidden">
                    <MarketplaceImage
                      src={post.imageUrl}
                      alt={post.author}
                      category="vegetables"
                      className="h-60 w-full object-cover"
                    />
                  </div>
                )}

                <div className="flex items-center justify-between border-t border-[#DAE2DB]/70 px-4 py-2.5 dark:border-[#303734]">
                  <div className="relative flex flex-wrap items-center gap-1.5">
                    {Object.entries(post.reactions).map(([emoji, count]) => (
                      <button
                        type="button"
                        key={emoji}
                        onClick={() => toggleReaction(post.id, emoji)}
                        className={`inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-xs font-bold transition ${
                          post.myReaction === emoji
                            ? 'bg-[#194D3D]/15 text-[#194D3D] ring-1 ring-[#194D3D]/40 dark:bg-[#3AA775]/20 dark:text-[#3AA775]'
                            : 'bg-[#F5F7F5] text-[#10221B] hover:bg-[#DAE2DB] dark:bg-[#111A16] dark:text-[#F3F5F4]'
                        }`}
                      >
                        <span>{emoji}</span>
                        <span>{count}</span>
                      </button>
                    ))}
                    <button
                      type="button"
                      onClick={() =>
                        setReactionPickerPostId((cur) => (cur === post.id ? null : post.id))
                      }
                      className="rounded-full bg-[#F5F7F5] px-2.5 py-1 text-xs font-bold text-[#52665A] hover:bg-[#DAE2DB] dark:bg-[#111A16] dark:text-[#AEB7B2]"
                    >
                      + React
                    </button>

                    {reactionPickerPostId === post.id && (
                      <div className="absolute bottom-full left-0 z-10 mb-1.5 flex items-center gap-1 rounded-full border border-[#DAE2DB] bg-white px-2 py-1.5 shadow-xl dark:border-[#303734] dark:bg-[#171B19]">
                        {REACTION_EMOJIS.map((emoji) => (
                          <button
                            type="button"
                            key={emoji}
                            onClick={() => {
                              toggleReaction(post.id, emoji);
                              setReactionPickerPostId(null);
                            }}
                            className="rounded-full p-1 text-lg transition hover:scale-125"
                          >
                            {emoji}
                          </button>
                        ))}
                      </div>
                    )}
                  </div>

                  <button
                    type="button"
                    onClick={() => setCommentPost(post)}
                    className="inline-flex items-center gap-1.5 rounded-xl px-2.5 py-1.5 text-xs font-bold text-[#52665A] hover:bg-[#F5F7F5] dark:text-[#AEB7B2] dark:hover:bg-[#111A16]"
                  >
                    <MessageCircle className="h-4 w-4" />
                    {totalComments}
                  </button>
                </div>
              </article>
            );
          })}
        </section>
      </div>

      {/* Create member update */}
      {composerOpen && (
        <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 p-0 sm:items-center sm:p-4">
          <form
            onSubmit={handleCreateUpdate}
            className="w-full max-w-md rounded-t-3xl bg-white p-5 shadow-2xl dark:bg-[#171B19] sm:rounded-3xl"
          >
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                Create an update
              </h3>
              <button
                type="button"
                onClick={() => setComposerOpen(false)}
                className="rounded-full p-1 text-[#52665A] hover:bg-[#F5F7F5]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            <textarea
              value={postBody}
              onChange={(e) => setPostBody(e.target.value)}
              rows={4}
              placeholder="Share a harvest update with the community..."
              className="w-full rounded-2xl border border-[#DAE2DB] bg-[#F5F7F5] p-3 text-sm text-[#10221B] outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16] dark:text-[#F3F5F4]"
            />
            {postImage && (
              <div className="relative mt-3 overflow-hidden rounded-2xl">
                <img src={postImage} alt="Upload preview" className="h-40 w-full object-cover" />
                <button
                  type="button"
                  onClick={() => setPostImage(undefined)}
                  className="absolute right-2 top-2 rounded-full bg-black/60 p-1 text-white"
                >
                  <X className="h-4 w-4" />
                </button>
              </div>
            )}
            <div className="mt-4 flex items-center justify-between">
              <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-xl border border-[#DAE2DB] px-3 py-2 text-xs font-bold text-[#10221B] hover:bg-[#F5F7F5] dark:border-[#303734] dark:text-[#F3F5F4]">
                <Camera className="h-4 w-4 text-[#194D3D] dark:text-[#3AA775]" />
                Add photo
                <input
                  type="file"
                  accept="image/*"
                  onChange={handleImageUpload}
                  className="hidden"
                />
              </label>
              <button
                type="submit"
                className="rounded-xl bg-[#194D3D] px-5 py-2 text-xs font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                Post update
              </button>
            </div>
          </form>
        </div>
      )}

      {activeUpdate && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="relative w-full max-w-md overflow-hidden rounded-3xl bg-white shadow-2xl dark:bg-[#171B19]">
            <div className="flex items-center justify-between px-4 py-3">
              <div>
                <p className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                  {activeUpdate.author}
                </p>
                <p className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                  {formatRelativeTime(activeUpdate.createdAt)} · Expires in{' '}
                  {Math.max(1, Math.ceil((Date.parse(activeUpdate.expiresAt) - currentTime) / 3_600_000))}h
                </p>
              </div>
              <button
                type="button"
                onClick={() => setActiveUpdate(null)}
                className="rounded-full p-1 text-[#52665A] hover:bg-[#F5F7F5] dark:text-[#AEB7B2] dark:hover:bg-[#111A16]"
                aria-label="Close update"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            {activeUpdate.imageUrl && (
              <img
                src={activeUpdate.imageUrl}
                alt="Update shared by a GHarvest member"
                className="max-h-[60vh] w-full bg-[#10221B] object-contain"
              />
            )}
            {activeUpdate.body && (
              <p className="whitespace-pre-line px-5 py-4 text-sm leading-relaxed text-[#10221B] dark:text-[#F3F5F4]">
                {activeUpdate.body}
              </p>
            )}
            <div className="px-5 pb-4 text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
              Updates are currently stored on this device.
            </div>
          </div>
        </div>
      )}

      {/* Weather Advisory Modal */}
      {showWeatherModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4">
          <div className="w-full max-w-sm rounded-3xl bg-white p-5 shadow-2xl dark:bg-[#171B19]">
            <div className="flex items-center justify-between">
              <h3 className="flex items-center gap-2 text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                <CloudSun className="h-5 w-5 text-[#CDA54D]" />
                Regional Weather
              </h3>
              <button
                type="button"
                onClick={() => setShowWeatherModal(false)}
                className="rounded-full p-1 text-[#52665A]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>
            <p className="mt-3 text-sm text-[#52665A] dark:text-[#AEB7B2]">
              Live weather forecasts are not connected in standalone mode. Check your local forecast for{' '}
              <span className="font-bold text-[#10221B] dark:text-[#F3F5F4]">
                {currentUser?.location || 'Ghana'}
              </span>
              .
            </p>
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setShowWeatherModal(false)}
                className="rounded-xl bg-[#F5F7F5] px-4 py-2 text-xs font-bold text-[#10221B] dark:bg-[#111A16] dark:text-[#F3F5F4]"
              >
                Close
              </button>
              <a
                href={`https://www.google.com/search?q=weather+${encodeURIComponent(
                  currentUser?.location || 'Ghana'
                )}`}
                target="_blank"
                rel="noopener noreferrer"
                className="rounded-xl bg-[#194D3D] px-4 py-2 text-xs font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                Open forecast
              </a>
            </div>
          </div>
        </div>
      )}

      <CommentModal post={commentPost} onClose={() => setCommentPost(null)} />
    </div>
  );
};
