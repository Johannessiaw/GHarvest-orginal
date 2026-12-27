import React from 'react';
import {
  Activity,
  Home,
  Map as MapIcon,
  ShoppingBag,
  User,
} from 'lucide-react';
import type { GhanaTransportType, LatLng, MainTab } from '../types';
import { HomeScreen } from './HomeScreen';
import { ProfileScreen } from './ProfileScreen';
import { MarketplaceScreen } from './marketplace/MarketplaceScreen';
import { MapExplorerScreen } from './transport/MapExplorerScreen';
import { SettingsHubScreen } from './SettingsHubScreen';
import { NotificationModal } from '../components/NotificationModal';

interface MainShellProps {
  onSignOut: () => void;
  tab: MainTab;
  onChangeTab: (tab: MainTab) => void;
  notifOpen: boolean;
  onChangeNotifOpen: (open: boolean) => void;
  transportPrefill: {
    coords: LatLng;
    label: string;
    transportType?: GhanaTransportType;
  } | null;
  onSetTransportPrefill: (
    prefill: {
      coords: LatLng;
      label: string;
      transportType?: GhanaTransportType;
    } | null
  ) => void;
}

const NAV_ITEMS: { id: MainTab; label: string; icon: React.FC<{ className?: string }> }[] = [
  { id: 'home', label: 'Home', icon: Home },
  { id: 'profile', label: 'Profile', icon: User },
  { id: 'market', label: 'Market', icon: ShoppingBag },
  { id: 'map', label: 'Map', icon: MapIcon },
  { id: 'activity', label: 'Activity', icon: Activity },
];

export const MainShell: React.FC<MainShellProps> = ({
  onSignOut,
  tab,
  onChangeTab,
  notifOpen,
  onChangeNotifOpen,
  transportPrefill,
  onSetTransportPrefill,
}) => {
  const handleFindTransport = (coords: LatLng, label: string) => {
    onSetTransportPrefill({ coords, label });
    onChangeTab('map');
  };

  return (
    <div className="min-h-screen bg-[#E9EFEA] dark:bg-[#050706]">
      <div className="relative mx-auto min-h-screen w-full max-w-md bg-[#F5F7F5] shadow-2xl dark:bg-[#090B0A] md:max-w-lg">
        {tab === 'home' && (
          <HomeScreen
            onNavigateTab={onChangeTab}
            onOpenNotifications={() => onChangeNotifOpen(true)}
          />
        )}
        {tab === 'profile' && <ProfileScreen onSignOut={onSignOut} />}
        {tab === 'market' && (
          <MarketplaceScreen
            onOpenNotifications={() => onChangeNotifOpen(true)}
            onFindTransport={handleFindTransport}
          />
        )}
        {tab === 'map' && (
          <MapExplorerScreen
            prefillDestination={transportPrefill}
            onClearPrefill={() => onSetTransportPrefill(null)}
          />
        )}
        {tab === 'activity' && <SettingsHubScreen />}

        {/* Bottom Navigation */}
        <nav className="fixed inset-x-0 bottom-0 z-30 mx-auto w-full max-w-md border-t border-[#DAE2DB] bg-white/95 px-2 pb-2 pt-1.5 backdrop-blur-md dark:border-[#303734] dark:bg-[#171B19]/95 md:max-w-lg">
          <div className="grid grid-cols-5 gap-1">
            {NAV_ITEMS.map((item) => {
              const Icon = item.icon;
              const active = tab === item.id;
              return (
                <button
                  type="button"
                  key={item.id}
                  onClick={() => onChangeTab(item.id)}
                  className={`flex flex-col items-center gap-0.5 rounded-2xl py-1.5 text-[11px] font-bold transition ${
                    active
                      ? 'bg-[#194D3D]/10 text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]'
                      : 'text-[#52665A] hover:text-[#10221B] dark:text-[#AEB7B2] dark:hover:text-[#F3F5F4]'
                  }`}
                >
                  <Icon className="h-5 w-5" />
                  <span>{item.label}</span>
                </button>
              );
            })}
          </div>
        </nav>

        <NotificationModal open={notifOpen} onClose={() => onChangeNotifOpen(false)} />
      </div>
    </div>
  );
};
