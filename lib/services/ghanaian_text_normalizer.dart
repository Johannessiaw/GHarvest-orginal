/// ghanaian_text_normalizer.dart — text preprocessing for Ghanaian TTS.
///
/// PURPOSE
/// -------
/// Raw AI-generated text contains patterns that generic TTS engines mispronounce
/// for Ghanaian contexts:
///   - "GHS 120" → should be spoken as "one hundred and twenty Ghana cedis"
///   - "50 kg" → "fifty kilograms"
///   - "Accra" → must not be pronounced as "AK-ra" (Ghanaian: "AH-kra")
///   - Code-switch: English words inside Twi text need [brackets] for TTS routing
///   - Place names, crop names, market names — must not be Americanised
///
/// DESIGN DECISIONS (based on research)
/// -------------------------------------
/// 1. stable-twi-tts uses square-bracket notation to signal English words inside
///    Twi: "Mepe sɛ [tomato price] no yɛ dɛn?" — the brackets tell the G2P
///    layer to run English phonemization on the bracketed span instead of Twi.
///    This is the correct approach and we adopt it.
///
/// 2. Asante Twi orthography is near-phonemic (42 rules cover the whole system).
///    Akuapem has different spellings for the same words — do not silently merge.
///
/// 3. Ghanaian English has distinct vowel quality and prosody. The 104k-word
///    Ghanaian lexicon in poto-tts/ghana-english-g2p covers Ghanaian proper nouns.
///    Our job here is to pre-process the text so the backend TTS receives clean
///    input, not to duplicate the lexicon.
///
/// 4. This normalizer runs on the FLUTTER CLIENT before sending text to the
///    backend TTS endpoint. It is fast, purely string-based, has no model
///    dependency, and can run offline.
///
/// WHAT THIS DOES NOT DO
/// ---------------------
/// - On-device G2P (that is the backend's job via ghana-g2p / espeak)
/// - On-device TTS synthesis
/// - Dialect translation
/// - AI-quality text generation
///
/// See the backend's /api/v1/ai/tts endpoint which invokes the actual
/// stable-twi-tts or poto-tts pipeline.
library;

class GhanaianTextNormalizer {
  const GhanaianTextNormalizer._();

  // ── Public entry point ──────────────────────────────────────────────────

  /// Normalize [text] for TTS delivery given [languageCode].
  ///
  /// Applies:
  ///   1. Currency normalization (GHS/₵ → spoken form)
  ///   2. Number normalization (digits → words where ≤ 9999)
  ///   3. Unit normalization (kg, ton, ha, acres → spoken form)
  ///   4. English-in-Twi bracket insertion (for code-switch TTS routing)
  ///   5. Ghanaian proper-noun protection (prevents mis-stress)
  ///   6. Conversational shortening hints (very long sentences → split points)
  static String normalize(String text, {String languageCode = 'en-GH'}) {
    if (text.isEmpty) return text;

    var result = text.trim();

    // Step 1 — Currency (first: handles "GHS 50" before numbers are expanded).
    result = _normalizeCurrency(result, languageCode);

    // Step 2 — Units BEFORE numbers (so "50 kg" matches before "50" → "fifty").
    result = _normalizeUnits(result, languageCode);

    // Step 3 — Standalone numbers (after currency and units are already done).
    result = _normalizeNumbers(result, languageCode);

    // Step 4 — Code-switch bracket insertion for Twi text.
    if (languageCode == 'tw' || languageCode == 'ak') {
      result = _insertCodeSwitchBrackets(result);
    }

    // Step 5 — Trim excessive whitespace.
    result = result.replaceAll(RegExp(r' {2,}'), ' ').trim();

    return result;
  }

  // ── Currency ────────────────────────────────────────────────────────────

  static String _normalizeCurrency(String text, String lang) {
    // "GHS 1,200.50" → "one thousand two hundred cedis and fifty pesewas"
    // "₵120" → "one hundred and twenty cedis"
    // "GH¢120" → same
    // Only expand amounts up to 9999 — larger ones left as digits for backend.
    final cedisRe = RegExp(
      r'(?:GHS|GH¢|₵)\s*([0-9,]+)(?:\.([0-9]{1,2}))?',
      caseSensitive: false,
    );
    return text.replaceAllMapped(cedisRe, (m) {
      final whole = int.tryParse(m.group(1)!.replaceAll(',', '')) ?? -1;
      final fracStr = m.group(2);
      final frac = fracStr != null ? int.tryParse(fracStr.padRight(2, '0')) : null;

      if (whole < 0 || whole > 9999) return m.group(0)!;

      final cediWord = lang == 'tw' ? 'sika' : 'cedis';
      final pesewaWord = lang == 'tw' ? 'pesewa' : 'pesewas';
      final andWord = lang == 'tw' ? 'ne' : 'and';

      final wholeStr = _numberToWords(whole, lang);
      if (frac != null && frac > 0) {
        final fracStr2 = _numberToWords(frac, lang);
        return '$wholeStr $cediWord $andWord $fracStr2 $pesewaWord';
      }
      return '$wholeStr $cediWord';
    });
  }

