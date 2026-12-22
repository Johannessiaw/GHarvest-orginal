class GHarvestLanguage {
  const GHarvestLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.voiceReady,
    this.asrWer,
    this.dialectNote = '',
  });

  final String code;
  final String name;
  final String nativeName;

  /// True only when a verified Ghanaian voice is wired to the runtime.
  /// Ghanaian English and Asante Twi are voice-ready via the backend pipeline.
  /// Device TTS does NOT count as voice-ready for Ghanaian languages.
  final bool voiceReady;

  /// Word error rate on KASA-42 or Griot Nano 1 benchmark (null = not measured).
  /// Lower is better. Informational only — do not display to users.
  final double? asrWer;

  /// Human-readable note about dialect or pronunciation caveats.
  final String dialectNote;
}

// Voice-ready means a verified Ghanaian voice pack is wired to the runtime.
// Text support does not imply that the device TTS has an accurate accent.
//
// ASR WER figures (where available) come from KASA-42 (42-language CTC model)
// and Griot Nano 1 (Akan/Dagbani/Ewe/GH-English/Ga), September 2026.
// All figures are ±5pp and trained on scripture — conversational WER is higher.
const gHarvestLanguages = <GHarvestLanguage>[
  GHarvestLanguage(
    code: 'en-GH',
    name: 'Ghanaian English',
    nativeName: 'English',
    voiceReady:
        true, // backend route; actual provider availability is checked at request time     // Griot Nano 1, greedy CTC
    dialectNote:
        'Ghanaian English prosody — distinct from US/UK. '
        'Kasa TTS uses the configured Ghanaian speech model for Accra, Kumasi, '
        'Takoradi and common Ghanaian proper nouns.',
  ),
  GHarvestLanguage(
    code: 'tw',
    name: 'Twi / Akan (Asante)',
    nativeName: 'Asante Twi',
    voiceReady:
        true, // backend route; actual provider availability is checked at request time     // KASA-42
    dialectNote:
        'Asante dialect — the most widely spoken and best-supported. '
        'Voice routing: twi-6 for pure Twi (26.8% phoneme error), '
        'twi-1 for code-switching (59.8% phoneme error). '
        'English words in Twi text should use [bracket] notation for '
        'correct code-switch pronunciation. License: CC-BY-NC-4.0.',
  ),
  GHarvestLanguage(
    code: 'ak',
    name: 'Twi / Akan (Akuapem)',
    nativeName: 'Akuapem Twi',
    voiceReady:
        false, // dedicated Akuapem TTS must be configured; no silent accent claim      // KASA-42 — significantly worse than Asante
    dialectNote:
        'Literary dialect with distinct orthography. '
        'ASR WER is 41.6% vs Asante 29.5% — do not treat them as equivalent. '
        'TTS falls back to Asante voice which may mispronounce Akuapem-specific forms.',
  ),
  GHarvestLanguage(
    code: 'fat',
    name: 'Fante',
    nativeName: 'Mfantse',
    voiceReady:
        false, // no verified Ghanaian-accented TTS route configured by default      // KASA-42
    dialectNote:
        'Related Akan variety. Good ASR (25.1% WER). '
        'Fante can be confused with Twi by the language-ID model out-of-domain.',
  ),
  GHarvestLanguage(
    code: 'gaa',
    name: 'Ga',
    nativeName: 'Gegã',
    voiceReady: false, // Griot Nano 1 — best in that model
    dialectNote:
        'Best ASR performance in Griot Nano 1 (15.8% WER). '
        'No verified Ghanaian-accented TTS currently available.',
  ),
  GHarvestLanguage(
    code: 'ee',
    name: 'Ewe',
    nativeName: 'Eʋegbe',
    voiceReady: false,
    dialectNote:
        'Tonal language — tone marks in text affect pronunciation. '
        'MMS TTS available but not Ghanaian-quality.',
  ),
  GHarvestLanguage(
    code: 'dag',
    name: 'Dagbani',
    nativeName: 'Dagbanli',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'gur',
    name: 'Gurene / Frafra',
    nativeName: 'Farefari',
    voiceReady: false, // High WER — use with caution
    dialectNote: 'ASR quality is low (62.5% WER). Voice pack pending.',
  ),
  GHarvestLanguage(
    code: 'dga',
    name: 'Dagaare',
    nativeName: 'Dagaare',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'gon',
    name: 'Gonja',
    nativeName: 'Nkonya',
    voiceReady: false, // Best in KASA-42
    dialectNote: 'Best ASR in KASA-42 (13.0% WER). No TTS beyond MMS.',
  ),
  GHarvestLanguage(
    code: 'kusa',
    name: 'Kusaal',
    nativeName: 'Kʋsaal',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'mam',
    name: 'Mampruli',
    nativeName: 'Mampruli',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'kas',
    name: 'Kasem',
    nativeName: 'Kassem',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'nzi',
    name: 'Nzema',
    nativeName: 'Nzema',
    voiceReady: false,
    dialectNote: 'ASR quality is poor (55.4% WER). Voice pack pending.',
  ),
  GHarvestLanguage(
    code: 'ada',
    name: 'Dangme',
    nativeName: 'Dangme',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'bni',
    name: 'Buli',
    nativeName: 'Buli',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'kon',
    name: 'Konkomba',
    nativeName: 'Likpakpaanl',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'sis',
    name: 'Sisaala',
    nativeName: 'Sisaali',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'wal',
    name: 'Wali',
    nativeName: 'Wali',
    voiceReady: false,
  ),
  GHarvestLanguage(
    code: 'aha',
    name: 'Ahanta',
    nativeName: 'A ɠanta',
    voiceReady: false,
    dialectNote:
        'No ASR or TTS. Akan family — Fante is nearest available relative.',
  ),
];
