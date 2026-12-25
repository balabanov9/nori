import '../models/floz_models.dart';
import 'net_probe_stub.dart' if (dart.library.io) 'net_probe_io.dart';

/// Checks real service reachability (YouTube, Telegram, Instagram, Discord,
/// ChatGPT, Google, X, Yandex RU direct) through the active Xray local HTTP proxy
/// when available, or honestly marks direct-network checks otherwise.
class ServiceChecker {
  static const List<ServiceTarget> defaultTargets = [
    ServiceTarget(
      id: 'youtube',
      name: 'YouTube',
      subtitle: 'youtube.com · видео и 204',
      url: 'https://www.youtube.com/generate_204',
      badgeHex: 0xFFE53935,
    ),
    ServiceTarget(
      id: 'telegram',
      name: 'Telegram',
      subtitle: 'api.telegram.org · мессенджер',
      url: 'https://api.telegram.org/',
      badgeHex: 0xFF229ED9,
    ),
    ServiceTarget(
      id: 'instagram',
      name: 'Instagram',
      subtitle: 'instagram.com · лента и медиа',
      url: 'https://www.instagram.com/robots.txt',
      badgeHex: 0xFFD62976,
    ),
    ServiceTarget(
      id: 'discord',
      name: 'Discord',
      subtitle: 'discord.com · голос и чаты',
      url: 'https://discord.com/api/v9/experiments',
      badgeHex: 0xFF5865F2,
    ),
    ServiceTarget(
      id: 'chatgpt',
      name: 'ChatGPT',
      subtitle: 'chatgpt.com · OpenAI API',
      url: 'https://chatgpt.com/robots.txt',
      badgeHex: 0xFF10A37F,
    ),
    ServiceTarget(
      id: 'google',
      name: 'Google',
      subtitle: 'gstatic.com/generate_204',
      url: 'https://www.gstatic.com/generate_204',
      badgeHex: 0xFF4285F4,
    ),
    ServiceTarget(
      id: 'x',
      name: 'X (Twitter)',
      subtitle: 'x.com · доступ к ленте',
      url: 'https://x.com/robots.txt',
      badgeHex: 0xFF2A312E,
    ),
    ServiceTarget(
      id: 'yandex',
      name: 'Яндекс · РФ',
      subtitle: 'ya.ru · проверка прямого обхода',
      url: 'https://ya.ru/generate_204',
      badgeHex: 0xFFCC8F1B,
      expectDirect: true,
    ),
  ];

  static Future<ServiceCheckResult> checkOne(
    ServiceTarget target, {
    int? httpProxyPort,
    Duration timeout = const Duration(seconds: 5),
  }) {
    return checkServiceImpl(target, httpProxyPort: httpProxyPort, timeout: timeout);
  }

  static Future<String?> fetchExitIp({int? httpProxyPort}) {
    return fetchExitIpImpl(httpProxyPort: httpProxyPort);
  }
}
