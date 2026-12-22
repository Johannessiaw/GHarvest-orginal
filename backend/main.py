from __future__ import annotations

import asyncio
import base64
import csv
import io
import logging
import math
import os
import re
import sqlite3
import time
import uuid
from collections import defaultdict
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Optional

import httpx
from fastapi import FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

try:
    from kasa_speech import (
        synthesize_twi_wav,
        transcribe_audio_bytes,
        warmup_models,
    )

    HAS_KASA_SPEECH = True
except Exception as exc:
    logging.warning("Kasa speech module unavailable: %s", exc)
    HAS_KASA_SPEECH = False

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("gharvest.backend")

APP_NAME = "GHarvest Voice & Marketplace API"
APP_VERSION = "2.1.0"
DB_PATH = os.getenv("GHARVEST_DB_PATH", str(Path(__file__).parent / "GHarvest.db"))
DEMO_MODE = os.getenv("GHARVEST_DEMO_MODE", "true").lower() in {"1", "true", "yes"}
MARKET_DATA_URL = os.getenv("MARKET_DATA_URL", "").strip()
MARKET_DATA_TOKEN = os.getenv("MARKET_DATA_TOKEN", "").strip()

MAX_AUDIO_BYTES = 12 * 1024 * 1024  # 12 MB
MAX_MESSAGES_PER_CONVERSATION = 40
_market_cache: dict[str, tuple[float, dict[str, Any]]] = {}
_market_cache_seconds = 120.0
_rate_buckets: dict[str, list[float]] = defaultdict(list)
http_client: Optional[httpx.AsyncClient] = None


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def normalize_language(lang: Optional[str]) -> str:
    raw = (lang or "en-GH").strip().lower()
    if raw.startswith("tw") or "twi" in raw or "akan" in raw:
        return "tw"
    return "en-GH"


def client_from_header(x_client_id: Optional[str]) -> str:
    cleaned = (x_client_id or "").strip()
    return cleaned if cleaned else "anonymous_client"


async def enforce_rate_limit(client_id: str, bucket: str, max_per_minute: int) -> None:
    now = time.monotonic()
    key = f"{client_id}:{bucket}"
    window = [t for t in _rate_buckets[key] if now - t < 60.0]
    if len(window) >= max_per_minute:
        raise HTTPException(status_code=429, detail="Too many requests. Please pause briefly.")
    window.append(now)
    _rate_buckets[key] = window


# ---------------------------------------------------------------------------
# Ghanaian Agricultural & Geographic Constants
# ---------------------------------------------------------------------------

CROP_ALIASES: dict[str, str] = {
    "tomato": "Tomato",
    "tomatoes": "Tomato",
    "ntoosi": "Tomato",
    "maize": "Maize",
    "corn": "Maize",
    "aburo": "Maize",
    "yam": "Yam",
    "yams": "Yam",
    "bayerɛ": "Yam",
    "bayere": "Yam",
    "cassava": "Cassava",
    "bankye": "Cassava",
    "plantain": "Plantain",
    "plantains": "Plantain",
    "bɔɔdeɛ": "Plantain",
    "boodee": "Plantain",
    "pepper": "Pepper",
    "peppers": "Pepper",
    "mako": "Pepper",
    "onion": "Onion",
    "onions": "Onion",
    "gyeene": "Onion",
    "rice": "Rice",
    "ɛmo": "Rice",
    "emo": "Rice",
    "cowpea": "Cowpea",
    "beans": "Cowpea",
    "adua": "Cowpea",
    "mango": "Mango",
    "mangoes": "Mango",
    "amango": "Mango",
    "cocoa": "Cocoa",
    "kookoo": "Cocoa",
}

CITY_COORDS: dict[str, tuple[float, float]] = {
    "Accra": (5.6037, -0.1870),
    "Kumasi": (6.6885, -1.6244),
    "Techiman": (7.5833, -1.9333),
    "Tamale": (9.4008, -0.8393),
    "Takoradi": (4.8845, -1.7554),
    "Cape Coast": (5.1053, -1.2466),
    "Sunyani": (7.3349, -2.3123),
    "Koforidua": (6.0941, -0.2591),
    "Ho": (6.6008, 0.4713),
    "Wa": (10.0601, -2.5099),
    "Bolgatanga": (10.7856, -0.8514),
    "Kasoa": (5.5345, -0.4168),
    "Ejura": (7.3833, -1.3667),
    "Kintampo": (8.0563, -1.7306),
}


def dist_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a))


# ---------------------------------------------------------------------------
# Database Setup & Seed Data
# ---------------------------------------------------------------------------

def db() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn


