import React, { useEffect, useState } from 'react';
import { ToastProvider } from './context/ToastContext';
import { ThemeProvider } from './context/ThemeContext';
import { AuthProvider, useAuth } from './context/AuthContext';
import { MarketplaceProvider } from './context/MarketplaceContext';
import { StaffProvider } from './context/StaffContext';
import { VoiceAssistantProvider, useVoiceAssistant } from './context/VoiceAssistantContext';
import { SplashScreen } from './screens/SplashScreen';
import { SignInScreen } from './screens/SignInScreen';
import { MainShell } from './screens/MainShell';
import { StaffPortalWebsite } from './screens/staff/StaffPortalWebsite';
import { KofiVoiceModal } from './components/KofiVoiceModal';
import { GlobalVoiceDock } from './components/GlobalVoiceDock';
import type { GhanaTransportType, LatLng, MainTab } from './types';

type AppRoute = 'splash' | 'signin' | 'main';

const isStaffPathname = () =>
  typeof window !== 'undefined' && window.location.pathname.startsWith('/staff');

const AppRouter: React.FC = () => {
  const { isSignedIn, signOut, signInAsGuest } = useAuth();
  const { registerHandlers } = useVoiceAssistant();

  const [isStaffSite, setIsStaffSite] = useState<boolean>(isStaffPathname);
  const [route, setRoute] = useState<AppRoute>('splash');
  const [activeTab, setActiveTab] = useState<MainTab>('home');
  const [notifOpen, setNotifOpen] = useState(false);
  const [transportPrefill, setTransportPrefill] = useState<{
    coords: LatLng;
    label: string;
    transportType?: GhanaTransportType;
  } | null>(null);

  useEffect(() => {
    const handlePopState = () => {
      setIsStaffSite(isStaffPathname());
    };
    window.addEventListener('popstate', handlePopState);
    return () => window.removeEventListener('popstate', handlePopState);
  }, []);

  const navigateToPath = (path: string) => {
    if (window.location.pathname !== path) {
      window.history.pushState({}, '', path);
    }
    setIsStaffSite(path.startsWith('/staff'));
  };

  const handleGetStarted = () => {
    if (isSignedIn) {
      setRoute('main');
    } else {
      setRoute('signin');
    }
  };

  const handleSignInSuccess = () => {
    setRoute('main');
  };

  const handleSignOut = () => {
    signOut();
    setRoute('signin');
  };

  const handleFindTransport = (
    coords: LatLng,
    label: string,
    transportType?: GhanaTransportType
  ) => {
    setTransportPrefill({ coords, label, transportType });
    setActiveTab('map');
    if (route !== 'main') setRoute('main');
  };

  useEffect(() => {
    registerHandlers({
      appRoute: isStaffSite ? 'admin' : route,
      activeTab,
      adminSection: 'dashboard',
      onStartFromSplash: handleGetStarted,
      onSignInGuest: () => {
        signInAsGuest();
        setRoute('main');
      },
      onSignOut: handleSignOut,
      onNavigateTab: (tab) => {
        setActiveTab(tab);
        if (route !== 'main') setRoute('main');
      },
      onOpenNotifications: () => setNotifOpen(true),
      onFindTransport: handleFindTransport,
      onNavigateAdminSection: () => {
        navigateToPath('/staff');
      },
    });
  });

  if (isStaffSite) {
    return (
      <>
        <StaffPortalWebsite onBackToApp={() => navigateToPath('/')} />
        <GlobalVoiceDock elevatedBottom={false} />
        <KofiVoiceModal />
      </>
    );
  }

  return (
    <>
      {route === 'splash' && <SplashScreen onGetStarted={handleGetStarted} />}
      {route === 'signin' && (
        <SignInScreen
          onSuccess={handleSignInSuccess}
          onOpenStaffPortal={() => navigateToPath('/staff')}
        />
      )}
      {route === 'main' && (
        <MainShell
          onSignOut={handleSignOut}
          tab={activeTab}
          onChangeTab={setActiveTab}
          notifOpen={notifOpen}
          onChangeNotifOpen={setNotifOpen}
          transportPrefill={transportPrefill}
          onSetTransportPrefill={setTransportPrefill}
        />
      )}
      <GlobalVoiceDock elevatedBottom={route === 'main'} />
      <KofiVoiceModal />
    </>
  );
};

export const App: React.FC = () => (
  <ThemeProvider>
    <ToastProvider>
      <AuthProvider>
        <MarketplaceProvider>
          <StaffProvider>
            <VoiceAssistantProvider>
              <AppRouter />
            </VoiceAssistantProvider>
          </StaffProvider>
        </MarketplaceProvider>
      </AuthProvider>
    </ToastProvider>
  </ThemeProvider>
);

export default App;
