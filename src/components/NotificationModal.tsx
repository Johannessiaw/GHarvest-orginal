import React, { useState } from 'react';
import { Bell, CheckCheck, Send, Volume2, X } from 'lucide-react';
import { useStaff } from '../context/StaffContext';
import { useAuth } from '../context/AuthContext';
import { useToast } from '../context/ToastContext';
import { useVoiceAssistant } from '../context/VoiceAssistantContext';

interface NotificationModalProps {
  open: boolean;
  onClose: () => void;
}

export const NotificationModal: React.FC<NotificationModalProps> = ({ open, onClose }) => {
  const { notifications, markAllNotificationsRead, markNotificationRead, addNotification } = useStaff();
  const { isStaff, staffUsername, currentUser } = useAuth();
  const { showToast } = useToast();
  const { speak } = useVoiceAssistant();
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');

  if (!open) return null;

  const userEmail = currentUser?.email?.trim().toLowerCase();
  const visibleNotifications = isStaff
    ? notifications
    : notifications.filter(
        (n) => !n.targetUserEmail || (userEmail && n.targetUserEmail.trim().toLowerCase() === userEmail)
      );

  const handlePublish = (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim() || !body.trim()) return;
    addNotification(title.trim(), body.trim(), 'staff', staffUsername);
    setTitle('');
    setBody('');
    showToast('Notification posted on this device.', 'success');
  };

  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 p-0 sm:items-center sm:p-4">
      <div className="flex max-h-[88vh] w-full max-w-lg flex-col overflow-hidden rounded-t-3xl bg-white shadow-2xl dark:bg-[#171B19] sm:rounded-3xl">
        <div className="flex items-center justify-between border-b border-[#DAE2DB] px-5 py-4 dark:border-[#303734]">
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-[#194D3D]/10 text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
              <Bell className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-base font-bold text-[#10221B] dark:text-[#F3F5F4]">Notifications</h2>
              <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">Alerts & community updates</p>
            </div>
          </div>
          <div className="flex items-center gap-1">
            <button
              type="button"
              onClick={markAllNotificationsRead}
              className="flex items-center gap-1 rounded-xl px-2.5 py-1.5 text-xs font-semibold text-[#194D3D] hover:bg-[#194D3D]/10 dark:text-[#3AA775]"
            >
              <CheckCheck className="h-4 w-4" />
              Mark read
            </button>
            <button
              type="button"
              onClick={onClose}
              className="rounded-xl p-1.5 text-[#52665A] hover:bg-[#F5F7F5] dark:text-[#AEB7B2] dark:hover:bg-[#303734]"
              aria-label="Close notifications"
            >
              <X className="h-5 w-5" />
            </button>
          </div>
        </div>

        <div className="flex-1 space-y-2.5 overflow-y-auto p-4">
          {isStaff && (
            <form
              onSubmit={handlePublish}
              className="mb-3 rounded-2xl border border-[#DAE2DB] bg-[#F5F7F5] p-3.5 dark:border-[#303734] dark:bg-[#111A16]"
            >
              <p className="mb-2 text-xs font-bold uppercase tracking-wider text-[#194D3D] dark:text-[#3AA775]">
                Post Staff Broadcast (Device-Local)
              </p>
              <input
                type="text"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="Update title"
                className="mb-2 w-full rounded-xl border border-[#DAE2DB] bg-white px-3 py-2 text-sm text-[#10221B] outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#F3F5F4]"
              />
              <textarea
                value={body}
                onChange={(e) => setBody(e.target.value)}
                placeholder="Write a message for farmers and buyers..."
                rows={2}
                className="mb-2 w-full rounded-xl border border-[#DAE2DB] bg-white px-3 py-2 text-sm text-[#10221B] outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#171B19] dark:text-[#F3F5F4]"
              />
              <button
                type="submit"
                className="inline-flex items-center gap-1.5 rounded-xl bg-[#194D3D] px-3.5 py-2 text-xs font-semibold text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              >
                <Send className="h-3.5 w-3.5" />
                Post Update
              </button>
            </form>
          )}

          {visibleNotifications.length === 0 ? (
            <div className="py-10 text-center text-sm text-[#52665A] dark:text-[#AEB7B2]">
              No notifications yet.
            </div>
          ) : (
            visibleNotifications.map((n) => (
              <button
                type="button"
                key={n.id}
                onClick={() => markNotificationRead(n.id)}
                className={`w-full rounded-2xl border p-3.5 text-left transition ${
                  n.read
                    ? 'border-[#DAE2DB] bg-white dark:border-[#303734] dark:bg-[#171B19]'
                    : 'border-[#194D3D]/30 bg-[#194D3D]/[0.05] dark:border-[#3AA775]/40 dark:bg-[#3AA775]/10'
                }`}
              >
                <div className="flex items-start justify-between gap-2">
                  <div className="flex flex-wrap items-center gap-2">
                    {!n.read && (
                      <span className="h-2 w-2 rounded-full bg-[#CDA54D]" />
                    )}
                    <h3 className="text-sm font-bold text-[#10221B] dark:text-[#F3F5F4]">
                      {n.title}
                    </h3>
                    {n.targetUserEmail && (
                      <span className="rounded bg-[#CDA54D]/20 px-1.5 py-0.5 text-[10px] font-bold text-[#7A5E18] dark:text-[#F3D892]">
                        Personal
                      </span>
                    )}
                  </div>
                  <div className="flex shrink-0 items-center gap-2">
                    <span className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                      {n.timestamp}
                    </span>
                    <span
                      role="button"
                      tabIndex={0}
                      onClick={(e) => {
                        e.stopPropagation();
                        speak(`${n.title}. ${n.body}`);
                      }}
                      onKeyDown={(e) => {
                        if (e.key === 'Enter' || e.key === ' ') {
                          e.stopPropagation();
                          speak(`${n.title}. ${n.body}`);
                        }
                      }}
                      className="rounded-lg p-1 text-[#194D3D] hover:bg-[#194D3D]/10 dark:text-[#3AA775]"
                      aria-label="Read notification aloud"
                    >
                      <Volume2 className="h-3.5 w-3.5" />
                    </span>
                  </div>
                </div>
                <p className="mt-1 text-xs leading-relaxed text-[#52665A] dark:text-[#AEB7B2]">
                  {n.body}
                </p>
              </button>
            ))
          )}
        </div>
      </div>
    </div>
  );
};
