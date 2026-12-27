import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { readStorage, writeStorage } from '../lib/storage';

const THEME_KEY = 'gharvest_theme_dark';

interface ThemeContextValue {
  isDark: boolean;
  toggleTheme: () => void;
  setDark: (value: boolean) => void;
}

const ThemeContext = createContext<ThemeContextValue | null>(null);

export const ThemeProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [isDark, setIsDark] = useState<boolean>(() => readStorage<boolean>(THEME_KEY, false));

  useEffect(() => {
    document.documentElement.classList.toggle('dark', isDark);
    writeStorage(THEME_KEY, isDark);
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
