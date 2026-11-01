enum GhanaVoiceLevel {
  naturalVoice,
  asrAvailable,
  textOnly,
}

enum GhanaLicenseStatus {
  green,
  yellow,
  red,
}

class GhanaLanguageSpec {
  const GhanaLanguageSpec({
    required this.code,
    required this.name,
    required this.iso6393,
    required this.voiceLevel,
    required this.hasTts,
    required this.g2pSupported,
    required this.codeSwitchSupported,
    required this.commercialUse,
    this.asrWer,
  });

  final String code;
  final String name;
  final String iso6393;
  final GhanaVoiceLevel voiceLevel;
  final bool hasTts;
  final bool g2pSupported;
  final bool codeSwitchSupported;
  final GhanaLicenseStatus commercialUse;
  final double? asrWer;
}

const List<GhanaLanguageSpec> ghanaLanguageMatrix = [
  GhanaLanguageSpec(
    code: 'en-GH',
    name: 'Ghanaian English',
    iso6393: 'eng',
    voiceLevel: GhanaVoiceLevel.naturalVoice,
    hasTts: true,
    g2pSupported: true,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.green,
    asrWer: 18.0,
  ),
  GhanaLanguageSpec(
    code: 'tw',
    name: 'Asante Twi',
    iso6393: 'twi',
    voiceLevel: GhanaVoiceLevel.naturalVoice,
    hasTts: true,
    g2pSupported: true,
    codeSwitchSupported: true,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 29.5,
  ),
  GhanaLanguageSpec(
    code: 'ak',
    name: 'Akuapem Twi',
    iso6393: 'twi',
    voiceLevel: GhanaVoiceLevel.asrAvailable,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 41.6,
  ),
  GhanaLanguageSpec(
    code: 'fat',
    name: 'Fante',
    iso6393: 'fat',
    voiceLevel: GhanaVoiceLevel.asrAvailable,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 25.1,
  ),
  GhanaLanguageSpec(
    code: 'gaa',
    name: 'Ga',
    iso6393: 'gaa',
    voiceLevel: GhanaVoiceLevel.asrAvailable,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 15.8,
  ),
  GhanaLanguageSpec(
    code: 'ee',
    name: 'Ewe',
    iso6393: 'ewe',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'dag',
    name: 'Dagbani',
    iso6393: 'dag',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'gur',
    name: 'Gurene / Frafra',
    iso6393: 'gur',
    voiceLevel: GhanaVoiceLevel.asrAvailable,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 62.5,
  ),
  GhanaLanguageSpec(
    code: 'dga',
    name: 'Dagaare',
    iso6393: 'dga',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'gon',
    name: 'Gonja',
    iso6393: 'gon',
    voiceLevel: GhanaVoiceLevel.asrAvailable,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 13.0,
  ),
  GhanaLanguageSpec(
    code: 'kusa',
    name: 'Kusaal',
    iso6393: 'kus',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'mam',
    name: 'Mampruli',
    iso6393: 'maw',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'kas',
    name: 'Kasem',
    iso6393: 'xsm',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'nzi',
    name: 'Nzema',
    iso6393: 'nzi',
    voiceLevel: GhanaVoiceLevel.asrAvailable,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
    asrWer: 55.4,
  ),
  GhanaLanguageSpec(
    code: 'ada',
    name: 'Dangme',
    iso6393: 'ada',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'bni',
    name: 'Buli',
    iso6393: 'bwu',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'kon',
    name: 'Konkomba',
    iso6393: 'xon',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'sis',
    name: 'Sisaala',
    iso6393: 'ssl',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'wal',
    name: 'Wali',
    iso6393: 'wlx',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
  GhanaLanguageSpec(
    code: 'aha',
    name: 'Ahanta',
    iso6393: 'aha',
    voiceLevel: GhanaVoiceLevel.textOnly,
    hasTts: false,
    g2pSupported: false,
    codeSwitchSupported: false,
    commercialUse: GhanaLicenseStatus.yellow,
  ),
];

GhanaLanguageSpec? specForCode(String code) {
  for (final spec in ghanaLanguageMatrix) {
    if (spec.code == code) return spec;
  }
  return null;
}
