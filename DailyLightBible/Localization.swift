import Foundation
import SwiftUI

// MARK: - In-app language (UI chrome only)
//
// Arabic follows the iPhone language by default (LanguagePref.system),
// with a manual override in More → Language. Only the app's interface
// chrome is translated here: Bible text, devotionals, prayers, courses,
// reading plans, session steps, and book names remain in English —
// translating that content is a separate, much larger job.

enum AppLang: String {
    case en
    case ar

    var layoutDirection: LayoutDirection {
        self == .ar ? .rightToLeft : .leftToRight
    }

    var locale: Locale {
        Locale(identifier: self == .ar ? "ar" : "en")
    }
}

enum LanguagePref: String, CaseIterable, Identifiable {
    case system
    case english
    case arabic

    var id: String { rawValue }

    var resolved: AppLang {
        switch self {
        case .arabic: return .ar
        case .english: return .en
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("ar") ? .ar : .en
        }
    }

    /// The persisted preference, for non-view code (notifications, errors).
    static var stored: LanguagePref {
        LanguagePref(rawValue: UserDefaults.standard.string(forKey: "languagePref") ?? "") ?? .system
    }
}

/// English-keyed string table. `t` returns the Arabic translation when the
/// resolved language is Arabic and falls back to the English key itself,
/// so a missing entry degrades to English instead of a raw key.
struct L10n {
    let lang: AppLang

    init(lang: AppLang) { self.lang = lang }

    static var current: L10n { L10n(lang: LanguagePref.stored.resolved) }

    func t(_ english: String) -> String {
        guard lang == .ar else { return english }
        return Self.arabic[english] ?? english
    }

    /// Format variant for strings with values, e.g. L.f("%d of %d", done, total).
    /// Placeholders must match between the English key and its translation.
    func f(_ english: String, _ args: CVarArg...) -> String {
        String(format: t(english), arguments: args)
    }

