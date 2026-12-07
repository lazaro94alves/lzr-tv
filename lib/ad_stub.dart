import 'package:flutter/widgets.dart';

class MobileAds {
  static final MobileAds instance = MobileAds();
  Future<InitializationStatus> initialize() async => InitializationStatus();
}

class InitializationStatus {}

class AdSize {
  final int width;
  final int height;
  const AdSize({required this.width, required this.height});
  static const AdSize banner = AdSize(width: 320, height: 50);

  static Future<AdSize?> getCurrentOrientationAnchoredAdaptiveBannerAdSize(
    int width,
  ) async =>
      banner;
}

class AdRequest {
  const AdRequest();
}

class LoadAdError {
  final String message;
  LoadAdError(this.message);
}

abstract class Ad {
  Future<void> dispose() async {}
}

abstract class AdWithView extends Ad {}

class BannerAdListener {
  final void Function(Ad)? onAdLoaded;
  final void Function(Ad, LoadAdError)? onAdFailedToLoad;
  const BannerAdListener({this.onAdLoaded, this.onAdFailedToLoad});
}

class BannerAd extends AdWithView {
  final String adUnitId;
  final AdSize size;
  final AdRequest request;
  final BannerAdListener listener;

  BannerAd({
    required this.adUnitId,
    required this.size,
    required this.request,
    required this.listener,
  });

  Future<void> load() async {}
}

class FullScreenContentCallback<T> {
  final void Function(T)? onAdDismissedFullScreenContent;
  final void Function(T, dynamic)? onAdFailedToShowFullScreenContent;
  const FullScreenContentCallback({
    this.onAdDismissedFullScreenContent,
    this.onAdFailedToShowFullScreenContent,
  });
}

class InterstitialAdLoadCallback {
  final void Function(InterstitialAd) onAdLoaded;
  final void Function(LoadAdError) onAdFailedToLoad;
  const InterstitialAdLoadCallback({
    required this.onAdLoaded,
    required this.onAdFailedToLoad,
  });
}

class InterstitialAd extends Ad {
  FullScreenContentCallback<InterstitialAd>? fullScreenContentCallback;

  static Future<void> load({
    required String adUnitId,
    required AdRequest request,
    required InterstitialAdLoadCallback adLoadCallback,
  }) async {}

  Future<void> show() async {}
}

class AdWidget extends StatelessWidget {
  final AdWithView ad;
  const AdWidget({super.key, required this.ad});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
