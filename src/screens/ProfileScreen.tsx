import React, { useState } from 'react';
import {
  ArrowLeft,
  BadgeCheck,
  Camera,
  ChevronDown,
  ChevronRight,
  LogOut,
  MessageSquare,
  Send,
  ShieldCheck,
  Trash2,
} from 'lucide-react';
import { VerificationStatus, type ConversationThread } from '../types';
import { useAuth } from '../context/AuthContext';
import { useMarketplace } from '../context/MarketplaceContext';
import { useStaff } from '../context/StaffContext';
import { useToast } from '../context/ToastContext';
import { fileToDataUrl } from '../lib/storage';
import { VerificationFlowScreen } from './VerificationFlowScreen';

interface ProfileScreenProps {
  onSignOut: () => void;
}

export const ProfileScreen: React.FC<ProfileScreenProps> = ({ onSignOut }) => {
  const {
    currentUser,
    profileImageUrl,
    setProfileImage,
    clearProfileImage,
    updateUserProfile,
  } = useAuth();
  const { orders, userListings } = useMarketplace();
  const { verificationStatus, conversations, sendMessage } = useStaff();
  const { showToast } = useToast();

  const [showVerification, setShowVerification] = useState(false);
  const [accountOpen, setAccountOpen] = useState(false);
  const [activeChat, setActiveChat] = useState<ConversationThread | null>(null);
  const [chatText, setChatText] = useState('');

  const [editName, setEditName] = useState(currentUser?.name || '');
  const [editPhone, setEditPhone] = useState(currentUser?.phone || '');
  const [editLocation, setEditLocation] = useState(currentUser?.location || '');

  const handlePhotoPick = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const dataUrl = await fileToDataUrl(file, 600, 0.78);
      setProfileImage(dataUrl);
      showToast('Profile photo updated.', 'success');
    } catch {
      showToast('Could not save profile photo.', 'warning');
    }
  };

  const handleSaveDetails = (e: React.FormEvent) => {
    e.preventDefault();
    updateUserProfile({
      name: editName.trim() || currentUser?.name,
      phone: editPhone.trim(),
      location: editLocation.trim(),
    });
    showToast('Account details saved on this device.', 'success');
  };

  if (showVerification) {
    return <VerificationFlowScreen onClose={() => setShowVerification(false)} />;
  }

  if (activeChat) {
    const liveChat = conversations.find((c) => c.id === activeChat.id) || activeChat;
    const handleSend = (e: React.FormEvent) => {
      e.preventDefault();
      if (!chatText.trim()) return;
      sendMessage(liveChat.id, chatText);
      setChatText('');
    };

    return (
      <div className="flex h-[calc(100vh-4rem)] flex-col bg-[#F5F7F5] dark:bg-[#090B0A]">
        <div className="flex items-center gap-3 border-b border-[#DAE2DB] bg-white px-4 py-3 dark:border-[#303734] dark:bg-[#171B19]">
          <button
            type="button"
            onClick={() => setActiveChat(null)}
            className="rounded-xl p-1.5 hover:bg-[#F5F7F5] dark:hover:bg-[#303734]"
          >
            <ArrowLeft className="h-5 w-5" />
          </button>
          <div>
            <h2 className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              {liveChat.name}
            </h2>
            <p className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">{liveChat.role}</p>
          </div>
        </div>

        <div className="bg-[#CDA54D]/15 px-4 py-1.5 text-center text-[11px] font-medium text-[#52665A] dark:text-[#E2BE67]">
          Device-local demo conversation — messages stay on this device.
        </div>

        <div className="flex-1 space-y-2.5 overflow-y-auto p-4">
          {liveChat.messages.map((m) => (
            <div
              key={m.id}
              className={`max-w-[80%] rounded-2xl px-3.5 py-2.5 text-sm ${
                m.sender === 'me'
                  ? 'ml-auto bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]'
                  : 'bg-white text-[#10221B] shadow-sm dark:bg-[#171B19] dark:text-[#F3F5F4]'
              }`}
            >
              <p>{m.text}</p>
              <p className="mt-1 text-right text-[10px] opacity-65">{m.timestamp}</p>
            </div>
          ))}
        </div>

        <form
          onSubmit={handleSend}
          className="flex items-center gap-2 border-t border-[#DAE2DB] bg-white p-3 dark:border-[#303734] dark:bg-[#171B19]"
        >
          <input
            type="text"
            value={chatText}
            onChange={(e) => setChatText(e.target.value)}
            placeholder="Write a message..."
            className="flex-1 rounded-full border border-[#DAE2DB] bg-[#F5F7F5] px-4 py-2.5 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
          />
          <button
            type="submit"
            className="flex h-10 w-10 items-center justify-center rounded-full bg-[#194D3D] text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
          >
            <Send className="h-4 w-4" />
          </button>
        </form>
      </div>
    );
  }

  return (
    <div className="space-y-5 px-4 pb-28 pt-5">
      <div className="rounded-3xl border border-[#DAE2DB] bg-white p-5 text-center shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
        <div className="relative mx-auto h-24 w-24">
          <div className="h-24 w-24 overflow-hidden rounded-full border-4 border-[#194D3D] bg-[#194D3D] text-3xl font-extrabold text-white dark:border-[#3AA775]">
            {profileImageUrl ? (
              <img
                src={profileImageUrl}
                alt={currentUser?.name || 'Profile'}
                className="h-full w-full object-cover"
              />
            ) : (
              <div className="flex h-full w-full items-center justify-center">
                {(currentUser?.name || 'J')[0].toUpperCase()}
              </div>
            )}
          </div>
          {verificationStatus === VerificationStatus.verified && (
            <span
              className="absolute bottom-0 right-0 flex h-7 w-7 items-center justify-center rounded-full border-2 border-white bg-red-600 text-white shadow"
              title="Verified member"
            >
              <BadgeCheck className="h-4 w-4" />
            </span>
          )}
        </div>

        <h1 className="mt-3 text-xl font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
          {currentUser?.name || 'Johannes'}
        </h1>
        <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
          {currentUser?.email || 'guest@gharvest.local'} • {currentUser?.location || 'Techiman, BE'}
        </p>

        <div className="mt-3 flex items-center justify-center gap-2">
          <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-xl bg-[#194D3D]/10 px-3 py-1.5 text-xs font-bold text-[#194D3D] hover:bg-[#194D3D]/20 dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
            <Camera className="h-3.5 w-3.5" />
            Upload photo
            <input type="file" accept="image/*" onChange={handlePhotoPick} className="hidden" />
          </label>
          {profileImageUrl && (
            <button
              type="button"
              onClick={clearProfileImage}
              className="inline-flex items-center gap-1 rounded-xl border border-[#DAE2DB] px-2.5 py-1.5 text-xs font-bold text-[#52665A] dark:border-[#303734] dark:text-[#AEB7B2]"
            >
              <Trash2 className="h-3.5 w-3.5" />
              Remove
            </button>
          )}
        </div>

        <div className="mt-5 grid grid-cols-3 gap-2 border-t border-[#DAE2DB] pt-4 dark:border-[#303734]">
          <div>
            <p className="text-lg font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              {orders.length}
            </p>
            <p className="text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">Orders</p>
          </div>
          <div>
            <p className="text-lg font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
              {userListings.length}
            </p>
            <p className="text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">Listings</p>
          </div>
          <div>
            <p className="text-lg font-extrabold text-[#10221B] dark:text-[#F3F5F4]">4.9</p>
            <p className="text-[11px] font-medium text-[#52665A] dark:text-[#AEB7B2]">Rating</p>
          </div>
        </div>
      </div>

      {/* Verification card */}
      <div className="rounded-3xl border border-[#DAE2DB] bg-white p-4 shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
        <div className="flex items-start justify-between gap-3">
          <div className="flex items-start gap-3">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-2xl bg-[#CDA54D]/20 text-[#9B7218] dark:text-[#E2BE67]">
              <ShieldCheck className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                Identity verification
              </h2>
              <p className="mt-0.5 text-xs text-[#52665A] dark:text-[#AEB7B2]">
                {verificationStatus === VerificationStatus.verified
                  ? 'Verified on this device.'
                  : verificationStatus === VerificationStatus.pending
                    ? 'Application submitted and waiting for staff review.'
                    : 'Verify with a Ghanaian ID to build trust with buyers.'}
              </p>
            </div>
          </div>
          <span
            className={`shrink-0 rounded-md px-2 py-0.5 text-[10px] font-bold ${
              verificationStatus === VerificationStatus.verified
                ? 'bg-emerald-100 text-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-300'
                : verificationStatus === VerificationStatus.pending
                  ? 'bg-amber-100 text-amber-800 dark:bg-amber-950/60 dark:text-amber-300'
                  : 'bg-[#F5F7F5] text-[#52665A] dark:bg-[#111A16] dark:text-[#AEB7B2]'
            }`}
          >
            {verificationStatus === VerificationStatus.verified
              ? 'Verified'
              : verificationStatus === VerificationStatus.pending
                ? 'Pending'
                : 'Not verified'}
          </span>
        </div>
        {verificationStatus === VerificationStatus.notSubmitted && (
          <button
            type="button"
            onClick={() => setShowVerification(true)}
            className="mt-4 w-full rounded-2xl bg-[#194D3D] py-3 text-sm font-bold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
          >
            Submit verification
          </button>
        )}
      </div>

      {/* Collapsible account details */}
      <div className="overflow-hidden rounded-3xl border border-[#DAE2DB] bg-white shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
        <button
          type="button"
          onClick={() => setAccountOpen((prev) => !prev)}
          className="flex w-full items-center justify-between px-5 py-4 text-left"
        >
          <span className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
            Account details
          </span>
          <ChevronDown
            className={`h-4 w-4 text-[#52665A] transition ${accountOpen ? 'rotate-180' : ''}`}
          />
        </button>
        {accountOpen && (
          <form onSubmit={handleSaveDetails} className="space-y-3 border-t border-[#DAE2DB] px-5 py-4 dark:border-[#303734]">
            <input
              type="text"
              value={editName}
              onChange={(e) => setEditName(e.target.value)}
              placeholder="Display name"
              className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3 py-2.5 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
            />
            <input
              type="tel"
              value={editPhone}
              onChange={(e) => setEditPhone(e.target.value)}
              placeholder="Phone number"
              className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3 py-2.5 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
            />
            <input
              type="text"
              value={editLocation}
              onChange={(e) => setEditLocation(e.target.value)}
              placeholder="Town / Region"
              className="w-full rounded-xl border border-[#DAE2DB] bg-[#F5F7F5] px-3 py-2.5 text-sm outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16]"
            />
            <button
              type="submit"
              className="w-full rounded-xl bg-[#194D3D] py-2.5 text-xs font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
            >
              Save changes
            </button>
          </form>
        )}
      </div>

      {/* Recent conversations */}
      <div className="rounded-3xl border border-[#DAE2DB] bg-white p-4 shadow-sm dark:border-[#303734] dark:bg-[#171B19]">
        <div className="mb-3 flex items-center gap-2 px-1">
          <MessageSquare className="h-4 w-4 text-[#194D3D] dark:text-[#3AA775]" />
          <h2 className="text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
            Recent conversations
          </h2>
        </div>
        <div className="space-y-2">
          {conversations.map((conv) => (
            <button
              type="button"
              key={conv.id}
              onClick={() => setActiveChat(conv)}
              className="flex w-full items-center justify-between rounded-2xl bg-[#F5F7F5] p-3 text-left transition hover:bg-[#DAE2DB]/50 dark:bg-[#111A16] dark:hover:bg-[#303734]/40"
            >
              <div className="min-w-0 flex-1 pr-2">
                <p className="text-sm font-bold text-[#10221B] dark:text-[#F3F5F4]">{conv.name}</p>
                <p className="truncate text-xs text-[#52665A] dark:text-[#AEB7B2]">{conv.preview}</p>
              </div>
              <ChevronRight className="h-4 w-4 shrink-0 text-[#52665A]" />
            </button>
          ))}
        </div>
      </div>

      {/* Sign out */}
      <button
        type="button"
        onClick={onSignOut}
        className="flex w-full items-center justify-center gap-2 rounded-2xl border border-red-200 bg-white py-3.5 text-sm font-bold text-red-600 hover:bg-red-50 dark:border-red-900/50 dark:bg-[#171B19] dark:text-red-400"
      >
        <LogOut className="h-4 w-4" />
        Sign out / Switch account
      </button>
    </div>
  );
};
