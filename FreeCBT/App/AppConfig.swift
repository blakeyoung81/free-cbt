import Foundation

enum AppConfig {
    static let appName = "Good Thoughts"

    /// Supabase project that hosts the Insight edge function.
    static let supabaseURL = URL(string: "https://yycillqxfvpanihnfgvt.supabase.co")!
    /// Publishable keys are safe to ship in the client. Access control lives in the edge function.
    static let supabasePublishableKey = "sb_publishable_ZQWMFvGuOZPSmIg6JhJIAg_N4vdxLOi"
    static var insightFunctionURL: URL { supabaseURL.appending(path: "functions/v1/insight-chat") }

    /// RevenueCat public Apple SDK key (starts with `appl_`). Public keys are safe to ship.
    /// Leave empty to use StoreKit 2 directly (local testing with StoreKit/FreeCBT.storekit).
    static let revenueCatAPIKey = "appl_BLYdXxblZCFgpkLOAnIDRAIrnTK"
    /// RevenueCat entitlement that unlocks Insight.
    static let insightEntitlementID = "insight"

    static let insightMonthlyProductID = "com.blakeyoung.freecbt.insight.monthly"
    static let insightAnnualProductID = "com.blakeyoung.freecbt.insight.annual"
    static var insightProductIDs: [String] { [insightMonthlyProductID, insightAnnualProductID] }

    static let privacyPolicyURL = URL(string: "https://blakeyoung81.github.io/good-thoughts/privacy.html")!
    static let supportURL = URL(string: "https://blakeyoung81.github.io/good-thoughts/support.html")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

enum StorageKeys {
    static let hasOnboarded = "hasOnboarded"
    static let appLockEnabled = "appLockEnabled"
    static let reminderEnabled = "reminderEnabled"
    static let reminderTime = "reminderTime"
}