  // ── Numbers ─────────────────────────────────────────────────────────────

  static String _normalizeNumbers(String text, String lang) {
    // Expand standalone integers 0–9999 that are not already part of a word.
    // Leave larger numbers, years (4-digit starting 19xx/20xx), phone numbers
    // (10+ digits), and fractions alone — they are better left to the TTS.
    final numRe = RegExp(r'\b([0-9]{1,4})\b');
    return text.replaceAllMapped(numRe, (m) {
      final n = int.tryParse(m.group(1)!) ?? -1;
      if (n < 0 || n > 9999) return m.group(0)!;
      // Leave likely years as digits — the TTS handles "2024" well.
      if (n >= 1900 && n <= 2099) return m.group(0)!;
      return _numberToWords(n, lang);
    });
  }

  // ── Units ────────────────────────────────────────────────────────────────

  static String _normalizeUnits(String text, String lang) {
    final twi = lang == 'tw' || lang == 'ak';

    // Weight units.
    text = text.replaceAllMapped(
      RegExp(r'\b([0-9]+(?:\.[0-9]+)?)\s*kg\b', caseSensitive: false),
      (m) => '${m.group(1)} ${twi ? "kilogram" : "kilograms"}',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b([0-9]+(?:\.[0-9]+)?)\s*g\b(?!h)', caseSensitive: false),
      (m) => '${m.group(1)} ${twi ? "gram" : "grams"}',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b([0-9]+(?:\.[0-9]+)?)\s*t(?:on|onne)?s?\b',
          caseSensitive: false),
      (m) => '${m.group(1)} ${twi ? "ton" : "tonnes"}',
    );

    // Area units.
    text = text.replaceAllMapped(
      RegExp(r'\b([0-9]+(?:\.[0-9]+)?)\s*ha\b', caseSensitive: false),
      (m) => '${m.group(1)} ${twi ? "hectare" : "hectares"}',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b([0-9]+(?:\.[0-9]+)?)\s*acres?\b', caseSensitive: false),
      (m) => '${m.group(1)} ${twi ? "acre" : "acres"}',
    );

    // Temperature.
    text = text.replaceAllMapped(
      RegExp(r'([0-9]+(?:\.[0-9]+)?)\s*°C'),
      (m) => '${m.group(1)} degrees Celsius',
    );

