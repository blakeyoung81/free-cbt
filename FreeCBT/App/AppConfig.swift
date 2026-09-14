import Foundation

enum AppConfig {
    /// Supabase project that hosts the Insight edge function.
    static let supabaseURL = URL(string: "https://yycillqxfvpanihnfgvt.supabase.co")!
    /// Publishable keys are safe to ship in the client. Access control lives in the edge function.
    static let supabasePublishableKey = "sb_publishable_ZQWMFvGuOZPSmIg6JhJIAg_N4vdxLOi"
    static var insightFunctionURL: URL { supabaseURL.appending(path: "functions/v1/insight-chat") }

    static let insightProductID = "com.blakeyoung.freecbt.insight.monthly"

    static let privacyPolicyURL = URL(string: "https://blakeyoung81.github.io/free-cbt/privacy.html")!
    static let supportURL = URL(string: "https://blakeyoung81.github.io/free-cbt/support.html")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

enum StorageKeys {
    static let hasOnboarded = "hasOnboarded"
    static let appLockEnabled = "appLockEnabled"
    static let reminderEnabled = "reminderEnabled"
    static let reminderTime = "reminderTime"
}
