import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { AuthRole, type UserProfile } from '../types';
import { readStorage, removeStorage, writeStorage } from '../lib/storage';

const SESSION_KEY = 'gharvest_session_user';
const DIRECTORY_KEY = 'gharvest_user_directory';
const PROFILE_IMAGE_KEY = 'gharvest_profile_image';
const STAFF_NAME_KEY = 'gharvest_staff_username';

const DEFAULT_DIRECTORY: UserProfile[] = [
  {
    name: 'Johannes Aboagye',
    email: 'johannes@gharvest.local',
    phone: '+233 24 555 6677',
    location: 'Techiman, BE',
    role: AuthRole.user,
    createdAt: new Date(Date.now() - 86400000 * 14).toISOString(),
  },
  {
    name: 'Ama Mensah',
    email: 'ama.mensah@gharvest.local',
    phone: '+233 24 578 9912',
    location: 'Techiman, BE',
    role: AuthRole.user,
    createdAt: new Date(Date.now() - 86400000 * 30).toISOString(),
  },
  {
    name: 'Kojo Owusu',
    email: 'kojo.owusu@gharvest.local',
    phone: '+233 20 431 6627',
    location: 'Accra, GA',
    role: AuthRole.user,
    createdAt: new Date(Date.now() - 86400000 * 9).toISOString(),
  },
  {
    name: 'Agnes Boateng',
    email: 'agnes.boateng@gharvest.local',
    phone: '+233 20 888 7766',
    location: 'Tamale, NR',
    role: AuthRole.user,
    createdAt: new Date(Date.now() - 86400000 * 21).toISOString(),
  },
];

interface AuthContextValue {
  currentUser: UserProfile | null;
  isSignedIn: boolean;
  isStaff: boolean;
  profileImageUrl: string | null;
  staffUsername: string;
  userDirectory: UserProfile[];
  signInAsGuest: () => void;
  signInWithPhone: (phone: string) => void;
  signInWithGoogle: (email: string) => void;
  createAccount: (name: string, email: string) => void;
  updateUserProfile: (patch: Partial<Pick<UserProfile, 'name' | 'email' | 'phone' | 'location'>>) => void;
  updateStaffUsername: (name: string) => void;
  setProfileImage: (dataUrl: string) => void;
  clearProfileImage: () => void;
  signOut: () => void;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export const AuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [currentUser, setCurrentUser] = useState<UserProfile | null>(() =>
    readStorage<UserProfile | null>(SESSION_KEY, null)
  );
  const [userDirectory, setUserDirectory] = useState<UserProfile[]>(() =>
    readStorage<UserProfile[]>(DIRECTORY_KEY, DEFAULT_DIRECTORY)
  );
  const [profileImageUrl, setProfileImageUrlState] = useState<string | null>(() =>
    readStorage<string | null>(PROFILE_IMAGE_KEY, null)
  );
  const [staffUsername, setStaffUsername] = useState<string>(() =>
    readStorage<string>(STAFF_NAME_KEY, 'GHarvest Staff')
  );

  useEffect(() => {
    const next = currentUser ? JSON.stringify(currentUser) : null;
    if (next) {
      if (window.localStorage.getItem(SESSION_KEY) !== next) writeStorage(SESSION_KEY, currentUser);
    } else {
      removeStorage(SESSION_KEY);
    }
  }, [currentUser]);

  useEffect(() => {
    const next = JSON.stringify(userDirectory);
    if (window.localStorage.getItem(DIRECTORY_KEY) !== next) writeStorage(DIRECTORY_KEY, userDirectory);
  }, [userDirectory]);

  useEffect(() => {
    if (profileImageUrl) {
      writeStorage(PROFILE_IMAGE_KEY, profileImageUrl);
    } else {
      removeStorage(PROFILE_IMAGE_KEY);
    }
  }, [profileImageUrl]);

  useEffect(() => {
    writeStorage(STAFF_NAME_KEY, staffUsername);
  }, [staffUsername]);

