from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Any


@dataclass
class AIAction:
    spoken_reply: str
    language: str
    intent: str
    nav_target: str | None = None
    slots: dict[str, Any] = field(default_factory=dict)


class KofiConversationEngine:
    TWI_WORDS = {
        "akwaaba", "me", "pɛ", "metɔn", "tɔn", "gua", "lɔre", "fie",
        "ntoosi", "aburo", "bankye", "bayerɛ", "boɔ", "kɔ",
    }
    CROPS = {
        "tomato": "Tomato", "tomatoes": "Tomato", "ntoosi": "Tomato",
        "maize": "Maize", "corn": "Maize", "aburo": "Maize",
        "cassava": "Cassava", "bankye": "Cassava",
        "yam": "Yam", "yams": "Yam", "bayerɛ": "Yam",
        "plantain": "Plantain", "borɔdeɛ": "Plantain",
    }
    PHONETIC_FIXES = {
        "me town": "metɔn",
        "may town": "metɔn",
        "to my talk": "tomato",
        "to my toe": "tomato",
        "kwɔ aba": "akwaaba",
        "gua no": "gua",
        "lorry": "lɔre",
    }

    def detect_language(self, text: str, hint: str | None = None) -> str:
        tokens = set(re.findall(r"[a-zɛɔ]+", text.lower()))
        if any(c in text.lower() for c in ("ɛ", "ɔ")) or len(tokens & self.TWI_WORDS) >= 1:
            return "tw"
        return hint if hint in {"tw", "en-GH"} else "en-GH"

    def respond(self, text: str, session_id: str = "default", language_hint: str | None = None) -> AIAction:
        clean = (text or "").strip()
        low = clean.lower()
        for wrong, right in self.PHONETIC_FIXES.items():
            low = low.replace(wrong, right)

        lang = self.detect_language(low, language_hint)

        if not clean:
            reply = "Mante wo yie. Mesrɛ wo san ka bio." if lang == "tw" else "I did not hear you clearly. Please speak again."
            return AIAction(spoken_reply=reply, language=lang, intent="retry")

        slots: dict[str, Any] = {}
        for k, v in self.CROPS.items():
            if k in low:
                slots["crop"] = v
                break
        nums = re.findall(r"\b\d+(?:\.\d+)?\b", low)
        if nums:
            slots["quantity"] = float(nums[0]) if "." in nums[0] else int(nums[0])

        if any(w in low for w in ("market", "gua", "price", "boɔ", "buy")):
            reply = "Merebue gua no so ama woahwɛ nnɔbae boɔ." if lang == "tw" else "Opening the market so you can check crop prices."
            return AIAction(spoken_reply=reply, language=lang, intent="check_market", nav_target="market", slots=slots)

        if any(w in low for w in ("sell", "tɔn", "metɔn", "harvest")):
            reply = "Yɛrekɔ baabi a wotɔn nnɔbae. Ka nnɔbae no ne ne dodoɔ." if lang == "tw" else "Opening the sell screen. Tell me your crop and quantity."
            return AIAction(spoken_reply=reply, language=lang, intent="sell_crop", nav_target="sell", slots=slots)

        if any(w in low for w in ("transport", "truck", "lɔre", "rider", "okada", "aboboyaa")):
            reply = "Merehwehwɛ lɔre a ɛbɛn wo ama wo." if lang == "tw" else "Opening transport to find drivers near you."
            return AIAction(spoken_reply=reply, language=lang, intent="find_transport", nav_target="transport", slots=slots)

        if any(w in low for w in ("map", "location", "where", "hefa")):
            reply = "Merebue asase mfonini no." if lang == "tw" else "Opening the map explorer."
            return AIAction(spoken_reply=reply, language=lang, intent="open_map", nav_target="map", slots=slots)

        if any(w in low for w in ("home", "fie", "back", "start")):
            reply = "Yɛresan akɔ fie." if lang == "tw" else "Going back to the home screen."
            return AIAction(spoken_reply=reply, language=lang, intent="go_home", nav_target="home", slots=slots)

        reply = (
            "Mete wo. Ka sɛ bue gua, tɔn nnɔbae, hwehwɛ lɔre, anaa kɔ fie."
            if lang == "tw"
            else "I am listening. Say open market, sell crops, find transport, or go home."
        )
        return AIAction(spoken_reply=reply, language=lang, intent="help", slots=slots)
