import Foundation
import UIKit
import GoogleMobileAds
import UserMessagingPlatform
import AppTrackingTransparency
import FirebaseAnalytics

/// Ad orchestration (spec v3 §3).
/// Fixed rules:
/// - 1 play = 1 result-screen view. Interstitial: result screen only, <= 1 per 2 plays,
///   >= 3 min interval, session cap 2, daily cap 4. D0 (install calendar day) = zero forced ads.
/// - Rewarded is opt-in only: hint (1 per set) and streak rescue. Daily rewarded cap 3.
/// - No-fill safety: if a rewarded ad is not available, the free fallback grants the feature.
/// Init order (spec): UMP consent -> custom ATT pre-prompt -> ATT dialog -> GAD init -> preload.
final class AdService: NSObject {
    static let shared = AdService()
    private override init() { super.init() }

    // Production AdMob units (registered 2026-12-24).
    private let appID = "ca-app-pub-6258470133022211~5494406078" // also in Info.plist
    private let interstitialUnit = "ca-app-pub-6258470133022211/3933912398"
    private let rewardedUnit = "ca-app-pub-6258470133022211/2620830722"

    private let d = UserDefaults.standard
    private var sessionInterstitials = 0
    private var lastInterstitialAt: Date?
    private var adsStarted = false
    private var interstitial: InterstitialAd?
    private var rewarded: RewardedAd?
    private var rewardedCompletion: ((Bool) -> Void)?
    private var rewardedEarned = false

    // MARK: - Lifecycle

    func configure() {
        if d.object(forKey: "installDate") == nil {
            d.set(DateUtil.todayKey(), forKey: "installDate")
        }
        let params = RequestParameters()
        params.isTaggedForUnderAgeOfConsent = false
        ConsentInformation.shared.requestConsentInfoUpdate(with: params) { [weak self] _ in
            guard let self else { return }
            ConsentForm.loadAndPresentIfRequired(from: self.rootVC) { _ in
                self.attFlow()
            }
        }
    }

    private func attFlow() {
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            // Custom pre-prompt (must not mimic the system dialog).
            let alert = UIAlertController(
                title: "広告について",
                message: "このアプリは無料で提供するため広告を表示します。次の画面でトラッキングを許可すると、あなたに合った広告が表示されます。許可しなくても、すべての機能をそのまま使えます。",
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "続ける", style: .default) { _ in
                ATTrackingManager.requestTrackingAuthorization { _ in
                    DispatchQueue.main.async { self.startAds() }
                }
            })
            rootVC.present(alert, animated: true)
        } else {
            startAds()
        }
    }

    private func startAds() {
        guard !adsStarted else { return }
        adsStarted = true
        MobileAds.shared.start { [weak self] _ in
            self?.loadInterstitial()
            self?.loadRewarded()
        }
    }

    private var rootVC: UIViewController {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController
            ?? scene?.windows.first?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc ?? UIViewController()
    }

    // MARK: - Loading

    private func loadInterstitial() {
        InterstitialAd.load(with: interstitialUnit, request: Request()) { [weak self] ad, _ in
            ad?.fullScreenContentDelegate = self
            self?.interstitial = ad
        }
    }

    private func loadRewarded() {
        RewardedAd.load(with: rewardedUnit, request: Request()) { [weak self] ad, _ in
            ad?.fullScreenContentDelegate = self
            self?.rewarded = ad
        }
    }

    // MARK: - Interstitial eligibility

    private var isD0: Bool { d.string(forKey: "installDate") == DateUtil.todayKey() }

    @discardableResult
    func onResultShown() -> Bool {
        Analytics.logEvent("result_view", parameters: nil)
        // D0 (install calendar day): no forced ads, and the day does not count.
        guard !isD0 else { return false }
        // Persistent cross-day counter: a daily one-set player reaches every-2nd-view
        // on their second day instead of never (the per-day key reset every morning).
        let total = d.integer(forKey: "resultViewsTotal") + 1
        d.set(total, forKey: "resultViewsTotal")
        guard total % 2 == 0 else { return false }
        guard sessionInterstitials < 2 else { return false }
        let today = DateUtil.todayKey()
        let shownKey = "interstitials-\(today)"
        guard d.integer(forKey: shownKey) < 4 else { return false }
        let lastTs = d.double(forKey: "lastInterstitialTs")
        if lastTs > 0, Date().timeIntervalSince1970 - lastTs < 180 { return false }
        guard let ad = interstitial else { return false }
        ad.present(from: rootVC)
        interstitial = nil
        sessionInterstitials += 1
        lastInterstitialAt = Date()
        d.set(Date().timeIntervalSince1970, forKey: "lastInterstitialTs")
        d.set(d.integer(forKey: shownKey) + 1, forKey: shownKey)
        Analytics.logEvent("interstitial_shown", parameters: nil)
        return true
    }

    // MARK: - Rewarded

    func showRewarded(completion: @escaping (Bool) -> Void) {
        let today = DateUtil.todayKey()
        let key = "rewarded-\(today)"
        guard d.integer(forKey: key) < 3 else {
            completion(freeGrantAvailable())
            return
        }
        guard let ad = rewarded else {
            completion(freeGrantAvailable())
            return
        }
        rewarded = nil
        rewardedEarned = false
        rewardedCompletion = { [weak self] earned in
            if earned { self?.d.set((self?.d.integer(forKey: key) ?? 0) + 1, forKey: key) }
            completion(earned)
        }
        ad.present(from: rootVC) { [weak self] in
            self?.rewardedEarned = true
        }
    }

    private func freeGrantAvailable() -> Bool {
        let key = "freeGrant-\(DateUtil.todayKey())"
        if d.bool(forKey: key) { return false }
        d.set(true, forKey: key)
        return true
    }
}

extension AdService: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        if ad is InterstitialAd {
            loadInterstitial()
        } else if ad is RewardedAd {
            let completion = rewardedCompletion
            let earned = rewardedEarned
            rewardedCompletion = nil
            loadRewarded()
            completion?(earned)
        }
    }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        if ad is InterstitialAd { loadInterstitial() }
        if ad is RewardedAd {
            let completion = rewardedCompletion
            rewardedCompletion = nil
            loadRewarded()
            completion?(false)
        }
    }
}