def init_db() -> None:
    conn = db()
    try:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS profiles (
                client_id TEXT PRIMARY KEY,
                name TEXT,
                role TEXT,
                phone TEXT,
                email TEXT,
                location TEXT,
                latitude REAL,
                longitude REAL,
                updated_at TEXT
            );
            CREATE TABLE IF NOT EXISTS conversations (
                id TEXT PRIMARY KEY,
                client_id TEXT,
                created_at TEXT,
                updated_at TEXT
            );
            CREATE TABLE IF NOT EXISTS messages (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                conversation_id TEXT,
                role TEXT,
                content TEXT,
                language TEXT,
                created_at TEXT
            );
            CREATE TABLE IF NOT EXISTS listings (
                id TEXT PRIMARY KEY,
                farmer_name TEXT,
                crop TEXT,
                category TEXT,
                description TEXT,
                quantity REAL,
                unit TEXT,
                asking_price REAL,
                market TEXT,
                latitude REAL,
                longitude REAL,
                status TEXT DEFAULT 'active',
                created_at TEXT
            );
            CREATE TABLE IF NOT EXISTS buyers (
                id TEXT PRIMARY KEY,
                name TEXT,
                crops TEXT,
                market TEXT,
                phone TEXT,
                latitude REAL,
                longitude REAL,
                verified INTEGER DEFAULT 1
            );
            CREATE TABLE IF NOT EXISTS transporters (
                id TEXT PRIMARY KEY,
                name TEXT,
                vehicle_type TEXT,
                capacity REAL,
                unit TEXT,
                base_fee REAL,
                per_unit_fee REAL,
                rating REAL,
                phone TEXT,
                verified INTEGER DEFAULT 1
            );
            CREATE TABLE IF NOT EXISTS orders (
                id TEXT PRIMARY KEY,
                listing_id TEXT,
                buyer_client_id TEXT,
                seller_client_id TEXT,
                quantity REAL,
                delivery_location TEXT,
                status TEXT,
                created_at TEXT
            );
            CREATE TABLE IF NOT EXISTS transport_bookings (
                id TEXT PRIMARY KEY,
                order_id TEXT,
                transporter_id TEXT,
                status TEXT,
                origin TEXT,
                destination TEXT,
                produce TEXT,
                quantity REAL,
                created_at TEXT,
                updated_at TEXT
            );
            CREATE TABLE IF NOT EXISTS transport_requests (
                id TEXT PRIMARY KEY,
                client_id TEXT,
                source_type TEXT,
                source_id TEXT,
                origin TEXT,
                destination TEXT,
                produce TEXT,
                quantity REAL,
                unit TEXT,
                pickup_deadline TEXT,
                status TEXT,
                created_at TEXT,
                updated_at TEXT
            );
            """
        )
        # Seed realistic Ghanaian demo data if empty
        existing_listings = conn.execute("SELECT COUNT(*) c FROM listings").fetchone()["c"]
        if existing_listings == 0:
            now = utc_now()
            conn.executemany(
                "INSERT INTO listings(id,farmer_name,crop,category,description,quantity,unit,asking_price,market,latitude,longitude,status,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)",
                [
                    ("lst-01", "Kwame Mensah", "Tomato", "vegetables", "Fresh Techiman tomatoes", 40, "crate", 45.0, "Techiman", 7.5833, -1.9333, "active", now),
                    ("lst-02", "Abena Osei", "Maize", "grains", "Dry white maize", 100, "bag", 220.0, "Ejura", 7.3833, -1.3667, "active", now),
                    ("lst-03", "Kofi Boateng", "Yam", "tubers", "Pona yam tubers", 200, "tuber", 18.0, "Tamale", 9.4008, -0.8393, "active", now),
                    ("lst-04", "Ama Serwaa", "Plantain", "fruits", "Apentu plantain bunches", 60, "bunch", 35.0, "Kumasi", 6.6885, -1.6244, "active", now),
                ],
            )
        existing_buyers = conn.execute("SELECT COUNT(*) c FROM buyers").fetchone()["c"]
        if existing_buyers == 0:
            conn.executemany(
                "INSERT INTO buyers(id,name,crops,market,phone,latitude,longitude,verified) VALUES(?,?,?,?,?,?,?,1)",
                [
                    ("buy-01", "Makola Fresh Mart", "Tomato, Pepper, Onion", "Accra", "0244001122", 5.6037, -0.1870),
                    ("buy-02", "Kumasi Central Aggregators", "Maize, Yam, Plantain", "Kumasi", "0208112233", 6.6885, -1.6244),
                    ("buy-03", "Techiman Wholesale Hub", "Tomato, Maize, Cowpea", "Techiman", "0553224455", 7.5833, -1.9333),
                ],
            )
        existing_transporters = conn.execute("SELECT COUNT(*) c FROM transporters").fetchone()["c"]
        if existing_transporters == 0:
            conn.executemany(
"INSERT INTO transporters(id,name,vehicle_type,capacity,unit,base_fee,per_unit_fee,rating,phone,verified) VALUES(?,?,?,?,?,?,?,?,?,1)",
[
("trn-01", "Yaw Cargo Kia", "Kia Truck", 120, "bag", 150.0, 12.0, 4.9, "0241998877"),
("trn-02", "Issah Aboboyaa Express", "Aboboyaa", 25, "crate", 40.0, 5.0, 4.7, "0542776655"),
("trn-03", "Mensah Logistics", "Pickup", 50, "bag", 90.0, 8.0, 4.8, "0209443322"),
],
)
conn.commit()
finally:
conn.close()

---------------------------------------------------------------------------


Pydantic Models


---------------------------------------------------------------------------

class ProfileRequest(BaseModel):
name: str
role: str = "farmer"
phone: str = ""
email: str = ""
location: str = ""
latitude: Optional[float] = None
longitude: Optional[float] = None
class ChatRequest(BaseModel):
message: str
language: str = "en-GH"
conversation_id: Optional[str] = None
latitude: Optional[float] = None
longitude: Optional[float] = None
class TTSRequest(BaseModel):
text: str
language: str = "en-GH"
mixed: bool = False
dialect: Optional[str] = None
voice: Optional[str] = None
provider: Optional[str] = None
speed: float = 1.12
class ListingRequest(BaseModel):
farmer_name: str
crop: str
category: str = "staples"
description: str = ""
quantity: float = Field(gt=0)
unit: str = "bag"
asking_price: float = Field(gt=0)
market: str = "Accra"
latitude: Optional[float] = None
longitude: Optional[float] = None
class TransportRequestCreation(BaseModel):
source_type: str = "direct"
source_id: str = ""
origin: str = ""
destination: str = ""
produce: str = ""
quantity: float = 1.0
unit: str = "bag"
pickup_deadline: str = ""

---------------------------------------------------------------------------


Conversation & Parsing Helpers


---------------------------------------------------------------------------

def get_profile(client_id: str) -> dict[str, Any]:
conn = db()
try:
row = conn.execute("SELECT * FROM profiles WHERE client_id=?", (client_id,)).fetchone()
return dict(row) if row else {"client_id": client_id}
finally:
conn.close()
def upsert_profile(client_id: str, request: ProfileRequest) -> dict[str, Any]:
now = utc_now()
conn = db()
try:
conn.execute(
"INSERT INTO profiles(client_id,name,role,phone,email,location,latitude,longitude,updated_at) "
"VALUES(?,?,?,?,?,?,?,?,?) "
"ON CONFLICT(client_id) DO UPDATE SET "
"name=excluded.name,role=excluded.role,phone=excluded.phone,email=excluded.email,"
"location=excluded.location,latitude=excluded.latitude,longitude=excluded.longitude,updated_at=excluded.updated_at",
(
client_id,
request.name.strip(),
request.role.strip().lower(),
request.phone.strip(),
request.email.strip(),
request.location.strip(),
request.latitude,
request.longitude,
now,
),
)
conn.commit()
return get_profile(client_id)
finally:
conn.close()
def conversation(conversation_id: Optional[str], client_id: str) -> str:
conn = db()
try:
if conversation_id:
row = conn.execute(
"SELECT id FROM conversations WHERE id=? AND client_id=?",
(conversation_id, client_id),
).fetchone()
if row:
return row["id"]
cid = str(uuid.uuid4())
now = utc_now()
conn.execute(
"INSERT INTO conversations(id,client_id,created_at,updated_at) VALUES(?,?,?,?)",
(cid, client_id, now, now),
)
conn.commit()
return cid
finally:
conn.close()
def save_message(cid: str, role: str, content: str, language: str) -> None:
conn = db()
try:
count = conn.execute(
"SELECT COUNT(*) c FROM messages WHERE conversation_id=?", (cid,)
).fetchone()["c"]
if count >= MAX_MESSAGES_PER_CONVERSATION:
delete_count = max(1, count - MAX_MESSAGES_PER_CONVERSATION + 1)
conn.execute(
"DELETE FROM messages WHERE id IN (SELECT id FROM messages WHERE conversation_id=? ORDER BY id LIMIT ?)",
(cid, delete_count),
)
now = utc_now()
conn.execute(
"INSERT INTO messages(conversation_id,role,content,language,created_at) VALUES(?,?,?,?,?)",
(cid, role, content, language, now),
)
conn.execute("UPDATE conversations SET updated_at=? WHERE id=?", (now, cid))
conn.commit()
finally:
conn.close()
def find_crop(text: str) -> Optional[str]:
value = text.lower()
for alias, canonical in sorted(
CROP_ALIASES.items(), key=lambda item: len(item[0]), reverse=True
):
if re.search(rf"\b{re.escape(alias)}\b", value):
return canonical
return None
def extract_quantity(text: str) -> Optional[float]:
words = text.lower().replace(",", "")
match = re.search(
r"\b(\d+(?:.\d+)?)\s*(?:bags?|sacks?|crates?|boxes?|kg|kgs|kilograms?|tonnes?|tons?|bunches?|units?|tubers?)\b",
words,
)
return float(match.group(1)) if match else None
def extract_locations(text: str) -> list[str]:
lower = text.lower()
found: list[tuple[int, str]] = []
for city in CITY_COORDS:
match = re.search(rf"\b{re.escape(city.lower())}\b", lower)
if match:
found.append((match.start(), city))
return [city for _, city in sorted(found)[:2]]
def intent_scores(text: str) -> list[str]:
s = " ".join(text.lower().split())
intents: list[str] = []
patterns = {
"nav_home": [r"\bhome\b", r"\bfie\b", r"dashboard", r"go back", r"san kɔ"],
"nav_profile": [r"\bprofile\b", r"\baccount\b", r"me ho nsɛm"],
"nav_map": [r"\bmap\b", r"asase mfonyin", r"where am i", r"my location"],
"nav_settings": [r"\bsettings?\b", r"nhyehyɛe", r"language", r"dark mode", r"light mode"],
"greeting": [
r"\bhello\b", r"\bhi\b", r"\bhey\b", r"\bakwaaba\b",
r"good morning", r"good afternoon", r"good evening",
r"meda wo akye", r"ɛte sɛn", r"ete sen",
],
"check_price": [
r"\bprice(?:s)?\b", r"how much", r"cost", r"market", r"\bgua\b",
r"sika", r"boɔ", r"\bbo\b", r"ɛyɛ sɛn", r"eye sen",
],
"find_buyer": [
r"\bbuyer(?:s)?\b", r"who will buy", r"find.*buyer",
r"hwan bɛtɔ", r"adetɔfo", r"ɔbɛtɔ",
],
"list_produce": [
r"sell", r"list my produce", r"create listing", r"publish my harvest",
r"post my produce", r"me pɛ sɛ metɔn", r"mepe se metɔn", r"ma tɔn",
],
"find_transport": [
r"transport", r"truck", r"lorry", r"lɔre", r"delivery", r"vehicle",
r"rider", r"okada", r"aboboyaa", r"akwantuo", r"ɔkɔ", r"ka me",
],
"check_weather": [r"weather", r"rain", r"forecast", r"temperature", r"osu", r"wim tebea"],
"track_order": [r"track.*order", r"order status", r"my orders", r"me orders", r"nhyehyɛe"],
"help": [r"\bhelp\b", r"what can you do", r"wobɛtumi ayɛ dɛn", r"boa me"],
"thanks": [r"\bthank", r"\bmedaase\b", r"meda wo ase"],
"farming_advice": [
r"yellow leaves?", r"pest", r"disease", r"fungus", r"fertili[sz]er",
r"irrigat", r"plant", r"harvest", r"soil", r"manure", r"blight",
r"ɔyare", r"nnɔbae", r"afifide",
],
}
for intent, expressions in patterns.items():
if any(re.search(expr, s) for expr in expressions):
intents.append(intent)
if not intents:
intents.append("general_farming")
if len(intents) > 1 and "greeting" in intents:
intents.remove("greeting")
return intents
def guess_speech_language(text: str, hint: str) -> str:
normalized = (text or "").lower()
twi_markers = (
"ɛ", "ɔ", "wo ho te", "me pɛ", "mepe", "anaa", "nnɔbae",
"akwaaba", "mepa", "meda wo ase", "boɔ", "gua", "lɔre", "fie",
)
if any(marker in normalized for marker in twi_markers):
return "tw"
return normalize_language(hint)
# ---------------------------------------------------------------------------
# Marketplace, Buyer & Transport Search Tools
# ---------------------------------------------------------------------------

def market_demo_search(crop: Optional[str], limit: int = 20) -> dict[str, Any]:
    conn = db()
    try:
        if crop:
            rows = conn.execute(
                "SELECT * FROM listings WHERE status='active' AND lower(crop) LIKE ? ORDER BY asking_price ASC LIMIT ?",
                (f"%{crop.lower()}%", limit),
            ).fetchall()
        else:
            rows = conn.execute(
                "SELECT * FROM listings WHERE status='active' ORDER BY created_at DESC LIMIT ?",
                (limit,),
            ).fetchall()
        return {
            "tool": "market_search",
            "source": "GHarvest marketplace",
            "is_live": False,
            "crop": crop or "all",
            "results": [dict(row) for row in rows],
        }
    finally:
        conn.close()


def market_csv_results(raw: bytes, crop: Optional[str], limit: int) -> list[dict[str, Any]]:
    text = raw.decode("utf-8-sig", errors="replace")
    rows = csv.DictReader(text.splitlines())
    requested = (crop or "").strip().lower()
    results: list[dict[str, Any]] = []
    for row in rows:
        commodity = (row.get("commodity") or row.get("crop") or "").strip()
        if not commodity or (requested and requested not in commodity.lower()):
            continue
        raw_price = (row.get("Price") or row.get("price") or row.get("asking_price") or "").strip()
        try:
            price = float(raw_price.replace(",", ""))
        except ValueError:
            continue
        market = (row.get("Market") or row.get("market") or row.get("district") or "").strip()
        results.append(
            {
                "crop": commodity,
                "asking_price": price,
                "price": price,
                "unit": "reported unit",
                "market": market or "Ghana",
                "region": (row.get("region") or "").strip(),
                "price_date": (row.get("date") or row.get("market_day") or "").strip(),
                "price_type": (row.get("Type") or row.get("type") or "").strip(),
                "source": "Ghana Ministry of Food and Agriculture SRID",
                "source_type": "published_snapshot",
            }
        )
    return results[:limit]


async def market_search(crop: Optional[str], limit: int = 20) -> dict[str, Any]:
    cache_key = f"{(crop or 'all').lower()}:{limit}"
    cached = _market_cache.get(cache_key)
    if cached and time.monotonic() - cached[0] < _market_cache_seconds:
        return {**cached[1], "cached": True}

    if MARKET_DATA_URL and http_client is not None:
        headers = {"Authorization": f"Bearer {MARKET_DATA_TOKEN}"} if MARKET_DATA_TOKEN else {}
        try:
            response = await http_client.get(
                MARKET_DATA_URL,
                params={"crop": crop or "", "limit": limit},
                headers=headers,
                timeout=5,
            )
            response.raise_for_status()
            content_type = response.headers.get("content-type", "").lower()
            if "csv" in content_type or MARKET_DATA_URL.lower().split("?", 1)[0].endswith(".csv"):
                results = market_csv_results(response.content, crop, limit)
            else:
                payload = response.json()
                results = payload.get("results", []) if isinstance(payload, dict) else payload
            if isinstance(results, list):
                result = {
                    "tool": "market_search",
                    "source": "Configured live market feed",
                    "is_live": True,
                    "crop": crop or "all",
                    "results": results[:limit],
                    "updated_at": utc_now(),
                }
                _market_cache[cache_key] = (time.monotonic(), result)
                return result
        except Exception as exc:
            logger.warning("Market feed failed, using local database: %s", exc)

    result = market_demo_search(crop, limit)
    _market_cache[cache_key] = (time.monotonic(), result)
    return result


def buyer_search(
    crop: Optional[str],
    lat: Optional[float] = None,
    lon: Optional[float] = None,
    limit: int = 8,
) -> dict[str, Any]:
    conn = db()
    try:
        rows = conn.execute("SELECT * FROM buyers WHERE verified=1 ORDER BY name").fetchall()
        matches = []
        query = (crop or "").lower()
        for row in rows:
            buyer = dict(row)
            if query and query not in buyer["crops"].lower():
                continue
            buyer["distance_km"] = (
                round(dist_km(lat, lon, buyer["latitude"], buyer["longitude"]), 1)
                if lat is not None and lon is not None
                else None
            )
            matches.append(buyer)
        matches.sort(key=lambda item: item["distance_km"] if item["distance_km"] is not None else 10**9)
        return {
            "tool": "buyer_search",
            "source": "GHarvest buyer directory",
            "buyers": matches[:limit],
        }
    finally:
        conn.close()


def transport_search(
    origin: str = "Local Farm",
    destination: str = "Market",
    produce: str = "Produce",
    quantity: float = 1.0,
) -> dict[str, Any]:
    conn = db()
    try:
        rows = conn.execute("SELECT * FROM transporters WHERE verified=1 ORDER BY rating DESC").fetchall()
        options = []
        for row in rows:
            t = dict(row)
            t["estimated_cost"] = round(
                float(t["base_fee"]) + max(float(quantity), 1.0) * float(t["per_unit_fee"])
            )
            options.append(t)
        return {
            "tool": "transport_search",
            "source": "GHarvest transporter directory",
            "transporters": options[:8],
            "origin": origin,
            "destination": destination,
            "produce": produce,
            "quantity": quantity,
        }
    finally:
        conn.close()


# ---------------------------------------------------------------------------
# Unified AI Navigation & Conversation Brain (Twi + Ghanaian English)
# ---------------------------------------------------------------------------

async def generate_ai_navigation_reply(
    text: str,
    language: str,
    latitude: Optional[float] = None,
    longitude: Optional[float] = None,
) -> dict[str, Any]:
    """
    Resolve user speech/text into:
    1. Clear spoken response (short, natural sentences for fast TTS)
    2. Exact app navigation target (`nav_target`)
    3. Optional UI setting command (`setting_action`)
    """
    is_twi = language == "tw"
    lower = text.lower().strip()
    intents = intent_scores(text)
    primary = intents[0]
    crop = find_crop(text)
    qty = extract_quantity(text) or 1.0
    locs = extract_locations(text)

    nav_target: Optional[str] = None
    setting_action: Optional[dict[str, Any]] = None

    # 1. Direct App & Setting Controls
    if "dark mode" in lower or "night mode" in lower:
        setting_action = {"setting": "theme", "value": True}
        msg = "Mayɛ screen no tuntum." if is_twi else "Switched to dark mode."
        return {"message": msg, "nav_target": None, "setting_action": setting_action, "tool_used": "setting_theme"}

    if "light mode" in lower or "day mode" in lower:
        setting_action = {"setting": "theme", "value": False}
        msg = "Mayɛ screen no hann." if is_twi else "Switched to light mode."
        return {"message": msg, "nav_target": None, "setting_action": setting_action, "tool_used": "setting_theme"}

    if "speak twi" in lower or "switch to twi" in lower or "ka twi" in lower:
        setting_action = {"setting": "language", "value": "tw"}
        return {"message": "Yoo, mɛka Twi ne wo.", "nav_target": None, "setting_action": setting_action, "tool_used": "setting_lang"}

    if "speak english" in lower or "switch to english" in lower or "ka borɔfo" in lower:
        setting_action = {"setting": "language", "value": "en-GH"}
        return {"message": "Okay, I will speak English with you.", "nav_target": None, "setting_action": setting_action, "tool_used": "setting_lang"}

    # 2. Screen Navigation & Task Intents
    if primary == "nav_home":
        nav_target = "home"
        msg = "Meresan akɔ fie. Ka gua anaa lɔre sɛ wopɛ mmoa." if is_twi else "Going back to Home. Say market or transport anytime."

    elif primary == "nav_profile":
        nav_target = "profile"
        msg = "Merebue wo profile ne wo din ho nsɛm." if is_twi else "Opening your profile."

    elif primary == "nav_map":
        nav_target = "map"
        msg = "Merebue map no so ama woahwɛ baabi a wowɔ." if is_twi else "Opening the map to show your area."

    elif primary == "nav_settings":
        nav_target = "settings"
        msg = "Merebue settings." if is_twi else "Opening settings."

    elif primary == "list_produce":
        nav_target = "sell"
        if crop:
            msg = (
                f"Merebue baabi a wobɛtɔn wo {crop} no. Twa foto anaa ka boɔ no."
                if is_twi
                else f"Opening the sell screen for {crop}. Take a photo or tell me your price."
            )
        else:
            msg = (
                "Merebue baabi a wode bɛtɔn wo nnɔbae. Ka nnɔbae no din."
                if is_twi
                else "Opening the sell screen. Tell me what crop you want to sell."
            )

    elif primary == "check_price":
        nav_target = "market"
        market_data = await market_search(crop, limit=3)
        items = market_data.get("results", [])
        if items:
            top = items[0]
            price_val = int(top["asking_price"]) if float(top["asking_price"]).is_integer() else top["asking_price"]
            msg = (
f"Merebue gua no so. {top['crop']} boɔ yɛ Ghana cedis {price_val} wɔ {top['market']}."
if is_twi
else f"Opening the market. {top['crop']} is {price_val} cedis per {top.get('unit', 'unit')} in {top['market']}."
)
else:
msg = (
"Merebue gua no so ama woahwɛ nnɔbae boɔ."
if is_twi
else "Opening the market so you can check crop prices."
)
elif primary == "find_buyer":
nav_target = "market"
buyers_data = buyer_search(crop, latitude, longitude, limit=3)
buyers = buyers_data.get("buyers", [])
if buyers:
first = buyers[0]
msg = (
f"Merebue gua no so. {first['name']} a ɔwɔ {first['market']} tɔ {first['crops']}."
if is_twi
else f"Opening the market. {first['name']} in {first['market']} is buying {first['crops']}."
)
else:
msg = (
"Merebue gua no so ama woanya atɔfoɔ."
if is_twi
else "Opening the market to find buyers for your harvest."
)
elif primary == "find_transport":
nav_target = "transport"
origin = locs[0] if len(locs) >= 1 else "your farm"
dest = locs[1] if len(locs) >= 2 else "the market"
tdata = transport_search(origin, dest, crop or "Produce", qty)
drivers = tdata.get("transporters", [])
if drivers:
d = drivers[0]
msg = (
f"Merebue akwantuo faako. {d['name']} wɔ {d['vehicle_type']} a ɛbɛtumi afa wo nneɛma."
if is_twi
else f"Opening transport. {d['name']} has a {d['vehicle_type']} available starting around {d['estimated_cost']} cedis."
)
else:
msg = (
"Merebue akwantuo faako ama woanya lɔre anaa okada."
if is_twi
else "Opening transport so we can find a truck or rider."
)
elif primary == "track_order":
nav_target = "orders"
msg = "Merebue wo nhyehyɛe ne orders." if is_twi else "Opening your orders."
elif primary == "check_weather":
nav_target = "home"
city = locs[0] if locs else "your area"
msg = (
f"Merebue fie ha ama woahwɛ wim tebea wɔ {city}."
if is_twi
else f"Showing the weather forecast on your home screen for {city}."
)
elif primary == "farming_advice":
msg = (
"Hwɛ ahaban no ase sɛ mmoawa wɔ hɔ anaa. Wobɛtumi atwa mfuw no foto wɔ fie ha ama Kofi ahwɛ."
if is_twi
else "Check under the leaves for pests and avoid watering late at night. You can also tap the camera on Home to show me a plant photo."
)
elif primary == "greeting":
msg = (
"Akwaaba! Ka sɛ bue gua, hwehwɛ lɔre, anaa tɔn nnɔbae na mɛboa wo."
if is_twi
else "Welcome to GHarvest! Say open market, sell produce, or find transport and I will take you there."
)
elif primary == "thanks":
msg = "Medaase nso. Ka biribiara a wohia." if is_twi else "You are welcome. Tell me what you need next."
else:
msg = (
"Mete wo. Ka sɛ bue gua, tɔn nnɔbae, hwehwɛ lɔre, anaa kɔ fie."
if is_twi
else "I am listening. You can say open market, sell crops, find transport, or go home."
)
return {
"message": msg,
"nav_target": nav_target,
"setting_action": setting_action,
"tool_used": primary,
}

---------------------------------------------------------------------------


Speech Helpers (ASR + TTS)


---------------------------------------------------------------------------

async def transcribe(
audio: bytes,
language: str,
filename: str,
audio_format: str,
) -> tuple[str, str, str]:
if not audio:
raise HTTPException(status_code=422, detail="The audio recording is empty.")
if len(audio) > MAX_AUDIO_BYTES:
raise HTTPException(status_code=413, detail="Audio file is too large.")
if audio_format.lower() not in {"wav", "mp3", "m4a", "aac", "webm", "ogg"}:
raise HTTPException(status_code=415, detail="Unsupported audio format.")
if not HAS_KASA_SPEECH:
raise HTTPException(status_code=503, detail="Local Kasa ASR model is not loaded.")
hint = normalize_language(language)
try:
transcript = await asyncio.to_thread(transcribe_audio_bytes, audio, filename)
except Exception as exc:
logger.exception("Kasa speech recognition failed")
raise HTTPException(status_code=503, detail="Speech recognition failed.") from exc
if not transcript.strip():
raise HTTPException(status_code=422, detail="I could not hear any speech. Please speak again.")
return transcript.strip(), "local_asr", guess_speech_language(transcript, hint)
async def synthesize(
text: str,
language: str,
mixed: bool = False,
dialect: Optional[str] = None,
voice: Optional[str] = None,
provider: Optional[str] = None,
speed: float = 1.12,
) -> tuple[bytes, str]:
del mixed, dialect, voice, provider
cleaned = text.strip()
if not cleaned:
raise HTTPException(status_code=422, detail="Text to speak cannot be empty.")
if len(cleaned) > 4000:
raise HTTPException(status_code=413, detail="Text to speak is too long.")
if not HAS_KASA_SPEECH:
raise HTTPException(status_code=503, detail="Local Kasa TTS model is not loaded.")
try:
audio = await asyncio.to_thread(synthesize_twi_wav, cleaned, speed)
except Exception as exc:
logger.exception("Kasa speech synthesis failed")
raise HTTPException(status_code=503, detail="Speech synthesis failed.") from exc
if not audio.startswith(b"RIFF"):
raise HTTPException(status_code=502, detail="Speech synthesis returned invalid WAV audio.")
return audio, "local_ghana_tts"

---------------------------------------------------------------------------


FastAPI Lifespan & App Setup


---------------------------------------------------------------------------

@asynccontextmanager
async def lifespan(app: FastAPI):
global http_client
init_db()
http_client = httpx.AsyncClient()
if HAS_KASA_SPEECH:
logger.info("Warming up Kasa ASR & TTS ONNX models...")
await asyncio.to_thread(warmup_models)
logger.info("Kasa ASR & TTS models ready.")
yield
if http_client is not None:
await http_client.aclose()
app = FastAPI(title=APP_NAME, version=APP_VERSION, lifespan=lifespan)
app.add_middleware(
CORSMiddleware,
allow_origins=[""],
allow_credentials=True,
allow_methods=[""],
allow_headers=["*"],
)

---------------------------------------------------------------------------


API Endpoints


---------------------------------------------------------------------------

@app.get("/")
async def root() -> dict[str, str]:
return {"name": APP_NAME, "version": APP_VERSION, "status": "running"}
@app.get("/health")
async def health() -> dict[str, Any]:
return {
"status": "ok",
"service": APP_NAME,
"version": APP_VERSION,
"capabilities": ["voice", "tts", "asr", "navigation", "marketplace"],
"speech_models_available": HAS_KASA_SPEECH,
}
@app.post("/api/v1/ai/chat")
async def chat(
request: ChatRequest,
x_client_id: Optional[str] = Header(None),
) -> dict[str, Any]:
client_id = client_from_header(x_client_id)
await enforce_rate_limit(client_id, "chat", 40)
lang = normalize_language(request.language)
cid = conversation(request.conversation_id, client_id)
save_message(cid, "user", request.message, lang)
ai_out = await generate_ai_navigation_reply(
request.message,
lang,
latitude=request.latitude,
longitude=request.longitude,
)
save_message(cid, "assistant", ai_out["message"], lang)
return {
"conversation_id": cid,
"message": ai_out["message"],
"language": lang,
"nav_target": ai_out["nav_target"],
"setting_action": ai_out["setting_action"],
"tool_used": ai_out["tool_used"],
"data_quality": "live_navigation",
}
@app.post("/api/v1/ai/voice")
async def voice(
audio: UploadFile = File(...),
language: str = Form("en-GH"),
conversation_id: Optional[str] = Form(None),
include_tts: bool = Form(True),
latitude: Optional[float] = Form(None),
longitude: Optional[float] = Form(None),
x_client_id: Optional[str] = Header(None),
) -> dict[str, Any]:
"""Single-pass Voice Endpoint: ASR -> AI Intent & Navigation -> Inline TTS WAV."""
client_id = client_from_header(x_client_id)
await enforce_rate_limit(client_id, "voice", 30)
data = await audio.read(MAX_AUDIO_BYTES + 1)
filename = audio.filename or "recording.wav"
audio_format = Path(filename).suffix.lower().lstrip(".")
if audio_format not in {"wav", "mp3", "m4a", "aac", "webm", "ogg"}:
audio_format = {
"audio/wav": "wav",
"audio/mpeg": "mp3",
"audio/mp4": "m4a",
"audio/aac": "aac",
"audio/webm": "webm",
"audio/ogg": "ogg",
}.get((audio.content_type or "").split(";")[0].lower(), "")
if not audio_format:
raise HTTPException(status_code=415, detail="The recording format is not supported.")
transcript, speech_provider, detected_language = await transcribe(
data,
language,
filename,
audio_format,
)
cid = conversation(conversation_id, client_id)
save_message(cid, "user", transcript, detected_language)
ai_out = await generate_ai_navigation_reply(
transcript,
detected_language,
latitude=latitude,
longitude=longitude,
)
reply_text = ai_out["message"]
save_message(cid, "assistant", reply_text, detected_language)
audio_b64: Optional[str] = None
if include_tts and HAS_KASA_SPEECH:
try:
wav_bytes, _ = await synthesize(reply_text, detected_language, speed=1.12)
audio_b64 = base64.b64encode(wav_bytes).decode("ascii")
except Exception as exc:
logger.warning("Inline TTS failed, client will fallback: %s", exc)
return {
"transcript": transcript,
"speech_provider": speech_provider,
"detected_language": detected_language,
"nav_target": ai_out["nav_target"],
"setting_action": ai_out["setting_action"],
"audio_base64": audio_b64,
"ai": {
"conversation_id": cid,
"message": reply_text,
"language": detected_language,
"nav_target": ai_out["nav_target"],
"setting_action": ai_out["setting_action"],
"tool_used": ai_out["tool_used"],
"data_quality": "voice_navigation",
},
}
@app.post("/api/v1/ai/tts")
async def tts(
request: TTSRequest,
x_client_id: Optional[str] = Header(None),
) -> dict[str, str]:
client_id = client_from_header(x_client_id)
await enforce_rate_limit(client_id, "tts", 40)
audio, provider = await synthesize(
request.text,
request.language,
mixed=request.mixed,
dialect=request.dialect,
voice=request.voice,
provider=request.provider,
speed=request.speed,
)
return {
"audio_base64": base64.b64encode(audio).decode("ascii"),
"provider": provider,
"language": normalize_language(request.language),
"mime_type": "audio/wav",
}
@app.get("/api/v1/produce/listings")
async def get_listings(crop: Optional[str] = None, limit: int = 20) -> dict[str, Any]:
return await market_search(crop, limit=limit)
@app.post("/api/v1/produce/listings")
async def create_listing(request: ListingRequest) -> dict[str, Any]:
conn = db()
try:
lid = f"lst-{uuid.uuid4().hex[:8]}"
now = utc_now()
conn.execute(
"INSERT INTO listings(id,farmer_name,crop,category,description,quantity,unit,asking_price,market,latitude,longitude,status,created_at) "
"VALUES(?,?,?,?,?,?,?,?,?,?,?,'active',?)",
(
lid,
request.farmer_name.strip(),
request.crop.strip(),
request.category.strip(),
request.description.strip(),
request.quantity,
request.unit.strip(),
request.asking_price,
request.market.strip(),
request.latitude,
request.longitude,
now,
),
)
conn.commit()
return {"ok": True, "id": lid, "status": "active"}
finally:
conn.close()
@app.get("/api/v1/orders")
async def get_orders(x_client_id: Optional[str] = Header(None)) -> dict[str, Any]:
client_id = client_from_header(x_client_id)
conn = db()
try:
rows = conn.execute(
"SELECT * FROM orders WHERE buyer_client_id=? OR seller_client_id=? ORDER BY created_at DESC",
(client_id, client_id),
).fetchall()
return {"orders": [dict(r) for r in rows]}
finally:
conn.close()
