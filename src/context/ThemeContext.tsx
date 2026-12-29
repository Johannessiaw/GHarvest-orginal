import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { readStorage, writeStorage } from '../lib/storage';

const THEME_KEY = 'gharvest_theme_dark';
const THEME_DEFAULT_MIGRATION_KEY = 'gharvest_theme_dark_default_v1';

interface ThemeContextValue {
  isDark: boolean;
  toggleTheme: () => void;
  setDark: (value: boolean) => void;
}

const ThemeContext = createContext<ThemeContextValue | null>(null);

export const ThemeProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [isDark, setIsDark] = useState<boolean>(() => {
    const hasAppliedDarkDefault = readStorage<boolean>(THEME_DEFAULT_MIGRATION_KEY, false);
    return hasAppliedDarkDefault ? readStorage<boolean>(THEME_KEY, true) : true;
  });

  useEffect(() => {
    document.documentElement.classList.toggle('dark', isDark);
    writeStorage(THEME_KEY, isDark);
    writeStorage(THEME_DEFAULT_MIGRATION_KEY, true);
  }, [isDark]);

  const toggleTheme = useCallback(() => setIsDark((prev) => !prev), []);
  const setDark = useCallback((value: boolean) => setIsDark(value), []);

  return (
    <ThemeContext.Provider value={{ isDark, toggleTheme, setDark }}>
      {children}
    </ThemeContext.Provider>
  );
};

export function useTheme() {
  const ctx = useContext(ThemeContext);
  if (!ctx) throw new Error('useTheme must be used within ThemeProvider');
  return ctx;
}
