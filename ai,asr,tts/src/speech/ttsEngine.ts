import { pythonSpeechWorker } from "./pythonWorker.js";

export class KasaTTSEngine {
  repoId: string;

  constructor(repoId?: string) {
    this.repoId =
      repoId || process.env.KASA_TTS_REPO || "Johannes2020/kasaTTS-mobile";
  }

  get available(): boolean {
    return pythonSpeechWorker.connected;
  }

  get status(): "unavailable" | "available" | "ready" {
    return pythonSpeechWorker.ttsStatus;
  }

  warmup(): Promise<unknown> {
    return pythonSpeechWorker.request("warmup_tts", {}, 900_000);
  }

  async reload(repoId = process.env.KASA_TTS_REPO || this.repoId): Promise<unknown> {
    const result = await pythonSpeechWorker.request("reload", { tts_repo: repoId }, 900_000);
    this.repoId = repoId;
    return result;
  }

  async synthesize(text: string): Promise<Buffer> {
    const encodedAudio = await pythonSpeechWorker.request<string>("synthesize", {
      text,
    });
    return Buffer.from(encodedAudio, "base64");
  }
}