    static let arabic: [String: String] = [
        // Tabs & navigation
        "Today": "اليوم",
        "Bible": "الكتاب المقدس",
        "Pray": "الصلاة",
        "Library": "المكتبة",
        "More": "المزيد",
        "Saved": "المحفوظة",
        "Close": "إغلاق",
        "Cancel": "إلغاء",
        "Save": "حفظ",
        "Delete": "حذف",
        "Share": "مشاركة",
        "Copy": "نسخ",
        "Clear": "مسح",
        "Next": "التالي",
        "Previous": "السابق",
        "Continue": "متابعة",
        "Begin": "ابدأ",
        "Skip": "تخطي",
        "Done": "تم",
        "Stop": "إيقاف",
        "Pause": "إيقاف مؤقت",
        "Resume": "استئناف",
        "Listen": "استمع",
        "OK": "حسنًا",
        "All": "الكل",
        "Free": "مجاني",
        "Pro": "Pro",
        "Amen": "آمين",
        "Please wait…": "يرجى الانتظار…",
        "Not now": "ليس الآن",
        "See Pro": "عرض Pro",
        "Terms": "الشروط",
        "Privacy Policy": "سياسة الخصوصية",
        "Terms of Use": "شروط الاستخدام",
        "Version": "الإصدار",
        "Profile": "الملف الشخصي",
        "About": "حول التطبيق",
        "Language": "اللغة",
        "System": "لغة النظام",
        "English": "English",
        "Arabic": "العربية",
        "Interface language. Bible text, devotionals, and prayers remain in English.":
            "لغة الواجهة. يبقى نص الكتاب المقدس والتأملات والصلوات باللغة الإنجليزية.",

        // Today
        "Verse": "آية",
        "Devotional": "تأمل",
        "Prayer": "صلاة",
        "Journal": "المذكرة",
        "Today's rhythm": "إيقاع اليوم",
        "%d of %d": "%d من %d",
        "Complete for today. Rest in it.": "اكتمل اليوم. استرح في ذلك.",
        "Verse of the day": "آية اليوم",
        "Received": "تم الاستلام",
        "Receive this verse": "استقبل هذه الآية",
        "Daily devotional": "التأمل اليومي",
        "Mark as read": "وضع علامة كمقروء",
        "Guided prayer": "صلاة موجَّهة",
        "Begin · 5, 10, or 15 minutes": "ابدأ · ٥ أو ١٠ أو ١٥ دقيقة",
        "Prayer journal": "مذكرة الصلاة",
        "You have journaled today. Your words are kept safely on this device.":
            "لقد كتبت في مذكرتك اليوم. كلماتك محفوظة بأمان على هذا الجهاز.",
        "What is on your heart today? A few honest lines are enough.":
            "ما الذي على قلبك اليوم؟ بضعة أسطر صادقة تكفي.",
        "Write in journal": "اكتب في المذكرة",
        "Tonight": "الليلة",
        "Sleep & rest": "النوم والراحة",
        "Listen before sleep": "استمع قبل النوم",
        "Continue reading": "متابعة القراءة",
        "Pick up in the Bible tab where you left off.":
            "تابع في تبويب الكتاب المقدس من حيث توقفت.",
        "Reading plan": "خطة القراءة",
        "%d of %d days complete": "اكتمل %d من %d يوم",
        "%d day(s)": "%d يوم",

        // Pray
        "Christian meditation": "تأمل مسيحي",
        "Sleep stories & night prayer": "قصص النوم وصلاة الليل",
        "5 · 10 · 15 min": "٥ · ١٠ · ١٥ دقيقة",
        "New entry": "إدخال جديد",
        "Your prayers, gratitudes, and answered prayers will live here — private, on this device.":
            "ستعيش صلواتك وامتنانك والصلوات المستجابة هنا — بشكل خاص، على هذا الجهاز.",
        "Answered": "مستجابة",
        "Mark answered": "وضع علامة كمستجابة",

        // Session player & journal editor
        "Take a moment to write what you sensed, asked, or received.":
            "خذ لحظة لكتابة ما شعرت به أو طلبته أو تلقيته.",
        "Journal about this prayer": "اكتب عن هذه الصلاة في المذكرة",
        "Step %d of %d": "الخطوة %d من %d",
        "%d:%02d remaining": "المتبقي %d:%02d",
        "Length": "المدة",
        "5 min": "٥ دقائق",
        "10 min": "١٠ دقائق",
        "15 min": "١٥ دقيقة",
        "30 min": "٣٠ دقيقة",
        "45 min": "٤٥ دقيقة",
        "Next step": "الخطوة التالية",
        "Listen (spoken guidance)": "الاستماع (إرشاد صوتي)",
        "Background music": "موسيقى الخلفية",
        "Sleep timer": "مؤقت النوم",
        "Off": "إيقاف",
        "Title": "العنوان",
        "Category": "الفئة",
        "Your prayer": "صلاتك",
        "Untitled prayer": "صلاة بلا عنوان",

        // Bible reader
        "Saved — bookmarks, highlights, notes": "المحفوظة — الإشارات المرجعية والتظليلات والملاحظات",
        "Continue: %@ %d": "متابعة: %@ %d",
        "Search results": "نتائج البحث",
        "No verses found. Try at least 3 letters.": "لم يتم العثور على آيات. جرّب ٣ أحرف على الأقل.",
        "Old Testament": "العهد القديم",
        "New Testament": "العهد الجديد",
        "Search verses — try “mercy”": "ابحث في الآيات — جرّب “mercy”",
        "%d chapters": "%d إصحاح",
        "Loading narration…": "جارٍ تحميل السرد…",
        "Audio · Pro": "الصوت · Pro",
        "Highlight": "التظليل",
        "Free plan includes %d highlights. Pro makes them unlimited.":
            "تتضمن الخطة المجانية %d تظليلًا. يجعلها Pro غير محدودة.",
        "Bookmarked": "تمت إضافة إشارة مرجعية",
        "Bookmark": "إشارة مرجعية",
        "Share verse image": "مشاركة صورة الآية",
        "Create verse image": "إنشاء صورة الآية",
        "Verse image sharing · Pro": "مشاركة صورة الآية · Pro",
        "Personal note": "ملاحظة شخصية",
        "Save note": "حفظ الملاحظة",
        "Free plan includes %d notes. Pro makes them unlimited.":
            "تتضمن الخطة المجانية %d ملاحظة. يجعلها Pro غير محدودة.",
        "Free limit reached": "تم بلوغ الحد المجاني",
        "Bookmarks": "الإشارات المرجعية",
        "Tap any verse to bookmark it.": "اضغط على أي آية لإضافة إشارة مرجعية إليها.",
        "Highlights": "التظليلات",
        "Highlights you add will appear here.": "ستظهر التظليلات التي تضيفها هنا.",
        "Notes": "الملاحظات",
        "Your verse notes will appear here.": "ستظهر ملاحظاتك على الآيات هنا.",
        "The narration recording couldn't load, so this chapter is being read by your device voice instead.":
            "تعذّر تحميل تسجيل السرد، لذا يُقرأ هذا الإصحاح بصوت جهازك بدلًا من ذلك.",
        "No human recording for this book yet, so this chapter is being read by your device voice.":
            "لا يوجد تسجيل بشري لهذا السفر بعد، لذا يُقرأ هذا الإصحاح بصوت جهازك.",
        "Gold": "ذهبي",
        "Rose": "وردي",
        "Sage": "أخضر مريمي",
        "Sky": "سماوي",
        "Lilac": "ليلكي",

        // Library
        "Reading plans": "خطط القراءة",
        "%d of %d days": "%d من %d يوم",
        "Worship music": "موسيقى العبادة",
        "%d min": "%d دقيقة",
        "Short courses": "دورات قصيرة",
        "%d lessons · %d done": "%d درس · اكتمل %d",
        "Devotionals": "التأملات",
        "Active plan": "الخطة النشطة",
        "Make this my active plan": "اجعل هذه خطتي النشطة",
        "Day %d": "اليوم %d",
        "Day complete": "اكتمل اليوم",
        "Mark day complete": "وضع علامة على اكتمال اليوم",
        "Practice: %@": "التطبيق العملي: %@",
        "Lesson complete": "اكتمل الدرس",
        "Mark lesson complete": "وضع علامة على اكتمال الدرس",

        // More / settings
        "Delete all your data?": "حذف جميع بياناتك؟",
        "Delete everything": "حذف كل شيء",
        "Bookmarks, highlights, notes, journal entries, progress, and settings on this device will be removed. Your subscription is managed by Apple and is not affected.":
            "ستتم إزالة الإشارات المرجعية والتظليلات والملاحظات وإدخالات المذكرة والتقدم والإعدادات على هذا الجهاز. اشتراكك تديره Apple ولن يتأثر.",
        "Your goals": "أهدافك",
        "Daily Light Bible Pro": "Daily Light Bible Pro",
        "Pro is active. Thank you": "Pro مفعّل. شكرًا لك",
        "Upgrade to Pro — 3-day free trial": "الترقية إلى Pro — تجربة مجانية لمدة ٣ أيام",
        "Restore purchases": "استعادة المشتريات",
        "Manage subscription": "إدارة الاشتراك",
        "Dev Pro (debug builds only)": "Dev Pro (لنسخ التصحيح فقط)",
        "Reading": "القراءة",
        "Appearance": "المظهر",
        "Light": "فاتح",
        "Dark": "داكن",
        "Scripture text size: %d": "حجم نص الكتاب المقدس: %d",
        "Line spacing: %d": "تباعد الأسطر: %d",
        "Translation": "الترجمة",
        "%@ (public domain)": "%@ (ملك عام)",
        "Notifications": "الإشعارات",
        "Morning verse": "آية الصباح",
        "Morning time": "وقت الصباح",
        "Evening prayer": "صلاة المساء",
        "Evening time": "وقت المساء",
        "Habit": "العادة",
        "Current streak": "السلسلة الحالية",
        "Show streak": "إظهار السلسلة",
        "Your streak works fully offline. Miss a day and a grace day repairs it once a week — showing up matters more than perfection.":
            "تعمل سلسلتك بالكامل دون اتصال. إذا فاتك يوم، يصلحها يوم سماح مرة واحدة في الأسبوع — الحضور أهم من الكمال.",
        "Background music in sessions": "موسيقى الخلفية في الجلسات",
        "Scripture: World English Bible, public domain. Audio Bible: World English Bible read by Winfred W. Henson (public domain, via eBible.org). Worship: historic public-domain hymn recordings via Internet Archive. Devotionals, prayers, and stories are original to Daily Light Bible.":
            "الكتاب المقدس: World English Bible، ملك عام. الكتاب المقدس الصوتي: World English Bible بصوت Winfred W. Henson (ملك عام، عبر eBible.org). العبادة: تسجيلات ترانيم تاريخية من الملك العام عبر Internet Archive. التأملات والصلوات والقصص أصلية لتطبيق Daily Light Bible.",
        "Delete all my data": "حذف جميع بياناتي",

        // Account
        "Delete your account?": "حذف حسابك؟",
        "Delete account and synced data": "حذف الحساب والبيانات المتزامنة",
        "Your account and the library synced to it will be removed from our server. Data on this device stays, and your subscription is managed by Apple and is not affected.":
            "ستتم إزالة حسابك والمكتبة المتزامنة معه من خادمنا. تبقى البيانات على هذا الجهاز، واشتراكك تديره Apple ولن يتأثر.",
        "Signed in": "تم تسجيل الدخول",
        "Cloud sync": "المزامنة السحابية",
        "Sync now": "زامن الآن",
        "Sign out": "تسجيل الخروج",
        "Delete account": "حذف الحساب",
        "Syncing…": "جارٍ المزامنة…",
        "On · %@": "مفعّلة · %@",
        "On": "مفعّلة",
        "You are using Daily Light as a guest. Everything works, and your data stays on this device. Sign in to sync your bookmarks, notes, journal, and streak across devices.":
            "أنت تستخدم Daily Light كضيف. كل شيء يعمل، وتبقى بياناتك على هذا الجهاز. سجّل الدخول لمزامنة إشاراتك المرجعية وملاحظاتك ومذكرتك وسلسلتك عبر الأجهزة.",
        "Continue with Google": "المتابعة باستخدام Google",
        "Email": "البريد الإلكتروني",
        "Password (8+ characters)": "كلمة المرور (٨ أحرف فأكثر)",
        "Create account": "إنشاء حساب",
        "Sign in with email": "تسجيل الدخول بالبريد الإلكتروني",
        "Already have an account? Sign in": "لديك حساب بالفعل؟ سجّل الدخول",
        "New here? Create an account": "جديد هنا؟ أنشئ حسابًا",
        "Email or password is incorrect.": "البريد الإلكتروني أو كلمة المرور غير صحيحة.",
        "That email already has an account. Sign in instead.":
            "هذا البريد الإلكتروني لديه حساب بالفعل. سجّل الدخول بدلًا من ذلك.",
        "Enter a valid email and a password of at least 8 characters.":
            "أدخل بريدًا إلكترونيًا صالحًا وكلمة مرور من ٨ أحرف على الأقل.",
        "Too many attempts. Wait a minute and try again.":
            "محاولات كثيرة جدًا. انتظر دقيقة وحاول مرة أخرى.",
        "Your session expired. Sign in again.": "انتهت جلستك. سجّل الدخول مرة أخرى.",
        "Sign-in failed. Try again in a moment.": "فشل تسجيل الدخول. حاول مرة أخرى بعد لحظة.",
        "Could not reach the server. Check your connection.":
            "تعذّر الوصول إلى الخادم. تحقق من اتصالك.",
        "Apple sign-in failed. Try again.": "فشل تسجيل الدخول بـ Apple. حاول مرة أخرى.",
        "Google sign-in failed. Try again.": "فشل تسجيل الدخول بـ Google. حاول مرة أخرى.",
        "Google sign-in is not available in this build.":
            "تسجيل الدخول بـ Google غير متاح في هذه النسخة.",

        // Onboarding
        "Begin each day in the light": "ابدأ كل يوم في النور",
        "The full Bible, a daily verse and devotional, guided prayer, worship, and sleep stories — in one calm place.":
            "الكتاب المقدس كاملًا، وآية وتأمل يومي، وصلاة موجَّهة، وعبادة، وقصص للنوم — في مكان واحد هادئ.",
        "What are you hoping for?": "ما الذي تأمله؟",
        "Choose any that fit. We will shape your Today page around them.":
            "اختر ما يناسبك. سنشكّل صفحة «اليوم» حول اختياراتك.",
        "A verse to wake up to": "آية تستيقظ عليها",
        "We can send your daily verse each morning, and a gentle evening prayer reminder. Change or turn them off anytime in Settings.":
            "يمكننا إرسال آيتك اليومية كل صباح، وتذكير لطيف بصلاة المساء. غيّرها أو أوقفها في أي وقت من الإعدادات.",
        "Morning verse notification": "إشعار آية الصباح",
        "Evening prayer notification": "إشعار صلاة المساء",
        "The Bible, daily verse, and devotional are free. Pro includes the full prayer, sleep, and course library, every reading plan, the human-voice Audio Bible (real narration, not a robot), and unlimited notes — $39.99/year or $5.99/month after a 3-day free trial.":
            "الكتاب المقدس والآية اليومية والتأمل مجانية. يشمل Pro مكتبة الصلاة والنوم والدورات كاملة، وكل خطط القراءة، والكتاب المقدس الصوتي بصوت بشري (سرد حقيقي، لا صوت آلي)، وملاحظات غير محدودة — ٣٩٫٩٩ دولارًا سنويًا أو ٥٫٩٩ دولارًا شهريًا بعد تجربة مجانية لمدة ٣ أيام.",
        "See Pro plans": "عرض خطط Pro",
        "You can explore free first and upgrade anytime.":
            "يمكنك الاستكشاف مجانًا أولًا والترقية في أي وقت.",
        "Your profile": "ملفك الشخصي",
        "Sign in with Apple, Google, or email to sync your library across devices — or continue as a guest. Everything works either way.":
            "سجّل الدخول بـ Apple أو Google أو البريد الإلكتروني لمزامنة مكتبتك عبر الأجهزة — أو تابع كضيف. كل شيء يعمل في الحالتين.",
        "Continue as guest": "المتابعة كضيف",

        // Paywall & monetization
        "The full prayer, meditation, sleep story, and course library — plus every reading plan, the human-voice Audio Bible, all worship playlists, unlimited notes and highlights, and verse image sharing.":
            "مكتبة الصلاة والتأمل وقصص النوم والدورات كاملة — بالإضافة إلى كل خطط القراءة، والكتاب المقدس الصوتي بصوت بشري، وكل قوائم العبادة، وملاحظات وتظليلات غير محدودة، ومشاركة صورة الآية.",
        "Full guided prayer & meditation library": "مكتبة الصلاة الموجَّهة والتأمل كاملة",
        "Sleep stories and calming meditations": "قصص النوم وتأملات مهدئة",
        "All reading plans and short courses": "كل خطط القراءة والدورات القصيرة",
        "Human-voice Audio Bible — real narration, not a robot":
            "الكتاب المقدس الصوتي بصوت بشري — سرد حقيقي، لا صوت آلي",
        "All worship playlists — historic hymn recordings":
            "كل قوائم العبادة — تسجيلات ترانيم تاريخية",
        "Unlimited notes and highlights": "ملاحظات وتظليلات غير محدودة",
        "Verse image sharing": "مشاركة صورة الآية",
        "Before you subscribe, honestly: the Audio Bible is a real human voice. Devotionals and guided prayer, meditation, and sleep sessions are read by your device's voice, not a human recording.":
            "قبل الاشتراك، بصراحة: الكتاب المقدس الصوتي بصوت بشري حقيقي. أما التأملات وجلسات الصلاة الموجَّهة والتأمل والنوم فيقرأها صوت جهازك، لا تسجيل بشري.",
        "Yearly": "سنوي",
        "per year · about $3.33/month": "سنويًا · نحو ٣٫٣٣ دولار شهريًا",
        "Monthly": "شهري",
        "per month": "شهريًا",
        "Start 3-day free trial": "ابدأ التجربة المجانية لمدة ٣ أيام",
        "Subscriptions are not available yet. Please try again later.":
            "الاشتراكات غير متاحة بعد. يرجى المحاولة مرة أخرى لاحقًا.",
        "3 days free, then %@ unless cancelled. Payment is charged to your Apple ID when the trial ends. The subscription renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in Settings → Apple ID → Subscriptions.":
            "٣ أيام مجانًا، ثم %@ ما لم يتم الإلغاء. تُخصم الدفعة من Apple ID الخاص بك عند انتهاء التجربة. يتجدد الاشتراك تلقائيًا ما لم يتم إلغاؤه قبل ٢٤ ساعة على الأقل من نهاية الفترة الحالية. يمكنك الإدارة أو الإلغاء في أي وقت من الإعدادات ← Apple ID ← الاشتراكات.",
        "%@/year": "%@/سنة",
        "%@/month": "%@/شهر",
        "Purchase could not be completed. Please try again.":
            "تعذّر إتمام الشراء. يرجى المحاولة مرة أخرى.",
        "Support is not available yet. Please try again later.":
            "الدعم غير متاح بعد. يرجى المحاولة مرة أخرى لاحقًا.",
        "God bless you. Thank you for supporting Daily Light Bible.":
            "باركك الله. شكرًا لدعمك Daily Light Bible.",
        "No active Pro subscription was found for this Apple ID.":
            "لم يتم العثور على اشتراك Pro نشط لهذا Apple ID.",
        "Restore could not be completed. Please try again.":
            "تعذّرت الاستعادة. يرجى المحاولة مرة أخرى.",
        "Bless the Developer": "بارك المطوّر",
        "Daily Light Bible is made by one developer. If this app blesses you, you can bless the developer back — God bless you.":
            "Daily Light Bible من صنع مطوّر واحد. إذا باركك هذا التطبيق، يمكنك أن تبارك المطوّر بالمقابل — باركك الله.",
        "Bless the Developer · %@": "بارك المطوّر · %@",
        "One-time tip. It unlocks no features — Pro is separate above.":
            "إكرامية لمرة واحدة. لا تفتح أي ميزات — Pro منفصل أعلاه.",

        // Notifications
        "End the day in peace — a short prayer and a psalm for the night are waiting.":
            "اختم اليوم بسلام — صلاة قصيرة ومزمور لليل في انتظارك.",

        // Goals, journal categories, topics & devotional themes (labels only;
        // the stored English values are unchanged)
        "Grow closer to God": "الاقتراب أكثر من الله",
        "Find peace in anxiety": "إيجاد السلام وسط القلق",
        "Read the Bible daily": "قراءة الكتاب المقدس يوميًا",
        "Pray more consistently": "الصلاة بانتظام أكبر",
        "Sleep better": "نوم أفضل",
        "Heal and forgive": "الشفاء والمغفرة",
        "Build a morning habit": "بناء عادة صباحية",
        "Gratitude": "الامتنان",
        "Family": "العائلة",
        "Health": "الصحة",
        "Work": "العمل",
        "Guidance": "الإرشاد",
        "Others": "آخرون",
        "Personal": "شخصي",
        "Anxiety": "القلق",
        "Morning": "الصباح",
        "Evening": "المساء",
        "Grief": "الحزن",
        "Healing": "الشفاء",
        "Forgiveness": "المغفرة",
        "Peace": "السلام",
        "Sleep": "النوم",
        "Courage": "الشجاعة",
        "Provision": "التدبير",
        "Hope": "الرجاء",
        "Comfort": "التعزية",
        "Strength": "القوة",
        "Joy": "الفرح",
        "Loneliness": "الوحدة",
        "Love": "المحبة",
        "Renewal": "التجديد",
        "Fear": "الخوف",
        "Rest": "الراحة",
        "Identity": "الهوية",
        "Wisdom": "الحكمة",
        "Trust": "الثقة",
        "Growth": "النمو",
        "Purpose": "الهدف",
        "Calling": "الدعوة",
        "Worth": "القيمة",
        "Contentment": "القناعة",
        "Holiness": "القداسة",
        "Meditation": "تأمل",
        "Keep your streak alive": "حافظ على سلسلتك",
        "A gentle minute in the Word keeps today in your streak.": "دقيقة هادئة في الكلمة تحفظ يومك في السلسلة.",
        "Enjoying Daily Light?": "هل تستمتع بـ Daily Light؟",
        "You finished today's devotional. Pro adds the human-voice Audio Bible, the full prayer and sleep library, and every reading plan.": "أنهيت تأمل اليوم. يضيف Pro الكتاب المقدس الصوتي بصوت بشري، ومكتبة الصلاة والنوم كاملة، وكل خطط القراءة.",
        "Not today": "ليس اليوم",
        "Forgot password?": "نسيت كلمة المرور؟",
        "Send reset code": "إرسال رمز إعادة التعيين",
        "Reset code": "رمز إعادة التعيين",
        "New password (8+ characters)": "كلمة مرور جديدة (٨ أحرف فأكثر)",
        "Reset password": "إعادة تعيين كلمة المرور",
        "If that email has an account, a reset code is on its way. It expires in 30 minutes.": "إذا كان لهذا البريد حساب، فإن رمز إعادة التعيين في طريقه إليك. تنتهي صلاحيته خلال ٣٠ دقيقة.",
        "Password reset by email is not available yet. Sign in with Apple or Google, or contact support for help.": "إعادة تعيين كلمة المرور بالبريد غير متاحة بعد. سجّل الدخول بـ Apple أو Google، أو تواصل مع الدعم للمساعدة.",
        "That reset code is invalid or expired. Request a new one.": "رمز إعادة التعيين غير صالح أو منتهي الصلاحية. اطلب رمزًا جديدًا.",
        "Password reset. Sign in with your new password.": "تمت إعادة تعيين كلمة المرور. سجّل الدخول بكلمة المرور الجديدة.",
    ]
}

private struct L10nKey: EnvironmentKey {
    static let defaultValue = L10n(lang: LanguagePref.stored.resolved)
}

extension View {
    /// Sheets do not reliably inherit the root language environment on
    /// every iOS version; apply this to sheet content explicitly.
    func dailyLightLocalized(_ store: LightStore) -> some View {
        environment(\.l10n, store.l10n)
            .environment(\.layoutDirection, store.lang.layoutDirection)
            .environment(\.locale, store.lang.locale)
    }
}

extension EnvironmentValues {
    var l10n: L10n {
        get { self[L10nKey.self] }
        set { self[L10nKey.self] = newValue }
    }
}