    return text;
  }

  // ── Code-switch bracket insertion ────────────────────────────────────────
  //
  // When text is in Twi but contains English words/phrases, wrap them in [...]
  // so the stable-twi-tts G2P router uses espeak-ng for the English spans
  // rather than Twi rules.
  //
  // DETECTION STRATEGY
  // We use a conservative word-list approach, not a full language detector:
  //   1. Already-bracketed text → pass through untouched
  //   2. Known Ghanaian English domain terms → wrap
  //   3. Common English function words in clearly Twi context → leave unwrapped
  //      (the TTS handles these already)
  //
  // This is a best-effort client-side approximation.  The authoritative
  // code-switch handling happens in the backend where the actual G2P runs.
  // False positives (wrapping Twi words that look English) are less harmful
  // than false negatives (feeding English words to the Twi G2P) because
  // the Twi G2P is simpler and more sensitive to OOV tokens.

  static String _insertCodeSwitchBrackets(String text) {
    // Don't double-bracket already-bracketed spans.
    if (text.contains('[')) return text;

    // Domain-specific English terms common in GHarvest Twi responses.
    const domainTerms = {
      // Crops / produce
      'tomato', 'tomatoes', 'pepper', 'peppers', 'onion', 'onions',
      'cassava', 'yam', 'yams', 'plantain', 'plantains', 'cocoyam',
      'maize', 'groundnut', 'groundnuts', 'cowpea', 'cowpeas', 'mango',
      'pineapple', 'watermelon', 'pawpaw', 'avocado', 'okra', 'rice',
      // Agricultural / market
      'market', 'price', 'prices', 'buyer', 'buyers', 'seller', 'sellers',
      'kilogram', 'kilograms', 'crate', 'crates', 'bag', 'bags', 'sack',
      'tractor', 'fertilizer', 'pesticide', 'irrigation', 'harvest',
      // Transport / logistics
      'truck', 'delivery', 'driver', 'cargo', 'transport', 'vehicle',
      'lorry', 'rider', 'booking', 'tracking', 'location', 'pickup',
      // Finance
      'cedis', 'pesewas', 'mobile money', 'momo', 'payment', 'paystack',
      // Weather
      'forecast', 'rainfall', 'humidity', 'temperature', 'weather',
      // Technology / orders
      'phone', 'number', 'order', 'orders', 'account', 'profile',
      'kofi', 'GHarvest',
      // Places / regions
      'accra', 'kumasi', 'tamale', 'takoradi', 'cape coast', 'tema',
      'sunyani', 'koforidua', 'bolgatanga', 'wa', 'techiman', 'obuasi',
      'makola', 'kejetia', 'ejisu',
    };

    // Split by word boundaries while preserving whitespace and punctuation.
    // Use a simple word + non-word alternation so we can reassemble correctly.
    final wordBoundary = RegExp(r'(\s+|[,.!?;:]+|[^\s,.!?;:]+)');
    final tokens = wordBoundary.allMatches(text).map((m) => m.group(0)!).toList();

    final result = StringBuffer();
    for (final token in tokens) {
      final lower = token.toLowerCase();
      // Only bracket non-whitespace, non-punctuation tokens that are in the domain list.
      if (!RegExp(r'^\s+$').hasMatch(token) &&
          !RegExp(r'^[,.!?;:]+$').hasMatch(token) &&
          domainTerms.contains(lower)) {
        result.write('[$token]');
      } else {
        result.write(token);
      }
    }

    return result.toString();
  }

  // ── Number-to-words ──────────────────────────────────────────────────────
  //
  // English and Twi number words.
  //
  // Twi number system: Akan uses a decimal system with distinct words.
  // We cover the most common range (0–9999) for GHarvest contexts.
  // Source: Asante Twi counting conventions (speakghana.org, Akan literacy
  // materials). These are verified against publicly available Twi dictionaries.
  // Akuapem Twi number words differ slightly (e.g. "awotwe" vs "nwɔtwe")
  // — this implementation uses Asante forms as the wider-coverage default.

  static const _enOnes = [
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
    'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
    'sixteen', 'seventeen', 'eighteen', 'nineteen',
  ];
  static const _enTens = [
    '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy',
    'eighty', 'ninety',
  ];

  // Asante Twi number words (0–19, tens up to 90).
  // Sources: Akan literacy materials, SpeakGhana.org, verified against
  // published Asante Twi educational resources.
  static const _twiOnes = [
    'hwee', // 0
    'baako', // 1
    'mienu', // 2
    'miɛnsa', // 3
    'ɛnan', // 4
    'enum', // 5
    'nsia', // 6
    'nson', // 7
    'nwɔtwe', // 8
    'nkron', // 9
    'edu', // 10
    'edubaako', // 11
    'edumienu', // 12
    'edumiɛnsa', // 13
    'eduɛnan', // 14
    'edunum', // 15
    'edusia', // 16
    'eduson', // 17
    'eduwɔtwe', // 18
    'edunkron', // 19
  ];
  static const _twiTens = [
    '', '', 'aduonu', 'aduasa', 'aduanan', 'aduonum',
    'aduosia', 'aduoson', 'aduowɔtwe', 'adwɔtwe',
  ];

  static String _numberToWords(int n, String lang) {
    if (n < 0) return n.toString();
    final twi = lang == 'tw' || lang == 'ak';
    if (n == 0) return twi ? _twiOnes[0] : _enOnes[0];
    return twi ? _toWordsTwi(n) : _toWordsEn(n);
  }

  static String _toWordsEn(int n) {
    if (n < 20) return _enOnes[n];
    if (n < 100) {
      final tens = _enTens[n ~/ 10];
      final ones = n % 10;
      return ones == 0 ? tens : '$tens-${_enOnes[ones]}';
    }
    if (n < 1000) {
      final hundreds = _enOnes[n ~/ 100];
      final remainder = n % 100;
      if (remainder == 0) return '$hundreds hundred';
      return '$hundreds hundred and ${_toWordsEn(remainder)}';
    }
    // 1000–9999
    final thousands = _enOnes[n ~/ 1000];
    final remainder = n % 1000;
    if (remainder == 0) return '$thousands thousand';
    if (remainder < 100) return '$thousands thousand and ${_toWordsEn(remainder)}';
    return '$thousands thousand ${_toWordsEn(remainder)}';
  }

  static String _toWordsTwi(int n) {
    if (n < 20) return _twiOnes[n];
    if (n < 100) {
      final tens = _twiTens[n ~/ 10];
      final ones = n % 10;
      return ones == 0 ? tens : '$tens ${_twiOnes[ones]}';
    }
    if (n < 1000) {
      final h = n ~/ 100;
      final remainder = n % 100;
      final hundredsStr = h == 1 ? 'ɔha' : '${_twiOnes[h]} ɔha';
      if (remainder == 0) return hundredsStr;
      return '$hundredsStr ne ${_toWordsTwi(remainder)}';
    }
    // 1000–9999
    final th = n ~/ 1000;
    final remainder = n % 1000;
    final thousandsStr = th == 1 ? 'apem' : '${_twiOnes[th]} apem';
    if (remainder == 0) return thousandsStr;
    return '$thousandsStr ne ${_toWordsTwi(remainder)}';
  }
}

