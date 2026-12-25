/// Smart country detector shared by URI link and Xray JSON subscription parsers.
/// 1) Decodes any Unicode regional-indicator emoji flag (e.g. 🇩🇪 -> DE, 🇨🇭 -> CH).
/// 2) Matches Russian & English country/city names across all 23 supported flags.
/// 3) Uses word-boundary checks for 2-letter ISO codes so "node"/"free"/"forum" never false-match.
class CountryDetector {
  static String? _fromEmojiFlag(String text) {
    final runes = text.runes.toList();
    for (var i = 0; i < runes.length - 1; i++) {
      final a = runes[i];
      final b = runes[i + 1];
      if (a >= 0x1F1E6 && a <= 0x1F1FF && b >= 0x1F1E6 && b <= 0x1F1FF) {
        return String.fromCharCodes([
          0x41 + (a - 0x1F1E6),
          0x41 + (b - 0x1F1E6),
        ]);
      }
    }
    return null;
  }

  static bool _hasToken(String lower, List<String> codes) {
    for (final code in codes) {
      final re = RegExp('(?<![a-z])$code(?![a-z])');
      if (re.hasMatch(lower)) return true;
    }
    return false;
  }

  static bool _hasAny(String lower, List<String> words) {
    for (final w in words) {
      if (lower.contains(w)) return true;
    }
    return false;
  }

  static String detect(String name, String host) {
    final emoji = _fromEmojiFlag(name) ?? _fromEmojiFlag(host);
    if (emoji != null) {
      return emoji == 'UK' ? 'GB' : emoji;
    }

    final s = '$name $host'.toLowerCase();

    if (_hasAny(s, ['нидерл', 'амстер', 'голлан', 'amsterdam', 'netherland']) || _hasToken(s, ['nl', 'ams'])) return 'NL';
    if (_hasAny(s, ['герман', 'франк', 'берлин', 'мюнхен', 'germany', 'frankfurt', 'berlin']) || _hasToken(s, ['de', 'fra'])) return 'DE';
    if (_hasAny(s, ['финля', 'хельс', 'finland', 'helsinki']) || _hasToken(s, ['fi', 'hel'])) return 'FI';
    if (_hasAny(s, ['швец', 'стокг', 'sweden', 'stockholm']) || _hasToken(s, ['se', 'sto'])) return 'SE';
    if (_hasAny(s, ['норвег', 'осло', 'norway', 'oslo']) || _hasToken(s, ['no', 'osl'])) return 'NO';
    if (_hasAny(s, ['эстон', 'талли', 'estonia', 'tallinn']) || _hasToken(s, ['ee', 'tll'])) return 'EE';
    if (_hasAny(s, ['латви', 'рига', 'latvia', 'riga']) || _hasToken(s, ['lv', 'rix'])) return 'LV';
    if (_hasAny(s, ['литв', 'вильн', 'lithuania', 'vilnius']) || _hasToken(s, ['lt', 'vno'])) return 'LT';
    if (_hasAny(s, ['польш', 'варша', 'краков', 'poland', 'warsaw']) || _hasToken(s, ['pl', 'waw'])) return 'PL';
    if (_hasAny(s, ['франц', 'париж', 'france', 'paris']) || _hasToken(s, ['fr', 'par'])) return 'FR';
    if (_hasAny(s, ['итал', 'милан', 'рим', 'italy', 'milan', 'rome']) || _hasToken(s, ['it', 'mil'])) return 'IT';
    if (_hasAny(s, ['испан', 'мадрид', 'барсел', 'spain', 'madrid', 'barcelona']) || _hasToken(s, ['es', 'mad', 'bcn'])) return 'ES';
    if (_hasAny(s, ['швейц', 'цюрих', 'женев', 'switzerland', 'zurich', 'geneva']) || _hasToken(s, ['ch', 'zrh'])) return 'CH';
    if (_hasAny(s, ['австр', 'вена', 'austria', 'vienna']) || _hasToken(s, ['at', 'vie'])) return 'AT';
    if (_hasAny(s, ['украин', 'киев', 'ukraine', 'kyiv']) || _hasToken(s, ['ua', 'iev'])) return 'UA';
    if (_hasAny(s, ['великоб', 'лондо', 'англи', 'britain', 'london']) || _hasToken(s, ['gb', 'uk', 'lon'])) return 'GB';
    if (_hasAny(s, ['сша', 'америк', 'нью-йорк', 'нью йорк', 'майами', 'даллас', 'new york', 'miami', 'dallas']) || _hasToken(s, ['us', 'usa', 'nyc', 'lax'])) return 'US';
    if (_hasAny(s, ['канад', 'торон', 'canada', 'toronto']) || _hasToken(s, ['ca', 'yyz'])) return 'CA';
    if (_hasAny(s, ['турц', 'стамб', 'анкар', 'turkey', 'turkiye', 'istanbul']) || _hasToken(s, ['tr', 'ist'])) return 'TR';
    if (_hasAny(s, ['япон', 'токио', 'осака', 'japan', 'tokyo']) || _hasToken(s, ['jp', 'tyo', 'nrt'])) return 'JP';
    if (_hasAny(s, ['сингап', 'singapore']) || _hasToken(s, ['sg', 'sin'])) return 'SG';
    if (_hasAny(s, ['казах', 'алмат', 'астан', 'kazakh', 'almaty', 'astana']) || _hasToken(s, ['kz', 'ala'])) return 'KZ';
    if (_hasAny(s, ['росс', 'москв', 'питер', 'спб', 'russia', 'moscow', 'обход']) || _hasToken(s, ['ru', 'msk', 'spb'])) return 'RU';

    if (_hasAny(s, ['европ', 'europe']) || _hasToken(s, ['eu'])) return 'EU';

    return 'GL';
  }
}
