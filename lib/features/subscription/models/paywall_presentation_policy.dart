/// Proposed Remote Config schema. This does not claim native NoCodes support.
class PaywallPresentationPolicy {
  const PaywallPresentationPolicy({this.requestedCloseVisible = true});
  final bool requestedCloseVisible;

  factory PaywallPresentationPolicy.fromPayload(Map<String, dynamic> payload) {
    final flag = payload['paywall_close_visible'];
    return PaywallPresentationPolicy(
      requestedCloseVisible: flag is bool ? flag : true,
    );
  }

  // SDK 11.3.0 cannot disable native Close/Back/swipe together. Keep every
  // dismissal path visible until a supported native adapter has been verified.
  static const nativeDismissControlSupported = false;
  bool get closeVisible =>
      requestedCloseVisible || !nativeDismissControlSupported;
}