  useEffect(() => {
    const handleStorage = (ev: StorageEvent) => {
      if (ev.key === DIRECTORY_KEY && ev.newValue) {
        try {
          setUserDirectory(JSON.parse(ev.newValue) as UserProfile[]);
        } catch {
          // ignore malformed event
        }
      }
      if (ev.key === PROFILE_IMAGE_KEY) {
        setProfileImageUrlState(ev.newValue ? readStorage<string | null>(PROFILE_IMAGE_KEY, null) : null);
      }
    };
    window.addEventListener('storage', handleStorage);
    return () => window.removeEventListener('storage', handleStorage);
  }, []);

  const upsertDirectory = useCallback((user: UserProfile) => {
    if (user.role === AuthRole.staff) return;
    setUserDirectory((prev) => {
      const idx = prev.findIndex((item) => item.email.toLowerCase() === user.email.toLowerCase());
      if (idx >= 0) {
        const next = [...prev];
        next[idx] = { ...next[idx], ...user };
        return next;
      }
      return [user, ...prev];
    });
  }, []);

  const signInAsGuest = useCallback(() => {
    const user: UserProfile = {
      name: 'Johannes',
      email: 'guest@gharvest.local',
      phone: '+233 24 000 0000',
      location: 'Techiman, BE',
      role: AuthRole.user,
      createdAt: new Date().toISOString(),
    };
    setCurrentUser(user);
    upsertDirectory(user);
  }, [upsertDirectory]);

  const signInWithPhone = useCallback(
    (phone: string) => {
      const clean = phone.trim();
      const user: UserProfile = {
        name: 'Farmer Member',
        email: `${clean.replace(/[^0-9]/g, '') || 'user'}@phone.gharvest.local`,
        phone: clean,
        location: 'Techiman, BE',
        role: AuthRole.user,
        createdAt: new Date().toISOString(),
      };
      setCurrentUser(user);
      upsertDirectory(user);
    },
    [upsertDirectory]
  );

  const signInWithGoogle = useCallback(
    (email: string) => {
      const trimmed = email.trim().toLowerCase();
      const rawName = trimmed.split('@')[0]?.replace(/[._-]/g, ' ') || 'GHarvest User';
      const displayName = rawName.replace(/\b\w/g, (c) => c.toUpperCase());
      const user: UserProfile = {
        name: displayName,
        email: trimmed,
        location: 'Accra, GA',
        role: AuthRole.user,
        createdAt: new Date().toISOString(),
      };
      setCurrentUser(user);
      upsertDirectory(user);
    },
    [upsertDirectory]
  );

  const createAccount = useCallback(
    (name: string, email: string) => {
      const user: UserProfile = {
        name: name.trim(),
        email: email.trim().toLowerCase(),
        location: 'Techiman, BE',
        role: AuthRole.user,
        createdAt: new Date().toISOString(),
      };
      setCurrentUser(user);
      upsertDirectory(user);
    },
    [upsertDirectory]
  );

  const updateUserProfile = useCallback(
    (patch: Partial<Pick<UserProfile, 'name' | 'email' | 'phone' | 'location'>>) => {
      setCurrentUser((prev) => {
        if (!prev) return prev;
        const updated: UserProfile = { ...prev, ...patch };
        upsertDirectory(updated);
        return updated;
      });
    },
    [upsertDirectory]
  );

  const updateStaffUsername = useCallback((name: string) => {
    const trimmed = name.trim();
    if (!trimmed) return;
    setStaffUsername(trimmed);
    setCurrentUser((prev) =>
      prev && prev.role === AuthRole.staff ? { ...prev, name: trimmed } : prev
    );
  }, []);

  const setProfileImage = useCallback((dataUrl: string) => {
    setProfileImageUrlState(dataUrl);
  }, []);

  const clearProfileImage = useCallback(() => {
    setProfileImageUrlState(null);
  }, []);

  const signOut = useCallback(() => {
    setCurrentUser(null);
  }, []);

  return (
    <AuthContext.Provider
      value={{
        currentUser,
        isSignedIn: Boolean(currentUser),
        isStaff: currentUser?.role === AuthRole.staff,
        profileImageUrl,
        staffUsername,
        userDirectory,
        signInAsGuest,
        signInWithPhone,
        signInWithGoogle,
        createAccount,
        updateUserProfile,
        updateStaffUsername,
        setProfileImage,
        clearProfileImage,
        signOut,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
};

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth must be used within AuthProvider');
  return ctx;
}