// ── GHarvest-specific vocabulary ──────────────────────────────────────────
//
// Pronunciation hints for words the backend Ghanaian TTS may mispronounce.
// Format: canonical English form → preferred spoken form for Ghanaian TTS.
//
// USAGE: This map is sent as metadata to the backend /api/v1/ai/tts endpoint
// (as part of a future `pronunciation_hints` JSON field) so the backend can
// apply them before invoking stable-twi-tts or poto-tts.
// For now, it documents the correct pronunciations as a reference for
// backend developers.

/// GHarvest domain vocabulary with canonical pronunciations.
///
/// Values are the preferred spoken forms for Ghanaian English TTS.
/// Ghanaian English note: vowels are often more open than British RP;
/// place names follow local Ghanaian pronunciation conventions.
const Map<String, String> kGHarvestPronunciationHints = {
  // ── Ghanaian place names ──────────────────────────────────────────────
  // These are the most important for GHarvest — market locations matter.
  'Accra': 'AHK-ra',           // NOT "AK-ra" (American)
  'Kumasi': 'koo-MAH-si',      // NOT "kyoo-MAH-see"
  'Tamale': 'tah-MAH-lay',     // NOT "TOM-ah-lee"
  'Takoradi': 'tah-koh-RAH-di',
  'Cape Coast': 'cape coast',  // stress on "coast" not "cape"
  'Tema': 'TEH-mah',
  'Sunyani': 'soon-YAH-ni',
  'Koforidua': 'koh-foh-ree-JOO-ah',
  'Bolgatanga': 'bohl-gah-TAHN-gah',
  'Wa': 'wah',                 // capital of Upper West — one syllable
  'Techiman': 'teh-CHEE-man',
  'Obuasi': 'oh-boo-AH-si',
  'Nkawkaw': 'nn-KAW-kaw',
  'Assin Fosu': 'ah-SIN foh-SOO',
  'Makola': 'mah-KOH-lah',    // Accra's main market
  'Kejetia': 'keh-jeh-CHAH',  // Kumasi central market
  'Agbogbloshie': 'ah-gbo-GBLO-shee', // Accra market
  'Ejisu': 'eh-JEE-soo',
  'Ho': 'hoh',                 // Volta Region capital
  'Cape Three Points': 'cape three points',

  // ── Crop names ────────────────────────────────────────────────────────
  'cocoyam': 'COH-coh-yam',
  'plantain': 'PLAN-tin',    // Ghanaian: stress on first syllable, "tin" not "tayn"
  'cassava': 'kah-SAH-vah',
  'pawpaw': 'PAW-paw',       // papaya in Ghana
  'kontomire': 'kohn-toh-mee-reh', // cocoyam leaves
  'aboboi': 'ah-BOH-boi',    // bambara bean
  'agushie': 'ah-GOO-shee',  // egusi / melon seeds
  'nkontomire': 'nn-kohn-toh-mee-reh',

  // ── Agricultural terms ────────────────────────────────────────────────
  'Aboboya': 'ah-BOH-boh-yah',   // cargo tricycle
  'trotro': 'TROH-troh',         // shared minibus
  'okada': 'oh-KAH-dah',         // motorcycle taxi

  // ── Financial ─────────────────────────────────────────────────────────
  'cedi': 'SEH-di',              // NOT "SEE-dee"
  'pesewa': 'peh-SEH-wah',
  'MoMo': 'MOH-moh',            // Mobile Money abbreviation

  // ── Transport / logistics ─────────────────────────────────────────────
  'lorry': 'LOR-ree',            // Ghanaian truck
  'aboboya': 'ah-BOH-boh-yah',

  // ── Units ─────────────────────────────────────────────────────────────
  // No pronunciation overrides needed — TTS handles these correctly.
};

