/**
 * Browser-safe LocalStateStore shim for ai,asr,tts/src/ai/persistence.ts.
 *
 * Keeps Kofi's memory, farm notebook, notifications, price tracker, and
 * learning progress saved locally in window.localStorage with zero Node.js
 * filesystem dependencies and zero external APIs.
 */

export interface PersistedState {
  version: number;
  savedAt: string;
  memory?: Record<string, unknown>;
  farmTools?: Record<string, unknown>;
  notifications?: Record<string, unknown>;
  prices?: Record<string, unknown>;
  kidProgress?: Record<string, unknown>;
}

const STORAGE_KEY = 'gharvest_kofi_ai_state_v1';

export class LocalStateStore {
  private readonly enabled: boolean;
  private state: PersistedState;
  private saveTimer: number | null = null;
  private readonly exporters = new Map<
    keyof Omit<PersistedState, 'version' | 'savedAt'>,
    () => Record<string, unknown>
  >();

  constructor(_customDir?: string) {
    this.enabled = typeof window !== 'undefined' && typeof window.localStorage !== 'undefined';
    this.state = this.loadFromStorage();
  }

  private loadFromStorage(): PersistedState {
    if (!this.enabled) {
      return { version: 1, savedAt: new Date().toISOString() };
    }
    try {
      const raw = window.localStorage.getItem(STORAGE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw) as Partial<PersistedState>;
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
          return {
            version: typeof parsed.version === 'number' ? parsed.version : 1,
            savedAt: typeof parsed.savedAt === 'string' ? parsed.savedAt : new Date().toISOString(),
            memory: parsed.memory && typeof parsed.memory === 'object' ? parsed.memory : undefined,
            farmTools: parsed.farmTools && typeof parsed.farmTools === 'object' ? parsed.farmTools : undefined,
            notifications:
              parsed.notifications && typeof parsed.notifications === 'object'
                ? parsed.notifications
                : undefined,
            prices: parsed.prices && typeof parsed.prices === 'object' ? parsed.prices : undefined,
            kidProgress:
              parsed.kidProgress && typeof parsed.kidProgress === 'object'
                ? parsed.kidProgress
                : undefined,
          };
        }
      }
    } catch {
      // Ignore corrupt local state and start fresh
    }
    return { version: 1, savedAt: new Date().toISOString() };
  }

  getSection<T>(section: keyof Omit<PersistedState, 'version' | 'savedAt'>): T | undefined {
    return this.state[section] as T | undefined;
  }

  registerExporter(
    section: keyof Omit<PersistedState, 'version' | 'savedAt'>,
    exporter: () => Record<string, unknown>
  ): void {
    this.exporters.set(section, exporter);
  }

  markDirty(): void {
    this.scheduleSave();
  }

  setSection(
    section: keyof Omit<PersistedState, 'version' | 'savedAt'>,
    value: Record<string, unknown>
  ): void {
    this.state[section] = value;
    this.scheduleSave();
  }

  scheduleSave(): void {
    if (!this.enabled || this.saveTimer !== null) return;
    this.saveTimer = window.setTimeout(() => {
      this.saveTimer = null;
      this.flushSync();
    }, 150);
  }

  flushSync(): void {
    if (!this.enabled) return;
    if (this.saveTimer !== null) {
      window.clearTimeout(this.saveTimer);
      this.saveTimer = null;
    }
    try {
      for (const [section, exporter] of this.exporters.entries()) {
        this.state[section] = exporter();
      }
      this.state.savedAt = new Date().toISOString();
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(this.state));
    } catch {
      // Storage full or unavailable
    }
  }

  get filePath(): string {
    return `localStorage:${STORAGE_KEY}`;
  }

  get isEnabled(): boolean {
    return this.enabled;
  }
}
