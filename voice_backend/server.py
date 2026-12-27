from __future__ import annotations

import asyncio
import base64
import json
from contextlib import asynccontextmanager
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from pydantic import BaseModel

from .ai import KofiConversationEngine
from .asr import KasaASREngine
from .tts import KasaTTSEngine

asr = KasaASREngine()
ai = KofiConversationEngine()
tts = KasaTTSEngine()


@asynccontextmanager
async def lifespan(app: FastAPI):
    await asyncio.gather(asyncio.to_thread(asr.warmup), asyncio.to_thread(tts.warmup))
    yield


app = FastAPI(title="GHarvest Voice AI", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


class ChatIn(BaseModel):
    message: str
    session_id: str = "default"
    language: str | None = None


@app.get("/health")
async def health():
    return {"status": "ok", "asr": asr.repo_id, "tts": tts.repo_id}


@app.post("/api/v1/chat")
async def chat(body: ChatIn):
    act = ai.respond(body.message, session_id=body.session_id, language_hint=body.language)
    wav = await asyncio.to_thread(tts.synthesize, act.spoken_reply)
    return {
        "reply": act.spoken_reply,
        "language": act.language,
        "intent": act.intent,
        "nav_target": act.nav_target,
        "slots": act.slots,
        "audio_base64": base64.b64encode(wav).decode("ascii"),
    }


@app.websocket("/ws/live-voice")
async def live_voice(ws: WebSocket):
    await ws.accept()
    lang = "en-GH"
    try:
        while True:
            msg = json.loads(await ws.receive_text())
            if msg.get("type") == "config":
                lang = msg.get("language", lang)
                continue
            if msg.get("type") == "audio_turn":
                raw = base64.b64decode(msg.get("audio_base64", ""))
                fmt = msg.get("format", "webm")
                transcript = await asyncio.to_thread(asr.transcribe, raw, f"turn.{fmt}", lang)
                await ws.send_json({"type": "transcript", "text": transcript, "language": lang})
                act = ai.respond(transcript, language_hint=lang)
                lang = act.language
                await ws.send_json({
                    "type": "ai_action",
                    "reply": act.spoken_reply,
                    "language": act.language,
                    "intent": act.intent,
                    "nav_target": act.nav_target,
                    "slots": act.slots,
                })
                wav = await asyncio.to_thread(tts.synthesize, act.spoken_reply)
                await ws.send_json({"type": "audio_chunk", "audio_base64": base64.b64encode(wav).decode("ascii")})
                await ws.send_json({"type": "turn_complete"})
    except WebSocketDisconnect:
        pass


@app.get("/", response_class=HTMLResponse)
async def ui():
    return HTMLResponse("""<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>Kofi Live Voice Tester</title></head>
<body style="font-family:sans-serif;background:#0f172a;color:#f8fafc;padding:24px;max-width:480px;margin:auto;">
  <h2>Kofi Live Voice Tester</h2>
  <div id="screen" style="padding:20px;background:#1e293b;border-radius:16px;margin-bottom:16px;font-size:18px;">
    🏡 Current Screen: <b>HOME</b>
  </div>
  <button id="btn" onclick="toggle()" style="width:100%;padding:16px;border-radius:999px;border:none;background:#10b981;color:#052e16;font-size:18px;font-weight:bold;cursor:pointer;">
    🎙️ Tap to Speak
  </button>
  <pre id="log" style="background:#020617;padding:12px;border-radius:12px;margin-top:16px;white-space:pre-wrap;min-height:140px;"></pre>
  <script>
    const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
    const ws = new WebSocket(`${proto}//${location.host}/ws/live-voice`);
    let rec, chunks = [], recording = false;
    const log = (t) => document.getElementById('log').textContent += t + '\\n';
    ws.onmessage = (e) => {
      const m = JSON.parse(e.data);
      if (m.type === 'transcript') log('You (ASR): ' + m.text);
      if (m.type === 'ai_action') {
        log('Kofi (AI): ' + m.reply);
        if (m.nav_target) {
          document.getElementById('screen').innerHTML = '🚀 Navigated to: <b>' + m.nav_target.toUpperCase() + '</b> ' + JSON.stringify(m.slots);
        }
      }
      if (m.type === 'audio_chunk') new Audio('data:audio/wav;base64,' + m.audio_base64).play();
    };
    async function toggle() {
      const btn = document.getElementById('btn');
      if (!recording) {
        const stream = await navigator.mediaDevices.getUserMedia({audio: true});
        chunks = [];
        rec = new MediaRecorder(stream);
        rec.ondataavailable = (e) => chunks.push(e.data);
        rec.onstop = () => {
          stream.getTracks().forEach(t => t.stop());
          const r = new FileReader();
          r.onloadend = () => ws.send(JSON.stringify({type: 'audio_turn', format: 'webm', audio_base64: r.result.split(',')[1]}));
          r.readAsDataURL(new Blob(chunks, {type: 'audio/webm'}));
        };
        rec.start();
        recording = true;
        btn.textContent = '🔴 Recording... Tap to Send';
        btn.style.background = '#ef4444';
      } else {
        rec.stop();
        recording = false;
        btn.textContent = '🎙️ Tap to Speak';
        btn.style.background = '#10b981';
      }
    }
  </script>
</body>
</html>""")
