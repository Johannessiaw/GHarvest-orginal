import React, { useState } from 'react';
import {
  AlertTriangle,
  Bell,
  Camera,
  CloudSun,
  MapPin,
  MessageCircle,
  Play,
  Plus,
  ShoppingBag,
  Store,
  TrendingUp,
  Truck,
  Volume2,
  X,
  BadgeCheck,
} from 'lucide-react';
import type { CommunityPost, MainTab } from '../types';
import { INITIAL_REELS, REACTION_EMOJIS } from '../data/catalog';
import { useAuth } from '../context/AuthContext';
import { useStaff } from '../context/StaffContext';
import { useMarketplace } from '../context/MarketplaceContext';
import { useToast } from '../context/ToastContext';
import { useVoiceAssistant } from '../context/VoiceAssistantContext';
import { fileToDataUrl } from '../lib/storage';
import { MarketplaceImage } from '../components/MarketplaceImage';
import { CommentModal } from '../components/CommentModal';

interface HomeScreenProps {
  onNavigateTab: (tab: MainTab) => void;
  onOpenNotifications: () => void;
}

export const HomeScreen: React.FC<HomeScreenProps> = ({
  onNavigateTab,
  onOpenNotifications,
}) => {
  const { currentUser, profileImageUrl } = useAuth();
  const { posts, trendingItems, outbreaks, unreadNotifCount, toggleReaction, addPost } = useStaff();
  const { navigateTo } = useMarketplace();
  const { showToast } = useToast();
  const { speak } = useVoiceAssistant();

  const [commentPost, setCommentPost] = useState<CommunityPost | null>(null);
  const [composerOpen, setComposerOpen] = useState(false);
  const [postBody, setPostBody] = useState('');
  const [postImage, setPostImage] = useState<string | undefined>(undefined);
  const [reactionPickerPostId, setReactionPickerPostId] = useState<string | null>(null);
  const [showWeatherModal, setShowWeatherModal] = useState(false);

  const userName = currentUser?.name?.split(' ')[0] || 'Johannes';

  const handleImageUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const dataUrl = await fileToDataUrl(file);
      setPostImage(dataUrl);
    } catch {
      showToast('Could not load image.', 'warning');
    }
  };

  const handleCreatePost = (e: React.FormEvent) => {
    e.preventDefault();
    if (!postBody.trim()) return;
    addPost(
      currentUser?.name || 'Johannes',
      currentUser?.location ? `Member • ${currentUser.location}` : 'GHarvest Member',
      postBody.trim(),
      postImage
    );
    setPostBody('');
    setPostImage(undefined);
    setComposerOpen(false);
    showToast('Post shared to the community feed.', 'success');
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
              {currentUser?.location || 'Techiman, BE'}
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
          <p className="text-xs font-semibold uppercase tracking-widest text-[#E2BE67]">
            Bono East Harvest Hub
          </p>
          <h1 className="mt-1 text-2xl font-extrabold tracking-tight">Welcome, {userName}</h1>
          <p className="mt-1 text-xs leading-relaxed text-white/85">
            Track live farm prices, stay ahead of crop outbreaks, and coordinate produce transport across Ghana.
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
          <div className="no-scrollbar flex gap-3 overflow-x-auto pb-1">
            {trendingItems.map((item) => (
              <button
                type="button"
                key={item.id}
                onClick={() => {
                  onNavigateTab('market');
                  navigateTo('list');
                }}
                className="w-40 shrink-0 overflow-hidden rounded-2xl border border-[#DAE2DB] bg-white text-left shadow-sm transition hover:border-[#194D3D]/50 dark:border-[#303734] dark:bg-[#171B19]"
              >
                <div className="h-24 w-full overflow-hidden">
                  <MarketplaceImage src={item.imageUrl} alt={item.name} category="vegetables" />
                </div>
                <div className="p-3">
                  <div className="flex items-center justify-between gap-1">
                    <span className="truncate text-sm font-bold text-[#10221B] dark:text-[#F3F5F4]">
                      {item.name}
                    </span>
                    <span className="rounded-md bg-[#194D3D]/10 px-1.5 py-0.5 text-[10px] font-bold text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
                      {item.change}
                    </span>
                  </div>
                  <p className="mt-0.5 text-xs font-semibold text-[#52665A] dark:text-[#AEB7B2]">
                    {item.price}
                  </p>
                </div>
              </button>
            ))}
          </div>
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
          <div className="no-scrollbar flex gap-3 overflow-x-auto pb-1">
            {outbreaks.map((alert) => {
              const badgeColor =
                alert.severity === 'High'
                  ? 'bg-red-100 text-red-700 dark:bg-red-950/60 dark:text-red-300'
                  : alert.severity === 'Medium'
                    ? 'bg-amber-100 text-amber-800 dark:bg-amber-950/60 dark:text-amber-300'
                    : 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-300';
              return (
                <div
                  key={alert.id}
                  className="w-60 shrink-0 rounded-2xl border border-[#DAE2DB] bg-white p-3.5 shadow-sm dark:border-[#303734] dark:bg-[#171B19]"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className={`rounded-md px-2 py-0.5 text-[10px] font-bold ${badgeColor}`}>
                      {alert.severity}
                    </span>
                    <div className="flex items-center gap-1.5">
                      <span className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                        {alert.region}
                      </span>
                      <button
                        type="button"
                        onClick={() =>
                          speak(
                            `${alert.title} in ${alert.region}. Severity ${alert.severity}. ${alert.description}`
                          )
                        }
                        className="rounded-lg p-1 text-[#194D3D] hover:bg-[#194D3D]/10 dark:text-[#3AA775]"
                        aria-label={`Read ${alert.title} aloud`}
                      >
                        <Volume2 className="h-3.5 w-3.5" />
                      </button>
                    </div>
                  </div>
                  <h3 className="mt-2 text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                    {alert.title}
                  </h3>
                  <p className="mt-1 line-clamp-2 text-xs leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
                    {alert.description}
                  </p>
                </div>
              );
            })}
          </div>
        </section>

        {/* Updates / Reels */}
        <section>
          <h2 className="mb-3 text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
            Updates & field clips
          </h2>
          <div className="no-scrollbar flex gap-3 overflow-x-auto pb-1">
            {INITIAL_REELS.map((reel) => (
              <div
                key={reel.id}
                style={{
                  background: `linear-gradient(155deg, ${reel.gradientFrom}, ${reel.gradientTo})`,
                }}
                className="flex h-40 w-36 shrink-0 flex-col justify-between rounded-2xl p-3 text-white shadow-sm"
              >
                <div className="flex items-center justify-between">
                  <span className="rounded-md bg-black/25 px-1.5 py-0.5 text-[10px] font-bold">
                    {reel.duration}
                  </span>
                  <div className="flex h-7 w-7 items-center justify-center rounded-full bg-white/20 backdrop-blur-sm">
                    <Play className="h-3.5 w-3.5 fill-white text-white" />
                  </div>
                </div>
                <div>
                  <p className="text-[11px] font-bold text-white/85">{reel.author}</p>
                  <p className="mt-0.5 line-clamp-2 text-xs font-bold leading-snug">{reel.title}</p>
                </div>
              </div>
            ))}
          </div>
        </section>

        {/* Community Feed */}
        <section className="space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              Community feed
            </h2>
            <button
              type="button"
              onClick={() => setComposerOpen(true)}
              className="inline-flex items-center gap-1.5 rounded-xl bg-[#194D3D] px-3 py-1.5 text-xs font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              <Plus className="h-3.5 w-3.5" />
              New post
            </button>
          </div>

          {/* Staff Spotlight */}
          <div className="rounded-2xl border border-[#CDA54D]/40 bg-[#CDA54D]/10 p-4 dark:bg-[#CDA54D]/12">
            <div className="flex items-center gap-2">
              <BadgeCheck className="h-4 w-4 text-[#194D3D] dark:text-[#E2BE67]" />
              <span className="text-xs font-extrabold uppercase tracking-wider text-[#194D3D] dark:text-[#E2BE67]">
                Staff spotlight
              </span>
            </div>
            <p className="mt-1.5 text-sm font-bold text-[#10221B] dark:text-[#F3F5F4]">
              Verified harvests reduce buyer risk
            </p>
            <p className="mt-0.5 text-xs leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
              Complete ID verification from your Profile tab to display the verified badge on your farm listings.
            </p>
          </div>

          {posts.map((post) => {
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
                      <p className="flex items-center gap-1 text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                        {post.author}
                        {post.isStaffPost && (
                          <BadgeCheck className="h-4 w-4 text-[#CDA54D]" />
                        )}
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

      {/* Create Post Modal */}
      {composerOpen && (
        <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 p-0 sm:items-center sm:p-4">
          <form
            onSubmit={handleCreatePost}
            className="w-full max-w-md rounded-t-3xl bg-white p-5 shadow-2xl dark:bg-[#171B19] sm:rounded-3xl"
          >
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                Create community post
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
              placeholder="Share harvest updates, price tips, or transport needs..."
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
                Publish
              </button>
            </div>
          </form>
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
                {currentUser?.location || 'Techiman, Ghana'}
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
                  currentUser?.location || 'Techiman Ghana'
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
