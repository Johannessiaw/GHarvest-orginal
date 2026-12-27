// Minimal type declarations only for ai,asr,tts/src/ai/persistence.ts during `tsc --noEmit`.
// At Vite dev/build time, persistence.ts is replaced by src/lib/browserPersistence.ts.

declare module 'node:fs' {
  const fs: Record<string, any>;
  export default fs;
}

declare module 'node:path' {
  const path: Record<string, any>;
  export default path;
}

declare namespace NodeJS {
  type Timeout = any;
}

declare const process: {
  env: Record<string, string | undefined>;
  pid: number;
  cwd: () => string;
};