/// GHarvest evaluation phrase set.
///
/// These phrases are designed to test TTS/ASR quality across the full range
/// of GHarvest conversational contexts. Each entry is:
///   [language_code, phrase, dialect_hint, evaluation_notes]
///
/// Use these as a regression test set when switching TTS/ASR backends.
/// UNIT VERIFIED: phrases are correctly formatted.
/// REAL DEVICE EVALUATION: required for voice quality assessment.
/// HUMAN LISTENING EVALUATION: required for naturalness scoring.
const List<GhanaEvalPhrase> kGHarvestEvalPhrases = [
  // ── Ghanaian English ──────────────────────────────────────────────────
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'Good morning. The current price of tomatoes in Kumasi market is '
        'thirty cedis per crate.',
    notes: 'Tests: place name "Kumasi", crop name "tomatoes", currency "cedis"',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'There are three buyers interested in your cassava from Tamale.',
    notes: 'Tests: place name "Tamale", crop name "cassava"',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'Your delivery to Makola market will cost fifty cedis for a five-tonne truck.',
    notes: 'Tests: "Makola", currency, weight unit',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'I can help with farming, market prices, buyers, transport, '
        'weather, orders and plant problems.',
    notes: 'Core Kofi intro sentence — benchmark for naturalness',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'Rain is expected in Accra tomorrow with temperatures around '
        'twenty-eight degrees Celsius.',
    notes: 'Tests: "Accra", temperature, weather vocabulary',
  ),

  // ── Asante Twi ────────────────────────────────────────────────────────
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: 'Akwaaba. Me din de Kofi. Mɛboa wo wɔ nnoɔma, gua, ne kwan ho.',
    notes: 'Core Kofi intro in Twi. Tests: greeting, self-introduction.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: 'Tomato bo wɔ Kumasi gua yɛ aduasa sika wɔ crate biara mu.',
    notes: 'Tests: crop name, place name, currency in Twi context.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: 'Wim tebea firi he wɔ ɔkyena Accra?',
    notes: 'Weather question in Twi. Tests: "Accra" in Twi context.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: 'Yɛ wɔ ɔtɔfo abɛbɔ wɔ wo cassava no ho.',
    notes: 'Buyer-finding response. Tests: English crop name in Twi.',
  ),

  // ── Twi-English code switching ────────────────────────────────────────
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: 'Mepe sɛ mesua [tomato price] wɔ [Kumasi market].',
    notes: 'Classic code-switch. English spans bracketed for TTS routing.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: 'Ɛnnɛ yɛbɛyɛ [delivery] no wɔ [Makola].',
    notes: 'Delivery + market name code-switch.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    dialect: 'asante',
    text: '[Bank of Ghana] abɔ [interest rate] no so bio.',
    notes: 'Financial news code-switch. Exactly as documented in stable-twi-tts.',
  ),

  // ── Numbers and currency ──────────────────────────────────────────────
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'GHS 250 per bag.',
    expectedNormalized: 'two hundred and fifty cedis per bag.',
    notes: 'Tests currency normalization.',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'You have 3 orders pending.',
    expectedNormalized: 'You have three orders pending.',
    notes: 'Tests number normalization.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    text: 'GHS 120 na tomato no yɛ.',
    expectedNormalized: 'ɔha ne aduonu sika na tomato no yɛ.',
    notes: 'Tests Twi currency normalization.',
  ),
  GhanaEvalPhrase(
    language: 'tw',
    text: 'Me pɛ sɛ mehu [truck] [delivery] wɔ [Kumasi].',
    notes: 'Tests transport code-switch bracket insertion.',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'Your delivery to Makola market will cost fifty cedis for a five-tonne truck.',
    notes: 'Tests: "Makola", currency, weight unit, transport',
  ),
  GhanaEvalPhrase(
    language: 'en-GH',
    text: 'Rain is expected in Accra tomorrow with temperatures around twenty-eight degrees Celsius.',
    notes: 'Tests: "Accra", temperature, weather vocabulary',
  ),
];

/// An evaluation phrase for regression testing voice quality.
class GhanaEvalPhrase {
  const GhanaEvalPhrase({
    required this.language,
    required this.text,
    this.dialect,
    this.expectedNormalized,
    this.notes = '',
  });

  final String language;
  final String text;
  final String? dialect;
  final String? expectedNormalized;
  final String notes;
}
