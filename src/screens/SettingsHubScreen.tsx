import React, { useState } from 'react';
import { Bell, Clock, MapPin, Moon, Settings, Sun, X } from 'lucide-react';
import { SAMPLE_ACTIVITIES } from '../data/catalog';
import { useTheme } from '../context/ThemeContext';
import { useToast } from '../context/ToastContext';

export const SettingsHubScreen: React.FC = () => {
  const { isDark, toggleTheme } = useTheme();
  const { showToast } = useToast();
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [pushEnabled, setPushEnabled] = useState(true);
  const [locationStatus, setLocationStatus] = useState('Not requested yet');

  const handleRequestLocation = () => {
    if (!navigator.geolocation) {
      setLocationStatus('Geolocation unavailable in this browser.');
      return;
    }
    setLocationStatus('Requesting location...');
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const coords = `${pos.coords.latitude.toFixed(4)}, ${pos.coords.longitude.toFixed(4)}`;
        setLocationStatus(`Located: ${coords}`);
        showToast('Location updated.', 'success');
      },
      () => {
        setLocationStatus('Permission denied — defaulting to Accra (5.6037, -0.1870).');
        showToast('Location denied; using Accra fallback.', 'warning');
      }
    );
  };

  return (
    <div className="space-y-5 px-4 pb-28 pt-5">
      <div className="rounded-3xl bg-gradient-to-br from-[#194D3D] to-[#0E3A2C] p-5 text-white shadow-lg">
        <div className="flex items-center justify-between">
          <div>
            <h1 className="text-2xl font-extrabold">Activity</h1>
            <p className="mt-1 text-xs text-white/80">Recent updates and device preferences</p>
          </div>
          <button
            type="button"
            onClick={() => setSettingsOpen(true)}
            className="inline-flex items-center gap-2 rounded-2xl bg-[#CDA54D] px-4 py-2.5 text-xs font-extrabold text-[#10221B] hover:bg-[#d9b462]"
          >
            <Settings className="h-4 w-4" />
            Settings
          </button>
        </div>
      </div>

      <div className="space-y-3">
        <h2 className="px-1 text-sm font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
          Recent activity
        </h2>
        {SAMPLE_ACTIVITIES.map((item) => (
          <div
            key={item.id}
            className="flex items-start gap-3 rounded-2xl border border-[#DAE2DB] bg-white p-4 shadow-sm dark:border-[#303734] dark:bg-[#171B19]"
          >
            <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[#194D3D]/10 text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
              <Clock className="h-4 w-4" />
            </div>
            <div className="flex-1">
              <div className="flex items-center justify-between gap-2">
                <h3 className="text-sm font-bold text-[#10221B] dark:text-[#F3F5F4]">
                  {item.title}
                </h3>
                <span className="shrink-0 text-[11px] text-[#52665A] dark:text-[#AEB7B2]">
                  {item.timestamp}
                </span>
              </div>
              <p className="mt-0.5 text-xs text-[#52665A] dark:text-[#AEB7B2]">{item.subtitle}</p>
            </div>
          </div>
        ))}
      </div>

      {settingsOpen && (
        <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 p-0 sm:items-center sm:p-4">
          <div className="w-full max-w-md rounded-t-3xl bg-white p-5 shadow-2xl dark:bg-[#171B19] sm:rounded-3xl">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-extrabold text-[#10221B] dark:text-[#F3F5F4]">
                Settings
              </h2>
              <button
                type="button"
                onClick={() => setSettingsOpen(false)}
                className="rounded-xl p-1.5 text-[#52665A] hover:bg-[#F5F7F5]"
              >
                <X className="h-5 w-5" />
              </button>
            </div>

            <div className="space-y-3">
              <div className="flex items-center justify-between rounded-2xl border border-[#DAE2DB] p-3.5 dark:border-[#303734]">
                <div className="flex items-center gap-3">
                  {isDark ? (
                    <Moon className="h-5 w-5 text-[#E2BE67]" />
                  ) : (
                    <Sun className="h-5 w-5 text-[#CDA54D]" />
                  )}
                  <div>
                    <p className="text-sm font-bold">Dark mode</p>
                    <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                      {isDark ? 'Using dark palette' : 'Using light palette'}
                    </p>
                  </div>
                </div>
                <button
                  type="button"
                  onClick={toggleTheme}
                  className={`relative h-7 w-12 rounded-full transition ${
                    isDark ? 'bg-[#3AA775]' : 'bg-[#DAE2DB]'
                  }`}
                  aria-label="Toggle dark mode"
                >
                  <span
                    className={`absolute top-1 h-5 w-5 rounded-full bg-white shadow transition ${
                      isDark ? 'left-6' : 'left-1'
                    }`}
                  />
                </button>
              </div>

              <div className="flex items-center justify-between rounded-2xl border border-[#DAE2DB] p-3.5 dark:border-[#303734]">
                <div className="flex items-center gap-3">
                  <Bell className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
                  <div>
                    <p className="text-sm font-bold">Push notifications</p>
                    <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">
                      Market price & outbreak alerts
                    </p>
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => setPushEnabled((p) => !p)}
                  className={`relative h-7 w-12 rounded-full transition ${
                    pushEnabled ? 'bg-[#194D3D] dark:bg-[#3AA775]' : 'bg-[#DAE2DB]'
                  }`}
                  aria-label="Toggle push notifications"
                >
                  <span
                    className={`absolute top-1 h-5 w-5 rounded-full bg-white shadow transition ${
                      pushEnabled ? 'left-6' : 'left-1'
                    }`}
                  />
                </button>
              </div>

              <div className="rounded-2xl border border-[#DAE2DB] p-3.5 dark:border-[#303734]">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-3">
                    <MapPin className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
                    <div>
                      <p className="text-sm font-bold">Location access</p>
                      <p className="text-xs text-[#52665A] dark:text-[#AEB7B2]">{locationStatus}</p>
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={handleRequestLocation}
                    className="shrink-0 rounded-xl bg-[#194D3D] px-3 py-1.5 text-xs font-bold text-white dark:bg-[#3AA775] dark:text-[#090B0A]"
                  >
                    Request
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
